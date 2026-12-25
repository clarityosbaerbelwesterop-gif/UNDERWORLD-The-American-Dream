"""uwp finish-marmor-weapon: raw .glb from `uwp build-marmor` -> WPN_*.blend under the weapon contract (T-PIPE-08).

  Tools/uwp finish-marmor-weapon <raw.glb> --spec <spec.json> [--out <WPN_X.blend>]

The .marmor script stays the source of truth for the mesh. This step adds what the raw file lacks: contract part
names with their origins on the pivots, sockets, the rigid rig with the Fire/Reload/Empty clips (same code as the
shipped weapons, props/weapons.py), one convex collision hull and TD-005 names. `uwp export` makes LOD1/LOD2.

Spec (Blender axes, metres: muzzle -Y, up +Z, the gun's right side is -X, origin where the right hand closes):
{"asset": "WPN_X", "combat_id": "WPN_Y",                         the row of combat.json that gives reload_time
 "parts": {"Frame": ["receiver", "stock"], "Slide": ["fore"]},   first raw name = the one whose pivot counts
 "eject": [x, y, z], "travel": 0.078, "collision": [{"center": [...], "size": [...]}]}
The muzzle socket is measured on the barrel. Every raw mesh must be named in "parts" exactly once.
"""
import json
import os
import re
import tempfile
from types import SimpleNamespace

import bmesh
import bpy
from mathutils import Matrix, Vector

from ..props import weapons as W
from ..vehicles.marmor_finish import MARK, LOD, FinishError, _bounds, _names, sabotage

REQUIRED = ("Frame", "Barrel", "Magazine", "Slide", "Trigger")
EXTRA = ("Bolt", "Shell")               # not part of the runtime contract: exported as SM_Bolt / SM_Shell (TD-005)
PARTS = REQUIRED + ("Hammer",) + EXTRA
BONES = {"Slide": "SlideBone", "Magazine": "MagBone", "Trigger": "TrigBone", "Bolt": "BoltBone", "Shell": "ShellBone"}


def _plain(name):
    return LOD.sub("", re.sub(r"\.\d{3}$", "", name))


def _collect(parts):
    """{contract name: (pivot, [objects])}; an unknown, missing or doubly used raw part is refused."""
    raw = {_plain(o.name): o for o in bpy.context.scene.objects if o.type == "MESH"}
    bad = [p for p in parts if p not in PARTS]
    if bad:
        raise FinishError(f"unknown contract part(s) {', '.join(bad)}; known: {', '.join(PARTS)}")
    named = [r for rs in parts.values() for r in rs]
    twice = sorted({r for r in named if named.count(r) > 1})
    gone, left = [r for r in named if r not in raw], [r for r in raw if r not in named]
    if twice or gone or left:
        raise FinishError("; ".join(f"raw part(s) {what}: {', '.join(names)}" for what, names in
                                    (("named twice", twice), ("not in the file", gone), ("not mapped in the spec", left)) if names))
    return {p: (raw[rs[0]].matrix_world.translation.copy(), [raw[r] for r in rs]) for p, rs in parts.items()}


def _part(name, pivot, obs, root):
    """One closed, welded object with applied transforms and its origin on the pivot.

    glTF splits vertices at every UV seam; without the weld the LOD step would tear the mesh open there. The
    shading of the raw file is kept as custom normals."""
    if sabotage("pivot"):
        pivot = Vector()
    for ob in obs:
        me = ob.data.copy()
        me.transform(ob.matrix_world)
        if ob.matrix_world.determinant() < 0:
            me.flip_normals()
        ob.data, ob.parent, ob.matrix_world = me, None, Matrix()
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
    ob = bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    ob.data.transform(Matrix.Translation(-pivot))
    normals = {}
    for poly in ob.data.polygons:                      # by face and corner position, so it survives the weld
        key = tuple(sorted(tuple(round(c, 6) for c in ob.data.vertices[v].co) for v in poly.vertices))
        normals[key] = {tuple(round(c, 6) for c in ob.data.vertices[ob.data.loops[li].vertex_index].co):
                        ob.data.corner_normals[li].vector.copy() for li in poly.loop_indices}
    if not sabotage("weld"):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-6)
        dead = [f for f in bm.faces if f.calc_area() < 1e-10]
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        bm.to_mesh(ob.data)
        bm.free()
    me, custom = ob.data, []
    for poly in me.polygons:
        pts = [tuple(round(c, 6) for c in me.vertices[v].co) for v in poly.vertices]
        known = normals.get(tuple(sorted(pts)), {})
        custom += [known.get(p, poly.normal) for p in pts]
    me.normals_split_custom_set(custom)
    ob.parent, ob.location = root, pivot
    return ob


