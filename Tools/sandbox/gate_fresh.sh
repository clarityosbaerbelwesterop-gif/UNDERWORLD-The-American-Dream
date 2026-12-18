#!/usr/bin/env bash
# Test a trusted commit without reusing imports or changing the caller's checkout.
set -euo pipefail
[[ $# == 1 ]] || { echo "usage: $0 <sha>" >&2; exit 2; }
cd "$(dirname "$0")/../.."
repo=$PWD
sha=$(git rev-parse --verify --end-of-options "$1^{commit}")
out=$(mktemp -d "${TMPDIR:-/tmp}/uw-gate.XXXXXX")
out=$(realpath "$out")
tree=$out/tree
echo "Commit $sha · Logs $out"
echo "$sha" > "$out/commit"
export GODOT=${GODOT:-/workspace/tools/godot}
export UWP_CACHE=${UWP_CACHE:-"$PWD/.cache/uwp_sources"}

GIT_LFS_SKIP_SMUDGE=1 git worktree add --detach "$tree" "$sha"
cleanup() {
    cd "$out"
    if [[ -d tree/Tests/logs ]]; then
        mv tree/Tests/logs logs || exit 1
    fi
    # Keep a dirty tree for inspection. Never force-remove generated changes.
    git -C "$repo" worktree remove "$tree" || { echo "Inspect $tree" >&2; exit 1; }
}
trap cleanup EXIT
cd "$tree"
# Worktrees inherit sparse patterns. LFS alone cannot restore omitted text files.
if [[ $(git config --bool core.sparseCheckout || true) == true ]]; then
    GIT_LFS_SKIP_SMUDGE=1 git sparse-checkout disable
fi
git lfs pull
git lfs ls-files > "$out/lfs.log"
if grep -qE '^[0-9a-f]+ - ' "$out/lfs.log"; then
    echo "Missing LFS content, see $out/lfs.log" >&2
    exit 1
fi
source Tests/lib/godot_errors.sh

status=0
"$GODOT" --headless --path GodotProject --import 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > "$out/import.log" || status=1
if [[ -n $(godot_log_errors "$out/import.log") ]]; then status=1; fi
if ((status)); then echo "Import failed, see $out/import.log" >&2; fi

# This is the sole merge gate. Diagnostic runs below cannot turn a failure green.
./Tests/run_all.sh 2>&1 | tee "$out/run_all.log" || status=1
grep -qx 'RUN_ALL: PASS' "$out/run_all.log" || status=1

# run_all stops at the first failure. Still collect evidence for every later suite.
mkdir -p Tests/logs
shopt -s nullglob
suites=(GodotProject/Tests/test_*.gd)
(( ${#suites[@]} )) || exit 1
for path in "${suites[@]}"; do
    name=$(basename "$path" .gd)
    log=Tests/logs/gameplay_$name.log
    [[ -f $log ]] && continue
    status=1
    echo "Diagnostic only: $name"
    save=$(mktemp -d "$out/save.XXXXXX")
    rc=0
    UW_SAVE_DIR="$save" timeout 600 "$GODOT" --headless --fixed-fps 60 --path GodotProject \
        --script "res://Tests/$name.gd" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > "$log" || rc=$?
    printf '%s exit=%s\n' "$name" "$rc" >> "$out/diagnostics.log"
done

awk '/^\[GPTEST\]\[PASS\]/{pass++} /^\[GPTEST\]\[FAIL\]/{fail++}
     /^(ERROR|SCRIPT ERROR|USER ERROR):/{errors++}
     END{printf "Gameplay checks: %d PASS, %d FAIL, %d errors\n", pass, fail, errors;
         exit (fail || errors || !pass)}' Tests/logs/gameplay_test_*.log | tee "$out/summary.log" || status=1
git diff --exit-code --stat HEAD || status=1
exit "$status"
