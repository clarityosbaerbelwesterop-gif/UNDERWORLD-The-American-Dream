"""Generic hero bake (T-WPN-03): the hero-pistol method (T-ART-05, weapons/baker.py) for every generated asset.

Input: the low-poly game parts a grammar generator built (any Principled materials, tiling UVs).
  1. high-poly bake source per part = copy + rounded angle-limited bevel + face-area weighted normals
     (the 'no razor-sharp CG edges' tell), materials and tiling UVs kept
  2. low-poly finish: triangulated (same triangulation for bake and glTF), hard edges > 30 deg = UV seams,
     ONE shared atlas for all parts
  3. Cycles CPU selected-to-active bakes: base colour / roughness / metallic with curvature edge wear
     (Bevel-node curvature x noise breakup: handled edges polish brighter and smoother on metal, lighter on
     wood/polymer, painted surfaces chip to bare metal), tangent normal (bevels + every material normal map),
     ambient occlusion; cavity darkening + dilation from weapons/baker.post
  4. ONE glTF material M_<name> (D / N / ORM), baked at 2x and box-filtered to `out_size` (TD-036: weapons
     ship 1024^2), the tiling materials are dropped (fewer draw calls)
Material custom property `uw_wear` = "chip" marks paint over metal; "none" disables wear for that material.
Emissive materials (signal lenses, lamps, screens - Emission Strength > 0) and materials with `uw_keep` = 1
keep their own slot after the bake (T-PROP-02): a baked atlas cannot glow, and the game swaps those materials.
"""
import math
import os
import tempfile
import time

import bmesh
import bpy
import numpy as np

from ..characters import pbr_textures as PBR
from ..weapons import baker as BK

LP_SHARP_DEG = 30.0


def _hp_copy(lp, bevel_w, segs):
    me = lp.data.copy()
    hp = bpy.data.objects.new(lp.name + "_HP", me)
    bpy.context.scene.collection.objects.link(hp)
    hp.matrix_world = lp.matrix_world.copy()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-6)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    m = hp.modifiers.new("Bevel", "BEVEL")
    m.width, m.segments, m.limit_method = bevel_w, segs, "ANGLE"
    m.angle_limit = math.radians(LP_SHARP_DEG)
    m.profile, m.miter_outer, m.use_clamp_overlap = 0.5, "MITER_ARC", True
    w = hp.modifiers.new("WN", "WEIGHTED_NORMAL")
    w.mode, w.keep_sharp, w.weight = "FACE_AREA", True, 100
    _apply(hp)
    return hp


def _apply(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def _finish_lp(lp):
    bm = bmesh.new()
    bm.from_mesh(lp.data)
    # no remove_doubles: welding touching shells (barrel + rib) gives edges with > 2 faces (NON_MANIFOLD)
    bmesh.ops.dissolve_degenerate(bm, dist=1e-7, edges=bm.edges)
    bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="BEAUTY", ngon_method="BEAUTY")
    bm.to_mesh(lp.data)
    bm.free()
    me = lp.data
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(LP_SHARP_DEG))
    for e in me.edges:
        e.use_seam = e.use_edge_sharp
    atlas = me.uv_layers.new(name="UW_Atlas")
    me.uv_layers.active = atlas
    atlas.active_render = True
    return atlas


# ------------------------------------------------------------------ bake shader chain (per HP material)
def _src(nt, bsdf, name, kind):
    s = bsdf.inputs[name]
    if s.links:
        return s.links[0].from_socket
    if kind == "rgb":
        n = nt.nodes.new("ShaderNodeRGB")
        n.outputs[0].default_value = tuple(s.default_value)
    else:
        n = nt.nodes.new("ShaderNodeValue")
        n.outputs[0].default_value = float(s.default_value)
    return n.outputs[0]


def _math(nt, op, a, b=None, clamp=False):
    n = nt.nodes.new("ShaderNodeMath")
    n.operation, n.use_clamp = op, clamp
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            n.inputs[i].default_value = float(v)
        else:
            nt.links.new(v, n.inputs[i])
    return n.outputs[0]


def _mix_rgb(nt, fac, a, b):
    n = nt.nodes.new("ShaderNodeMix")
    n.data_type = "RGBA"
    nt.links.new(fac, n.inputs[0])
    for sock, v in ((n.inputs[6], a), (n.inputs[7], b)):
        if isinstance(v, tuple):
            sock.default_value = v
        else:
            nt.links.new(v, sock)
    return n.outputs[2]


