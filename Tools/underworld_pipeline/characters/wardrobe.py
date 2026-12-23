"""Real garments for every character (T-LOOK-08 / T-CHAR-02).

The spec lists what a person wears, from the skin outwards:

    "wardrobe": [
      {"part": "TShirt", "asset": "shirts01/clothes/toigo_basic_tucked_t-shirt", "color": [0.44, 0.44, 0.45]},
      {"part": "Boots",  "asset": "shoes03/clothes/mindfront_shoes_biker_boots_male", "tris": 4000, ...},
      {"part": "Jeans",  "asset": "pants02/clothes/mindfront_male_trousers_1", ...},
      {"part": "Jacket", "asset": "own:UW_Bomber", ...}
    ]

Assets are MakeHuman clothes (.mhclo, CC0 or CC-BY, see Docs/ASSET_LICENSES.md) from the packs in
.cache/uwp_sources/mh_packs, or our own pieces in the same format ("own:<name>" =
Blender/Source/Characters/Wardrobe/<name>/). A .mhclo binds every vertex to the MakeHuman base mesh,
so one garment fits every body we morph and inherits its skin weights exactly.

The list order is the layer order. Later pieces lie on top: what they hide is removed (skin first,
then the inner garments), what pokes through is tucked in. No garment is ever inflated to hide a fault.
"""
import glob
import heapq
import math
import os

import bpy  # first: with the bpy wheel, bmesh and mathutils only exist after it
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from underworld_pipeline.characters import pbr_textures as PBR
from underworld_pipeline.characters import wardrobe_maps as MAPS
from underworld_pipeline.characters.wardrobe_maps import WardrobeError

OWN_ROOT = os.path.join("Blender", "Source", "Characters", "Wardrobe")
# header texts that rule an item out even when its pack is labelled CC0 / CC-BY
BAD_LICENCE = ("agpl", "noncommercial", "non-commercial", "by-nc", "by nc")
MAP_KEYS = {"diffusetexture": "diffuse", "normalmaptexture": "normal", "bumpmaptexture": "bump", "ormtexture": "orm"}


def asset_dir(cache_dir, repo_root, ref):
    if ref.startswith("own:"):
        return os.path.join(repo_root, OWN_ROOT, ref[4:])
    if ref.startswith("sys:"):
        return os.path.join(cache_dir, "makehuman_system_assets", ref[4:])
    return os.path.join(cache_dir, "mh_packs", ref)


def find_asset(cache_dir, repo_root, ref):
    """-> dict(mhclo, folder, diffuse, normal, bump, author, license). Fails closed."""
    d = asset_dir(cache_dir, repo_root, ref)
    clo = sorted(glob.glob(os.path.join(glob.escape(d), "*.mhclo")))
    if len(clo) != 1:
        raise WardrobeError(f"garment '{ref}': {len(clo)} .mhclo files in {d}; "
                            "run Tools/underworld_pipeline/fetch_sources.py --groups wardrobe")
    out = {"ref": ref, "mhclo": clo[0], "folder": d, "author": "", "license": ""}
    mat = ""
    with open(clo[0], encoding="utf-8", errors="ignore") as f:
        head = []
        for line in f:
            if line.startswith("verts "):
                break
            head.append(line)
    text = "".join(head)
    if any(b in text.lower() for b in BAD_LICENCE):
        raise WardrobeError(f"garment '{ref}' carries a licence we may not ship")
    for line in head:
        k = line.strip().lstrip("#").strip()
        low = k.lower()
        if low.startswith("author"):
            out["author"] = k.split(None, 1)[1].strip(" :") if " " in k else ""
        elif low.startswith("license"):
            out["license"] = k.split(None, 1)[1].strip(" :") if " " in k else ""
        elif low.startswith("material "):
            mat = k.split(None, 1)[1].strip()
    mats = [os.path.join(d, mat)] if mat and os.path.isfile(os.path.join(d, mat)) else sorted(glob.glob(os.path.join(glob.escape(d), "*.mhmat")))
    if mats:
        with open(mats[0], encoding="utf-8", errors="ignore") as f:
            for line in f:
                k = line.split(None, 1)
                if len(k) == 2 and k[0].lower() in MAP_KEYS:
                    p = os.path.join(d, os.path.basename(k[1].strip()))
                    if os.path.isfile(p):
                        out[MAP_KEYS[k[0].lower()]] = p
    # toigo's packs ship tangent normal maps in the bump slot ("...-NORM.png", "...-norm.png")
    if "normal" not in out and "norm" in os.path.basename(out.get("bump", "")).lower():
        out["normal"] = out["bump"]
    return out


