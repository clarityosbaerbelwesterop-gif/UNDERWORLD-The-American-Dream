"""uwp finish-marmor-vehicle: raw .glb from `uwp build-marmor` -> VH_*.blend under the vehicle contract (T-PIPE-08).

  Tools/uwp finish-marmor-vehicle <raw.glb> --spec <spec.json> [--out <VH_X.blend>]

The .marmor script stays the source of truth for the mesh. This step adds what the raw file lacks: TD-005 names,
part origins on their pivots, sockets, wheel data and an arch-safe convex collision. Only the full level (LOD0) is
taken over: `uwp export` makes LOD1/LOD2 for every asset, so ranges and budgets stay the same for the whole fleet.

Raw file, as Marmor's documentation describes it: a moving part `Wheel_FL` is an empty node on its pivot holding
`Wheel_FL_LOD0..n`; everything without a joint is `<name>_LOD0`; `<name>_collision` is Marmor's own hull.
Spec: {"asset": "VH_X", "parts": {"car": "Body", "trim": "Frame"}, "seat": [x, y, z],
       "collision": [{"center": [x, y, z], "size": [x, y, z]}, ...]}  (Blender axes: front -Y, up +Z, metres)
`parts` maps raw names onto contract names; several raw names may share one. Everything else must already fit.
Materials: mat("Paint" | "Glass" | "Headlight" | "Taillight", ...) under exactly these names, because the game repaints cars and
switches lamps by name. So no bake() and no game_ready() over the whole car: both melt all opaque parts into one material.
"""
import json
import os
import re

import bmesh
import bpy
from mathutils import Matrix, Vector

from . import interior as INT

WHEELS = ("Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR")
REQUIRED = WHEELS + ("Body", "Interior", "Hood", "Bumper_F", "Bumper_R", "Door_FL", "Door_FR")
PARTS = REQUIRED + ("Trunk", "Cabin",      # a pickup has a bed instead of a trunk
                     "Frame", "Door_RL", "Door_RR", "SteeringWheel")
LOD = re.compile(r"_LOD(\d+)$")
MATERIALS = ("Paint", "Glass", "Headlight", "Taillight")     # garage_job.gd, material_pass.gd, car_lights.gd, car_fire.gd
MARK = "uw_marmor_source"          # on the root of every .blend this step wrote


class FinishError(Exception):
    """The raw file breaks the vehicle contract (exit 1)."""


def sabotage(mode):
    return os.environ.get("UW_MARMOR_FINISH_SABOTAGE") == mode


def _collect(parts):
    """{contract name: (pivot, [objects])} from the imported scene; levels > 0 and Marmor's hull are left out."""
    out = {}
    for ob in bpy.context.scene.objects:
        if ob.type != "MESH":
            continue
        name = re.sub(r"\.\d{3}$", "", ob.name)
        level = LOD.search(name)
        if (level and int(level.group(1)) and not sabotage("levels")) or name.endswith("_collision"):
            continue
        raw = LOD.sub("", name)
        part = parts.get(raw, raw)
        if part not in PARTS:
            raise FinishError(f"raw part '{raw}' is no vehicle part; map it in the spec ('parts') to one of: {', '.join(PARTS)}")
        # The pivot is the empty that carries the level, or the mesh node itself. Merged parts sit at the origin.
        holder = ob.parent if level and ob.parent and re.sub(r"\.\d{3}$", "", ob.parent.name) == raw else ob
        pivot = holder.matrix_world.translation.copy()
        first, obs = out.setdefault(part, (pivot, []))
        if (first - pivot).length > 1e-4:
            raise FinishError(f"{part}: its raw parts have different pivots {tuple(first)} / {tuple(pivot)}")
        obs.append(ob)
    return out


def _part(name, pivot, obs, root):
    """One object with applied transforms, its origin on the pivot, parented to the root."""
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
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    ob = obs[0]
    ob.data.transform(Matrix.Translation(-pivot))
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    dead = [f for f in bm.faces if f.calc_area() < 1e-10]
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    ob.parent, ob.location = root, pivot
    return ob


def _bounds(ob):
    pts = [ob.matrix_world @ v.co for v in ob.data.vertices]
    return [Vector(f(p[i] for p in pts) for i in range(3)) for f in (min, max)]