def _edge_mask(nt, radius, noise_scale, amount):
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.samples = 8
    bev.inputs["Radius"].default_value = radius
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    nt.links.new(bev.outputs[0], dot.inputs[0])
    nt.links.new(geo.outputs["Normal"], dot.inputs[1])
    curv = _math(nt, "SUBTRACT", 1.0, dot.outputs["Value"])
    rng = nt.nodes.new("ShaderNodeMapRange")
    rng.inputs[1].default_value, rng.inputs[2].default_value = 0.01, 0.10
    nt.links.new(curv, rng.inputs[0])
    tc = nt.nodes.new("ShaderNodeTexCoord")
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = noise_scale
    noise.inputs["Detail"].default_value = 6.0
    nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])
    brk = nt.nodes.new("ShaderNodeMapRange")
    brk.inputs[1].default_value, brk.inputs[2].default_value = 0.38, 0.62
    nt.links.new(noise.outputs["Fac"], brk.inputs[0])
    m = _math(nt, "MULTIPLY", rng.outputs[0], brk.outputs[0])
    return _math(nt, "MULTIPLY", m, amount, clamp=True)


def _bake_chain(mat, radius, noise_scale, amount):
    """-> {albedo, rough, metal} output sockets with edge wear applied (cached on the material)."""
    nt = mat.node_tree
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        raise RuntimeError(f"hero_bake: material {mat.name} has no Principled BSDF")
    base, rough, metal = _src(nt, bsdf, "Base Color", "rgb"), _src(nt, bsdf, "Roughness", "v"), _src(nt, bsdf, "Metallic", "v")
    wear = mat.get("uw_wear", "auto")
    if wear == "none" or amount <= 0:
        return {"albedo": base, "rough": rough, "metal": metal}
    mask = _edge_mask(nt, radius, noise_scale, amount)
    if wear == "chip":                                   # paint over steel: edges chip to bare metal
        albedo = _mix_rgb(nt, mask, base, (0.56, 0.57, 0.58, 1.0))
        rough_o = _math(nt, "ADD", _math(nt, "MULTIPLY", rough, _math(nt, "SUBTRACT", 1.0, mask)),
                        _math(nt, "MULTIPLY", mask, 0.32))
        metal_o = _math(nt, "MAXIMUM", metal, mask)
        return {"albedo": albedo, "rough": rough_o, "metal": metal_o}
    # handled edges: metal polishes (brighter, smoother), dielectrics lighten a little
    light = nt.nodes.new("ShaderNodeMix")
    light.data_type, light.blend_type = "RGBA", "SCREEN"
    nt.links.new(base, light.inputs[6])
    light.inputs[7].default_value = (0.42, 0.42, 0.42, 1.0)
    light.inputs[0].default_value = 1.0
    f_alb = _math(nt, "MULTIPLY", mask, _math(nt, "ADD", 0.45, _math(nt, "MULTIPLY", metal, 0.55)))
    albedo = _mix_rgb(nt, f_alb, base, light.outputs[2])
    k = _math(nt, "ADD", 0.22, _math(nt, "MULTIPLY", metal, 0.33))           # 0.22 dielectric .. 0.55 metal
    rough_o = _math(nt, "MULTIPLY", rough, _math(nt, "SUBTRACT", 1.0, _math(nt, "MULTIPLY", mask, k)), clamp=True)
    return {"albedo": albedo, "rough": rough_o, "metal": metal}


