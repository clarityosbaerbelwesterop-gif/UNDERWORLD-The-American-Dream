#!/usr/bin/env bash
# Underworld focused checks. No asset downloads or paid work is started here.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$DIR/.." && pwd)"
cd "$REPO"

usage() {
  cat <<'HELP'
Usage: bash Tests/run_lane.sh {model|levels|gameplay|animation|effects|build|polish|full}
  model      Run the existing Blender-to-Godot asset import fixtures
  levels     Run the existing L.A., New York, level and world collision tests
  gameplay   Run all top-level gameplay regressions
  animation  Run character clip, foot/hand IK and movement-transition tests
  effects    Run time, weather, haze, particles, decals and shot-effect tests
  build      Run one Linux export and executable boot check
  polish     Capture M01 Forward Plus review shots; human/GPU review stays open
  full       Run the existing required regression suite and ONE build
HELP
}

case "${1:-}" in
  -h|--help) [ "$#" -eq 1 ] || exit 2; usage; exit 0 ;;
esac
if [ "$#" -ne 1 ]; then usage >&2; exit 2; fi

case "$1" in
  model)
    echo "[LANE] model: generated import fixtures; per-asset acceptance is separate"
    exec "$DIR/run_asset_import_tests.sh"
    ;;
  levels)
    echo "[LANE] levels: L.A., New York and collision coverage, not all-level visual approval"
    python3 "$DIR/run_level_manifest_tests.py"
    exec "$DIR/run_gameplay_tests.sh" test_level test_world test_world_ny test_world_collision
    ;;
  gameplay)
    exec "$DIR/run_gameplay_tests.sh"
    ;;
  animation)
    echo "[LANE] animation: clips, IK and movement transitions; not an animation art review"
    exec "$DIR/run_gameplay_tests.sh" test_sit_clips test_carry_clips test_enter_exit \
      test_foot_ik test_foot_slip test_hand_ik test_vault test_fence_vault test_ragdoll
    ;;
  effects)
    echo "[LANE] effects: headless behavior, not water, rendered VFX or GPU performance"
    exec "$DIR/run_gameplay_tests.sh" test_time_of_day test_weather test_look_haze \
      test_fx test_fx_textures test_shot_fx test_decals
    ;;
  build)
    exec "$REPO/Tools/build/build_linux.sh"
    ;;
  polish)
    captures="$(mktemp -d "${TMPDIR:-/tmp}/uw-polish.XXXXXX")"
    echo "[LANE] polish captures: $captures"
    mkdir "$captures/save"
    UW_SAVE_DIR="$captures/save" UW_CAPTURE_DIR="$captures" "$REPO/Tools/godot_phase8_capture.sh" --renderer fwdplus \
      --script res://Tests/tools/capture_m01_review.gd
    for shot in 01_gameplay_camera_start 04_jason_closeup 07_street_level; do
      if [ ! -s "$captures/$shot.png" ]; then
        echo "[LANE][FAIL] missing review shot: $captures/$shot.png" >&2
        exit 1
      fi
    done
    echo "[LANE] capture evidence only: independent art/play review and GPU performance still open"
    ;;
  full)
    "$DIR/run_all.sh"
    exec "$REPO/Tools/build/build_linux.sh"
    ;;
  *) usage >&2; exit 2 ;;
esac
