"""uwp finish-marmor-gear: raw .glb from `uwp build-marmor` -> SM_Prop_*.blend of a hard piece somebody wears (T-PIPE-08).

  Tools/uwp finish-marmor-gear <raw.glb> --spec <asset>.gear.json [--out <SM_Prop_X.blend>]
  Tools/uwp finish-marmor-gear --waist SK_NPC_Cop_LA          # prints the waist line a .marmor script is drawn on

The .marmor script is the source of the mesh. It is drawn in metres (any unit, Marmor converts) around the hips bone of ONE
body: x = y = 0 is the bone, z = 0 its height, front -Y. This step joins the many raw nodes to a few named parts, puts the
origin under the middle of the piece on its lowest point (as every prop), keeps the way from the hips bone to that origin in
the root property `uw_from_hips_m` (metres, Blender axes),
adds one convex collision hull, and MEASURES the fit: a belt that cuts into the clothes or stands off is refused.
Spec: {"asset": "SM_Prop_X", "body": "SK_NPC_Cop_LA", "bone": "Hips",
       "parts": {"Belt": ["belt", "buckle"], ...},       raw names or their beginnings; the longest match wins
       "fit": {"part": "Belt", "cloth": ["Pants"], "max_poke_m": 0.002, "max_gap_m": 0.012}}      optional
UW_MARMOR_GEAR_SABOTAGE = fit | origin | parts breaks the step (tests/test_marmor_gear.py must then fail).
"""
import json
import math
import os
import re

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

from ..vehicles.marmor_finish import LOD, MARK, FinishError, _names, _part

BAND = 0.055          # height of the trousers' waistband that carries a belt


def sabotage(mode):
    return os.environ.get("UW_MARMOR_GEAR_SABOTAGE") == mode


def body_cloth(repo, body, cloth):
    """World-space triangles of the body's garments with the hips bone in the origin (rest pose)."""
    bpy.ops.wm.open_mainfile(filepath=os.path.join(repo, "Blender", "Source", "Characters", body, body + ".blend"))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    hips = Vector((0, 0, (arm.matrix_world @ arm.data.bones["Hips"].head_local).z))
    verts, polys = [], []
    for o in bpy.data.objects:
        if o.type != "MESH" or not o.name.endswith(tuple(cloth)):
            continue
        base = len(verts)
        verts += [o.matrix_world @ v.co - hips for v in o.data.vertices]
        polys += [[base + i for i in f.vertices] for f in o.data.polygons]
    if not polys:
        raise FinishError(f"{body} has no garment {cloth}")
    return verts, polys


def waist_line(verts, polys, step=10):
    """The hull of the waistband, one point per `step` degrees of its outward normal, left and right averaged."""
    pts = []
    for f in polys:
        co = [verts[i] for i in f]
        for a, b in zip(co, co[1:] + co[:1]):
            for k in range(12):
                z = BAND * k / 11
                if (a.z - z) * (b.z - z) < 0:
                    p = a.lerp(b, (z - a.z) / (b.z - a.z))
                    pts.append((p.x, p.y))
    n = 72

    def far(i):
        a = math.tau * i / n
        return sum(max(s * x * math.sin(a) - y * math.cos(a) for x, y in pts) for s in (-1, 1)) / 2
    h = [far(i) for i in range(n)]
    for _ in range(3):
        h = [(h[i - 1] + 2 * h[i] + h[(i + 1) % n]) / 4 for i in range(n)]
    out = []
    for i in range(0, n, max(1, round(step / 5))):
        a, d = math.tau * i / n, (h[(i + 1) % n] - h[i - 1]) / (2 * math.tau / n)
        out.append((math.sin(a) * h[i] + math.cos(a) * d, -math.cos(a) * h[i] + math.sin(a) * d))
    return out


