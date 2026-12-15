---
name: uw-workflow
description: Use at the start of every UNDERWORLD task and when finishing one. The orient → plan → small steps → test → prove → document → hand-off loop for Claude Code on this Godot game.
---
# UNDERWORLD work loop

1. **Orient (≤ 5 calls):** `git status`, `git log --oneline -5`, newest entry of `Docs/Handoffs/CLAUDE_CODE_JOURNAL.md`, `Docs/Handoffs/CLAUDE_CODE_SPLIT.md` (is the task in *your* territory?), the task's row in `Docs/TASK_BOARD.md`, `Docs/BLOCKERS.md`. Unfinished step in the journal → continue exactly there.
2. **Sync:** `git fetch origin && git merge origin/agents/team-1` (no rebase). Read new `Docs/Handoffs/REQ_*.md` and `Docs/Handoffs/lanes/*.md` that touch your area.
3. **Pick one small task** (one module, one PR-sized change). Never repeat a BLOCKED task; the same failure at most twice, then write it down (BLOCKED + reason) and take the next independent task.
4. **Plan:** write task ID, goal, steps, expected files, acceptance criteria into your journal as IN PROGRESS; mark your row in TASK_BOARD IN PROGRESS; WIP commit.
5. **Read before building:** `grep -n` / `sed -n` on the existing system (skill `uw-godot-systems`). Do not build what exists. The master prompt and task board are huge: never read them whole.
6. **Build in small steps;** after each step run the single affected test (skill `uw-testing-gate`), commit WIP, push your branch. Long runs (Blender bakes, the gate) in the background with a log file.
7. **Tests + sabotage mode** for every new behaviour (not a self-failing extra check: the *normal* checks must go red).
8. **Evidence:** full gate on a fresh worktree of the exact commit, sabotage table, assets through `uwp export --profile gate`, review sheet, captures with renderer named (skill `uw-gpu-capture`). **Look at every image yourself** and describe honestly what you see.
9. **Self-review** with skill `uw-art-quality-gate` (assets) or the DoD in `CLAUDE.md` (code); tick acceptance criteria one by one.
10. **Docs:** TASK_BOARD (your rows → READY FOR REVIEW with evidence), ASSET_REGISTRY, ASSET_LICENSES, BLOCKERS, TD (PROPOSED), handoff note `Docs/Handoffs/claude-code/<task>.md`, journal entry (≤ 15 lines).
11. **Hand off:** set `READY-TO-MERGE` in `Docs/Handoffs/lanes/claude-code.md` (see SPLIT §5). Report to the owner in German (skill `uw-report-german`).

Rules of thumb: save early and often (WIP commit + push after every sub-step; a crashed session loses everything not committed). Missing information → do not invent, list it as a question in the report. Canon gaps (names, story) → owner decision, not yours.
