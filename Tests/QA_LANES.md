# Underworld QA lanes

Use a prepared checkout with the repository's pinned toolchain and hydrated
assets. Run one command at a time per checkout: the existing suites share Godot
import state and some log names. For parallel runs, use separate checkouts.

```bash
bash Tests/run_lane.sh model
bash Tests/run_lane.sh levels
bash Tests/run_lane.sh gameplay
bash Tests/run_lane.sh animation
bash Tests/run_lane.sh effects
bash Tests/run_lane.sh build
bash Tests/run_lane.sh polish
bash Tests/run_lane.sh full
bash Tests/test_run_lane.sh       # runner-only contract tests, no engine required
```

| Lane | Evidence produced | Deliberately not claimed |
| --- | --- | --- |
| Model | Existing Blender-to-Godot import fixtures, including LOD, rig and bounds assertions | Acceptance of every shipping model; use the [per-model check](../Tools/underworld_pipeline/godot/STATIC_MODEL_ACCEPTANCE.md) and art review |
| Levels | Campaign scene/transition manifest plus existing M01, L.A., New York and world-collision suites | Complete mission/level playthrough or visual sign-off |
| Gameplay | All top-level gameplay regressions exactly as in the merge gate | Human or uninterrupted full-campaign completion |
| Animation | Sit/carry clips, vehicle enter/exit, foot/hand IK and foot slip, vault/fence transitions, ragdoll | Animation art or all characters, weapons and cutscenes |
| Effects | Time/day-night and lights, weather and haze, particle scenes/textures, shot effects and decals | Water behavior/appearance, rendered VFX review, or GPU performance |
| Build | One Linux export and exported executable smoke test | Other platforms or production deployment |
| Polish | M01 Forward Plus CPU captures in a fresh directory, checked for expected artifacts | Art approval or any FPS claim; independent visual/player review and real GPU measurement remain required |

`full` runs the existing required regression entry point, then the Linux build
once if regressions pass. It does not rerun overlapping focused lanes and does
not report human polish as automatically approved. In CI, the merge regression
step, failure digest, build step and best-effort visual capture remain separate
and in their original order. Only the build step delegates through the runner.

See [Quality Gate](../Docs/QUALITY_GATE.md) for all review rules.