def check(obs, spec):
    """All contract violations of the finished parts, in words."""
    errs = [f"part {n} is missing" for n in REQUIRED if n not in obs]
    if errs:
        return errs
    lo = {n: _bounds(o)[0] for n, o in obs.items()}
    hi = {n: _bounds(o)[1] for n, o in obs.items()}
    length = max(v.y for v in hi.values()) - min(v.y for v in lo.values())
    if not 0.10 < length < 1.6:
        errs.append(f"weapon is {length:.2f} m long: wrong units?")
    if lo["Barrel"].y > lo["Frame"].y or lo["Barrel"].y > -0.05:
        errs.append("the muzzle must point to -Y (Godot +Z)")
    f0, f1 = lo["Frame"], hi["Frame"]
    if not (f0.y < 0 < f1.y and f0.z < 0 < f1.z):
        errs.append("the origin must lie inside the grip of the Frame (right hand)")
    if abs(f0.x + f1.x) > 0.01:
        errs.append(f"the weapon is not centred on x=0 ({(f0.x + f1.x) * 500:.0f} mm off)")
    e = spec["eject"]
    if e[0] >= 0:
        errs.append("the ejection port belongs on the gun's right side (-X), like the pistol's")
    if not (f0.y < e[1] < f1.y and f0.z < e[2] < f1.z):
        errs.append("the eject socket lies outside the Frame")
    for n in ("Slide", "Trigger", "Bolt", "Shell"):
        if n in obs and not all(lo[n][i] - 0.005 <= obs[n].location[i] <= hi[n][i] + 0.005 for i in range(3)):
            errs.append(f"{n}: the pivot lies outside the part")
    return errs


def _muzzle(barrel):
    """Centre of the ring at the very front of the barrel."""
    pts = [barrel.matrix_world @ v.co for v in barrel.data.vertices]
    y = min(p.y for p in pts)
    ring = [p for p in pts if p.y < y + 0.002]
    return Vector(((min(p.x for p in ring) + max(p.x for p in ring)) / 2, y - 0.002,
                   (min(p.z for p in ring) + max(p.z for p in ring)) / 2))


def _actions(reload_s, travel, obs):
    """The pump clips of the shipped shotgun; the bolt follows the pump, shells go from the hand into the tube."""
    acts = W._std_actions(reload_s, travel, (0.0, 0.0, 0.0), pump_after=True)
    pump = acts["Fire"][1]["SlideBone"]             # hold the end of the stroke: Godot's import drops a one-frame peak
    f, end_of_stroke = max(pump, key=lambda k: abs(k[1][1]))
    pump.insert(pump.index((f, end_of_stroke)) + 1, (f + 1, end_of_stroke))
    for _end, keys in acts.values():
        keys["BoltBone"] = keys["SlideBone"]
    end, keys = acts["Reload"]
    shell, step = [(0, (0, 0, 0))], int(end * 0.18)
    for i in range(4):
        f = int(end * 0.06) + i * step
        shell += [(f, (0, 0.03, -0.11)), (f + int(step * 0.45), (0, 0.004, -0.012)), (f + int(step * 0.6), (0, 0, 0)),
                  (f + step - 2, (0, -0.075, 0))]
    keys["ShellBone"] = shell + [(shell[-1][0] + 2, (0, 0, 0))]
    for _end, keys in acts.values():
        for part, bone in BONES.items():
            if part not in obs:
                keys.pop(bone, None)
    return acts


