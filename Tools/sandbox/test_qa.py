"""Small command doubles for T-QA-06. No worktrees, downloads or engine required."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent


class QaTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.env = dict(os.environ, PATH=f"{self.root}:{os.environ['PATH']}",
                        TMPDIR=temp.name, GODOT=str(self.root / "engine"))
        self.command("engine", """
if [[ $* == *--import ]]; then
    [[ ${CASE:-} != import ]] || echo 'ERROR: broken import'
    exit 0
fi
echo "$*" >> "$TMPDIR/calls"
[[ -d $UW_SAVE_DIR ]] || exit 3
case ${UW_QA_SABOTAGE:-} in
    crash) exit 139 ;;
    error) echo 'SCRIPT ERROR: script crashed' ;&
    broken) echo '[GPTEST][FAIL] a'; echo '[GPTEST][FAIL] b'
            echo '[GPTEST] RESULT: FAIL (2)'; exit 1 ;;
esac
echo '[GPTEST][PASS] normal'
echo '[GPTEST] RESULT: PASS'
""")

    def command(self, name, body):
        script = self.root / name
        script.write_text("#!/usr/bin/env bash\nset -eu\n" + body)
        script.chmod(0o700)

    def test_marker_requires_review(self):
        cmd = [sys.executable, HERE / "handoff.py", "T-QA-06", "Check", "log", "GPU"]
        self.command("git", """
case "$1" in
    rev-parse) echo 123456789abcdef ;;
    branch) echo agents/claude-code ;;
    status) if [[ ${DIRTY:-} ]]; then echo " M script"; fi ;;
    merge-base) exit 0 ;;
    *) exit 55 ;;
esac
""")
        run = subprocess.run(cmd, env=self.env, text=True, capture_output=True, check=True)
        self.assertIn("IN PROGRESS", run.stdout)
        self.assertNotIn("READY-TO-MERGE:", run.stdout)
        cmd.extend(["--reviewed", "1234567"])
        run = subprocess.run(cmd, env=self.env, text=True, capture_output=True, check=True)
        self.assertIn("READY-TO-MERGE: agents/claude-code @ 123456789abc", run.stdout)
        run = subprocess.run(cmd, env=dict(self.env, DIRTY="1"), text=True, capture_output=True)
        self.assertNotEqual(run.returncode, 0)
        self.assertNotIn("READY-TO-MERGE:", run.stdout)

    def test_table(self):
        self.env["UW_QA_SABOTAGE"] = "crash"  # clean baseline must ignore this
        cmd = [sys.executable, HERE / "sabotage_table.py", "test_settings", "UW_QA_SABOTAGE"]
        for mode in ("broken", "undetected", "crash", "error"):
            with self.subTest(mode=mode):
                run = subprocess.run([*cmd, mode], env=self.env, text=True, capture_output=True)
                self.assertIn("| baseline | 0 | 1 | 0 | yes |", run.stdout)
                self.assertEqual(run.returncode, 0 if mode == "broken" else 1)
                if mode == "broken":
                    self.assertIn("| broken | 1 | 0 | 2 | yes |", run.stdout)

    def gate(self, case):
        self.command("git", """
case "$1" in
    rev-parse) echo deadbeef ;;
    config) echo true ;;
    sparse-checkout) [[ $2 == disable ]]; touch complete ;;
    worktree)
        [[ $* == 'worktree add --detach '*deadbeef ]]
        mkdir -p "$4/Tests/lib" "$4/GodotProject/Tests"
        cp Tests/lib/godot_errors.sh "$4/Tests/lib/"
        cp "$TMPDIR/runner" "$4/Tests/run_all.sh"
        touch "$4"/GodotProject/Tests/test_{first,last}.gd ;;
    lfs)
        if [[ $2 == pull ]]; then touch lfs
        elif [[ $CASE == missing ]]; then echo '1234abcd - Assets/missing.glb'
        fi ;;
    diff) [[ $CASE != dirty ]] ;;
    -C) [[ $3 == worktree && $4 == remove ]]; touch "$TMPDIR/removed" ;;
    *) exit 55 ;;
esac
""")
        self.command("runner", """
[[ -f lfs && -f complete ]]
mkdir -p Tests/logs
echo '[GPTEST][PASS] first' > Tests/logs/gameplay_test_first.log
if [[ $CASE == early ]]; then echo 'RUN_ALL: FAIL (gameplay)'; exit 1; fi
echo '[GPTEST][PASS] last' > Tests/logs/gameplay_test_last.log
echo 'RUN_ALL: PASS'
""")
        run = subprocess.run([HERE / "gate_fresh.sh", "deadbeef"], env=dict(self.env, CASE=case),
                             text=True, capture_output=True)
        self.assertEqual(run.returncode, 0 if case == "clean" else 1, run.stdout + run.stderr)
        self.assertTrue((self.root / "removed").exists())
        out, = self.root.glob("uw-gate.*")
        if case == "missing":
            self.assertIn("Missing LFS content", run.stderr)
            self.assertFalse((out / "run_all.log").exists())
            return
        self.assertIn("2 PASS, 0 FAIL", run.stdout)
        self.assertTrue((out / "logs/gameplay_test_last.log").exists())
        self.assertTrue((out / "run_all.log").exists())

    def test_green(self):
        self.gate("clean")
        self.assertFalse((self.root / "calls").exists())

    def test_diagnostics_only_for_missing_suites(self):
        self.gate("early")
        calls = (self.root / "calls").read_text().splitlines()
        self.assertEqual(len(calls), 1)
        self.assertIn("test_last.gd", calls[0])

    def test_unhydrated_lfs(self):
        self.gate("missing")

    def test_dirty(self):
        self.gate("dirty")

    def test_import_error_even_with_exit_zero(self):
        self.gate("import")


if __name__ == "__main__":
    unittest.main()