def measure_fit(ob, verts, polys, z0=0.004, z1=0.052):
    """(deepest poke of the cloth through the inside of the band, largest gap at the widest places), in metres."""
    me = ob.data
    band = BVHTree.FromPolygons([ob.matrix_world @ v.co for v in me.vertices], [list(p.vertices) for p in me.polygons])
    cloth = BVHTree.FromPolygons(verts, polys)
    mid = Vector((0, 0.03, 0))
    poke, gaps = 0.0, []
    for z in (z0, (z0 + z1) / 2, z1):
        for k in range(72):
            a = math.tau * k / 72
            d, o = Vector((math.sin(a), -math.cos(a), 0)), mid + Vector((0, 0, z))
            inside, skin = band.ray_cast(o, d), cloth.ray_cast(o + d * 0.5, -d)
            if inside[0] is None:
                raise FinishError("the band is not closed around the body")
            if skin[0] is not None:
                gap = (inside[0] - skin[0]).dot(d)
                poke = max(poke, -gap)
                gaps.append(gap)
    # A belt bridges hollows (the small of the back, the belly), so the gap counts where it touches: the closest quarter.
    gaps.sort()
    return poke, gaps[len(gaps) // 4]


def _which(raw, parts):
    best = None
    for name, heads in parts.items():
        for h in heads:
            if (raw == h or raw.startswith(h)) and (best is None or len(h) > len(best[1])):
                best = (name, h)
    return best[0] if best else None


def _collect(asset, parts):
    out = {}
    for ob in [o for o in bpy.context.scene.objects if o.type == "MESH"]:
        name = re.sub(r"\.\d{3}$", "", ob.name)
        level = LOD.search(name)
        if (level and int(level.group(1))) or name.endswith("_collision"):
            continue
        raw = LOD.sub("", name)
        if raw == asset:                # what has no joint is merged under the name of the asset: the first part's first piece
            raw = next(iter(parts.values()))[0]
        part = _which(raw, parts)
        if part is None and sabotage("parts"):
            continue
        if part is None:
            raise FinishError(f"raw piece '{raw}' belongs to no part; name it in the spec ('parts')")
        out.setdefault(part, []).append(ob)
    missing = [p for p in parts if p not in out]
    if missing:
        raise FinishError("no raw piece for part " + ", ".join(missing))
    return out


def _hull(asset, obs, root):
    """One box around everything: props only need it when they lie on the ground, worn gear drops it."""
    pts = [ob.matrix_world @ v.co for ob in obs for v in ob.data.vertices]
    lo, hi = (Vector(f(p[i] for p in pts) for i in range(3)) for f in (min, max))
    name = f"UCX_{asset}_00-convcolonly"
    me = bpy.data.meshes.new(name)
    co = [[(lo, hi)[i >> a & 1][a] for a in range(3)] for i in range(8)]
    me.from_pydata(co, [], [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)])
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = root


def finish(raw, spec_path, out=None, repo=None):
    spec = json.load(open(spec_path, encoding="utf-8"))
    asset = spec["asset"]
    if not re.fullmatch(r"(SM_Prop|PT)_[A-Z][A-Za-z0-9]*(_[A-Za-z0-9]+)*", asset):
        raise FinishError(f"asset name '{asset}' must be SM_Prop_<Name>")
    out = os.path.abspath(out or os.path.join(repo, "Blender", "Source", "Props", asset, asset + ".blend"))
    if os.path.splitext(os.path.basename(out))[0] != asset:
        raise FinishError(f"--out must be named {asset}.blend")
    if os.path.exists(out):             # never replace a prop another generator built
        bpy.ops.wm.open_mainfile(filepath=out)
        old = bpy.data.objects.get(asset)
        if old is None or MARK not in old:
            raise FinishError(f"{out} was not made by this step; choose a new asset name")
    fit = spec.get("fit")
    cloth = body_cloth(repo, spec["body"], fit["cloth"]) if fit else None
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system, sc.unit_settings.scale_length = "METRIC", 1.0
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(raw))
    bpy.context.view_layer.update()
    found = _collect(asset, spec["parts"])
    root = bpy.data.objects.new(asset, None)
    sc.collection.objects.link(root)
    obs = {name: _part(name, Vector(), meshes, root) for name, meshes in sorted(found.items())}
    keep = set(obs.values()) | {root}
    for ob in [o for o in sc.objects if o not in keep]:
        bpy.data.objects.remove(ob, do_unlink=True)
    bpy.context.view_layer.update()
    note = ""
    if fit:
        poke, gap = measure_fit(obs[fit["part"]], *cloth)
        note = f" poke={poke * 1000:.1f}mm gap={gap * 1000:.1f}mm"
        if poke > fit["max_poke_m"] and not sabotage("fit"):
            raise FinishError(f"{fit['part']} cuts {poke * 1000:.1f} mm into the clothes of {spec['body']}")
        if gap > fit["max_gap_m"] and not sabotage("fit"):
            raise FinishError(f"{fit['part']} stands {gap * 1000:.1f} mm off the clothes of {spec['body']}")
    pts = [v.co for ob in obs.values() for v in ob.data.vertices]
    lo, hi = (Vector(f(p[i] for p in pts) for i in range(3)) for f in (min, max))
    home = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    if not sabotage("origin"):
        for ob in obs.values():
            ob.data.transform(Matrix.Translation(-home))
    root.name = asset                   # only now: the raw nodes held these names
    for name, ob in obs.items():
        ob.name = ob.data.name = f"{asset}_{name}"
    _names(asset, obs.values())
    for ob in obs.values():             # the raw file has one shared atlas material: keep one slot per part
        mats = [s.material for s in ob.material_slots]
        if len(set(mats)) == 1:
            for p in ob.data.polygons:
                p.material_index = 0
            while len(ob.data.materials) > 1:
                ob.data.materials.pop()
    bpy.context.view_layer.update()
    _hull(asset, obs.values(), root)
    root["uw_from_hips_m"], root["uw_bone"], root["uw_body"] = [round(v, 5) for v in home], spec.get("bone", "Hips"), spec["body"]
    root[MARK] = asset + ".marmor"
    bpy.data.orphans_purge(do_recursive=True)
    for img in bpy.data.images:
        if img.source == "FILE" and not img.packed_file:
            img.pack()
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)
    count = {n: sum(len(p.vertices) - 2 for p in o.data.polygons) for n, o in obs.items()}
    print(f"[UWP] finish-marmor-gear: {out} tris={sum(count.values())} {count} from_hips={[round(v, 4) for v in home]}{note}")
    return out
