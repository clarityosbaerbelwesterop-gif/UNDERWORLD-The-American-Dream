#!/usr/bin/env bash
# T-PIPE-01 end-to-end test for Tools/underworld_pipeline (owner Bot 2).
#   Tools/underworld_pipeline/tests/run_tests.sh [--no-godot]
# (... 8. catalogue, 9. prop/building/weapon generators, 10. audio library T-AUD-01)
# 1. builds test assets procedurally (bpy)        5. Blender re-import check (verify_glb.py)
# 2. runs the exporter (good assets -> exit 0)     6. Godot headless import in a throw-away project
# 3. runs it on a broken asset (-> exit 1 + codes)    (+ LOD post-import script) and node/anim checks
# 4. option/exit-code checks, JSON report checks   7. validate-all / export-all on Blender/Source
# Everything is written to $UWP_TEST_DIR (default /tmp/uwp_test); the repo is not modified.
# Exit 0 + "UWP TESTS: PASS" on success.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../../.." && pwd)"
# shellcheck source=/dev/null
. "$REPO/Tests/lib/godot_errors.sh"
UWP="$REPO/Tools/uwp"
BLENDER="${BLENDER:-/workspace/tools/blender/blender}"
GODOT="${GODOT:-/workspace/tools/godot}"
T="${UWP_TEST_DIR:-/tmp/uwp_test}"
NO_GODOT=0; [ "${1:-}" = "--no-godot" ] && NO_GODOT=1
FAILS=0
ok()   { echo "[TEST][PASS] $*"; }
bad()  { echo "[TEST][FAIL] $*"; FAILS=$((FAILS+1)); }
expect_rc() { # name expected actual log
  if [ "$3" -eq "$2" ]; then ok "$1 -> exit $3"; else bad "$1 -> exit $3 (expected $2), log $4"; grep -E '^\[UWP\]|Traceback|Error' "$4" | tail -20; fi; }
run_uwp() { local log="$1"; shift; "$UWP" "$@" > "$log" 2>&1; echo $?; }

rm -rf "$T"; mkdir -p "$T/src" "$T/out" "$T/logs"
echo "== [1] build test assets"
"$BLENDER" -b --factory-startup --python-exit-code 1 --python "$HERE/make_test_assets.py" -- --out-dir "$T/src" > "$T/logs/make.log" 2>&1
expect_rc "make_test_assets.py" 0 $? "$T/logs/make.log"

# T-PROP-02 regression: coincident UVs on two distinct materials are valid, but a true overlap
# within one material must still be reported. The sabotage run deliberately merges the slots and
# must make the same assertion fail (guard against a vacuous checker that always returns 0).
echo "== [1b] UV overlap regression + sabotage (material-aware overlap detection)"
UWP_REPO="$REPO" "$BLENDER" -b --factory-startup --python-exit-code 1 --python "$HERE/test_uv_overlap_materials.py" > "$T/logs/uv_overlap.log" 2>&1
rc=$?
expect_rc "UV overlaps are scoped to texture materials" 0 "$rc" "$T/logs/uv_overlap.log"
grep -F '[TEST][PASS]' "$T/logs/uv_overlap.log" | tail -4
UWP_REPO="$REPO" UWP_UV_OVERLAP_SABOTAGE=1 "$BLENDER" -b --factory-startup --python-exit-code 1 --python "$HERE/test_uv_overlap_materials.py" > "$T/logs/uv_overlap_sabotage.log" 2>&1
rc=$?
if [ "$rc" -ne 0 ] && grep -Fq '[TEST][FAIL] different-material coincident triangles' "$T/logs/uv_overlap_sabotage.log"; then
  ok "UV overlap sabotage (collapsed material slots) causes the regression test to fail"
else
  bad "UV overlap sabotage did not trigger the expected failure (rc=$rc)"
fi

echo "== [2] export good assets"
rc=$(run_uwp "$T/logs/barrel.log" export "$T/src/PT_UWP_Barrel.blend" --category Props --out "$T/out/PT_UWP_Barrel/PT_UWP_Barrel.glb")
expect_rc "export PT_UWP_Barrel (Props: LODs + convex collision + preview)" 0 "$rc" "$T/logs/barrel.log"
rc=$(run_uwp "$T/logs/rig.log" export "$T/src/PT_UWP_RigTest.blend" --category Test --out "$T/out/PT_UWP_RigTest/PT_UWP_RigTest.glb")
expect_rc "export PT_UWP_RigTest (skinned + 2 actions)" 0 "$rc" "$T/logs/rig.log"
rc=$(run_uwp "$T/logs/barrel_nolod.log" export "$T/src/PT_UWP_Barrel.blend" --category Props --no-lod --no-collision --no-preview --out "$T/out/nolod/PT_UWP_Barrel.glb")
expect_rc "export --no-lod --no-collision --no-preview" 0 "$rc" "$T/logs/barrel_nolod.log"
rc=$(run_uwp "$T/logs/barrel_box.log" export "$T/src/PT_UWP_Barrel.blend" --category Props --collision box --lod-ratios 0.3 --no-preview --out "$T/out/box/PT_UWP_Barrel.glb")
expect_rc "export --collision box --lod-ratios 0.3" 0 "$rc" "$T/logs/barrel_box.log"
rc=$(run_uwp "$T/logs/barrel_tri.log" export "$T/src/PT_UWP_Barrel.blend" --category Props --collision trimesh --no-preview --out "$T/out/tri/PT_UWP_Barrel.glb")
expect_rc "export --collision trimesh" 0 "$rc" "$T/logs/barrel_tri.log"