def _apply(ob, mod):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier=mod.name)


def triangles(ob):
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


def clean_mesh(ob):
    """What a quadric collapse leaves behind: loose edges, three faces on one edge, two fans on one vertex.

    Only connections are cut; no face moves, UVs and weights stay. -> number of repaired places
    """
    import bmesh
    if ob.data.shape_keys:
        return 0
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    n = 0
    fat = [e for e in bm.edges if len(e.link_faces) > 2]
    if fat:
        n += len(fat)
        bmesh.ops.split_edges(bm, edges=fat)
    wire = [e for e in bm.edges if not e.link_faces]
    if wire:
        n += len(wire)
        bmesh.ops.delete(bm, geom=wire, context="EDGES")
    for v in [v for v in bm.verts if v.link_faces and not v.is_manifold]:
        rims = [e for e in v.link_edges if len(e.link_faces) == 1]
        fans = _fans(v)
        if fans > 1:
            n += 1
            bmesh.utils.vert_separate(v, rims or list(v.link_edges))
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        n += len(loose)
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    if n:
        bm.to_mesh(ob.data)
        ob.data.update()
    bm.free()
    return n


def _fans(v):
    """How many separate fans of faces meet in this vertex."""
    left, fans = set(v.link_faces), 0
    while left:
        fans += 1
        todo = [left.pop()]
        while todo:
            f = todo.pop()
            for e in f.edges:
                if v in e.verts:
                    for g in e.link_faces:
                        if g in left:
                            left.discard(g)
                            todo.append(g)
    return fans


def reduce_to(ob, target_tris):
    """Quadric collapse to a triangle target (UVs and weights are interpolated); never adds triangles."""
    have = triangles(ob)
    if not target_tris or have <= target_tris:
        return have
    if ob.data.shape_keys:
        raise WardrobeError(f"{ob.name}: cannot reduce a mesh with shape keys")
    m = ob.modifiers.new("Reduce", "DECIMATE")
    m.ratio = target_tris / have
    m.use_collapse_triangulate = True
    _apply(ob, m)
    return triangles(ob)


def smooth_surface(ob, levels):
    if levels:
        m = ob.modifiers.new("Smooth", "SUBSURF")
        m.levels = m.render_levels = int(levels)
        m.boundary_smooth = "PRESERVE_CORNERS"
        _apply(ob, m)


