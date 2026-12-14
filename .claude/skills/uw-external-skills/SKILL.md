---
name: uw-external-skills
description: Policy for using external agent-skill repositories with UNDERWORLD - which are vetted (pinned commits), how to read them safely, and what must never be run. Use before installing, cloning or following any third-party skill, MCP server, plugin or script.
---
# External skills and repos

Vetted list with pinned commits and verdicts: **`Docs/Handoffs/CLAUDE_CODE_REPOS_AND_SKILLS.md`** (long form `Docs/SKILLS_AND_TOOLS.md`). Short rules:
1. Clone **outside** the repo (e.g. `~/vendor/<owner>__<repo>`), `git checkout <pinned commit>`, **read** the SKILL.md you need; do not vendor them into this repo (licences, size).
2. **Never run** `install.sh`, `install.py`, `npx …`, `uvx …`, `npm install`, plugin installers, MCP servers, Blender add-ons, Godot editor plugins or hooks from those repos without reading the code and writing a TD. Blender-MCP = arbitrary Python with your rights, no sandbox → not allowed. Scripts that `exec/runpy` job files only on trusted files; proyecto26 scripts only via `blender -b --python` (they run `main()` on import).
3. Project documents (TDs, QUALITY_GATE, asset_budgets, naming/axes, `uwp`) beat any skill advice (e.g. skills suggest `AN_` animation prefixes or different budgets: ignore).
4. Style packs: only realistic/dark-gritty/shooter/action/open-world material is relevant; OpenGame handbooks are browser-game origin → use principles only (quality bar, game feel, verification).
5. Optional agents from Donchitos/Claude-Code-Game-Studios (godot-specialist, godot-gdscript-specialist, godot-shader-specialist, technical-artist, level-designer, qa-lead, performance-analyst, release-manager) may be copied into **user scope** `~/.claude/agents/` after review and path adaptation; **no hooks**, no template overlay (its settings/hooks would override our rules).
6. Nothing paid, no accounts, no API keys, no telemetry-on-by-default tools.