echo "== [3] negative cases"
rc=$(run_uwp "$T/logs/broken.log" export "$T/src/PT_UWP_Broken.blend" --category Props --out "$T/out/PT_UWP_Broken/PT_UWP_Broken.glb")
expect_rc "export PT_UWP_Broken (must fail validation)" 1 "$rc" "$T/logs/broken.log"
[ ! -f "$T/out/PT_UWP_Broken/PT_UWP_Broken.glb" ] && ok "no .glb written for failed asset" || bad "broken asset was exported"
rc=$(run_uwp "$T/logs/humanoid.log" validate "$T/src/PT_UWP_RigTest.blend" --category Characters --budget-key Test --report "$T/out/humanoid.json")
expect_rc "validate RigTest as Characters (non-humanoid bones)" 1 "$rc" "$T/logs/humanoid.log"
rc=$(run_uwp "$T/logs/hum_ok.log" export "$T/src/PT_UWP_Humanoid.blend" --category Characters --budget-key Test --no-preview --out "$T/out/PT_UWP_Humanoid/PT_UWP_Humanoid.glb")
expect_rc "export PT_UWP_Humanoid (Characters, humanoid bones, faces -Y)" 0 "$rc" "$T/logs/hum_ok.log"
rc=$(run_uwp "$T/logs/hum_back.log" validate "$T/src/PT_UWP_HumanoidBack.blend" --category Characters --budget-key Test --report "$T/out/hum_back.json")
expect_rc "validate PT_UWP_HumanoidBack (faces +Y, must fail FRONT_AXIS)" 1 "$rc" "$T/logs/hum_back.log"
rc=$(run_uwp "$T/logs/strict.log" validate "$REPO/Blender/Source/Test/PT_PipelineTest_Crate.blend" --strict --report "$T/out/strict.json")
expect_rc "validate --strict (warnings become errors)" 1 "$rc" "$T/logs/strict.log"
# B-PT-01 (T-BUILD-02): render-mesh trimesh collision with a 4 mm paint stripe = a wall the
# player's cylinder snags on. The exporter must refuse it; an authored flat UCX_ slab passes.
rc=$(run_uwp "$T/logs/lip.log" export "$T/src/PT_UWP_LipFloor.blend" --category Environment --no-preview --out "$T/out/lip/PT_UWP_LipFloor.glb")
expect_rc "export PT_UWP_LipFloor (4 mm stripe in trimesh collision, must fail)" 1 "$rc" "$T/logs/lip.log"
grep -q "COLLISION_MICRO_LIP" "$T/logs/lip.log" && ok "COLLISION_MICRO_LIP reported for the 4 mm stripe" || bad "COLLISION_MICRO_LIP missing in $T/logs/lip.log"
[ ! -f "$T/out/lip/PT_UWP_LipFloor.glb" ] && ok "no .glb written for the micro-lip floor" || bad "micro-lip floor was exported"
rc=$(run_uwp "$T/logs/flat.log" export "$T/src/PT_UWP_FlatFloor.blend" --category Environment --no-preview --out "$T/out/flat/PT_UWP_FlatFloor.glb")
expect_rc "export PT_UWP_FlatFloor (same stripe, authored flat UCX_ slab)" 0 "$rc" "$T/logs/flat.log"
# T-PIPE-06 release gate (--profile gate = strict + LODs/collision required + TD-012 budgets).
rc=$(run_uwp "$T/logs/gate_ok.log" export "$T/src/PT_UWP_Barrel.blend" --category Props --profile gate --no-preview --out "$T/out/gate/PT_UWP_Barrel.glb")
expect_rc "export --profile gate PT_UWP_Barrel (LODs + convex collision)" 0 "$rc" "$T/logs/gate_ok.log"
rc=$(run_uwp "$T/logs/gate_nolod.log" export "$T/src/PT_UWP_Barrel.blend" --category Props --profile gate --no-lod --no-preview --out "$T/out/gate_nolod/PT_UWP_Barrel.glb")
expect_rc "export --profile gate --no-lod (release gate requires LODs)" 1 "$rc" "$T/logs/gate_nolod.log"
grep -q "LOD_MISSING" "$T/logs/gate_nolod.log" && ok "LOD_MISSING reported by the release gate" || bad "LOD_MISSING missing in $T/logs/gate_nolod.log"
rc=$(run_uwp "$T/logs/hull.log" export "$T/src/PT_UWP_Barrel.blend" --category Props --no-lod --no-preview --out "$T/out/hull/PT_UWP_Barrel.glb")
python3 - "$T/out/hull/PT_UWP_Barrel.manifest.json" <<'PYH' && ok "convex hull within the 64-vertex budget (was 65)" || bad "convex hull over budget"
import json, sys
m = json.load(open(sys.argv[1]))
v = [c["vertices"] for c in m["collision"]["generated"]]
print("[TEST] hull vertices", v)
sys.exit(0 if v and max(v) <= 64 else 1)
PYH
# T-PIPE-06 A-13: measured foot sliding is checked against animation.foot_slide_max_m (1 cm).
mkdir -p "$T/out/slide"
printf '{"clips": {"A_PT_Walk": {"foot_sliding_m": 0.0486}, "A_PT_Run": {"foot_sliding_m": 0.0}}}' > "$T/out/slide/PT_UWP_Barrel.anim_report.json"
rc=$(run_uwp "$T/logs/slide_gate.log" export "$T/src/PT_UWP_Barrel.blend" --category Props --profile gate --no-preview --out "$T/out/slide/PT_UWP_Barrel.glb")
expect_rc "release gate rejects 4.86 cm foot sliding (anim_report)" 1 "$rc" "$T/logs/slide_gate.log"
grep -q "ANIM_FOOT_SLIDE: A_PT_Walk" "$T/logs/slide_gate.log" && ok "ANIM_FOOT_SLIDE names the clip" || bad "ANIM_FOOT_SLIDE missing in $T/logs/slide_gate.log"
rc=$(run_uwp "$T/logs/parts.log" validate "$REPO/Blender/Source/Vehicles/VH_Sedan_01/VH_Sedan_01.blend" --report "$T/out/parts.json")
grep -q "NAME_MESH_PREFIX" "$T/logs/parts.log" && bad "functional part names (Wheel_FL, Door_FL ...) flagged as naming errors" || ok "functional part names are not naming errors (runtime contract)"
rc=$(run_uwp "$T/logs/missing.log" export "$T/src/Nope.blend" --category Props --out "$T/out/x.glb")
expect_rc "missing input file" 4 "$rc" "$T/logs/missing.log"
rc=$(run_uwp "$T/logs/nocat.log" validate "$T/src/PT_UWP_Barrel.blend" --report "$T/out/nocat.json")
expect_rc "no category outside Blender/Source" 4 "$rc" "$T/logs/nocat.log"
rc=$(run_uwp "$T/logs/badarg.log" export)
expect_rc "bad CLI args" 4 "$rc" "$T/logs/badarg.log"

echo "== [4] JSON report / manifest checks"
python3 - "$T" <<'PY'
import json, os, sys
T = sys.argv[1]; fails = 0
def check(c, m):
    global fails
    print(("[TEST][PASS] " if c else "[TEST][FAIL] ") + m); fails += 0 if c else 1
J = lambda p: json.load(open(os.path.join(T, p)))
b = J("out/PT_UWP_Barrel/PT_UWP_Barrel.validation.json")
check(b["result"] == "PASS" and b["exit_code"] == 0, "barrel report result PASS / exit_code 0")
m = J("out/PT_UWP_Barrel/PT_UWP_Barrel.manifest.json")
check(m["triangles"]["lod0"] <= m["triangles"]["budget"] == 5000, f"barrel LOD0 tris {m['triangles']['lod0']} <= Props budget")
t = m["triangles"]["per_lod_total"]
check(t["LOD0"] > t["LOD1"] > t["LOD2"] > 0, f"barrel LOD tri totals decrease {t}")
check(abs(m["aabb_godot"]["min"][1]) < 0.01 and abs(m["aabb_godot"]["size"][1] - 0.94) < 0.01, f"barrel Godot AABB {m['aabb_godot']}")
check([c["name"] for c in m["collision"]["generated"]] == ["UCX_PT_UWP_Barrel-convcolonly"], "barrel convex collision generated")
tri = json.load(open(os.path.join(T, "out", "tri", "PT_UWP_Barrel.manifest.json")))
tri_names = [c["name"] for c in tri["collision"]["generated"]]
check(tri_names and not any("_LOD" in n for n in tri_names),
      "trimesh collision is built from LOD0, never a decimated LOD (B-PT-02): %s" % tri_names)
