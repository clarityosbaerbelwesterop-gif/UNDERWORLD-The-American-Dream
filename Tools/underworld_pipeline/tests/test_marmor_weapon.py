"""T-PIPE-08: raw weapon .glb -> weapon contract (weapons/marmor_finish.py). Runs in Blender, WITHOUT Marmor.

The raw file is a stand-in of boxes made by Blender in the layout Marmor writes (one node per part, on its pivot).
It proves this step, not Marmor.   ... --python test_marmor_weapon.py -- <work dir>
UW_MARMOR_FINISH_SABOTAGE = pivot | weld | collision | sockets breaks the step; the test must then fail.
"""
import json
import sys
from pathlib import Path

import bpy
from mathutils import Matrix

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
sys.path.insert(0, str(HERE.parents[1]))
from underworld_pipeline.weapons import marmor_finish as MW  # noqa: E402

DIR = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
DIR.mkdir(parents=True, exist_ok=True)
GUN, TRAVEL = "PT_UWP_MarmorGun", 0.08
# raw name: (pivot, size, centre), metres, muzzle -Y
RAW = {"receiver": ((0, 0, 0), (0.036, 0.20, 0.06), (0, -0.13, 0.04)), "stock": ((0, 0, 0), (0.03, 0.30, 0.08), (0, 0.12, 0)),
       "barrel": ((0, 0, 0), (0.022, 0.46, 0.022), (0, -0.46, 0.05)), "tube": ((0, 0, 0), (0.024, 0.42, 0.024), (0, -0.43, 0.02)),
       "fore": ((0, -0.41, 0.02), (0.04, 0.18, 0.04), (0, -0.41, 0.02)), "trigger": ((0, -0.066, 0.01), (0.007, 0.01, 0.03), (0, -0.066, 0.0)),
       "bolt": ((0, -0.15, 0.05), (0.02, 0.08, 0.02), (0, -0.15, 0.05)), "shell": ((0, -0.157, 0.02), (0.02, 0.06, 0.02), (0, -0.157, 0.02))}
SPEC = {"asset": GUN, "combat_id": "WPN_Shotgun_01", "travel": TRAVEL, "eject": [-0.02, -0.15, 0.05],
        "parts": {"Frame": ["receiver", "stock"], "Barrel": ["barrel"], "Magazine": ["tube"], "Slide": ["fore"], "Trigger": ["trigger"],
                  "Bolt": ["bolt"], "Shell": ["shell"]},
        "collision": [{"center": [0, -0.2, 0.03], "size": [0.04, 0.98, 0.08]}]}
FAILS = []


def ok(cond, text):
    print(f"[TEST][{'PASS' if cond else 'FAIL'}] {text}")
    if not cond:
        FAILS.append(text)


def raw_gun(path, turned=False, skip=()):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc, s = bpy.context.scene, -1 if turned else 1
    mat = bpy.data.materials.new("atlas")
    for name, (pivot, size, at) in RAW.items():
        if name in skip:
            continue
        bpy.ops.mesh.primitive_cube_add(size=1)
        ob = bpy.context.active_object
        ob.data.transform(Matrix.Translation([(a - p) * (s if i == 1 else 1) for i, (a, p) in enumerate(zip(at, pivot))])
                          @ Matrix.Diagonal((*size, 1)))
        ob.name, ob.location = name, (pivot[0], pivot[1] * s, pivot[2])
        ob.data.materials.append(mat)
    sc.view_layers[0].update()
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True)


def run(name, out=GUN, **change):
    """Error text, or '' when the step went through."""
    raw, sp = DIR / f"{name}.glb", DIR / f"{name}.json"
    raw_gun(raw, **{k: v for k, v in change.items() if k in ("turned", "skip")})
    sp.write_text(json.dumps({**SPEC, **{k: v for k, v in change.items() if k in SPEC}}))
    try:
        MW.finish(str(raw), str(sp), str(DIR / f"{out}.blend"), str(REPO))
        return ""
    except MW.FinishError as e:
        return str(e)


def near(a, b, tol=1e-4):
    return all(abs(x - y) < tol for x, y in zip(a, b))


def reach(action, bone, axis=1):
    """Largest movement of a bone along the gun in a clip."""
    act = bpy.data.actions[action]
    curves = act.fcurves if hasattr(act, "fcurves") else act.layers[0].strips[0].channelbags[0].fcurves
    return max((abs(k.co.y) for c in curves if f'"{bone}"' in c.data_path and c.array_index == axis for k in c.keyframe_points), default=0.0)


err = run("good")
ok(err == "", f"a good raw weapon goes through {err}")
obs = {o.name: o for o in bpy.data.objects}
want = {GUN, "Frame", "Barrel", "Magazine", "Slide", "Trigger", "SM_Bolt", "SM_Shell", "WeaponRig", "SOCKET_Grip", "SOCKET_Muzzle", "SOCKET_Eject"}
ok(want <= set(obs), f"contract nodes present, missing: {sorted(want - set(obs))}")
ok(any(n.startswith(f"UCX_{GUN}") for n in obs), "one collision hull")
if want <= set(obs):
    at = {n: obs[n].matrix_world.translation for n in want}
    ok(near(at["Slide"], RAW["fore"][0]) and near(at["Trigger"], RAW["trigger"][0]) and near(at["SM_Bolt"], RAW["bolt"][0])
       and near(at["SM_Shell"], RAW["shell"][0]), "moving parts turn and slide around their own pivots")
    ok(near(at["SOCKET_Muzzle"], (0, -0.692, 0.05)) and near(at["SOCKET_Grip"], (0, 0, 0)) and near(at["SOCKET_Eject"], SPEC["eject"]),
       f"muzzle socket in front of the bore, eject on the right, grip at the origin ({at['SOCKET_Muzzle'].y:.3f})")
    ok(len(obs["Barrel"].data.vertices) == 8, f"the split vertices of the .glb are welded again ({len(obs['Barrel'].data.vertices)})")
    box = MW._bounds(obs["Frame"])
    ok(near(box[0], (-0.018, -0.23, -0.04)) and near(box[1], (0.018, 0.27, 0.07)), "joined parts stay where they were modelled")
    fire, reload_ = f"A_{GUN}_Fire", f"A_{GUN}_Reload"
    ok(abs(reach(fire, "SlideBone") - TRAVEL) < 1e-5 and abs(reach(fire, "BoltBone") - TRAVEL) < 1e-5, "the pump and the bolt rack together after a shot")
    ok(reach(reload_, "ShellBone", 2) > 0.05 and f"A_{GUN}_Empty" in bpy.data.actions, "the reload brings shells from below")
ok("muzzle must point" in run("turned", turned=True), "a gun pointing backwards is refused")
ok("not in the file: trigger" in run("missing", skip=("trigger",)), "a missing part is refused by name")
ok("not mapped" in run("unmapped", parts={k: v for k, v in SPEC["parts"].items() if k != "Shell"}), "a raw part the spec forgot is refused")
ok("right side" in run("left", eject=[0.02, -0.15, 0.05]), "an ejection port on the left is refused")
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.collection.objects.link(bpy.data.objects.new("PT_UWP_Foreign", None))
bpy.ops.wm.save_as_mainfile(filepath=str(DIR / "PT_UWP_Foreign.blend"))
ok("not made by this step" in run("foreign", out="PT_UWP_Foreign", asset="PT_UWP_Foreign"), "a .blend of another generator is never overwritten")
print(f"[TEST] RESULT: {'PASS' if not FAILS else 'FAIL'} ({len(FAILS)})")
sys.exit(1 if FAILS else 0)
