---
name: uw-git-lfs
description: Git and Git LFS rules for UNDERWORLD - branches, no-ff merges, no force-push, LFS discipline, shared-file protocol with the other team. Use before every commit, push or merge.
---
# Git + LFS rules

**Branches:** yours is `agents/claude-code` (sub-branches `agents/claude-code/<task-id>-<slug>` allowed). team-1 integrates on `agents/team-1` (Regie merges into it). `main` is not yours. Lane branches `agents/lane-*` belong to team-1: read them (`git log origin/agents/lane-12-jason-art`), never write.

**Never:** force-push, rebase shared branches, `reset --hard` on shared branches, squash merges, history rewrite, delete branches/repos, push to `agents/team-1` or `main`, self-merge into team-1, commit secrets or files > 100 MB.

**Always:**
- Update from team-1 with `git fetch origin && git merge origin/agents/team-1`; your own merges with `--no-ff`. Conflicts: ownership table in `CLAUDE_CODE_SPLIT.md` decides; shared docs → keep both sides; binary conflict → owner's version (`git checkout --ours/--theirs -- <file>` deliberately, then check).
- Commit message `[T-XXX-NN] short summary`, one logical step per commit. Stage **explicit files** (`git add <paths>`), never blind `git add -A`.
- Before each commit: `git status --short` (only expected files?), `git diff --stat`, `git lfs ls-files | tail`, `git diff --cached --stat` (binaries must be ~130-byte LFS pointers). `git lfs install` once per clone. `git lfs fsck --pointers` when in doubt.
- Binaries only via LFS (.blend .glb .gltf .fbx .png .jpg .exr .hdr .tga .wav .ogg .mp3 .mp4 .ttf .otf .res …, see `.gitattributes` – protected). The 106-binaries-as-blobs incident of PR #14 must not happen again.
- LFS budget on GitHub free ≈ 1 GB storage + 1 GB/month bandwidth (≈ 0.5 GB used). No bake intermediates, no raw sources > 4K, never `.cache/uwp_sources/`. **Ask the owner before ~700 MB**; paid data packs are forbidden.
- Push your branch after every sub-step (`git push origin agents/claude-code`). A push is only visible to the team after the Regie merges – that is intended.
- Generated files (`Tools/uwp build-*`, `build_*.gd`) are committed together with the generator change; the gate fails on a dirty tree after the run.
- Fresh-worktree verification: `git worktree add /tmp/wt <sha> && cd /tmp/wt && git lfs pull`; remove the worktree afterwards (only your own temp ones).

**Shared-file protocol:** hot files (`player_controller.gd`, `character_visual.gd`, `camera_rig.gd`, TASK_BOARD, registry, BLOCKERS, TDs, catalog, cli.py) → tiny, additive, focused commits right after merging the latest team-1, announced in your journal (`SHARED-EDIT <file>`). Need a change in the other side's area → write `Docs/Handoffs/REQ_<name>.md` instead of editing.
Journal rule: you only write `CLAUDE_CODE_JOURNAL.md`; you never edit `AGENTS_TEAM1_JOURNAL.md`.
