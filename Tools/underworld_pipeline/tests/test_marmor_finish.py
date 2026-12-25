"""T-PIPE-08: raw car .glb -> vehicle contract (vehicles/marmor_finish.py). Runs in Blender, WITHOUT Marmor.

The raw file is a stand-in made of boxes and cylinders by Blender, laid out as Marmor's documentation describes its
game_ready() export. It proves this step, not Marmor.   ... --python test_marmor_finish.py -- <work dir>
UW_MARMOR_FINISH_SABOTAGE = pivot | levels | collision | sockets | materials breaks the step; the test must then fail.
"""
import json
import os
import sys
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1]))
from underworld_pipeline.vehicles import marmor_finish as MF  # noqa: E402

DIR = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
DIR.mkdir(parents=True, exist_ok=True)
CAR = "PT_UWP_MarmorCar"
SPEC = {"asset": CAR, "parts": {CAR: "Body", "Windows": "Cabin"}, "seat": [0.42, -0.10, 0.52],
        "collision": [{"center": [0, 0, 0.66], "size": [1.7, 4.4, 0.6]}, {"center": [0, 0.2, 1.1], "size": [1.4, 2.0, 0.4]}]}
R, WX, WF, WR = 0.34, 0.80, -1.40, 1.45
FAILS = []


def ok(cond, text):
    print(f"[TEST][{'PASS' if cond else 'FAIL'}] {text}")
    if not cond:
        FAILS.append(text)


