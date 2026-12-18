#!/usr/bin/env python3
"""Compare a clean gameplay suite with explicit debug negative controls."""
import argparse
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("suite", help="e.g. test_minimap")
    parser.add_argument("switch", help="e.g. UW_MINIMAP_SABOTAGE")
    parser.add_argument("modes", nargs="+", help="e.g. rotation footprints")
    args = parser.parse_args()
    project = Path(__file__).resolve().parents[2] / "GodotProject"
    if not re.fullmatch(r"test_\w+", args.suite) or not (project / "Tests" / f"{args.suite}.gd").is_file():
        parser.error("expected a gameplay suite name without path or extension")
    if not re.fullmatch(r"UW_[A-Z0-9_]+_SABOTAGE", args.switch):
        parser.error("expected UW_<AREA>_SABOTAGE")
    if not all(re.fullmatch(r"[\w.-]+", m) for m in args.modes):
        parser.error("invalid control mode")

    env = {k: v for k, v in os.environ.items() if not (k.startswith("UW_") and k.endswith("_SABOTAGE"))}
    command = [env.get("GODOT", "/workspace/tools/godot"), "--headless", "--fixed-fps", "60",
               "--path", str(project), "--script", f"res://Tests/{args.suite}.gd"]
    logs = Path(tempfile.mkdtemp(prefix=f"uw-{args.suite}-"))
    print(f"Logs {logs}", file=sys.stderr)
    print(f"| {args.suite} · {args.switch} | Exit | PASS | FAIL | Expected |")
    print("|---|---:|---:|---:|---|")
    success = True
    for i, mode in enumerate([None, *args.modes]):
        if mode is not None:
            env[args.switch] = mode
        log = logs / f"{i:02d}-{mode or 'baseline'}.log"
        with tempfile.TemporaryDirectory() as save, log.open("wb") as stream:
            try:
                code = subprocess.run(command, env=dict(env, UW_SAVE_DIR=save), timeout=600,
                                      stdout=stream, stderr=subprocess.STDOUT).returncode
            except subprocess.TimeoutExpired:
                code = 124
        text = re.sub(r"\x1b\[[0-9;]*m", "", log.read_text(errors="replace"))
        lines = text.splitlines()
        passed = sum(s.startswith("[GPTEST][PASS]") for s in lines)
        failed = sum(s.startswith("[GPTEST][FAIL]") for s in lines)
        if mode is None:
            ok = code == 0 and passed > 0 and failed == 0 and "[GPTEST] RESULT: PASS" in lines
        else:
            ok = code == 1 and failed > 0 and any(s.startswith("[GPTEST] RESULT: FAIL") for s in lines)
        if any(s.startswith(("ERROR:", "SCRIPT ERROR:", "USER ERROR:")) for s in lines):
            ok = False
        print(f"| {mode or 'baseline'} | {code} | {passed} | {failed} | {'yes' if ok else 'NO'} |")
        success &= ok
    return 0 if success else 1


if __name__ == "__main__":
    sys.exit(main())
