# Handoff T-PIPE-08 – Marmor as the modelling tool (PARTIAL: blocked at the build)

**Working copy:** `wt-marmor`, base `12a09be4`. **What the player gets: nothing yet.** No Marmor model exists.

## Where it stopped
The command that would have compiled the Marmor CLI was refused by the session's automatic permission check
(reason given: "Undermining Oversight"). The same command also held read-only review steps, so which part triggered
the refusal is not known. It was not retried in another form, and no Marmor code has been run. The build needs the owner's OK:

```bash
cd /home/user/andreadev3d/marmor      # read-only clone, commit d79e7573758b69aa1186d905255d49cf9c21836b
CARGO_TARGET_DIR=/tmp/claude-0/marmor-target nice -n 10 cargo build --release --locked -p marmor-cli
```
It fetches the locked crates from crates.io, compiles them, and writes only to that target folder and cargo's cache.

## Review of the pinned source (read, not run)
- GPL-3.0-or-later, a modified Forma/Sculta; parts are ports of Blender algorithms (GPL-2.0-or-later). `NOTICE` says so.
- No `build.rs` in any workspace crate. CLI dependencies: `libm serde serde_json thiserror smallvec ttf-parser` and their helpers,
  all from crates.io with checksums. The sources (and build scripts) of those crates were **not** read.
- By pattern search over the crates: network code only in `marmor-server`; `unsafe` only in `marmor-wasm`; no telemetry.
- The CLI writes the paths it is given. Only `.blend` export starts another program (Blender, from `BLENDER_BIN` or `PATH`) and
  writes a temporary file. We never use that export.
- Scripts can read files (`load`, image and font paths); our step passes `--no-fs`.
- Not used: `marmor-server`, `marmor-mcp`, npm package, the prebuilt `wasm/marmor.wasm`.

## What works now
`UW_MARMOR=<binary> Tools/uwp build-marmor <script> --out <raw.glb> [--render p.png] [--require Wheel_FL,…]`
(`Tools/underworld_pipeline/marmor_run.py`). It refuses a missing tool, a binary inside this repository and any version other
than 0.6.0 (exit 4); passes no tokens or proxy settings; rejects failed or truncated output and missing nodes; and replaces the target
file only after all checks. Tested with a stub in place of the binary: **this proves our step, not Marmor**.
Marmor's own lint (`--critique`) is printed, but in its source findings do not change the exit code of `eval`: read them, they stop nothing.
The version text does not prove the commit; the builder has to record the binary's SHA-256.

| Run | Result |
|---|---|
| `test_marmor_run.py` | 9 tests pass |
| `UW_MARMOR_SABOTAGE=pin` / `nodes` / `stale` | 4 / 2 / 3 tests fail |

## Baseline of the shipped assets (counted from the .glb files)
| Asset | LOD0 / 1 / 2 triangles | Budget | Images |
|---|---|---|---|
| Pickup | 11 870 / 5 860 / 2 327 | 60 000 | 1 (number plate) |
| Sedan | 12 082 / 5 966 / 2 367 | 60 000 | 1 (number plate) |
| Van | 10 986 / 5 412 / 2 147 | 60 000 | 2 (plate, livery) |
| Pistol | 5 270 / 978 / 488 | 8 000 | 3 |
| Pump shotgun | 2 760 / 1 352 / 672 | 8 000 | 3 |

All six cars get their front end from one trim generator and look alike from the front. The pickup is the weakest: a sedan nose and cabin with thin bed walls. It is the first trial asset.

## Remaining design (from Marmor's documentation, unverified)
1. The `.marmor` script beside the `.blend` in `Blender/Source/...` is the source of truth for the mesh.
2. Marmor documents the same axes as TD-004 (front −Y, up +Z; +Z forward in the .glb). Check it in Godot all the same.
3. `joint()` keeps wheels and doors as nodes on their pivot. `game_ready()` merges everything without a joint, so `Hood`, `Trunk`,
   `Bumper_F/R` and `Cabin` need a joint too. Its LODs hang below each moving part and its collision node is `<name>_collision`.
4. A new Blender step must import the raw file, regroup the levels by our naming, add `SOCKET_*`, the seat contract and
   `UCX_*-convcolonly`, write wheel radius, wheelbase and track, and save the `.blend`. Then `uwp validate` and `uwp export --profile gate`.
5. Characters: Marmor has skin, remesh and mask/sculpt operations, but nothing here shows that it can match the MakeHuman bodies.
   Proposal until tried: bodies stay MakeHuman; Marmor makes gear (holsters, plates, helmets, badges, hand props).

## Independent review
At 18:18 UTC on 2026-12-24 nothing had been built: no target folder, no cargo registry cache; no Marmor source or binary is in this repository.
At 18:29 UTC another session (neither the implementer's report nor this review) started the documented build. Its result was not used or judged here;
whoever owns it has to confirm the owner's OK and record the SHA-256. Baseline counts confirmed for the assets in the table.
Fixed in the runner: a rejected run could overwrite the old render (`--render`); a binary that does not start gave a Python traceback;
nodes with the same name were counted once. Each has a test that fails on the old runner.
The task itself stays **not delivered**: there is no model to judge.

## Open
Build; trials for car, weapon and character; the Blender step; Godot probe; side-by-side pictures; scores and time per asset.
The full merge gate was not run.
