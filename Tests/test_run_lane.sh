#!/usr/bin/env bash
# Dependency-free runner contract tests; these do not run the game suites.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
sandbox="$(mktemp -d)"
trap 'rm -rf "$sandbox"' EXIT
mkdir -p "$sandbox/Tests" "$sandbox/Tools/build" "$sandbox/captures"
cp "$HERE/run_lane.sh" "$sandbox/Tests/"
export TEST_CALLS="$sandbox/calls" TMPDIR="$sandbox/captures"
mkdir -p "$sandbox/bin"
cat > "$sandbox/bin/python3" <<'PYTHON'
#!/usr/bin/env bash
printf "python3 %s\n" "$(basename "$1")" >> "$TEST_CALLS"
if [ "${FAIL_STEP:-}" = "python3" ]; then exit 23; fi
PYTHON
chmod +x "$sandbox/bin/python3"
export PATH="$sandbox/bin:$PATH"
for path in Tests/run_asset_import_tests.sh Tests/run_gameplay_tests.sh Tests/run_all.sh Tools/build/build_linux.sh Tools/godot_phase8_capture.sh; do
  cat > "$sandbox/$path" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
name="$(basename "$0")"
printf '%s %s\n' "$name" "$*" >> "$TEST_CALLS"
if [ "$name" = "${FAIL_STEP:-}" ]; then exit 23; fi
if [[ "$name" == godot_phase8_capture.sh && "${SKIP_SHOTS:-0}" == 0 ]]; then
  test "$UW_SAVE_DIR" = "$UW_CAPTURE_DIR/save"
  test -d "$UW_SAVE_DIR"
  for shot in 01_gameplay_camera_start 04_jason_closeup 07_street_level; do
    printf mock > "$UW_CAPTURE_DIR/$shot.png"
  done
fi
STUB
  chmod +x "$sandbox/$path"
done
cli="$sandbox/Tests/run_lane.sh"
run() {
  local expected="$1" rc=0
  shift
  : > "$TEST_CALLS"
  bash "$cli" "$@" > "$sandbox/output.log" 2>&1 || rc=$?
  if [ "$rc" -ne "$expected" ]; then
    cat "$sandbox/output.log"
    echo "expected exit $expected, got $rc: $*" >&2
    exit 1
  fi
}
calls() { diff -u <(printf '%s\n' "$@") "$TEST_CALLS"; }

run 0 model; calls 'run_asset_import_tests.sh '
run 0 levels; calls 'python3 run_level_manifest_tests.py' 'run_gameplay_tests.sh test_level test_world test_world_ny test_world_collision'
FAIL_STEP=python3 run 23 levels; calls 'python3 run_level_manifest_tests.py'
run 0 gameplay; calls 'run_gameplay_tests.sh '
run 0 animation; calls 'run_gameplay_tests.sh test_sit_clips test_carry_clips test_enter_exit test_foot_ik test_foot_slip test_hand_ik test_vault test_fence_vault test_ragdoll'
run 0 effects; calls 'run_gameplay_tests.sh test_time_of_day test_weather test_look_haze test_fx test_fx_textures test_shot_fx test_decals'
FAIL_STEP=run_gameplay_tests.sh run 23 animation
FAIL_STEP=run_gameplay_tests.sh run 23 effects
run 0 build; calls 'build_linux.sh '
run 0 polish; calls 'godot_phase8_capture.sh --renderer fwdplus --script res://Tests/tools/capture_m01_review.gd'
grep -q 'independent art/play review and GPU performance still open' "$sandbox/output.log"
SKIP_SHOTS=1 run 1 polish; grep -q 'missing review shot' "$sandbox/output.log"
FAIL_STEP=godot_phase8_capture.sh run 23 polish
FAIL_STEP=run_asset_import_tests.sh run 23 model
run 0 full; calls 'run_all.sh ' 'build_linux.sh '
FAIL_STEP=run_all.sh run 23 full; calls 'run_all.sh '
FAIL_STEP=build_linux.sh run 23 full; calls 'run_all.sh ' 'build_linux.sh '
run 2 nonsense; test ! -s "$TEST_CALLS"
run 2 levels test_level; test ! -s "$TEST_CALLS"
run 0 --help; test ! -s "$TEST_CALLS"
echo "QA LANE CONTRACT: PASS (dispatch, missing evidence, status propagation, single build)"