def check(obs):
    """All contract violations of the finished parts, in words."""
    errs = [f"part {n} is missing" for n in REQUIRED if n not in obs]
    if errs:
        return errs
    wheels = {n: obs[n] for n in WHEELS}
    if any(ob.location.y > 0 for n, ob in wheels.items() if n[-2] == "F") or wheels["Wheel_RL"].location.y < 0:
        errs.append("front wheels must lie at -Y (the front of the car, Godot +Z)")
    if any((ob.location.x > 0) != (n[-1] == "L") for n, ob in obs.items() if n.startswith(("Wheel_", "Door_"))):
        errs.append("the car's left (L) must lie at +X")
    for n, ob in wheels.items():
        lo, hi = _bounds(ob)
        off = (lo + hi) / 2 - ob.location
        if max(abs(off.y), abs(off.z)) > 0.005:
            errs.append(f"{n}: pivot is {max(abs(off.y), abs(off.z)) * 100:.1f} cm off the wheel centre")
        if abs(lo.z) > 0.01:
            errs.append(f"{n}: tyre bottom at z={lo.z:.3f}, must stand on 0")
        if abs((hi.z - lo.z) - (hi.y - lo.y)) > 0.01:
            errs.append(f"{n}: not round ({hi.y - lo.y:.3f} x {hi.z - lo.z:.3f} m)")
    for n in ("Door_FL", "Door_FR", "Door_RL", "Door_RR"):
        if n in obs:
            lo, _ = _bounds(obs[n])
            if abs(lo.y - obs[n].location.y) > 0.06:
                errs.append(f"{n}: pivot must sit on the front edge (hinge), it is {abs(lo.y - obs[n].location.y) * 100:.0f} cm away")
    return errs


def check_materials(asset, obs):
    """What the game finds by material name must be there; the windows must let light through."""
    mats = {s.material.name: s.material for ob in obs for s in ob.material_slots if s.material}
    errs = [f"no material '{w}' (the game finds it by name; a baked car has one material for everything)"
            for w in MATERIALS if f"M_{asset}_{w}" not in mats]
    glass = mats.get(f"M_{asset}_Glass")
    if glass and glass.use_nodes:
        bsdf = next((n for n in glass.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        alpha = bsdf and bsdf.inputs["Alpha"]
        if alpha and not alpha.is_linked and alpha.default_value > 0.99:
            errs.append("Glass is opaque, give it an alpha below 1")
    return errs


def _names(asset, obs):
    """TD-005 names for materials and images."""
    mats = []
    for ob in obs:
        for s in ob.material_slots:
            if s.material and s.material not in mats:
                mats.append(s.material)
    for i, m in enumerate(mats):
        word = "".join(w[:1].upper() + w[1:] for w in re.findall(r"[A-Za-z0-9]+", re.sub(r"\.\d{3}$", "", m.name)))
        m.name = f"M_{asset}_{word or i}"
        if not m.use_nodes:
            continue
        kinds = {}
        for link in m.node_tree.links:
            if link.from_node.type == "TEX_IMAGE":
                to = link.to_node.type
                kinds[link.from_node] = "N" if to == "NORMAL_MAP" else "ORM" if to in ("SEPARATE_COLOR", "GROUP") else \
                    "E" if link.to_socket.name.startswith("Emission") else "D"
        for node, kind in kinds.items():
            if node.image:
                node.image.name = f"T_{asset}_{word or i}_{kind}"


def _collision(asset, boxes, root, wheels):
    bm = bmesh.new()
    for b in boxes:
        c, s = Vector(b["center"]), Vector(b["size"])
        for i in range(8):
            bm.verts.new([c[a] + s[a] * (0.5 if i >> a & 1 else -0.5) for a in range(3)])
    res = bmesh.ops.convex_hull(bm, input=bm.verts)
    hull = {g for g in res["geom"] if isinstance(g, bmesh.types.BMFace)}
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f not in hull], context="FACES_ONLY")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    low = min(v.co.z for v in bm.verts)
    need = 0.6 * min(w.location.z for w in wheels)      # below this the suspension rays start inside the hull
    if low < need:
        bm.free()
        raise FinishError(f"collision reaches down to z={low:.2f}, the wheels need z >= {need:.2f}")
    name = f"UCX_{asset}-convcolonly"
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = root


