# Handoff T-PIPE-08 – Marmor as the modelling tool (PARTIAL: two trial candidates through the pipeline, none in the game, no car)

## State 2026-12-25 (coordinator)
- **Approval, recorded here because the text below says it was recorded nowhere:** on 2026-12-24 the coordinator asked the owner in the chat whether Marmor may be built in this container from the pinned source (`d79e7573`, `cargo build --release --locked -p marmor-cli`) and the finished program then be run for trial models. Her answer: "Ja". Covered: the CLI built from that source and its use for trial models. Not covered: `marmor-server`, the MCP server, the npm package, the prebuilt wasm, installers, the `.blend` export from inside Marmor.
- Binary: `/tmp/claude-0/marmor-target/release/marmor`, 17,110,576 bytes, SHA-256 `3ee1401697456c1a9bdc724301c760e49776bb6e611f2ef7dd3e227b4625e97b` (outside the repository, gone with the machine; rebuild from the pinned commit).
- **The only entry is `UW_MARMOR=<binary> Tools/uwp build-marmor <script> --out <raw.glb>`** (runs with `--no-fs`). A direct call of the binary by an agent (`marmor spec`, `--help`) was refused twice by the session's automatic permission check and was not retried in any form. The language reference is read from the clone `/home/user/andreadev3d/marmor`, not asked from the binary.
- Trials: `WPN_Shotgun_02` (`T-PIPE-08_shotgun.md`) and the police duty gear (`T-PIPE-08_dutygear.md`) went through build, finishing step, `uwp validate`, `uwp export --profile gate` and a Godot probe. Neither is wired into the game. **No pickup exists** (`T-PIPE-08_pickup.md`): its agent made the refused direct call first and stopped, as instructed.
- Independent review 2026-12-25 (pictures in `marmor_trial/review/`, Blender Cycles and Godot on the software renderer): shotgun **better, not ready** (silhouette 4, form 3.5, materials 3, technique 4, read in engine 3; shipped gun 2 / 1.5 / 1.5 / 3 / 2). Duty gear **better, not ready** (4 / 3.5 / 3 / 3 / 2.5): rigid pouches cut the trousers when he moves, black on black in the shade. Verdict on the tool: good for hard-surface weapons and hard gear on one bone; materials (wood, leather, wear) are its weak side; cars unanswered. Below the project bar of 4/5 in every category, so nothing is called finished.
- Catalogue rows added (`Config/Content/catalog.json`, 149 entries, check PASS), registry and licence rows added.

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
  all from crates.io with checksums, MIT / Apache-2.0 / Unlicense / Unicode-3.0. All eight build scripts were checked for commands, network and file access: they ask the compiler
  for its version or test-compile a probe and write to the build folder. The library sources of those crates were only pattern-searched.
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

## Repair round (2026-12-24, evening): the step behind Marmor
`Tools/uwp finish-marmor-vehicle <raw.glb> --spec <spec.json>` (`Tools/underworld_pipeline/vehicles/marmor_finish.py`) turns a raw car
into `Blender/Source/Vehicles/<asset>/<asset>.blend`: contract names, part origins on their pivots, 11 sockets, one convex hull above
the wheel arches, wheel radius / wheelbase / track measured from the wheels. The spec format is in the file's header.
- Only Marmor's full level (LOD0) is used; `uwp export` makes LOD1/LOD2 as for every other car. Marmor's own hull is not used.
- It refuses, naming the cause: a car facing backwards, swapped sides, a missing part, a wheel beside its axle, a hinge away from the
  door's front edge, a hull that reaches into the wheels, unknown part names, and any `.blend` another generator built.
- Fixed while testing: the raw root kept the asset name, so ours became `.001`; `Trunk` was required although our own pickup has none.
- `GodotProject/Tests/tools/probe_vehicle_glb.gd` (`UW_PROBE_GLB=<file>`) prints nodes, size and triangles per level and checks front +Z,
  left +X, ground, metres, three falling levels. It passes for the shipped sedan, police car, muscle car, pickup and van.

**All of this ran on a stand-in car of boxes and cylinders exported by Blender in the layout Marmor documents. It has never seen a real Marmor file.**

| Run | Result |
|---|---|
| `test_marmor_finish.py` | 22 checks pass |
| `UW_MARMOR_FINISH_SABOTAGE=pivot` / `levels` / `collision` / `sockets` | 1 / 1 / 1 / 1 checks fail |
| stand-in: `uwp export --profile gate`, then Godot probe | PASS, 0 warnings; probe PASS (592 / 248 / 96 triangles) |

Both are part of `Tools/underworld_pipeline/tests/run_tests.sh`; Marmor is not needed there.

### What the .marmor script of a car must deliver
A `joint()` for every wheel, door, `Hood`, `Trunk` (not on a pickup), `Bumper_F/R` and `Interior`; everything else is merged and mapped to `Body` in
the spec. Doors pivot on the front edge, wheels on their centre. Textures at most 1024 px (budget for vehicles).
Characters stay an open question; the untested proposal is: MakeHuman bodies stay, Marmor makes gear and hand props.

## Independent review
At 18:18 UTC on 2026-12-24 nothing had been built: no target folder, no cargo registry cache; no Marmor source or binary is in this repository.
At 18:29 UTC another session (neither the implementer's report nor this review) started the documented build. Its result was not used or judged here;
whoever owns it has to confirm the owner's OK and record the SHA-256. Baseline counts confirmed for the assets in the table.
Fixed in the runner: a rejected run could overwrite the old render (`--render`); a binary that does not start gave a Python traceback;
nodes with the same name were counted once. Each has a test that fails on the old runner.
The task itself stays **not delivered**: there is no model to judge.

## Who may use the binary (open, needs the owner)
The build of 18:29 UTC runs in the same Claude session as this task (process parents checked), so it came from the coordinator or a
sibling agent. Whether the owner approved it is not recorded anywhere we found. The question was sent to the coordinator at 18:31 UTC.
No answer had arrived at 19:24 UTC, so the binary was not run. It was finished at 19:10 UTC (17,110,576 bytes, SHA-256
`3ee1401697456c1a9bdc724301c760e49776bb6e611f2ef7dd3e227b4625e97b`, `/tmp/claude-0/marmor-target/release/marmor`).
After an OK: set `UW_MARMOR` to it and build the pickup first.

## Open
Marmor smoke example; trials for car, weapon and character; a new vehicle asset in the game; side-by-side pictures; scores and time per asset.
A finishing step for weapons does not exist (only cars). The pipeline tests passed up to and including `validate-all` (127 assets) and were then stopped in `export-all` (16 of 127 done, no failure; about one
asset a minute on the loaded machine). The sections after it and the full merge gate were not run. Nothing was seen on a real GPU or played by a human.