def mark_hems(ob, deg=80.0):
    """Edges folded tighter than `deg` stay crisp: averaged normals smear light across hems and soles."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    c = math.cos(math.radians(deg))
    n = 0
    for e in bm.edges:
        fs = e.link_faces
        sharp = len(fs) == 2 and fs[0].normal.dot(fs[1].normal) < c
        e.smooth = not sharp
        n += sharp
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    return n


def _bvh(ob):
    me = ob.data
    return BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [tuple(p.vertices) for p in me.polygons])


def opening_distance(ob):
    """Distance (m, along the cloth) of every vertex to the nearest edge of the garment.

    An edge is an open border or a hem that folds back on itself (closed shells with a lining).
    """
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    dist = [math.inf] * len(bm.verts)
    heap = []
    for e in bm.edges:
        fs = e.link_faces
        if len(fs) != 2 or fs[0].normal.dot(fs[1].normal) < -0.85:
            for v in e.verts:
                if dist[v.index] > 0.0:
                    dist[v.index] = 0.0
                    heap.append((0.0, v.index))
    bm.verts.ensure_lookup_table()
    heapq.heapify(heap)
    while heap:
        d, i = heapq.heappop(heap)
        if d > dist[i]:
            continue
        v = bm.verts[i]
        for e in v.link_edges:
            j = e.other_vert(v).index
            nd = d + e.calc_length()
            if nd < dist[j]:
                dist[j] = nd
                heapq.heappush(heap, (nd, j))
    bm.free()
    return dist


def _covering(trees, origin, direction, reach, start):
    """True if the look ends on cloth that is further from its own edge than one can peer in there.

    A tight cuff hides the skin right behind its edge, a wide hem does not: the allowance grows with the
    gap between skin and cloth, up to the garment's margin.
    """
    for tree, faces, dist, margin in trees:
        o, gone = origin, 0.0
        while gone < reach:
            loc, _, f, d = tree.ray_cast(o, direction, reach - gone)
            if loc is None:
                break
            gone += d
            if min(dist[i] for i in faces[f]) > min(margin, 0.010 + 2.5 * max(0.0, gone - start)):
                return True
            o = loc + direction * 1e-4
            gone += 1e-4
    return False


def hidden_vertices(inner, outers, reach=0.13, start=0.012, tilt_deg=32.0):
    """Vertices of `inner` that lie under closed cloth: outers = [(object, margin_m), ...].

    Straight out and tilted to four sides, every look must end on cloth that is at least margin_m away
    from a hem, cuff, collar or open front. So the skin next to every opening stays (the packs' own
    delete lists cut it away and left black holes), and nothing shows when the cloth slides in motion.
    """
    trees = []
    for ob, margin in outers:
        trees.append((_bvh(ob), [tuple(p.vertices) for p in ob.data.polygons], opening_distance(ob), margin))
    if not trees:
        return set()
    s, c = math.sin(math.radians(tilt_deg)), math.cos(math.radians(tilt_deg))
    looks = [Vector((0, 0, 1)), Vector((s, 0, c)), Vector((-s, 0, c)), Vector((0, s, c)), Vector((0, -s, c))]
    hidden = set()
    for v in inner.data.vertices:
        n = v.normal
        if n.length < 1e-6:
            continue
        q = n.to_track_quat("Z", "Y")
        o = v.co - n * start
        if all(_covering(trees, o, q @ d, reach, start) for d in looks):
            hidden.add(v.index)
    return hidden


def inside_shoes(body, shoe, below=0.012):
    """Skin of a foot in a closed shoe: everything lower than the shoe's opening."""
    dist = opening_distance(shoe)
    out = set()
    for side in (1, -1):
        rim = [v.co for v, d in zip(shoe.data.vertices, dist) if d == 0.0 and v.co.x * side > 0]
        rim = [c for c in rim if c.z > 0.06]
        if rim:
            top = min(c.z for c in rim) - below
            out |= {v.index for v in body.data.vertices if v.co.x * side > 0 and v.co.z < top}
    return out


def inside_trousers(body, legs, below=0.030, above=0.030):
    """Skin inside closed trousers, from under the waistband to above the leg openings.

    Looks from the skin outwards miss the crotch, where the legs bend away from the cloth: when he
    runs or crouches skin would shine through exactly there.
    """
    rim = [v.co.z for v, d in zip(legs.data.vertices, opening_distance(legs)) if d == 0.0]
    if not rim:
        return set()
    mid = (min(rim) + max(rim)) / 2
    top = min(z for z in rim if z > mid) - below
    foot = max(z for z in rim if z <= mid) + above
    leg = {g.index for g in body.vertex_groups
           if g.name == "Hips" or g.name.endswith(("UpperLeg", "LowerLeg"))}
    out = set()
    for v in body.data.vertices:
        if foot < v.co.z < top and sum(g.weight for g in v.groups if g.group in leg) > 0.5:
            out.add(v.index)
    return out


