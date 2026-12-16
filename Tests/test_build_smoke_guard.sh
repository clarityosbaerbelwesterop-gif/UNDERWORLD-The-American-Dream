#!/usr/bin/env bash
# T-BUILD-03: exercise the real export guard with an isolated fake engine.
# No Godot, GPU, templates or LFS objects required for this regression.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/Tools/build" "$tmp/GodotProject" "$tmp/home/.local/share/godot/export_templates/4.7.2.stable"
cp "$DIR/../Tools/build/build_linux.sh" "$tmp/Tools/build/"
touch "$tmp/home/.local/share/godot/export_templates/4.7.2.stable/linux_release.x86_64"
cat > "$tmp/godot" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${*: -1}" == --version ]]; then
  echo 4.7.2.stable.official.test
  exit 0
fi
out="${*: -1}"
case "${MOCK_MODE:-clean}" in
  exporter_exit) echo "exporter failed"; exit 41 ;;
  export_error) echo "ERROR: missing dependency" ;;
  export_color) printf '\033[31mERROR:\033[0m broken resource\n' ;;
  export_script) echo "SCRIPT ERROR: invalid script" ;;
  export_user) echo "USER ERROR: invalid asset" ;;
esac
cat > "$out" <<'GAME'
#!/usr/bin/env bash
case "${MOCK_MODE:-clean}" in
  no_engine) echo "UNDERWORLD: GameBoot"; exit 0 ;;
  no_boot) echo "Godot Engine v4.7.2"; exit 0 ;;
esac
echo "Godot Engine v4.7.2"
echo "UNDERWORLD: GameBoot"
case "${MOCK_MODE:-clean}" in
  crash) exit 42 ;;
  signal) kill -TERM "$$" ;;
  logged_error) echo "SCRIPT ERROR: test fixture"; exit 0 ;;
  clean) exit 0 ;;
esac
GAME
chmod +x "$out"
FAKE
chmod +x "$tmp/godot"
check() {
  local mode="$1" expected="$2" sabotage="${3:-0}" rc=0
  HOME="$tmp/home" GODOT="$tmp/godot" MOCK_MODE="$mode" UW_BUILD_SABOTAGE="$sabotage" \
    bash "$tmp/Tools/build/build_linux.sh" >"$tmp/result.log" 2>&1 || rc=$?
  if [[ "$rc" -ne "$expected" ]]; then
    echo "[TEST][FAIL] build guard $mode sabotage=$sabotage expected=$expected actual=$rc"
    cat "$tmp/result.log"
    return 1
  fi
  echo "[TEST][PASS] build guard $mode sabotage=$sabotage exit=$rc"
}
check clean 0
check crash 42
check signal 143
check logged_error 6
check no_engine 7
check no_boot 8
check clean 6 1
check exporter_exit 41
check export_error 6
check export_color 6
check export_script 6
check export_user 6
check clean 6 export
# --no-run must still reject errors emitted by the exporter.
rc=0
HOME="$tmp/home" GODOT="$tmp/godot" MOCK_MODE=export_error UW_BUILD_SABOTAGE=0 bash "$tmp/Tools/build/build_linux.sh" --no-run >"$tmp/result.log" 2>&1 || rc=$?
[[ "$rc" -eq 6 ]] || { cat "$tmp/result.log"; exit 1; }
echo "[TEST][PASS] export_error --no-run exit=$rc"
echo "BUILD_SMOKE_GUARD: PASS (14 cases)"