def _sockets(seat, obs, root):
    x, y, z = seat
    lo, hi = zip(*(_bounds(o) for o in obs.values()))
    y0, y1 = min(v.y for v in lo), max(v.y for v in hi)
    half = max(_bounds(obs["Door_FL"])[1].x, -_bounds(obs["Door_FR"])[0].x)
    hood, trunk = _bounds(obs["Hood"])[0].z, _bounds(obs.get("Trunk") or obs["Hood"])[0].z
    places = {"Seat_Driver": (x, y, z), "Seat_Passenger": (-x, y, z), "SteeringWheel": tuple(INT.wheel_frame(seat)[0])}
    for side, s in (("Left", 1), ("Right", -1)):
        places[f"Exit_{side}"] = (s * (half + 0.45), y - 0.08, 0.0)
        places[f"Enter_{side}"] = (s * (half + 0.55), y - 0.25, 0.0)
        places[f"Headlight_{side[0]}"] = (s * half * 0.72, y0 - 0.02, hood - 0.07)
        places[f"Taillight_{side[0]}"] = (s * half * 0.72, y1 + 0.02, trunk - 0.07)
    for n, loc in places.items():
        ob = bpy.data.objects.new(f"SOCKET_{n}", None)
        ob.empty_display_type, ob.empty_display_size = "ARROWS", 0.25
        bpy.context.scene.collection.objects.link(ob)
        ob.parent, ob.location = root, loc


def finish(raw, spec_path, out=None, repo=None):
    spec = json.load(open(spec_path, encoding="utf-8"))
    asset = spec["asset"]
    if not re.fullmatch(r"(VH|PT)_[A-Z][A-Za-z0-9]*(_[A-Za-z0-9]+)*", asset):
        raise FinishError(f"asset name '{asset}' must be VH_<Name>")
    out = os.path.abspath(out or os.path.join(repo, "Blender", "Source", "Vehicles", asset, asset + ".blend"))
    if os.path.splitext(os.path.basename(out))[0] != asset:
        raise FinishError(f"--out must be named {asset}.blend")
    if os.path.exists(out):             # never replace a car another generator built
        bpy.ops.wm.open_mainfile(filepath=out)
        old = bpy.data.objects.get(asset)
        if old is None or MARK not in old:
            raise FinishError(f"{out} was not made by this step; choose a new asset name")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system, sc.unit_settings.scale_length = "METRIC", 1.0
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(raw))
    bpy.context.view_layer.update()
    found = _collect(spec.get("parts", {}))
    root = bpy.data.objects.new(asset, None)
    sc.collection.objects.link(root)
    obs = {}
    for name, (pivot, meshes) in sorted(found.items()):
        obs[name] = _part(name, pivot, meshes, root)
    keep = set(obs.values()) | {root}
    for ob in [o for o in sc.objects if o not in keep]:
        bpy.data.objects.remove(ob, do_unlink=True)
    root.name = asset                   # only now: the raw nodes held these names
    for name, ob in obs.items():
        ob.name, ob.data.name = name, name
    bpy.context.view_layer.update()
    errs = check(obs)
    if errs:
        raise FinishError("; ".join(errs))
    _names(asset, obs.values())
    errs = [] if sabotage("materials") else check_materials(asset, obs.values())
    if errs:
        raise FinishError("; ".join(errs))
    wheels = [obs[n] for n in WHEELS]
    if not sabotage("collision"):
        _collision(asset, spec["collision"], root, wheels)
    if not sabotage("sockets"):
        _sockets(spec["seat"], obs, root)
    fl, fr, rl = (obs[n].location for n in WHEELS[:3])
    root["uw_wheel_radius_m"] = round(fl.z, 4)
    root["uw_wheelbase_m"] = round(rl.y - fl.y, 4)
    root["uw_track_width_m"] = round(fl.x - fr.x, 4)
    root[MARK] = os.path.basename(raw)
    bpy.data.orphans_purge(do_recursive=True)
    for img in bpy.data.images:
        if img.source == "FILE" and not img.packed_file:
            img.pack()
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)
    tris = sum(len(p.vertices) - 2 for o in obs.values() for p in o.data.polygons)
    print(f"[UWP] finish-marmor-vehicle: {out} parts={len(obs)} tris={tris} wheel_r={root['uw_wheel_radius_m']}"
          f" wheelbase={root['uw_wheelbase_m']} track={root['uw_track_width_m']}")
    return out
