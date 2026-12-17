# Claude Code journal

Newest entry on top, ≤ 15 lines each. Format: `YYYY-MM-DD HH:MM MEZ · <task id> · IN PROGRESS|DONE|BLOCKED` · evidence (gate result + check count, sabotage table, images with renderer/GPU) · next step.
Only Claude Code writes this file. The Regie journal is `AGENTS_TEAM1_JOURNAL.md` (read only for Claude Code). Handoff notes per finished task: `Docs/Handoffs/claude-code/<task>.md`.

- 2026-12-15 · T-L12-JASON-ART-100 (Runde 100, Kit-Punkt 1 REQ_L12_JASON_LOD) · DONE · "gestreckte LOD-Shards": generate.py _clean_lod_mesh entfernt entartete/UV-kollabierte LOD-Gesichter nach Decimate-Collapse (leere Levels verworfen statt Shard-Node). `uwp export --profile gate` PASS exit 0, errors=0 warnings=0. audit_lods.gd: 0 of 22, exit 0 (LODs UV+Material+Tangents, LOD0 Range). uvstretch: LOD0-Source-UV-Stretch bleibt (unvermeidbar via Pipeline, LOD0 nicht dezimiert); Dezimierte LODs bewahren UV-Verhältnisse. Lane-Tests: mission PASS, fence_vault PASS; player alle PASS (Watchdog-Timeout, kein Assert); weapon alle PASS außer Reload-Timing 3.9s (prä-existierend, nicht LOD-bezogen). Branch agents/lane-12-jason-art bereit für Commit.