check(m["textures"] and m["textures"][0]["size"] == [256, 256] and m["textures"][0]["packed"], "barrel texture recorded (256², packed)")
check("SM_PT_UWP_Barrel_Body" in m.get("texel_density", {}), "barrel texel density recorded in manifest")
check("SM_PT_UWP_Barrel_Body" in m.get("uv_overlap", {}) and m["uv_overlap"]["SM_PT_UWP_Barrel_Body"]["overlap_fraction"] < 0.05, "barrel UV overlap < 5%")
check("SOCKET_Top" in m["sockets"], "barrel socket recorded")
check(os.path.getsize(os.path.join(T, "out/PT_UWP_Barrel/PT_UWP_Barrel_preview.png")) > 5000, "barrel preview PNG rendered")
r = J("out/PT_UWP_RigTest/PT_UWP_RigTest.manifest.json")
an = {a["name"]: a for a in r["animations"]}
check(set(an) == {"A_PT_UWP_RigTest_Bend", "A_PT_UWP_RigTest_Twist"}, f"rig animations {sorted(an)}")
check(an["A_PT_UWP_RigTest_Bend"]["loop"] and not an["A_PT_UWP_RigTest_Twist"]["loop"], "rig loop flags (Bend cyclic, Twist not)")
check(r["armatures"]["Armature"]["bones"] == ["Base", "Mid", "Tip"], "rig bones in manifest")
check(r["sockets"]["SOCKET_Tip"]["parent_bone"] == "Tip", "bone socket recorded")
rv = J("out/PT_UWP_RigTest/PT_UWP_RigTest.validation.json")
check(rv["steps"]["verify"]["glb"]["skins"][0]["joints"] == 3, "rig glb has a 3-joint skin")
br = J("out/PT_UWP_Broken/PT_UWP_Broken.validation.json")
codes = {i["code"] for i in br["issues"] if i["severity"] == "error"}
want = {"ROOT_MISSING", "NAME_OBJECT", "TRANSFORM_SCALE", "NO_UVS", "NO_MATERIAL", "LOOSE_GEOMETRY", "TRI_BUDGET",
        "ORIGIN_GROUND", "NAME_MATERIAL", "TEXTURE_SIZE", "BONE_INFLUENCES", "WEIGHT_UNNORMALIZED", "UV_OVERLAP",
        "NAME_ACTION", "NAME_ACTION_LOOP"}
check(want <= codes, f"broken report error codes ⊇ expected (missing: {sorted(want - codes)})")
check(br["result"] == "VALIDATION_FAILED" and br["exit_code"] == 1, "broken report result VALIDATION_FAILED / 1")
h = J("out/humanoid.json")
check(any(i["code"] == "HUMANOID_BONES" for i in h["issues"]), "Characters validation reports HUMANOID_BONES")
hb = J("out/hum_back.json")
check({i["code"] for i in hb["issues"] if i["severity"] == "error"} == {"FRONT_AXIS"}, "backwards humanoid fails only with FRONT_AXIS")
hm = J("out/PT_UWP_Humanoid/PT_UWP_Humanoid.manifest.json")
check(len(hm["armatures"]["Armature"]["bones"]) == 22 and hm["collision"]["mode"] == "none", "humanoid: 22 profile bones, no collision for Characters")
s = J("out/strict.json")
check(s["exit_code"] == 1 and any(i["code"] == "ORIGIN_CENTRE" and i["severity"] == "error" for i in s["issues"]), "--strict promoted ORIGIN_CENTRE warning to error")
n = J("out/nolod/PT_UWP_Barrel.manifest.json")
check(n["lods"] == "skipped (--no-lod)" or n["lods"] == [] or not any("_LOD" in x for x in n["nodes"]), "--no-lod: no LOD nodes")
check(not any(x.startswith("UCX_") for x in n["nodes"]), "--no-collision: no UCX nodes")
bx = J("out/box/PT_UWP_Barrel.manifest.json")
check(bx["collision"]["generated"][0]["vertices"] == 8 and "LOD1" in bx["triangles"]["per_lod_total"] and "LOD2" not in bx["triangles"]["per_lod_total"], "--collision box (8 verts) + single LOD ratio")
tr = J("out/tri/PT_UWP_Barrel.manifest.json")
check(all(c["name"].endswith("-colonly") for c in tr["collision"]["generated"]) and len(tr["collision"]["generated"]) == 2, "--collision trimesh: one -colonly per mesh")
sys.exit(1 if fails else 0)
PY
[ $? -eq 0 ] || FAILS=$((FAILS+1))

