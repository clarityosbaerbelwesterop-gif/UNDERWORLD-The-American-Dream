#!/usr/bin/env python3
"""Print a review draft. This tool never edits, commits, pushes or approves a gate."""
import argparse
from datetime import datetime
from pathlib import Path
import re
import subprocess
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parents[2]


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()


def draft(task, summary, evidence, remaining, sha, now, ready):
    status = "READY FOR REVIEW" if ready else "IN PROGRESS"
    line = f"- {now} · {task} · {status} · {summary} {evidence} Offen: {remaining}"
    note = (f"# {task} – {summary}\n\n`agents/claude-code` @ `{sha}` · {status}\n\n"
            f"## Nachweis\n\n{evidence}\n\n## Offen\n\n{remaining}")
    marker = f"READY-TO-MERGE: agents/claude-code @ {sha} – {task}" if ready else ""
    return line, note, marker


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("task")
    parser.add_argument("summary")
    parser.add_argument("evidence")
    parser.add_argument("remaining")
    parser.add_argument("--reviewed", metavar="TESTED_SHA",
                        help="include the proposed marker after manual gate and ownership review")
    args = parser.parse_args()
    if not re.fullmatch(r"T-[A-Z0-9-]+[a-z]?", args.task):
        parser.error("expected a single T-AREA-ID")
    if any(not s.strip() or len(s.splitlines()) != 1 or "\n" in s or "\r" in s
           for s in (args.summary, args.evidence, args.remaining)):
        parser.error("supply one nonempty line for each field")
    head = git("rev-parse", "HEAD")
    if args.reviewed is not None:
        if not re.fullmatch("[0-9a-f]{7,40}", args.reviewed) or git("rev-parse", "--verify", args.reviewed + "^{commit}") != head:
            parser.error("the reviewed commit must match HEAD")
        if git("branch", "--show-current") != "agents/claude-code" or git("status", "--porcelain"):
            parser.error("use the clean handoff branch")
        git("merge-base", "--is-ancestor", "origin/agents/team-1", head)
    stamp = datetime.now(ZoneInfo("Europe/Berlin")).strftime("%Y-%m-%d %H:%M %Z").replace("CEST", "MESZ").replace("CET", "MEZ")
    line, note, marker = draft(args.task, args.summary, args.evidence, args.remaining,
                               head[:12], stamp, args.reviewed is not None)
    print(f"CLAUDE_CODE_JOURNAL.md\n{line}\n\nclaude-code/{args.task}.md\n{note}")
    if marker:
        print(f"\nlanes/claude-code.md\n{marker}")


if __name__ == "__main__":
    main()
