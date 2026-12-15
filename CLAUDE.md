# CLAUDE.md – UNDERWORLD – THE AMERICAN DREAM

You are **Claude Code**, the second development team on this game (since 2026-12-13). You own roughly **50 %** of the remaining work,
the autonomous **team-1** (OpenCode bots on a separate Linux box: Regie + lanes l4/l9/l10/l11/l12/l13) owns the other half.
Your territory, branch and hand-off rules: **`Docs/Handoffs/CLAUDE_CODE_SPLIT.md`** (read it right after this file).
Owner: **Bärbel Westerop** (ClarityCompassAI, Moers). Report to her **in German**, short, honest, never fake completion.

**Note for team-1 bots (OpenCode lanes/Regie):** this file applies to you too (conventions, git rules, definition of done, protected files). Where it talks about *your branch / hand-off*, your own lane brief rules; the ownership table is `Docs/Handoffs/CLAUDE_CODE_SPLIT.md`.

## What this is
Original open-world third-person crime shooter (GTA-quality bar, 100 % original IP). Protagonist Jason. Ch.1 Los Angeles (fictional districts), Ch.2 New York.
Godot **4.7.2** (GDScript, Forward Plus, Jolt) · Blender **5.2.4 LTS** headless (`bpy`) → glTF 2.0 → Godot · Git LFS for all binaries.
Status 2026-12-13 (honest): roughly 25–30 % of the whole game, 65–70 % of M01. Gameplay systems, open-world LA, the whole story chain (CH1+CH2) and ~40 headless test
suites exist, but **art is blockout/WIP: no asset is PRODUCTION-READY**. Nobody has judged the game on a real GPU yet – you probably have one, the team box does not.

## Toolchain (exact versions; document deviations in `Docs/TOOLCHAIN_SANDBOX.md`)
| Tool | Version |
|---|---|
| Godot | 4.7.2.stable.official.ed1daf0bf (standard build), export templates 4.7.2.stable (Linux + Windows) |
| Blender | 5.2.4 LTS, always `-b --factory-startup --python-exit-code 1`; its bundled Python needs `PIL` + `numpy` |
| git + git-lfs | 3.x, `git lfs install` before the first commit |
| Python (audio/tools) | any venv with `numpy scipy soundfile` → `UWP_PYTHON=<venv>/bin/python` |
```bash
export GODOT=/path/to/Godot_v4.7.2-stable_linux.x86_64 BLENDER=/path/to/blender UWP_PYTHON=/path/to/venv/bin/python
# one-shot bootstrap (read it first): Tools/sandbox/bootstrap_cloud.sh --templates
```
The team box paths (`/opt/uw/...`, `/workspace/...`) are **not** yours; scripts read `GODOT`, `BLENDER`, `UWP_PYTHON` – set them.

## Commands
```bash
git lfs pull
./Tests/run_all.sh                                   # MERGE GATE, must print "RUN_ALL: PASS" (1922 checks at 09db831; numbers only go up)
UW_SAVE_DIR=$(mktemp -d) $GODOT --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_weapon.gd   # one suite
$GODOT --headless --path GodotProject --import       # re-import after asset changes
Tools/uwp --help                                     # asset pipeline: validate, export --profile gate, build-character|weapon|vehicle|env|props|buildings|weapons|vehicles|fx|decals|audio, catalog, review-sheet
Tools/build/build_linux.sh                           # Linux export -> Builds/linux/Underworld.x86_64 (boots Scenes/Game_M01.tscn)
Tools/godot_phase8_capture.sh --renderer auto --scene res://... | --script res://Tests/tools/<x>.gd --res 1920x1080   # in-engine screenshots/video
```
Run the full gate on a **fresh worktree of the exact commit** before you call anything done: `git worktree add /tmp/wt <sha> && cd /tmp/wt && git lfs pull && ./Tests/run_all.sh`.

## Layout (see `README.md`, TD-006)
`Docs/` design + production docs · `Config/` specs/budgets/catalog · `Blender/Source/<Kategorie>/<Asset>/` .blend sources (LFS) · `Tools/uwp` + `Tools/underworld_pipeline/` generators/validators/exporter ·
`Assets/` exported .glb + .import + manifest + validation (mirrors Blender/Source) · `GodotProject/{Scripts,Scenes,Data,Tests}` (`GodotProject/Assets` is a symlink to `../Assets`) ·
`Tests/` gate scripts · `Builds/` gitignored. System map: skill `uw-godot-systems`.

## Conventions (binding; details in skills)
- **TD-004** 1 unit = 1 m, Blender −Y = Godot +Z (front), +Z up → +Y; apply transforms. **TD-005** naming prefixes `SK_ SM_ A_ M_ T_ VH_ WPN_ PT_ UCX_ SOCKET_ DC_ FX_ ENV_`; **never** an action name ending in `_Loop`/`_Cycle`.
  **TD-010** physics layers 1 World, 2 Player, 3 Characters, 4 Vehicles, 5 Hitboxes; input map only via `GodotProject/Scripts/tools/setup_input_map.gd`. Budgets: `Config/asset_budgets.json`.
