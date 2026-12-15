# Claude Code journal

Newest entry on top, ≤ 15 lines each. Format: `YYYY-MM-DD HH:MM MEZ · <task id> · IN PROGRESS|DONE|BLOCKED` · evidence (gate result + check count, sabotage table, images with renderer/GPU) · next step.
Only Claude Code writes this file. The Regie journal is `AGENTS_TEAM1_JOURNAL.md` (read only for Claude Code). Handoff notes per finished task: `Docs/Handoffs/claude-code/<task>.md`.

- 2026-12-15 · T-L12-JASON-ART-100 (Runde 100, Kit-Punkt 1 REQ_L12_JASON_LOD) · IN PROGRESS · "gestreckte LOD-Shards": uvstretch.py belegt 47/48 LOD-Meshes gestreckt, Bart/Augen LOD1-3 zu 100% entartet (area3D~0). Fix in Tools/underworld_pipeline/generate.py: _clean_lod_mesh entfernt entartete Gesichter nach Decimate-Collapse, leere LOD-Levels werden verworfen statt als Shard-Node exportiert. Nächstes: `uwp export --profile gate` für SK_Jason, dann uvstretch/audit_lods Nachbeweis, 4 Lane-Tests, Commit, Handoff, Regie-Meldung.