def _collision(asset, boxes, root):
    bm = bmesh.new()
    for b in boxes:
        c, s = Vector(b["center"]), Vector(b["size"])
        for i in range(8):
            bm.verts.new([c[a] + s[a] * (0.5 if i >> a & 1 else -0.5) for a in range(3)])
    hull = {g for g in bmesh.ops.convex_hull(bm, input=bm.verts)["geom"] if isinstance(g, bmesh.types.BMFace)}
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f not in hull], context="FACES_ONLY")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    me = bpy.data.meshes.new(f"UCX_{asset}_00-convcolonly")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(me.name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = root


def _pack(img):
    """Colour and ORM as JPEG like the shipped weapons (a quarter of the size); the normal map stays PNG."""
    if not img.name.endswith(("_D", "_ORM")):
        if not img.packed_file:
            img.pack()
        return
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, img.name + ".jpg")
        img.file_format = "JPEG"
        img.save(filepath=path, quality=92)
        with open(path, "rb") as f:
            data = f.read()
        img.pack(data=data, data_len=len(data))
        img.filepath_raw = "//" + img.name + ".jpg"


def finish(raw, spec_path, out=None, repo=None):
    with open(spec_path, encoding="utf-8") as f:
        spec = json.load(f)
    asset = spec["asset"]
    if not re.fullmatch(r"(WPN|PT)_[A-Z][A-Za-z0-9]*(_[A-Za-z0-9]+)*", asset):
        raise FinishError(f"asset name '{asset}' must be WPN_<Name>")
    repo = repo or os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
    out = os.path.abspath(out or os.path.join(repo, "Blender", "Source", "Weapons", asset, asset + ".blend"))
    if os.path.splitext(os.path.basename(out))[0] != asset:
        raise FinishError(f"--out must be named {asset}.blend")
    reload_s = W._combat(repo, spec["combat_id"]).get("reload_time")
    if not reload_s:
        raise FinishError(f"combat.json has no reload_time for '{spec['combat_id']}'")
    if os.path.exists(out):             # never replace a weapon another generator built
        bpy.ops.wm.open_mainfile(filepath=out)
        old = bpy.data.objects.get(asset)
        if old is None or MARK not in old:
            raise FinishError(f"{out} was not made by this step; choose a new asset name")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system, sc.unit_settings.scale_length = "METRIC", 1.0
    sc.render.fps = W.FPS
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(raw))
    bpy.context.view_layer.update()
    found = _collect(spec["parts"])
    root = bpy.data.objects.new(asset, None)
    sc.collection.objects.link(root)
    obs = {n: _part(n, pivot, meshes, root) for n, (pivot, meshes) in sorted(found.items())}
    keep = set(obs.values()) | {root}
    for ob in [o for o in sc.objects if o not in keep]:
        bpy.data.objects.remove(ob, do_unlink=True)
    root.name = asset                   # only now: the raw nodes held these names
    for name, ob in obs.items():
        ob.name = ob.data.name = name if name not in EXTRA else "SM_" + name
    bpy.context.view_layer.update()
    errs = check(obs, spec)
    if errs:
        raise FinishError("; ".join(errs))
    _names(asset, obs.values())
    if not sabotage("collision"):
        _collision(asset, spec["collision"], root)
    muzzle = _muzzle(obs["Barrel"])
    if sabotage("sockets"):
        muzzle.y = -muzzle.y
    bones = {BONES[n]: (n, tuple(ob.location), None) for n, ob in obs.items() if n in BONES}
    W.rig_and_sockets(SimpleNamespace(name=asset, root=root), obs, muzzle=tuple(muzzle), eject=tuple(spec["eject"]),
                      bones=bones, actions=_actions(float(reload_s), float(spec["travel"]), obs))
    root[MARK] = os.path.basename(raw)
    bpy.data.orphans_purge(do_recursive=True)
    for img in bpy.data.images:
        if img.source == "FILE":
            _pack(img)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)
    tris = sum(len(p.vertices) - 2 for o in obs.values() for p in o.data.polygons)
    print(f"[UWP] finish-marmor-weapon: {out} parts={len(obs)} tris={tris} muzzle=({muzzle.x:.3f}, {muzzle.y:.3f}, {muzzle.z:.3f})")
    return out
