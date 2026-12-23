#!/usr/bin/env bash
# T-BUILD-05 - export the Windows build on Linux. Produces Builds/windows/Underworld.exe (+ Underworld.pck).
#
#   Tools/build/build_windows.sh [--wine]
#
# Any ERROR line of the exporter fails the build (exit 6), so do missing or empty files (5) and a player
# that is no Windows program (7). --wine starts it headless under Wine and looks for the GameBoot banner (8);
# without it nobody has started this build, and the last line says so. A real Windows PC is still the proof.
# Needs windows_release_x86_64.exe in ~/.local/share/godot/export_templates/4.7.2.stable/ (exit 3).
# Env: GODOT, WINE (default: wine), UW_BUILD_SABOTAGE=1 (negative control: plants an export error, exit 6).
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GODOT="${GODOT:-/workspace/tools/godot}"
OUT="$REPO/Builds/windows"
RUN=0
for arg in "$@"; do
  case "$arg" in
    --wine) RUN=1 ;;
    -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
    *) echo "unknown arg: $arg" >&2; exit 4 ;;
  esac
done
[[ -x "$GODOT" ]] || { echo "error: Godot not found at $GODOT (set GODOT=...)" >&2; exit 2; }
VERSION="$("$GODOT" --headless --version | grep -oE '^[0-9]+\.[0-9]+(\.[0-9]+)?\.[a-z]+')"
TEMPLATE="$HOME/.local/share/godot/export_templates/$VERSION/windows_release_x86_64.exe"
[[ -f "$TEMPLATE" ]] || { echo "error: export template missing: $TEMPLATE" >&2; exit 3; }

mkdir -p "$OUT"
rm -f -- "$OUT/Underworld.exe" "$OUT/Underworld.pck" "$OUT/export.log" "$OUT/smoke.log"
"$GODOT" --headless --path "$REPO/GodotProject" --export-release Windows "$OUT/Underworld.exe" 2>&1 | tee "$OUT/export.log"
[[ "${UW_BUILD_SABOTAGE:-0}" == 1 ]] && echo "ERROR: planted failure (UW_BUILD_SABOTAGE=1)" >>"$OUT/export.log"
if sed -E 's/\x1B\[[0-9;]*m//g' "$OUT/export.log" | grep -nE '^(ERROR|SCRIPT ERROR|USER ERROR):' >&2; then
  echo "error: engine errors in $OUT/export.log" >&2
  exit 6
fi
for f in Underworld.exe Underworld.pck; do
  [[ -s "$OUT/$f" ]] || { echo "error: export produced no $f" >&2; exit 5; }
done
[[ "$(head -c 2 "$OUT/Underworld.exe")" == MZ ]] || { echo "error: Underworld.exe is no Windows program" >&2; exit 7; }
STATE="not started by anyone"
if [[ $RUN -eq 1 ]]; then
  ( cd "$OUT" && timeout 300 "${WINE:-wine}" Underworld.exe --headless --quit-after 300 ) >"$OUT/smoke.log" 2>&1 </dev/null || true
  grep -q "UNDERWORLD: GameBoot" "$OUT/smoke.log" || { echo "error: no 'UNDERWORLD: GameBoot' in $OUT/smoke.log" >&2; exit 8; }
  STATE="boots under Wine"
fi
echo "build_windows: OK ($(du -h "$OUT/Underworld.exe" | cut -f1) + $(du -h "$OUT/Underworld.pck" | cut -f1) data, $STATE)"