- **Generated files are changed through their generator** (`build_level_calloway.gd`, `build_world_la.gd`, `build_fx.gd`, `uwp build-*`), never by hand; the gate fails if a run leaves the tree dirty.
- **Protected files** (change only with the owner's explicit OK): `Tests/run_all.sh`, `Tests/lib/**`, `Tests/check_toolchain.sh`, `Docs/QUALITY_GATE.md`, `Config/asset_budgets.json`, `.gitattributes`.
  `Tools/underworld_pipeline/godot/uw_lod_post_import.gd` must stay byte-identical to `GodotProject/Scripts/import/uw_lod_post_import.gd`.
- Placeholders are `PT_*` and never final. Do not invent canon (names, story): put it into `Docs/BLOCKERS.md` / a TD as PROPOSED for the owner.
- Third-party assets: CC0 / CC-BY only, logged in `Docs/ASSET_LICENSES.md`. **Mixamo is banned, MetaHuman is unusable.** Free tools only: **$0, no paid service, no card, no new subscription** without the owner's explicit OK.

## Git rules
- Your branch: **`agents/claude-code`** (from `agents/team-1`). Sub-branches `agents/claude-code/<task-id>-<slug>` are fine for risky work. Push only your own branches.
- **No force-push, no rebase of shared branches, no history rewrite, no squash, no `reset --hard` on shared branches, never delete branches.** Update with `git fetch && git merge origin/agents/team-1`. Merges always `--no-ff`.
- You do **not** push to `agents/team-1` or `main`: the Regie merges `agents/claude-code` into `agents/team-1` (`--no-ff`) after `RUN_ALL: PASS`. Commit messages `[T-XXX-NN] …`. Details: skill `uw-git-lfs`.
- Binaries only via LFS (check `git lfs ls-files`, `git diff --cached --stat` before every commit). Nothing > 100 MB, LFS budget ≈ 1 GB (ask the owner above ~700 MB). **Never commit secrets**, never print tokens.

## Definition of done (every task)
1. Acceptance criteria met and proven · 2. `RUN_ALL: PASS` on a fresh worktree of the exact commit, check count ≥ before · 3. new logic has tests **and a sabotage mode** (`UW_<AREA>_SABOTAGE`, debug builds only; table mode → exit → FAIL count; re-run old modes) ·
4. assets: `uwp export --profile gate` PASS, review sheet, independent review ≥ 4/5 in every category, in-engine capture with renderer named · 5. generators run, tree clean, LFS pointers ·
6. docs: `Docs/TASK_BOARD.md` (your rows only), `ASSET_REGISTRY.md`, `ASSET_LICENSES.md`, TD as PROPOSED, handoff note `Docs/Handoffs/claude-code/<task>.md`, journal `Docs/Handoffs/CLAUDE_CODE_JOURNAL.md` · 7. honest report (skill `uw-report-german`).
"Done" without 1–7 means "partial". Never say AAA / production-ready / tested / playable without evidence; unverified = say so.

## Where to read (order)
1. `Docs/Handoffs/CLAUDE_CODE_SPLIT.md` (your territory) · 2. `Docs/Prompts/UNDERWORLD_MASTER_PROMPT.md` (current master prompt; use `grep -n '^#'` and `sed -n`, it is ~1200 lines; §14.0 = latest state) ·
3. `Docs/QUALITY_GATE.md`, `Docs/TECHNICAL_DECISIONS.md`, `Docs/TASK_BOARD.md`, `Docs/BLOCKERS.md`, `Docs/PRODUCTION_PLAN.md`, `Docs/ASSET_REGISTRY.md` · 4. `Docs/Handoffs/AGENTS_TEAM1_JOURNAL.md` (team-1 director journal, **read only for you**) and `Docs/Handoffs/lanes/*.md` ·
5. pipeline docs `Docs/PIPELINE_{CHARACTERS,WEAPONS,VEHICLES,ENVIRONMENT,LOOKDEV}.md`, `Docs/GAME_DESIGN.md`, `Docs/Missions/`, `Docs/ArtDirection/`.
**Stale (historical, do not follow where they differ):** `Docs/CLAUDE_CODE_HANDOFF.md` and `Docs/Prompts/CLAUDE_CODE_MASTER_PROMPT.md` (Nov 2026: "MERGE-FREIGABE: NEIN", PRs into main, "no new content before GPU check"), `Docs/HANDOFF_PROTOCOL.md` (rebase advice; we merge instead).
Precedence: this file > `CLAUDE_CODE_SPLIT.md` > `QUALITY_GATE.md`/TDs/`asset_budgets.json` > master prompt > skills. If the repo contradicts a doc, the repo wins – fix the doc.

## Skills (`.claude/skills/`, adapted; they never override the above)
`uw-workflow` · `uw-git-lfs` · `uw-testing-gate` · `uw-godot-systems` · `uw-asset-pipeline` · `uw-art-quality-gate` · `uw-art-direction` · `uw-weapons-vehicles` · `uw-animation-contract` · `uw-vfx-audio` · `uw-mission-design` · `uw-gpu-capture` · `uw-report-german` · `uw-external-skills`.
External skill repos (read-only, pinned, never installers/MCP): `Docs/Handoffs/CLAUDE_CODE_REPOS_AND_SKILLS.md`.

## Safety
Never run installers, `npx`/`uvx`, MCP servers, Blender add-ons or Godot editor plugins from third-party repos without reading them and writing a TD. No secrets in repo, logs, reports or commit messages.
External or irreversible actions (purchases, store/Steam submissions, publishing, e-mails/posts in the owner's name, repo visibility, LFS data packs) only with the owner's explicit OK.