# ------------------------------------------------------------------ bake
def _bake(pairs, res, samples_ao, cage, max_ray, chains):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.use_denoising = False
    sc.render.bake.margin_type = "EXTEND"
    if sc.world is None:
        sc.world = bpy.data.worlds.new("UW_BakeWorld")
    sc.world.light_settings.distance = max_ray * 12.0
    ims = {k: BK._img(f"UW_hb_{k}", res, k == "albedo") for k in ("albedo", "normal", "rough", "metal", "ao")}
    tmat = bpy.data.materials.new("UW_HeroBakeTarget")
    tmat.use_nodes = True
    tex = tmat.node_tree.nodes.new("ShaderNodeTexImage")
    saved, saved_idx = {}, {}
    for nm, (hp, lp) in pairs.items():
        saved[nm] = [s.material for s in lp.material_slots]
        ix = np.zeros(len(lp.data.polygons), np.int32)
        lp.data.polygons.foreach_get("material_index", ix)
        saved_idx[nm] = ix              # materials.clear() resets every face to slot 0
        lp.data.materials.clear()
        lp.data.materials.append(tmat)
    times = {}

    def run(key, typ, samples, emit=None, **kw):
        tex.image = ims[key]
        tmat.node_tree.nodes.active = tex
        sc.cycles.samples = samples
        t0 = time.time()
        for i, (nm, (hp, lp)) in enumerate(pairs.items()):
            swaps = []
            if emit:
                for mat in {s.material for s in hp.material_slots if s.material}:
                    nt = mat.node_tree
                    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
                    prev = out.inputs["Surface"].links[0].from_socket if out.inputs["Surface"].links else None
                    em = nt.nodes.new("ShaderNodeEmission")
                    nt.links.new(chains[mat.name][emit], em.inputs["Color"])
                    nt.links.new(em.outputs[0], out.inputs["Surface"])
                    swaps.append((nt, out, prev, em))
            for o in sc.objects:
                o.select_set(False)
                o.hide_render = o not in (hp, lp)
            hp.select_set(True)
            lp.select_set(True)
            bpy.context.view_layer.objects.active = lp
            for a in ("visible_camera", "visible_diffuse", "visible_glossy", "visible_shadow", "visible_transmission"):
                setattr(lp, a, False)
            bpy.ops.object.bake(type=typ, use_selected_to_active=True, cage_extrusion=cage, max_ray_distance=max_ray,
                                margin=6, use_clear=(i == 0), **kw)
            for a in ("visible_camera", "visible_diffuse", "visible_glossy", "visible_shadow", "visible_transmission"):
                setattr(lp, a, True)
            for nt, out, prev, em in swaps:
                if prev is not None:
                    nt.links.new(prev, out.inputs["Surface"])
                nt.nodes.remove(em)
        times[key] = round(time.time() - t0, 1)
        print(f"[HERO-BAKE] {key} {times[key]} s", flush=True)

    run("albedo", "EMIT", 4, emit="albedo")
    run("rough", "EMIT", 4, emit="rough")
    run("metal", "EMIT", 4, emit="metal")
    run("normal", "NORMAL", 8, normal_space="TANGENT")
    run("ao", "AO", samples_ao)
    for o in sc.objects:
        o.hide_render = False
    out = {k: BK.px(im) for k, im in ims.items()}
    for nm, (hp, lp) in pairs.items():
        lp.data.materials.clear()
        for m in saved[nm]:
            lp.data.materials.append(m)
        lp.data.polygons.foreach_set("material_index", saved_idx[nm])   # labels / lamps keep their slot
    for im in ims.values():
        bpy.data.images.remove(im)
    bpy.data.materials.remove(tmat)
    return out, times


def _kept(mat, labels=True):
    """True for materials that must survive the bake as their own slot (emissive or uw_keep).
    labels=False ignores uw_keep: a label atlas on a tiny object (cash bundle) is better baked than kept."""
    if mat is None:
        return False
    if labels and int(mat.get("uw_keep", 0)):
        return True
    b = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if mat.use_nodes else None
    if b is None:
        return False
    col = b.inputs["Emission Color"].default_value
    return b.inputs["Emission Strength"].default_value > 0.0 and max(col[0], col[1], col[2]) > 0.0