echo "== [4b] pure-numpy unit checks (no Blender)"
# procedural_assets.py needs numpy only (no bpy). The system python3 here has no numpy, the
# Blender-bundled interpreter does, so prefer that one.
NUMPY_PY="${NUMPY_PY:-}"
if [ -z "$NUMPY_PY" ]; then
  # A bpy-wheel `blender` shim (Tools/sandbox/bootstrap_*.sh) is a Python script: its shebang
  # interpreter is the venv that holds bpy + numpy.
  SHIM_PY=""
  _bl="$(readlink -f "${BLENDER:-/workspace/tools/blender/blender}" 2>/dev/null || true)"
  if [ -n "$_bl" ] && head -c2 "$_bl" 2>/dev/null | grep -q '#!'; then
    SHIM_PY="$(head -1 "$_bl" | sed 's/^#!//' | awk '{print $1}')"
  fi
  for c in /workspace/tools/blender/*/python/bin/python3* $SHIM_PY /opt/uwtools/venv/bin/python /usr/local/venv/bin/python python3; do
    [ -x "$c" ] || continue
    "$c" -c "import numpy" 2>/dev/null && { NUMPY_PY="$c"; break; }
  done
fi
[ -n "$NUMPY_PY" ] || { bad "no python with numpy found for unit checks"; NUMPY_PY=python3; }
"$NUMPY_PY" - "$REPO" <<'PYUNIT'
import os, sys, numpy as np
repo = sys.argv[1]
here = os.path.join(repo, "Tools", "underworld_pipeline", "characters")
sys.path.insert(0, os.path.join(repo, "Tools", "underworld_pipeline"))
sys.path.insert(0, here)
import importlib.util
spec = importlib.util.spec_from_file_location("proc", os.path.join(here, "procedural_assets.py"))
proc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(proc)

fails = 0
def check(cond, what):
    global fails
    print(("[TEST][PASS] " if cond else "[TEST][FAIL] ") + what)
    if not cond:
        fails += 1

# Skin-space lip mask (SK_NPC_Sam landmarks, metres). Regression: np.clip(t, 0, 1) saturates at 1,
# so a clipped parameter turned every point above the lip into a full-strength mask and the whole
# face was painted in lip colour.
MZ, UP, LO = 1.6552, 1.6662, 1.6477
m = lambda x, z: float(proc.lip_mask(np.array([x]), np.array([z]), MZ, UP, LO)[0])
check(0.95 <= m(0.008, MZ) <= 1.0, "lip_mask: full strength at the opening")
check(m(0.008, UP + 0.002) == 0.0, "lip_mask: zero above the upper vermilion border")
check(m(0.008, LO - 0.002) == 0.0, "lip_mask: zero below the lower vermilion border")
check(m(0.0, 1.69) == 0.0 and m(0.0, 1.61) == 0.0, "lip_mask: zero on forehead and chin")
# cos(pi/2) is 6e-17, not exactly 0, so "outside" needs a tolerance - a real value there
# would be >= 0.1, not 1e-9.
check(m(0.05, MZ) <= 1e-6 and m(0.05, 1.6600) <= 1e-6, "lip_mask: zero outside the mouth width")
check(0.0 < m(0.008, (MZ + UP) * 0.5) < 1.0, "lip_mask: partial on the upper lip body")
Z, X = np.meshgrid(np.linspace(1.60, 1.71, 300), np.linspace(-0.06, 0.06, 300), indexing="ij")
grid = proc.lip_mask(X, Z, MZ, UP, LO)
check(not np.isnan(grid).any(), "lip_mask: NaN-free over the whole face box")
# Texture-resolution float32 regression: cos(pi/2 * 1.0) is -1e-17 in float32, and a negative base
# to a fractional power is NaN - which silently turned ~90 % of the skin maps black.
Zf, Xf = np.meshgrid(np.linspace(1.60, 1.71, 1024, dtype=np.float32),
                     np.linspace(-0.06, 0.06, 1024, dtype=np.float32), indexing="ij")
gf = proc.lip_mask(Xf, Zf, np.float32(MZ), np.float32(UP), np.float32(LO))
check(int(np.isnan(gf).sum()) == 0, "lip_mask: NaN-free in float32 at texture resolution")
check(0.01 < float((gf > 0.05).mean()) < 0.12, "lip_mask: float32 coverage unchanged (2-12%)")
check(0.01 < float((grid > 0.05).mean()) < 0.12, "lip_mask: covers the lips only (2-12% of the face box)")
sys.exit(1 if fails else 0)
PYUNIT
[ $? -eq 0 ] || FAILS=$((FAILS+1))

echo "== [5] Blender re-import verification"
cat > "$T/expect_blender.json" <<JSON
{"assets": [
 {"glb": "$T/out/PT_UWP_Barrel/PT_UWP_Barrel.glb",
  "objects": ["PT_UWP_Barrel", "SM_PT_UWP_Barrel_Body", "SM_PT_UWP_Barrel_Lid", "SOCKET_Top", "UCX_PT_UWP_Barrel-convcolonly"],
  "lod_children": {"SM_PT_UWP_Barrel_Body": ["SM_PT_UWP_Barrel_Body_LOD1", "SM_PT_UWP_Barrel_Body_LOD2"],
                   "SM_PT_UWP_Barrel_Lid": ["SM_PT_UWP_Barrel_Lid_LOD1", "SM_PT_UWP_Barrel_Lid_LOD2"]}},
 {"glb": "$T/out/nolod/PT_UWP_Barrel.glb", "objects": ["SM_PT_UWP_Barrel_Body"],
  "absent": ["SM_PT_UWP_Barrel_Body_LOD1", "UCX_PT_UWP_Barrel-convcolonly"]},
 {"glb": "$T/out/PT_UWP_RigTest/PT_UWP_RigTest.glb",
  "objects": ["PT_UWP_RigTest", "Armature", "SK_PT_UWP_RigTest_Tube", "SOCKET_Tip", "UCX_PT_UWP_RigTest-convcolonly"],
  "armature_bones": ["Base", "Mid", "Tip"], "actions": ["A_PT_UWP_RigTest_Bend", "A_PT_UWP_RigTest_Twist"],
  "animated_bone": ["A_PT_UWP_RigTest_Bend", "Tip", 16]}
]}
JSON
"$BLENDER" -b --factory-startup --python-exit-code 1 --python "$HERE/verify_glb.py" -- --expect "$T/expect_blender.json" > "$T/logs/verify_blender.log" 2>&1
rc=$?; grep -E '^\[VERIFY\]' "$T/logs/verify_blender.log"
expect_rc "verify_glb.py" 0 $rc "$T/logs/verify_blender.log"

echo "== [7] validate-all / export-all on Blender/Source"
rc=$(run_uwp "$T/logs/validate_all.log" validate-all --report "$T/out/validate_all.json")
expect_rc "validate-all (repo Blender/Source)" 0 "$rc" "$T/logs/validate_all.log"
rc=$(run_uwp "$T/logs/export_all.log" export-all --no-preview --out-root "$T/out/all" --report "$T/out/export_all.json")
expect_rc "export-all --no-preview --out-root (repo Blender/Source)" 0 "$rc" "$T/logs/export_all.log"
grep -E '^\[UWP\] (Blender|skip|RESULT)' "$T/logs/validate_all.log" "$T/logs/export_all.log"

if [ $NO_GODOT -eq 0 ] && [ -x "$GODOT" ]; then
  echo "== [6] Godot headless import (throw-away project $T/godot)"
  G="$T/godot"; mkdir -p "$G/assets"
  printf 'config_version=5\n\n[application]\n\nconfig/name="uwp_test"\n' > "$G/project.godot"
  cp "$REPO/Tools/underworld_pipeline/godot/uw_lod_post_import.gd" "$HERE/godot_verify.gd" "$G/"
  cp "$T/out/PT_UWP_Barrel/PT_UWP_Barrel.glb" "$T/out/PT_UWP_RigTest/PT_UWP_RigTest.glb" "$G/assets/"
  cp "$T/out/all/Test/PT_PipelineTest_Crate.glb" "$T/out/PT_UWP_Humanoid/PT_UWP_Humanoid.glb" "$G/assets/"
  # pre-seed .import files so the very first import runs the LOD post-import script
  for f in "$G"/assets/*.glb; do
    printf '[remap]\n\nimporter="scene"\ntype="PackedScene"\n\n[params]\n\nimport_script/path="res://uw_lod_post_import.gd"\n' > "$f.import"
  done
  "$GODOT" --headless --path "$G" --import > "$T/logs/godot_import1.log" 2>&1
  rc=$?
  n=$(grep -c '^\[UWP-GODOT\]' "$T/logs/godot_import1.log")
  [ "$n" -eq 4 ] && ok "LOD post-import script ran for 4 .glb files" || bad "LOD post-import script ran $n times (expected 4)"
  grep -E '^\[UWP-GODOT\]' "$T/logs/godot_import1.log"
  ierrs="$(godot_log_errors "$T/logs/godot_import1.log")"
  if [ $rc -ne 0 ] || [ -n "$ierrs" ]; then
    bad "Godot import (rc=$rc)"; echo "$ierrs" | head -20
  else ok "Godot import, no errors"; fi
  cat > "$G/expect.json" <<'JSON'
{"assets": [
 {"path": "res://assets/PT_UWP_Barrel.glb",
  "nodes": {"SM_PT_UWP_Barrel_Body": "MeshInstance3D", "SM_PT_UWP_Barrel_Body_LOD1": "MeshInstance3D", "SM_PT_UWP_Barrel_Body_LOD2": "MeshInstance3D",
            "SM_PT_UWP_Barrel_Lid": "MeshInstance3D", "SM_PT_UWP_Barrel_Lid_LOD2": "MeshInstance3D", "SOCKET_Top": "Node3D"},
  "lod_ranges": {"SM_PT_UWP_Barrel_Body": [0, 15], "SM_PT_UWP_Barrel_Body_LOD1": [15, 40], "SM_PT_UWP_Barrel_Body_LOD2": [40, 100]},
  "collision": {"UCX_PT_UWP_Barrel": "ConvexPolygonShape3D"}, "aabb_min_y": 0.0},
 {"path": "res://assets/PT_UWP_RigTest.glb",
  "nodes": {"Skeleton3D": "Skeleton3D", "SK_PT_UWP_RigTest_Tube": "MeshInstance3D", "SOCKET_Tip": "Node3D"},
  "collision": {"UCX_PT_UWP_RigTest": "ConvexPolygonShape3D"}, "bones": ["Base", "Mid", "Tip"],
  "animations": {"A_PT_UWP_RigTest_Bend": 1.0, "A_PT_UWP_RigTest_Twist": 0.5},
  "animate": ["A_PT_UWP_RigTest_Bend", "Mid", 0.5], "aabb_min_y": 0.0},
 {"path": "res://assets/PT_PipelineTest_Crate.glb",
  "nodes": {"SM_PT_PipelineTest_Crate_Body": "MeshInstance3D", "SM_PT_PipelineTest_Crate_Body_LOD1": "MeshInstance3D"},
  "lod_ranges": {"SM_PT_PipelineTest_Crate_Body_LOD2": [50, 150]},
  "collision": {"UCX_PT_PipelineTest_Crate": "ConcavePolygonShape3D"}, "aabb_min_y": 0.0},
 {"path": "res://assets/PT_UWP_Humanoid.glb", "nodes": {"Skeleton3D": "Skeleton3D"},
  "front_bone": "LeftToes", "left_bone": "LeftHand", "bone_count": 22, "aabb_min_y": 0.0}
]}
JSON
  "$GODOT" --headless --path "$G" --script res://godot_verify.gd -- "$G/expect.json" > "$T/logs/godot_verify.log" 2>&1
  rc=$?; grep -E '^\[GODOT\]' "$T/logs/godot_verify.log"
  expect_rc "godot_verify.gd" 0 $rc "$T/logs/godot_verify.log"
  if grep -qE '^(SCRIPT ERROR|USER ERROR):' "$T/logs/godot_verify.log"; then bad "Godot verify script errors"; grep -E -A3 '^(SCRIPT ERROR|USER ERROR):' "$T/logs/godot_verify.log"; fi
else
  echo "== [6] Godot check skipped"
fi

echo "== [7] review-sheet (system Python / Pillow, no Blender)"
# The fixture needs Pillow too: CI runners have no system Pillow (T-QA-01 run #2).
PIL_PY=""
for c in "${UWP_PYTHON:-}" python3 $SHIM_PY /opt/uwtools/venv/bin/python; do
  [ -n "$c" ] && "$c" -c "import PIL" 2>/dev/null && { PIL_PY="$c"; break; }
done
[ -n "$PIL_PY" ] || { bad "no python with Pillow for the review-sheet fixture"; PIL_PY=python3; }
T="$T" "$PIL_PY" -c "
from PIL import Image, ImageDraw
import os
t = os.environ['T']
def mk(path, color, text):
    im = Image.new('RGB', (200, 160), color)
    ImageDraw.Draw(im).text((10, 70), text, fill=(255, 255, 255))
    im.save(path)
mk(t + '/ref_sheet.png', (20, 80, 160), 'REF')
mk(t + '/ren_a.png', (160, 40, 40), 'REN-A')
mk(t + '/ren_b.png', (40, 140, 60), 'REN-B')
"
"$REPO/Tools/uwp" review-sheet PT_UWP_Sheet \
  --ref "$T/ref_sheet.png" \
  --renders "$T/ren_a.png" "$T/ren_b.png" \
  --out "$T/out/review_sheet.png" \
  --title PT_UWP_Sheet > "$T/logs/review_sheet.log" 2>&1
rc=$?
expect_rc "uwp review-sheet PT_UWP_Sheet" 0 "$rc" "$T/logs/review_sheet.log"
if [ -f "$T/out/review_sheet.png" ]; then ok "review-sheet PNG written"; else bad "review-sheet PNG missing"; fi

echo "== [8] content catalogue (P1, T-DATA-01; plain Python, no Blender)"
rc=$(run_uwp "$T/logs/catalog_check.log" catalog check)
expect_rc "uwp catalog check (repo catalogue <-> combat.json <-> Assets/)" 0 "$rc" "$T/logs/catalog_check.log"
rc=$(run_uwp "$T/logs/catalog_status.log" catalog status --out "$T/out/CATALOG_STATUS.md")
expect_rc "uwp catalog status" 0 "$rc" "$T/logs/catalog_status.log"
grep -q "| WPN_Pistol_01 | weapon | WIP |" "$T/out/CATALOG_STATUS.md" 2>/dev/null && ok "status report lists the pistol as WIP" || bad "status report incomplete ($T/out/CATALOG_STATUS.md)"
rc=$(run_uwp "$T/logs/catalog_build.log" catalog build --milestone P5 --dry-run)
expect_rc "uwp catalog build --milestone P5 --dry-run" 0 "$rc" "$T/logs/catalog_build.log"
grep -q "RUN\] build-weapon Config/Weapons/WPN_Pistol_01.json" "$T/logs/catalog_build.log" && grep -q "RUN\] build-weapons --only WPN_SMG_01" "$T/logs/catalog_build.log" \
  && grep -q "RUN\] build-vehicle Config/Vehicles/VH_Motorcycle_01.json" "$T/logs/catalog_build.log" \
  && ok "build plans pistol + grammar weapons + the spec-driven motorcycle (T-VEH-03)" || bad "catalog build plan wrong ($T/logs/catalog_build.log)"
# Negative: a sabotaged catalogue must fail with the right reasons.
python3 - "$REPO/Config/Content/catalog.json" "$T/out/catalog_bad.json" <<'PYEOF'
import json, sys
c = json.load(open(sys.argv[1]))
c["entries"] = [e for e in c["entries"] if e["id"] not in ("WPN_SMG_01", "SK_NPC_Kings_B")]  # combat refs dangle
c["entries"].append(dict(c["entries"][0]))                                                     # duplicate id
for e in c["entries"]:
    if e["id"] == "VH_Plane_Small_01":
        e["status"] = "WIP"; e["asset"] = "Assets/Vehicles/VH_Plane_Small_01/VH_Plane_Small_01_MISSING.glb"      # claims a file that is not there
    if e["id"] == "SM_LA_Hydrant":
        e["status"] = "PRODUCTION-READY"                                                        # no review record
json.dump(c, open(sys.argv[2], "w"))
PYEOF
rc=$(run_uwp "$T/logs/catalog_bad.log" catalog --catalog "$T/out/catalog_bad.json" check)
expect_rc "uwp catalog check on a sabotaged catalogue (must fail)" 1 "$rc" "$T/logs/catalog_bad.log"
for pat in "asset WPN_SMG_01 not in catalogue" "model SK_NPC_Kings_B not in catalogue" "duplicate id SK_Jason" "VH_Plane_Small_01: asset Assets/Vehicles/VH_Plane_Small_01/VH_Plane_Small_01_MISSING.glb does not exist" "SM_LA_Hydrant: PRODUCTION-READY without a review record"; do
  grep -qF "$pat" "$T/logs/catalog_bad.log" && ok "catalogue error reported: $pat" || bad "catalogue error missing: $pat"
done
# Negative: a .glb on disk that nobody catalogued.
mkdir -p "$T/catrepo/Assets/Props/SM_Stray" "$T/catrepo/Config/Content" "$T/catrepo/GodotProject/Data/Content"
: > "$T/catrepo/Assets/Props/SM_Stray/SM_Stray.glb"
echo '{"entries": []}' > "$T/catrepo/Config/Content/catalog.json"
echo '{"weapons": {}, "armor": {}, "factions": {}}' > "$T/catrepo/GodotProject/Data/Content/combat.json"
rc=$(run_uwp "$T/logs/catalog_stray.log" catalog --repo "$T/catrepo" check)
expect_rc "uwp catalog check with an uncatalogued .glb (must fail)" 1 "$rc" "$T/logs/catalog_stray.log"
grep -qF "uncatalogued asset on disk: Assets/Props/SM_Stray/SM_Stray.glb" "$T/logs/catalog_stray.log" && ok "uncatalogued .glb reported" || bad "uncatalogued .glb not reported"

echo "== [9] prop generator (P2, T-PROP-01): build -> release gate, without network"
# Synthetic 16 px texture cache for every library set, so CI needs no Poly Haven download.
"$PIL_PY" - "$REPO/Tools/underworld_pipeline/props/kit.py" "$T/propcache/textures" <<'PYEOF'
import re, sys, os
ids = sorted(set(re.findall(r'\(\s*"([a-z0-9_]+)",\s*\(', open(sys.argv[1]).read())))
from PIL import Image
for i in ids:
    d = os.path.join(sys.argv[2], i); os.makedirs(d, exist_ok=True)
    for ch, col in (("diff", (128, 120, 110)), ("nor_gl", (128, 128, 255)), ("rough", (180, 180, 180)), ("ao", (230, 230, 230))):
        Image.new("RGB", (16, 16), col).save(os.path.join(d, f"{i}_{ch}_1k.png"))
print(len(ids), "sets")
PYEOF
mkdir -p "$T/proprepo"
# T-PROP-02: representative hero paths include the Gold Bar UV-overlap regression,
# label materials, emissive traffic-signal lenses, and a plain baked wearable. Fast bake changes
# only resolution/samples; it still executes the same material/UV and export code paths.
UWP_HERO_FAST=1 UWP_CACHE="$T/propcache" "$UWP" build-props --repo "$T/proprepo" --only SM_LA_Hydrant,SM_LA_StreetSign,SM_LA_TrafficLight,SM_Prop_GoldBar,SM_Prop_Vest_Heavy > "$T/logs/props_build.log" 2>&1
expect_rc "uwp build-props (five hero-bake regressions)" 0 $? "$T/logs/props_build.log"
[ "$(grep -c '^\[HERO-BAKE\] SM_' "$T/logs/props_build.log")" = "5" ] \
  && ok "hero bake ran for all five representative props" || bad "hero bake did not run for every representative prop"

# Check the actual hero-baked Gold Bar (not a recipe-only fixture): the label atlas may keep its
# own UVs, but it must not overlap itself; the square bake UVs must preserve the stamp's 4:1 shape.
GOLD_BAR_BLEND="$T/proprepo/Blender/Source/Props/SM_Prop_GoldBar/SM_Prop_GoldBar.blend"
echo "== [9a] Gold Bar baked UV / square-atlas aspect regression + sabotage"
UWP_REPO="$REPO" UWP_UV_DIAG_BLEND="$GOLD_BAR_BLEND" "$BLENDER" -b --factory-startup --python-exit-code 1 --python "$HERE/inspect_prop_uv.py" > "$T/logs/goldbar_uv_mesh_diag.log" 2>&1
rc=$?
expect_rc "generated Gold Bar material-scoped UV and square-atlas aspect regression" 0 "$rc" "$T/logs/goldbar_uv_mesh_diag.log"
grep -E '^\[TEST\]\[(PASS|FAIL|INFO)\]' "$T/logs/goldbar_uv_mesh_diag.log" | tail -16
UWP_REPO="$REPO" UWP_UV_DIAG_BLEND="$GOLD_BAR_BLEND" UWP_UV_DIAG_SABOTAGE=1 "$BLENDER" -b --factory-startup --python-exit-code 1 --python "$HERE/inspect_prop_uv.py" > "$T/logs/goldbar_uv_mesh_sabotage.log" 2>&1
rc=$?
if [ "$rc" -ne 0 ] && grep -Fq '[TEST][FAIL] Gold Bar overall UV overlap' "$T/logs/goldbar_uv_mesh_sabotage.log"; then
  ok "Gold Bar UV sabotage (merge label into bake material) trips the overlap gate"
else
  bad "Gold Bar UV sabotage did not trip the overlap gate (rc=$rc)"
  grep -E '^\[TEST\]\[(PASS|FAIL|INFO)\]' "$T/logs/goldbar_uv_mesh_sabotage.log" | tail -16
fi

HERO_GATE_ASSETS=(
  Environment/LA/SM_LA_Hydrant Environment/LA/SM_LA_StreetSign Environment/LA/SM_LA_TrafficLight
  Environment/LA/SM_LA_TrashCan Environment/LA/SM_LA_BusStop Environment/LA/SM_LA_Dumpster
  Environment/LA/SM_LA_PhoneBooth Environment/LA/SM_LA_NewspaperBox Environment/LA/SM_LA_ParkingMeter
  Props/SM_Prop_CashBundle Props/SM_Prop_Phone Props/SM_Prop_GoldBar Props/SM_Prop_DrugBrick
  Props/SM_Prop_Duffel Props/SM_Prop_Barrel Props/SM_Prop_Pallet Props/SM_Prop_Toolbox
  Props/SM_Prop_Workbench Props/SM_Prop_Vest_Light Props/SM_Prop_Vest_Heavy Props/SM_Prop_Helmet_Tactical
)
REP_GATE_ASSETS=(
  Environment/LA/SM_LA_Hydrant Environment/LA/SM_LA_StreetSign Environment/LA/SM_LA_TrafficLight
  Props/SM_Prop_GoldBar Props/SM_Prop_Vest_Heavy
)
for a in "${REP_GATE_ASSETS[@]}"; do
  n="$(basename "$a")"
  rc=$(run_uwp "$T/logs/props_gate_$n.log" export "$T/proprepo/Blender/Source/$a/$n.blend" --category "${a%/*}" --profile gate --no-preview --out "$T/out/props/$n/$n.glb")
  expect_rc "generated representative $n passes the fast-mode release gate" 0 "$rc" "$T/logs/props_gate_$n.log"
  if [ "$n" = "SM_Prop_GoldBar" ] && [ "$rc" -ne 0 ]; then
    python3 - "$T/out/props/$n/$n.validation.json" <<'PYEOF'
import json, os, sys
path = sys.argv[1]
if not os.path.isfile(path):
    print("[TEST][FAIL] Gold Bar gate diagnostic: validation report missing", flush=True)
else:
    report = json.load(open(path, encoding="utf-8"))
    issues = [f"{i.get('code')} {i.get('message')} {i.get('data', {})}" for i in report.get("issues", [])]
    print(f"[TEST][FAIL] Gold Bar gate diagnostic: result={report.get('result')} issues={issues}", flush=True)
PYEOF
    grep -E '^\[TEST\]\[(PASS|FAIL|INFO)\]' "$T/logs/goldbar_uv_mesh_diag.log" | tail -16
  fi
done

# Production-resolution sweep (not UWP_HERO_FAST): build and gate all 21 props with the real
# 1024² output / 2048² supersampled bake / AO settings. Fast representative checks above stay useful
# for quick GLB/material assertions; this scratch build is the higher-fidelity release-gate evidence.
GOLD_BAR_FULL_REPO="$T/proprepo_production"
mkdir -p "$GOLD_BAR_FULL_REPO"
HERO_PROP_IDS="$(printf '%s\n' "${HERO_GATE_ASSETS[@]}" | awk -F/ '{print $NF}' | paste -sd, -)"
UWP_HERO_BAKE=1 UWP_HERO_FAST=0 UWP_CACHE="$T/propcache" "$UWP" build-props --repo "$GOLD_BAR_FULL_REPO" --only "$HERO_PROP_IDS" > "$T/logs/props_build_production.log" 2>&1
expect_rc "production-resolution uwp build-props (all 21 Hero-Bake assets)" 0 $? "$T/logs/props_build_production.log"
[ "$(grep -c '^\[HERO-BAKE\] SM_' "$T/logs/props_build_production.log")" = "21" ] \
  && ok "production-resolution Hero-Bake ran for all 21 props" || bad "production-resolution Hero-Bake ran for $(grep -c '^\[HERO-BAKE\] SM_' "$T/logs/props_build_production.log") props (expected 21)"
asset_count="$(find "$GOLD_BAR_FULL_REPO/Blender/Source" -type f -name '*.blend' | wc -l)"
[ "$asset_count" -eq 21 ] && ok "production scratch build contains all 21 source assets" || bad "production scratch build contains $asset_count .blend assets (expected 21)"
GOLD_BAR_FULL_BLEND="$GOLD_BAR_FULL_REPO/Blender/Source/Props/SM_Prop_GoldBar/SM_Prop_GoldBar.blend"
UWP_REPO="$REPO" UWP_UV_DIAG_BLEND="$GOLD_BAR_FULL_BLEND" UWP_UV_DIAG_EXPECT_SIZE=1024 "$BLENDER" -b --factory-startup --python-exit-code 1 --python "$HERE/inspect_prop_uv.py" > "$T/logs/goldbar_uv_fullres.log" 2>&1
rc=$?
expect_rc "production-resolution Gold Bar square-atlas / UV regression" 0 "$rc" "$T/logs/goldbar_uv_fullres.log"
grep -E '^\[TEST\]\[(PASS|FAIL|INFO)\]' "$T/logs/goldbar_uv_fullres.log" | tail -16
for a in "${HERO_GATE_ASSETS[@]}"; do
  n="$(basename "$a")"
  rc=$(run_uwp "$T/logs/props_gate_production_$n.log" export "$GOLD_BAR_FULL_REPO/Blender/Source/$a/$n.blend" --category "${a%/*}" --profile gate --no-preview --out "$T/out/props_production/$n/$n.glb")
  expect_rc "production-resolution $n passes the release gate" 0 "$rc" "$T/logs/props_gate_production_$n.log"
  if [ "$n" = "SM_Prop_GoldBar" ] && [ "$rc" -ne 0 ]; then
    python3 - "$T/out/props_production/$n/$n.validation.json" <<'PYEOF'
import json, os, sys
path = sys.argv[1]
if not os.path.isfile(path):
    print("[TEST][FAIL] production Gold Bar gate report missing", flush=True)
else:
    report = json.load(open(path, encoding="utf-8"))
    issues = [f"{i.get('code')} {i.get('message')} {i.get('data', {})}" for i in report.get("issues", [])]
    print(f"[TEST][FAIL] production Gold Bar gate: result={report.get('result')} issues={issues}", flush=True)
PYEOF
    grep -E '^\[TEST\]\[(PASS|FAIL|INFO)\]' "$T/logs/goldbar_uv_fullres.log" | tail -16
  fi
done
python3 - "$T/out/props_production/SM_Prop_GoldBar/SM_Prop_GoldBar.glb" <<'PYEOF' && ok "production Gold Bar GLB retains both baked-gold and label materials on faces" || bad "production Gold Bar GLB lost a material slot or its faces"
import json, struct, sys
raw = open(sys.argv[1], "rb").read()
n = struct.unpack_from("<I", raw, 12)[0]
g = json.loads(raw[20:20 + n])
used = {g["materials"][p["material"]]["name"] for m in g["meshes"] for p in m["primitives"] if "material" in p}
print("materials with faces:", sorted(used))
sys.exit(0 if any(name.startswith("M_SM_Prop_GoldBar") for name in used) and any("Labels" in name for name in used) else 1)
PYEOF

# CI-only visual evidence: render all 21 freshly baked production-resolution .blend files from four
# standard angles. Keep these images outside the repo/test scratch tree so CI can upload them without
# committing generated assets. They are review captures, not a substitute for human art approval.
if [ -n "${UWP_HERO_REVIEW_CAPTURE_DIR:-}" ]; then
  echo "== [9b] production Hero-Bake review captures (four Cycles angles per prop)"
  REVIEW_DIR="$UWP_HERO_REVIEW_CAPTURE_DIR"
  mkdir -p "$REVIEW_DIR"
  for a in "${HERO_GATE_ASSETS[@]}"; do
    n="$(basename "$a")"
    blend="$GOLD_BAR_FULL_REPO/Blender/Source/$a/$n.blend"
    shot="$REVIEW_DIR/${n}_review.jpg"
    "$BLENDER" -b --factory-startup --python-exit-code 1 \
      --python "$REPO/Tools/underworld_pipeline/bake/product_render.py" -- \
      --blend "$blend" --out "$shot" --res 384 --samples 16 --views right,q3,left,q3back \
      > "$T/logs/prop_review_$n.log" 2>&1
    rc=$?
    expect_rc "four-angle Cycles review capture for $n" 0 "$rc" "$T/logs/prop_review_$n.log"
    if [ -s "$shot" ] && [ "$(wc -c < "$shot")" -gt 5000 ]; then
      ok "review capture written for $n"
    else
      bad "review capture missing or too small for $n ($shot)"
    fi
  done
  CONTACT_SHEET="$REVIEW_DIR/hero_props_contact.jpg"
  "$PIL_PY" "$HERE/make_prop_contact_sheet.py" "$REVIEW_DIR" "$CONTACT_SHEET" \
    > "$T/logs/prop_contact_sheet.log" 2>&1
  rc=$?
  expect_rc "21-prop visual contact sheet" 0 "$rc" "$T/logs/prop_contact_sheet.log"
  [ -s "$CONTACT_SHEET" ] && ok "Hero-Bake contact sheet ready for review" || bad "Hero-Bake contact sheet missing"
  [ -s "$REVIEW_DIR/hero_props_contact_api.jpg" ] && ok "API contact thumbnail ready" || bad "API contact thumbnail missing"
  [ -s "$REVIEW_DIR/SM_Prop_GoldBar_review_api.jpg" ] && ok "API Gold Bar detail thumbnail ready" || bad "API Gold Bar detail thumbnail missing"
  "$PIL_PY" "$HERE/publish_prop_review_annotations.py" --check \
    "$REVIEW_DIR/hero_props_contact_api.jpg" "$REVIEW_DIR/SM_Prop_GoldBar_review_api.jpg" \
    > "$T/logs/prop_annotation_check.log" 2>&1
  expect_rc "prop review thumbnails fit the GitHub annotation limits" 0 "$?" "$T/logs/prop_annotation_check.log"
fi

UWP_CACHE="$T/propcache" "$UWP" build-buildings --repo "$T/proprepo" --only SM_LA_Bldg_LiquorStore,SM_LA_Bldg_Hangar > "$T/logs/bldg_build.log" 2>&1
expect_rc "uwp build-buildings (liquor store: openings, bars, awning; hangar: barrel vault)" 0 $? "$T/logs/bldg_build.log"
for n in SM_LA_Bldg_LiquorStore SM_LA_Bldg_Hangar; do
  rc=$(run_uwp "$T/logs/bldg_gate_$n.log" export "$T/proprepo/Blender/Source/Environment/LA/$n/$n.blend" --category Environment/LA --profile gate --no-preview --out "$T/out/props/$n/$n.glb")
  expect_rc "generated $n passes the release gate (<= 8 materials, LODs, collision)" 0 "$rc" "$T/logs/bldg_gate_$n.log"
done
# build-weapons writes into --repo (it reads combat.json there): build into a scratch copy instead
mkdir -p "$T/wpnrepo/GodotProject/Data/Content" && cp "$REPO/GodotProject/Data/Content/combat.json" "$T/wpnrepo/GodotProject/Data/Content/"
UWP_CACHE="$T/propcache" "$UWP" build-weapons --repo "$T/wpnrepo" --only WPN_Rifle_01,WPN_Revolver_01 > "$T/logs/wpn_build.log" 2>&1
expect_rc "uwp build-weapons (rifle: 5 parts + rig; revolver: cylinder + hammer)" 0 $? "$T/logs/wpn_build.log"
for n in WPN_Rifle_01 WPN_Revolver_01; do
  rc=$(run_uwp "$T/logs/wpn_gate_$n.log" export "$T/wpnrepo/Blender/Source/Weapons/$n/$n.blend" --category Weapons --profile gate --no-preview --out "$T/out/wpn/$n/$n.glb")
  expect_rc "generated $n passes the release gate (sockets, LODs, collision)" 0 "$rc" "$T/logs/wpn_gate_$n.log"
done
grep -q '"A_WPN_Rifle_01_Reload"' "$T/out/wpn/WPN_Rifle_01/WPN_Rifle_01.manifest.json" 2>/dev/null && grep -q 'SOCKET_Muzzle' "$T/out/wpn/WPN_Rifle_01/WPN_Rifle_01.manifest.json" \
  && ok "rifle manifest has SOCKET_Muzzle + A_WPN_Rifle_01_Reload" || bad "rifle manifest misses socket/clip"
grep -q "T_Prop_LA_StreetSign_Labels_D" "$T/out/props/SM_LA_StreetSign/SM_LA_StreetSign.manifest.json" 2>/dev/null \
  && ok "street sign labels packed into one atlas texture" || bad "label atlas missing in SM_LA_StreetSign manifest"
# T-PROP-02: the label material survives the hero bake as its own slot WITH faces (the bake once reset
# every face to slot 0 - the slot stayed, the text vanished). Count materials referenced by primitives.
python3 - "$T/out/props/SM_LA_StreetSign/SM_LA_StreetSign.glb" <<'PYEOF' && ok "street sign: baked material + label material both carry faces after the hero bake" || bad "street sign label lost its faces in the hero bake"
import json, struct, sys
raw = open(sys.argv[1], "rb").read()
n = struct.unpack_from("<I", raw, 12)[0]
g = json.loads(raw[20:20 + n])
used = {g["materials"][p["material"]]["name"] for m in g["meshes"] for p in m["primitives"] if "material" in p}
print("materials with faces:", sorted(used))
sys.exit(0 if any("Labels" in name for name in used) and any(name.startswith("M_SM_LA_StreetSign") for name in used) else 1)
PYEOF
# T-PROP-02: emissive traffic-signal material must survive in the exported mesh, not just as a slot.
python3 - "$T/out/props/SM_LA_TrafficLight/SM_LA_TrafficLight.glb" <<'PYEOF' && ok "traffic light: at least one emissive material is still assigned to faces" || bad "traffic light lost its emissive material faces"
import json, struct, sys
raw = open(sys.argv[1], "rb").read()
n = struct.unpack_from("<I", raw, 12)[0]
g = json.loads(raw[20:20 + n])
used = {p.get("material", -1) for mesh in g.get("meshes", []) for p in mesh.get("primitives", [])}
emissive = [i for i, mat in enumerate(g.get("materials", [])) if any(float(c) > 1e-5 for c in mat.get("emissiveFactor", []))]
print("emissive material indices used by faces:", sorted(used & set(emissive)))
sys.exit(0 if used & set(emissive) else 1)
PYEOF
# Negative: no texture cache -> loud failure, never silent grey materials.
UWP_CACHE="$T/propcache_empty" "$UWP" build-props --repo "$T/proprepo" --only SM_LA_Hydrant > "$T/logs/props_nocache.log" 2>&1
rc=$?
[ $rc -ne 0 ] && grep -q "CC0 texture sets missing" "$T/logs/props_nocache.log" && ok "build-props without texture cache fails loudly" || bad "build-props without cache did not fail (rc $rc)"

echo "== [10] audio library (T-AUD-01; plain Python: numpy + scipy + soundfile, no Blender)"
rc=$(run_uwp "$T/logs/audio_list.log" build-audio --list)
expect_rc "uwp build-audio --list" 0 "$rc" "$T/logs/audio_list.log"
APY=""
for PYC in "${UWP_PYTHON:-}" python3 "$(head -1 "$(readlink -f "$BLENDER")" 2>/dev/null | sed -n 's/^#!//p' | awk '{print $1}')"; do
  [ -n "$PYC" ] && "$PYC" -c "import numpy, scipy, soundfile" 2>/dev/null && { APY="$PYC"; break; }
done
if [ -z "$APY" ]; then
  bad "no python with numpy + scipy + soundfile for the audio tests (Tools/sandbox/bootstrap_cloud.sh installs them)"
else
  "$APY" "$HERE/test_audio_pipeline.py" --scratch "$T/audio" > "$T/logs/audio_pipeline.log" 2>&1
  rc=$?
  grep -E '^\[TEST\]\[FAIL\]' "$T/logs/audio_pipeline.log" || true
  expect_rc "audio pipeline (registry, bindings, table up to date, Ogg levels, loop seams, determinism)" 0 "$rc" "$T/logs/audio_pipeline.log"
fi

echo "logs: $T/logs"
if [ $FAILS -eq 0 ]; then echo "UWP TESTS: PASS"; exit 0; else echo "UWP TESTS: FAIL ($FAILS)"; exit 1; fi
