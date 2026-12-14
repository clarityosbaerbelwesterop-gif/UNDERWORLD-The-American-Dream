---
name: uw-testing-gate
description: How UNDERWORLD tests work - run_all.sh merge gate, single headless Godot suites, the [GPTEST] format, sabotage (negative control) modes, flaky tests, check counts. Use when writing or running any test.
---
# Tests and the merge gate

**Gate:** `./Tests/run_all.sh` must print `RUN_ALL: PASS` on a fresh worktree of the exact commit (`git lfs pull` first). Stages: placeholder-glb scan → `Tests/check_toolchain.sh` (Blender-Python has PIL+numpy; a Python with numpy+scipy+soundfile = `UWP_PYTHON`) → pipeline smoke → uwp tool tests (`Tools/underworld_pipeline/tests/`) → asset import tests (`Tests/run_asset_import_tests.sh`, `GodotProject/Tests/Import/test_assets.gd`) → all `GodotProject/Tests/test_*.gd` headless (≈ 40 suites, 1922 checks at 09db831; the count only goes **up**; count the "checks passed" lines yourself and record it) → tree-unchanged check.
Never delete, loosen or skip a test, never lower a threshold to get green. Flaky = bug: find the cause (async navmesh, audio at exit, frame timing); wait on signals/functions (e.g. `Vehicle.enter_duration()`), never on fixed seconds.

**One suite:** `UW_SAVE_DIR=$(mktemp -d) $GODOT --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_x.gd` (each test gets its own save dir; see `Tests/run_gameplay_tests.sh`). Output lines `[GPTEST][PASS|FAIL] message` and `[GPTEST] RESULT: PASS`; any `ERROR:`/`SCRIPT ERROR:` line fails the run. Logs in `Tests/logs/` (gitignored).

**Suite pattern** (copy `GodotProject/Tests/test_hud.gd`): `extends SceneTree`, `check(cond, msg)` prints PASS/FAIL, `await physics_frame` helpers (`frames(n)`, `seconds(s)`), a watchdog that `quit(1)`, runs against the **real** scene (e.g. `res://Scenes/Levels/LA_CallowayAve.tscn`), asserts game **state** (health, signals, positions), not timers. Header comment states the sabotage switch. Autopilot: `test_playthrough.gd` plays M01 by input only (TD-023) and must stay green.
Warn: `_probe_*.gd` files in `GodotProject/Tests/` are scratch (`run_gameplay_tests.sh` only runs `test_*.gd`); do not add new probes to commits.

**Sabotage rule (TD-016 style):** every new feature gets an env switch `UW_<AREA>_SABOTAGE=<n>` read through `OS.is_debug_build() and OS.get_environment(...)` so the release export ignores it. It must corrupt the **real production logic or data** so that the *normal* checks fail (forbidden: a sabotage that only trips an extra check written for it). Existing areas: MISSION, SAVE, ANIM, VEHICLE/VEH, PLAYTHROUGH, AI, LOOK, LEVEL, HUD, COMBAT/WEAPON, BUILD, AUDIO, TOOLCHAIN, JASON, FX, DECAL, BOOT, ASSET, VAULT. In every report: table **mode → exit code → number of FAIL**, and re-run **all** older modes (they must stay red).

**Where to add what:** gameplay logic → `GodotProject/Tests/test_<feature>.gd` (picked up automatically); asset contract → import test + `uwp` validators + manifest; generator → `Tools/underworld_pipeline/tests/`; level/world → `test_level`, `test_world*`, `test_world_collision` (baseline in `Tests/Data/world_collision_baseline.json` may only go **down**).
**Visual claims** need captures (skill `uw-gpu-capture`); headless cannot see. FPS only from a real GPU.
