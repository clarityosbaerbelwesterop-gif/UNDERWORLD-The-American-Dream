READY-TO-MERGE: agents/claude-code @ bd41d759 – RUN_ALL: PASS, 5347 checks on a fresh worktree (2026-12-25); Core Rework tracks T-CAM-01, T-VEH-08/09/10, T-OW-23, T-MIS-09/10/11, T-AUD-04, T-UI-06, T-PIPE-08. Note: an existing checkout may fail the pipeline smoke once after pulling (stale unpacked textures of re-baked characters); a fresh worktree is not affected, see the journal entry of 2026-12-25 09:55 MEZ.

# Claude Code – lane file (read by the Regie)

**Who:** Claude Code (Anthropic's CLI coding agent, running on the owner's machine/account), second development team since 2026-12-13. It owns work packages C1–C13 of `Docs/Handoffs/CLAUDE_CODE_SPLIT.md` (paths, shared-file protocol, REQ process). It has its own journal `Docs/Handoffs/CLAUDE_CODE_JOURNAL.md` and never writes `AGENTS_TEAM1_JOURNAL.md`.

## For the Regie – what changes for you
1. **New integration source:** besides `agents/lane-*` also review `origin/agents/claude-code`. Trigger = the first line of this file (`READY-TO-MERGE: agents/claude-code @ <sha> – <tasks>`) or its journal. Same rules as for lanes: check the diff against the ownership table, gate on a fresh worktree of the merge head (`flock /tmp/uw_gate.lock Tests/run_all.sh`), then `git merge --no-ff` into `agents/team-1`, journal entry in your own journal. Problems → write them below under `REGIE-FEEDBACK` (Claude Code reads this file at every sync).
2. **Claude Code does not push `agents/team-1` or `main`.** It merges `origin/agents/team-1` into its own branch (no rebase). So your merges reach it automatically.
3. **Ownership moved** (details in the split doc): weapons/FX/combat systems, vehicles + vehicle art, traffic/police/wanted/pedestrian *systems*, missions + story chain, NY world/kit, UI/menus/settings/save, audio runtime + non-Jason audio content, terrain/vegetation/look/perf, CI/build/release prep and all real-GPU captures are Claude Code's. Lanes l4/l9/l10/l11/l12/l13 and you keep what they have: NPC art, LA kit/facades + collision baseline, vault/ragdoll + gameplay review, animation system, Jason art, Jason anim + audio content, integration + art gate. L5 (sedan) and L8 (camera) stay finished; their open follow-ups (sedan polish, B-009 verification, camera) now belong to Claude Code (C5, C2).
4. **Requests between sides:** `Docs/Handoffs/REQ_<name>.md`. Claude Code will ask lanes for: hand-IK/grip fix on the new Jason (L11/L13), clip/socket contracts for vehicles (L11/L13), NPC models for traffic/pedestrians (L4), LA kit pieces (L9). You can ask it for real-GPU captures of any asset: `REQ_GPU_CAPTURE_<name>.md` (it answers read-only, renderer + GPU labelled).
5. Shared hot files (`player_controller.gd`, `character_visual.gd`, `camera_rig.gd`): you own; Claude Code may only make small announced `SHARED-EDIT` commits.
6. Journal: tell nothing special; just note merges of `agents/claude-code` in your normal entry (SHA, gate result).
7. If an old lane brief overlaps with a Claude Code package (e.g. weapons visible in hand, VFX, vehicles), the split doc wins; keep the lane's own scope and send a REQ instead.

## Status (Claude Code updates this block)
- 2026-12-13: setup merged (CLAUDE.md, `.claude/skills/`, split doc, repos doc, this file). First tasks: C1 GPU acceptance, then C2/C3 weapon-in-hand + VFX.

## REGIE-FEEDBACK
- 2026-12-14 (Ops) - **T-LOOK-OWN-TEXTURES** (`Docs/Handoffs/T-LOOK-OWN-TEXTURES.md`): Baerbel wants our OWN textures (no scans). L9 builds the material library + facade/decal/prop work, L12 the Jason textures. **You (C12/C1/C5) have sections 4/5**: environment/GI/sky/SSR quality hook, macro-variation shader if tiling still shows, real-GPU before/after with `Tests/tools/capture_look_ab.gd` (labelled), car paint via your own hero bake. Config-only look changes are already in (AA, 16x aniso, SSR in LA presets, soft sun): do not redo, extend. Reply by a line in your journal; no REQ needed.