def cull_hidden(inner, outers, also=(), **kw):
    """Delete the faces of `inner` whose every corner is hidden; islands of a few faces go with them."""
    hid = hidden_vertices(inner, outers, **kw) | set(also)
    if not hid:
        return 0
    bm = bmesh.new()
    bm.from_mesh(inner.data)
    dead = {f for f in bm.faces if all(v.index in hid for v in f.verts)}
    # a scrap of up to 12 faces surrounded by removed ones is a miss of the looks, not a visible part
    seen = set()
    for f0 in bm.faces:
        if f0 in dead or f0 in seen:
            continue
        part, stack, touches_dead = [], [f0], False
        seen.add(f0)
        while stack:
            f = stack.pop()
            part.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g in dead:
                        touches_dead = True
                    elif g not in seen:
                        seen.add(g)
                        stack.append(g)
        if touches_dead and len(part) <= 40:
            dead.update(part)
    n = len(dead)
    bmesh.ops.delete(bm, geom=list(dead), context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(inner.data)
    bm.free()
    inner.data.update()
    return n


def tuck_under(inner, outer, margin=0.0025, probe=0.03, border_hops=1, rounds=3):
    """Move vertices of `inner` that lie outside `outer` back underneath it (all shape keys follow)."""
    from underworld_pipeline.characters.clothing import _border_face_indices
    border = _border_face_indices(outer, hops=border_hops)
    tree = _bvh(outer)
    moved = set()
    me = inner.data
    for _ in range(rounds):
        n_round = 0
        for v in me.vertices:
            hit = tree.find_nearest(v.co, probe)
            if hit[0] is None or hit[2] in border:
                continue
            loc, nrm = hit[0], hit[1]
            out = (v.co - loc).dot(nrm)
            if out > -margin:
                step = nrm * (-margin - out)
                if out < 0 and step.length < 2e-4:
                    continue
                v.co += step
                if me.shape_keys:
                    for kb in me.shape_keys.key_blocks:
                        kb.data[v.index].co += step
                moved.add(v.index)
                n_round += 1
        if not n_round:
            break
    me.update()
    return len(moved)


def sole_height(mh, asset):
    """How far the sole of a shoe reaches below the bare foot (metres)."""
    ob, _ = mh.load_mhclo(asset["mhclo"], "UW_SoleProbe", inherit_shapes=False)
    low = min(v.co.z for v in ob.data.vertices)
    foot = float(mh.verts_bl[mh.body_vert_indices, 2].min())
    me = ob.data
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    return max(0.0, foot - low)


def uv_polygons(ob):
    uv = ob.data.uv_layers.active.data
    return [[tuple(uv[li].uv) for li in p.loop_indices] for p in ob.data.polygons]


def texel_density(ob, size):
    uv = ob.data.uv_layers.active.data
    me = ob.data
    me.calc_loop_triangles()
    a_uv = a_3d = 0.0
    for t in me.loop_triangles:
        p = [uv[i].uv for i in t.loops]
        a_uv += abs((p[1] - p[0]).cross(p[2] - p[0])) * 0.5
        a_3d += t.area
    return size * math.sqrt(a_uv / max(a_3d, 1e-9))


def bake_ao(ob, size=512, samples=48, distance=0.10):
    """Ambient occlusion of one garment with everything else the person wears still in the scene."""
    sc = bpy.context.scene
    prev = sc.render.engine
    sc.render.engine = "CYCLES"
    from underworld_pipeline.cycles_device import configure
    configure(sc)
    sc.cycles.samples = samples
    sc.cycles.use_denoising = False
    if sc.world is None:
        sc.world = bpy.data.worlds.new("UW_World")
    sc.world.light_settings.distance = distance
    img = bpy.data.images.new("UW_AO", size, size, alpha=False, float_buffer=True)
    img.colorspace_settings.name = "Non-Color"
    saved = [s.material for s in ob.material_slots]
    mat = bpy.data.materials.new("UW_AOMat")
    mat.use_nodes = True
    node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = img
    mat.node_tree.nodes.active = node
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    b = sc.render.bake
    b.use_selected_to_active = False
    b.margin = 6
    bpy.ops.object.bake(type="AO")
    a = np.empty(size * size * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    a = a.reshape(size, size, 4)[..., 0]
    ob.data.materials.clear()
    for m in saved:
        ob.data.materials.append(m)
    bpy.data.materials.remove(mat)
    bpy.data.images.remove(img)
    sc.render.engine = prev
    return a


def upscale(a, size):
    k = size // a.shape[0]
    if k <= 1:
        return a
    return MAPS.box_blur(np.repeat(np.repeat(a, k, 0), k, 1)[..., None], k // 2)[..., 0]


def garment_material(ob, prefix, part, asset, cfg, ao=None):
    size = int(cfg.get("texture_size", 1024))
    c = dict(cfg, _px_per_m=texel_density(ob, size))
    maps = MAPS.garment_maps(asset, uv_polygons(ob), c)
    ao_full = None if ao is None else upscale(ao, size) ** float(cfg.get("ao_strength", 1.0))
    own_orm = asset.get("orm")
    if own_orm:
        orm = MAPS.load_rgba(own_orm, size)[..., :3]
        if ao_full is not None:
            orm[..., 0] *= ao_full
    else:
        orm = MAPS.orm(maps["D"], maps["mask"], float(cfg.get("roughness", 0.85)), float(cfg.get("roughness_spread", 0.10)),
                       cfg.get("metal", []), ao_full)
    albedo = maps["D"]
    if ao_full is not None and cfg.get("ao_in_albedo", 0.0):
        k = float(cfg["ao_in_albedo"])
        albedo = MAPS.to_srgb(MAPS.to_linear(albedo) * (1.0 - k + k * ao_full[..., None]))
    n_size = int(cfg.get("normal_size", size))
    nrm = maps["N"] if n_size == size else maps["N"].reshape(n_size, size // n_size, n_size, size // n_size, 3).mean((1, 3))
    p = f"T_{prefix}_{part}"
    return PBR.make_pbr_material(
        f"M_{prefix}_{part}",
        albedo_img=PBR.pack_np_image(p + "_D", albedo, file_format="JPEG", jpeg_quality=93),
        normal_img=PBR.pack_np_image(p + "_N", nrm, non_color=True),
        orm_img=PBR.pack_np_image(p + "_ORM", orm, non_color=True, file_format="JPEG", jpeg_quality=90),
        normal_strength=1.0,
    )


ARM_BONES = ("Shoulder", "Arm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little")


def _arm_share(ob):
    arm = {g.index for g in ob.vertex_groups if any(b in g.name for b in ARM_BONES) and "Shoulder" not in g.name}
    return [sum(g.weight for g in v.groups if g.group in arm) for v in ob.data.vertices]


def lengthen(ob, extra_m, from_frac=0.45):
    """Let the body of a shirt hang extra_m lower: the lower from_frac of it is stretched, sleeves stay."""
    arms = _arm_share(ob)
    zs = [v.co.z for v, a in zip(ob.data.vertices, arms) if a < 0.2]
    lo, hi = min(zs), max(zs)
    z0 = lo + (hi - lo) * from_frac
    for v, a in zip(ob.data.vertices, arms):
        if v.co.z < z0 and a < 0.2:
            t = (z0 - v.co.z) / (z0 - lo)
            v.co.z -= extra_m * t * t * (3.0 - 2.0 * t) ** 0.5
    ob.data.update()


def cut_above(ob, z_max):
    """Remove the part of a boot shaft that stands inside a trouser leg."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, z_max), plane_no=(0, 0, 1), clear_outer=True)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def drape_over(ob, inners, clearance=0.005, probe=0.05, rounds=12):
    """Push cloth off everything it lies on and even the push out over its neighbours, so no dents appear."""
    trees = [_bvh(o) for o in inners]
    me = ob.data
    adj = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        adj[a].append(b)
        adj[b].append(a)
    total = 0
    for _ in range(rounds):
        push = [Vector() for _ in me.vertices]
        hit = 0
        for v in me.vertices:
            for t in trees:
                loc, nrm, _, d = t.find_nearest(v.co, probe)
                if loc is None:
                    continue
                need = clearance - (v.co - loc).dot(nrm)
                if need > 1e-4 and need > push[v.index].length:
                    push[v.index] = nrm * need
                    hit += 1
        if not hit:
            break
        total += hit
        for i, v in enumerate(me.vertices):
            near = sum((push[j] for j in adj[i]), Vector()) / max(1, len(adj[i]))
            v.co += push[i] if push[i].length > near.length * 0.6 else near * 0.6
        me.update()
    return total


def smooth_weights(ob, rounds, max_inf=4):
    """Even out skin weights along the cloth: neighbours bound to different parts of the body would tear."""
    me = ob.data
    n, g = len(me.vertices), len(ob.vertex_groups)
    w = np.zeros((n, g))
    for v in me.vertices:
        for e in v.groups:
            w[v.index, e.group] = e.weight
    ed = np.empty(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", ed)
    i, j = np.concatenate([ed[0::2], ed[1::2]]), np.concatenate([ed[1::2], ed[0::2]])
    cnt = np.maximum(np.bincount(i, minlength=n), 1)[:, None]
    for _ in range(rounds):
        acc = np.zeros_like(w)
        np.add.at(acc, i, w[j])
        w += (acc / cnt - w) * 0.5
    top = np.argsort(-w, axis=1)[:, :max_inf]
    for vi in range(n):
        s = w[vi, top[vi]].sum()
        for k in range(g):
            if w[vi, k] > 0 and k not in top[vi]:
                ob.vertex_groups[k].remove([vi])
        for k in top[vi]:
            if w[vi, k] / s > 1e-3:
                ob.vertex_groups[int(k)].add([vi], float(w[vi, k] / s), "REPLACE")
            else:
                ob.vertex_groups[int(k)].remove([vi])


def dress(mh, body_ob, cfgs, name, cache_dir, repo_root):
    """Load and fit every piece. -> ordered dict part -> (object, asset, cfg)."""
    out = {}
    for c in cfgs:
        part = c["part"]
        if part in out:
            raise WardrobeError(f"{name}: two garments called {part}")
        asset = find_asset(cache_dir, repo_root, c["asset"])
        ob, _ = mh.load_mhclo(asset["mhclo"], f"{name}_{part}", inherit_shapes=False)
        if c.get("inflate_m"):
            for v in ob.data.vertices:
                v.co += v.normal * float(c["inflate_m"])
            ob.data.update()
        smooth_surface(ob, c.get("subdivide", 0))
        if c.get("cut_above_m"):
            sole = min(v.co.z for v in ob.data.vertices)
            cut_above(ob, sole + float(c["cut_above_m"]))
        if c.get("lengthen_m"):
            lengthen(ob, float(c["lengthen_m"]))
        if c.get("drape"):
            drape_over(ob, [body_ob] + [p[0] for p in out.values()], clearance=float(c["drape"]))
        if c.get("smooth_weights"):
            smooth_weights(ob, int(c["smooth_weights"]))
        if c.get("mirrored_uv", part in ("Boots", "Shoes", "Suit")):
            ob["uw_allow_uv_overlap"] = True      # left and right share one texture
        out[part] = (ob, asset, c)
        print(f"[WARDROBE] {part}: {c['asset']} ({asset['license'] or '?'}, {asset['author'] or '?'}) {triangles(ob)} tris")
    return out


def layer(body_ob, pieces):
    """Skin and inner garments: tuck what pokes out, drop what nobody can see, then hit the triangle targets."""
    vals = list(pieces.values())
    obs = [p[0] for p in vals]
    removed = {}
    for i, inner in enumerate([body_ob] + obs):
        outers = [(o, float(c.get("margin_m", 0.03))) for o, _, c in vals[i:]]
        if outers:
            # cloth may bulge through the piece above it (boot shaft in a trouser leg): start deeper inside
            feet = set()
            if inner is body_ob:
                for key, (o, _, c) in pieces.items():
                    if key in ("Boots", "Shoes") and not c.get("open_shoe"):
                        feet |= inside_shoes(body_ob, o)
                    if key in ("Jeans", "Pants", "Trousers", "Suit") and not c.get("torn"):
                        feet |= inside_trousers(body_ob, o)
            removed[inner.name] = cull_hidden(inner, outers, feet, start=0.012 if inner is body_ob else 0.032)
    print(f"[WARDROBE] hidden faces removed: {removed}")
    for ob, _, cfg in vals:
        before = triangles(ob)
        after = reduce_to(ob, int(cfg.get("tris", 0)))
        if after != before:
            print(f"[WARDROBE] {ob.name}: {before} -> {after} tris")
        fixed = clean_mesh(ob)
        if fixed:
            print(f"[WARDROBE] {ob.name}: {fixed} broken connections repaired")
    for ob in obs:
        mark_hems(ob)
    for i, (outer, _, cfg) in enumerate(vals):
        for inner in [body_ob] + obs[:i]:
            n = tuck_under(inner, outer, margin=float(cfg.get("clearance_m", 0.0025)), rounds=int(cfg.get("tuck_rounds", 3)))
            if n:
                print(f"[WARDROBE] tucked {n} vertices of {inner.name} under {outer.name}")
    return removed