def _down(a, f):
    if f == 1:
        return a
    h, w, c = a.shape
    return a.reshape(h // f, f, w // f, f, c).mean(axis=(1, 3))


def _pack(name, rgb, non_color, fmt, quality=92):
    h, w = rgb.shape[:2]
    im = bpy.data.images.new(name + "_tmp", w, h, alpha=False)
    im.colorspace_settings.name = "Non-Color" if non_color else "sRGB"
    rgba = np.concatenate([np.clip(rgb, 0, 1), np.ones((h, w, 1), np.float32)], axis=2).astype(np.float32)
    im.pixels.foreach_set(rgba.ravel())
    ext = ".jpg" if fmt == "JPEG" else ".png"
    with tempfile.TemporaryDirectory(prefix="uwp_hb_") as td:
        path = os.path.join(td, name + ext)
        im.filepath_raw, im.file_format = path, fmt
        im.save(filepath=path, quality=quality) if fmt == "JPEG" else im.save(filepath=path)
        bpy.data.images.remove(im)
        out = bpy.data.images.load(path, check_existing=False)
        out.name = name
        out.colorspace_settings.name = "Non-Color" if non_color else "sRGB"
        out.pack()
    return out


def hero_bake(name, objs, out_size=1024, supersample=2, bevel_w=0.0008, bevel_segs=3, samples_ao=32,
              wear=1.0, uv_margin=0.004, fast=None, keep_labels=True):
    """objs: {part_name: low-poly object}. Replaces every part's materials with one baked M_<name>.
    Returns stats dict. UWP_HERO_FAST=1 -> 256 px / 4 AO samples (iteration only, never commit)."""
    t0 = time.time()
    fast = os.environ.get("UWP_HERO_FAST") == "1" if fast is None else fast
    res = 256 if fast else out_size * supersample
    samples_ao = 4 if fast else samples_ao
    parts = {k: o for k, o in objs.items() if o is not None and o.type == "MESH" and len(o.data.polygons)}
    hps = {k: _hp_copy(o, bevel_w, bevel_segs) for k, o in parts.items()}
    for o in parts.values():
        _finish_lp(o)
    BK.unwrap(list(parts.values()), LP_SHARP_DEG + 1, margin=uv_margin, correct_aspect=False)  # square atlas
    size = max(max(o.dimensions) for o in parts.values())
    chains = {}
    for hp in hps.values():
        for s in hp.material_slots:
            if s.material and s.material.name not in chains:
                chains[s.material.name] = _bake_chain(s.material, bevel_w * 2.5, 60.0 / max(size, 0.05), wear)
    maps, times = _bake({k: (hps[k], parts[k]) for k in parts}, res, samples_ao,
                        cage=bevel_w * 2.0, max_ray=bevel_w * 5.0 + 0.002, chains=chains)
    D, N, ORM, cover = BK.post(maps)
    f = 1 if fast else supersample
    D, ORM = _down(D, f), _down(ORM, f)
    N = _down(N * 2.0 - 1.0, f)
    N = N / np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-6) * 0.5 + 0.5
    mat = PBR.make_pbr_material(f"M_{name}", _pack(f"T_{name}_D", D, False, "JPEG", 94),
                                _pack(f"T_{name}_N", N, True, "PNG"),
                                _pack(f"T_{name}_ORM", ORM, True, "JPEG", 94), normal_strength=1.0)
    old = set()
    for k, lp in parts.items():
        me = lp.data
        atlas, uv0 = me.uv_layers["UW_Atlas"], me.uv_layers[0]
        buf = np.empty(len(me.loops) * 2, np.float32)
        atlas.data.foreach_get("uv", buf)
        slots = [s.material for s in lp.material_slots]
        keep_slot = np.array([_kept(m, keep_labels) for m in slots] or [False], bool)
        pidx = np.zeros(len(me.polygons), np.int32)
        me.polygons.foreach_get("material_index", pidx)
        keep_poly = keep_slot[np.clip(pidx, 0, len(keep_slot) - 1)]
        if keep_poly.any():          # kept faces (labels, lamps) keep their own UVs - a label atlas needs them
            tot = np.zeros(len(me.polygons), np.int32)
            me.polygons.foreach_get("loop_total", tot)
            start = np.zeros(len(me.polygons), np.int32)
            me.polygons.foreach_get("loop_start", start)
            orig = np.empty_like(buf)
            uv0.data.foreach_get("uv", orig)
            b2, o2 = buf.reshape(-1, 2), orig.reshape(-1, 2)
            for pi in np.nonzero(keep_poly)[0]:
                b2[start[pi]:start[pi] + tot[pi]] = o2[start[pi]:start[pi] + tot[pi]]
        uv0.data.foreach_set("uv", buf)
        me.uv_layers.remove(me.uv_layers["UW_Atlas"])
        me.uv_layers.active = me.uv_layers[0]
        me.uv_layers[0].active_render = True
        slots = [s.material for s in lp.material_slots]
        kept = [m for m in dict.fromkeys(slots) if _kept(m, keep_labels)]
        idx = np.zeros(len(me.polygons), np.int32)
        me.polygons.foreach_get("material_index", idx)
        remap = np.array([1 + kept.index(m) if m in kept else 0 for m in slots] or [0], np.int32)
        idx = remap[np.clip(idx, 0, len(remap) - 1)]
        old |= {m for m in slots if m and m not in kept}
        me.materials.clear()
        me.materials.append(mat)
        for m in kept:
            me.materials.append(m)
        me.polygons.foreach_set("material_index", idx)
        lp["uw_allow_uv_overlap"] = 0
        lp["uw_hero_baked"] = 1
    for hp in hps.values():
        me = hp.data
        bpy.data.objects.remove(hp)
        bpy.data.meshes.remove(me)
    for m in old:
        if m.users == 0:
            bpy.data.materials.remove(m)
    stats = {"res": res, "out": D.shape[0], "coverage": round(cover, 3), "times": times,
             "seconds": round(time.time() - t0, 1)}
    print(f"[HERO-BAKE] {name}: {stats}", flush=True)
    return stats