def raw_car(path, turned=False, skip=(), wheel_off=0.0, baked=False, clear=True):
    """Marmor-shaped stand-in: empties on the pivots with *_LODn below, a merged body, a hull."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    mats = {}
    for word in ("Paint", "Glass", "Headlight", "Taillight"):
        mats[word] = m = bpy.data.materials.new(word)
        m.use_nodes = True
    if clear:
        mats["Glass"].node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.3
        mats["Glass"].surface_render_method = "BLENDED"
    s = -1 if turned else 1

    def empty(name, parent=None, loc=(0, 0, 0)):
        ob = bpy.data.objects.new(name, None)
        sc.collection.objects.link(ob)
        ob.parent, ob.location = parent, loc
        return ob
    root = empty(CAR)

    def mesh(name, parent, size, at=(0, 0, 0), wheel=False, mat="Paint"):
        if wheel:
            bpy.ops.mesh.primitive_cylinder_add(radius=R, depth=0.2, vertices=32, rotation=(0, 1.5707963, 0))
        else:
            bpy.ops.mesh.primitive_cube_add(size=1)
        ob = bpy.context.active_object
        if not wheel:
            ob.scale = size
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        ob.data.transform(__import__("mathutils").Matrix.Translation(at))
        ob.name, ob.parent = name, parent
        ob.data.materials.append(mats["Paint" if baked and mat != "Glass" else mat])
    for i in (0, 1):
        mesh(f"{CAR}_LOD{i}", root, (1.7, 4.4, 0.4), (0, 0, 0.62))
    mesh(f"{CAR}_collision", root, (1.7, 4.4, 1.2), (0, 0, 0.7))
    mesh("Windows", root, (1.3, 1.5, 0.4), (0, 0.2, 1.1), mat="Glass")      # Marmor leaves glass out of its levels

    def moving(name, pivot, size=None, at=(0, 0, 0), mat="Paint"):
        if name in skip:
            return
        e = empty(name, root, (pivot[0], s * pivot[1], pivot[2]))
        for i in (0, 1):
            mesh(f"{name}_LOD{i}", e, size, (at[0], s * at[1], at[2]), wheel=size is None, mat=mat)
    for side, x in (("L", WX), ("R", -WX)):
        moving(f"Wheel_F{side}", (x, WF, R), at=(0, wheel_off, 0))
        moving(f"Wheel_R{side}", (x, WR, R))
        moving(f"Door_F{side}", (x * 1.06, -0.8, 0.7), (0.04, 0.96, 0.5), (0, 0.5, 0))
    moving("Hood", (0, -0.9, 0.86), (1.4, 1.2, 0.04), (0, -0.6, 0))
    moving("Trunk", (0, 1.4, 0.86), (1.4, 0.8, 0.04), (0, 0.4, 0))
    moving("Bumper_F", (0, -2.25, 0.5), (1.7, 0.1, 0.2), mat="Headlight")
    moving("Bumper_R", (0, 2.25, 0.5), (1.7, 0.1, 0.2), mat="Taillight")
    moving("Interior", (0, 0, 0), (1.3, 1.4, 0.1), (0, 0, 0.88))
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True)


def refused(word, label, raw=None, spec=None, out=None, **kw):
    raw = raw or DIR / "bad.glb"
    if kw or not raw.exists():
        raw_car(raw, **kw)
    path = DIR / "bad.json"
    path.write_text(json.dumps(spec or SPEC))
    try:
        MF.finish(str(raw), str(path), str(out or DIR / f"bad/{CAR}.blend"))
    except MF.FinishError as e:
        ok(word in str(e), f"{label}: refused, names the cause ({e})")
    else:
        ok(False, f"{label}: accepted")
    ok(not (DIR / f"bad/{CAR}.blend").exists(), f"{label}: no .blend left behind")


def main():
    good, spec = DIR / "good.glb", DIR / "good.json"
    raw_car(good)
    spec.write_text(json.dumps(SPEC))
    blend = DIR / f"{CAR}.blend"
    blend.unlink(missing_ok=True)
    try:
        MF.finish(str(good), str(spec), str(blend))
    except MF.FinishError as e:
        ok(False, f"good car refused: {e}")
        return
    bpy.ops.wm.open_mainfile(filepath=str(blend))
    obs, root = bpy.data.objects, bpy.data.objects[CAR]
    parts = sorted(o.name for o in obs if o.type == "MESH" and not o.name.startswith("UCX_"))
    ok(parts == sorted(MF.REQUIRED + ("Trunk", "Cabin")), f"exactly the contract parts, no left-over levels or Marmor hull: {parts}")
    want = {"Wheel_FL": (WX, WF, R), "Wheel_RR": (-WX, WR, R), "Door_FL": (WX * 1.06, -0.8, 0.7), "Hood": (0, -0.9, 0.86)}
    ok(all((obs[n].location - __import__("mathutils").Vector(p)).length < 1e-4 for n, p in want.items()), "origins on the pivots")
    ok(len(obs["Body"].data.polygons) in (6, 12), f"only the full level is taken over ({len(obs['Body'].data.polygons)} faces)")
    got = [root["uw_wheel_radius_m"], root["uw_wheelbase_m"], root["uw_track_width_m"]]
    ok(all(abs(a - b) < 1e-3 for a, b in zip(got, (R, WR - WF, 2 * WX))), f"wheel radius, wheelbase, track measured: {got}")
    socks = {o.name for o in obs if o.name.startswith("SOCKET_")}
    need = {f"SOCKET_{n}" for n in ("Seat_Driver", "Seat_Passenger", "SteeringWheel", "Exit_Left", "Exit_Right", "Enter_Left",
                                    "Enter_Right", "Headlight_L", "Headlight_R", "Taillight_L", "Taillight_R")}
    ok(socks == need, f"all 11 sockets ({len(socks)})")
    hull = obs.get(f"UCX_{CAR}-convcolonly")
    ok(hull is not None and len(hull.data.vertices) <= 64, "one convex hull within 64 vertices")
    ok(all(m.name.startswith(f"M_{CAR}_") for m in bpy.data.materials if m.users), "materials follow TD-005")
    MF.finish(str(good), str(spec), str(blend))
    ok(True, "a car made by this step can be rebuilt")
    # game_ready() and bake() melt every opaque part into one material; the game finds paint and lamps by name.
    refused("no material 'Headlight'", "car baked into one material", baked=True)
    (DIR / "bad.glb").unlink()
    if os.environ.get("UW_MARMOR_FINISH_SABOTAGE"):
        return
    refused("Glass is opaque", "windows nobody can look through", clear=False)
    (DIR / "bad.glb").unlink()
    raw_car(DIR / "bed.glb", skip=("Trunk",))
    MF.finish(str(DIR / "bed.glb"), str(spec), str(DIR / f"bed/{CAR}.blend"))
    ok("SOCKET_Taillight_L" in bpy.data.objects, "a pickup without a Trunk part is accepted (like VH_Pickup_01)")
    refused("front wheels", "car facing backwards", turned=True)
    (DIR / "bad.glb").unlink()
    refused("Wheel_RL is missing", "missing wheel", skip=("Wheel_RL",))
    refused("off the wheel centre", "wheel beside its axle", wheel_off=0.05)
    refused("collision reaches down", "hull over the wheels", raw=good,
            spec=dict(SPEC, collision=[{"center": [0, 0, 0.5], "size": [1.7, 4.4, 1.0]}]))
    refused("map it in the spec", "unknown part", raw=good, spec=dict(SPEC, parts={}))
    foreign = DIR / f"foreign/{CAR}.blend"
    foreign.parent.mkdir(exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(foreign))
    before = foreign.read_bytes()
    refused("not made by this step", "asset of another generator", raw=good, out=foreign)
    ok(foreign.read_bytes() == before, "the foreign .blend is untouched")


main()
print(f"[TEST] marmor_finish: {'PASS' if not FAILS else 'FAIL'} ({len(FAILS)})")
sys.exit(1 if FAILS else 0)
