"""T-PIPE-08: raw worn gear .glb -> SM_Prop_* (props/marmor_gear.py). Runs in Blender, WITHOUT Marmor.

The raw file is a stand-in made by Blender in the layout Marmor writes: a merged <asset>_LOD0, pieces <name>_LOD0 below
empties, a hull. The body is the real police officer.   ... --python test_marmor_gear.py -- <work dir>
UW_MARMOR_GEAR_SABOTAGE = fit | origin | parts breaks the step; the test must then fail.
"""
import json
import math
import sys
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
sys.path.insert(0, str(HERE.parents[1]))
from underworld_pipeline.props import marmor_gear as MG  # noqa: E402

DIR = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
DIR.mkdir(parents=True, exist_ok=True)
GEAR = "PT_UWP_MarmorGear"
SPEC = {"asset": GEAR, "body": "SK_NPC_Cop_LA", "parts": {"Belt": ["belt", "buckle"], "Holster": ["holster"], "HolsterStrap": ["holster_strap"]},
        "fit": {"part": "Belt", "cloth": ["Pants"], "max_poke_m": 0.003, "max_gap_m": 0.012}}
FAILS = []


def ok(cond, text):
    print(f"[TEST][{'PASS' if cond else 'FAIL'}] {text}")
    if not cond:
        FAILS.append(text)


def raw_gear(path, line, extra=(), grow=0.0):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    mat = bpy.data.materials.new("atlas")
    root = bpy.data.objects.new(GEAR, None)
    sc.collection.objects.link(root)

    def mesh(name, parent, verts, faces, at=(0, 0, 0)):
        me = bpy.data.meshes.new(name)
        me.from_pydata([[c + d for c, d in zip(v, at)] for v in verts], [], faces)
        me.uv_layers.new()
        me.materials.append(mat)
        ob = bpy.data.objects.new(name, me)
        sc.collection.objects.link(ob)
        ob.parent = parent

    def ring(off):
        out = []
        for x, y in line:
            r = math.hypot(x, y - 0.03)
            out.append((x * (1 + off / r), 0.03 + (y - 0.03) * (1 + off / r)))
        return out
    n, inner, outer = len(line), ring(0.002 + grow), ring(0.007 + grow)
    verts = [(x, y, z) for z in (0.0, 0.057) for r in (inner, outer) for x, y in r]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces += [(j, i, 2 * n + i, 2 * n + j), (n + i, n + j, 3 * n + j, 3 * n + i), (2 * n + i, 3 * n + i, 3 * n + j, 2 * n + j), (i, j, n + j, n + i)]
    for lod in (0, 1):
        mesh(f"{GEAR}_LOD{lod}", root, verts, faces)
    mesh(f"{GEAR}_collision", root, verts, faces)
    box = [(x, y, z) for z in (-1, 1) for y in (-1, 1) for x in (-1, 1)]
    bf = [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)]
    for name, size, at in (("buckle", (0.03, 0.005, 0.03), (0, -0.1, 0.028)), ("holster", (0.03, 0.03, 0.09), (-0.2, 0.02, -0.02)),
                           ("holster_strap", (0.01, 0.04, 0.01), (-0.2, 0.02, 0.09)), *extra):
        e = bpy.data.objects.new(name, None)
        sc.collection.objects.link(e)
        e.parent = root
        mesh(name + "_LOD0", e, [[a * b for a, b in zip(v, size)] for v in box], bf, at)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True)


def run(name, spec=SPEC, **kw):
    """Error text, or '' when the step went through."""
    raw, sp = DIR / f"{name}.glb", DIR / f"{name}.json"
    raw_gear(raw, LINE, **kw)
    sp.write_text(json.dumps(spec))
    try:
        MG.finish(str(raw), str(sp), str(DIR / f"{GEAR}.blend"), str(REPO))
        return ""
    except MG.FinishError as e:
        return str(e)


LINE = MG.waist_line(*MG.body_cloth(str(REPO), "SK_NPC_Cop_LA", ["Pants"]))
ok(len(LINE) == 36 and all(0.07 < math.hypot(x, y - 0.03) < 0.19 for x, y in LINE), f"waist of the officer measured ({len(LINE)} points)")
err = run("good")
ok(err == "", f"a belt drawn on that waist is taken {err}")
obs = {o.name: o for o in bpy.data.objects}
want = {GEAR, f"{GEAR}_Belt", f"{GEAR}_Holster", f"{GEAR}_HolsterStrap", f"UCX_{GEAR}_00-convcolonly"}
ok(set(obs) == want, f"only the named parts and one hull are left: {sorted(set(obs) ^ want)}")
if set(obs) >= want:
    low = min(v.co.z for o in obs.values() if o.type == "MESH" for v in o.data.vertices)
    ok(abs(low) < 1e-5, f"it stands on its origin (lowest point {low:.4f})")
    pts = [v.co for o in obs.values() if o.type == "MESH" and not o.name.startswith("UCX") for v in o.data.vertices]
    mid = [(min(p[i] for p in pts) + max(p[i] for p in pts)) / 2 for i in (0, 1)]
    ok(max(map(abs, mid)) < 1e-4, f"in its own middle ({mid[0]:.4f}, {mid[1]:.4f})")
    way = list(obs[GEAR]["uw_from_hips_m"])
    ok(abs(way[2] + 0.11) < 1e-4 and abs(way[0]) > 0.005, f"and knows its way from the hips bone ({[round(v, 3) for v in way]})")
    ok(len(obs[f"{GEAR}_Belt"].data.polygons) == 36 * 8 + 12, "the belt is the full level plus the buckle, no second level in it")
ok("cuts" in run("small", grow=-0.012), "a belt 12 mm too small is refused")
ok("off the clothes" in run("large", grow=0.03), "a belt 30 mm too large is refused")
ok("belongs to no part" in run("stray", extra=(("baton", (0.01, 0.01, 0.1), (0.2, 0, 0)),)), "an unknown raw piece is refused by name")
ok("no raw piece" in run("missing", spec={**SPEC, "parts": {**SPEC["parts"], "Radio": ["radio"]}}), "a part without a piece is refused")
print(f"[TEST] RESULT: {'FAIL (%d)' % len(FAILS) if FAILS else 'PASS'}")
sys.exit(1 if FAILS else 0)
