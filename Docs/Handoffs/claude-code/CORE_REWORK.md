# Core Rework (started 2026-12-24)

## Why
The owner played the build of `b2eaa57c` on 2026-12-24 and rejected it ("grottenschlecht", "so unfertig, gar nichts läuft").
An independent live QA on the same day (RTX PRO 6000, Godot 4.7.2 Forward+ Vulkan, private browser stream, normal input,
no cheats) confirmed the core problem: **player, camera, vehicles and environment do not hold together.**
"Arrival" was completed, "The Route" was played up to the last street and then lost in traffic.

The earlier plan (polish pass, score, loading pictures) is stopped. This is a rework of the core, not a new start:
story, usable assets and working systems stay.

## The owner's plan (binding, her order)
1. **Player:** movement, camera, animation and combat tuned to each other again.
2. **Vehicles:** driving feel, physics and traffic AI reworked from the ground up.
3. **Models:** characters, cars and buildings re-judged against new quality standards; weak assets replaced.
4. **World:** one Brooklyn street brought completely to target quality.
5. **Gameplay:** one complete heist staged there again and played a lot.

Only when that section is fun and looks convincing is the new base carried to the rest of the game.
New York has the highest priority. GTA V / VI are the yardstick for feel and finish, never something to copy.

## Acceptance (from the live QA report, section 6)
1. Reproduce, fix at the cause, add regression tests.
2. Under real player input, all 16 story stations from the prologue to the credits, including restart, death, checkpoint,
   change of scene, money and story progress.
3. One complete heist and one Brooklyn street, by day and by night, as the visual benchmark.
4. Linux export, resource import, CI and a play test on a real GPU. No weakened test limits, no placeholders sold as solutions.
5. Passed changes are committed one by one on our own branch; team lanes are not changed unasked; merge only after integration and checks.

## Stages
| Stage | What | Tasks | State |
|---|---|---|---|
| 1 | The P0 faults of the live QA | T-CAM-01 camera · T-VEH-08 driving feel · T-OW-23 traffic · T-MIS-09 mission guidance, hints, carrying · T-QA-28 old open items (section 5) | IN PROGRESS |
| 2 | Player and story hold under real input | T-MIS-10 resume matrix of the 16 stations · T-CINE-01 conversations free of passers-by · T-QA-29 playthrough by input · T-GP-06 player feel (movement, animation, combat, hip fire) | PLANNED |
| 3 | The benchmark section | T-NY-03 Fulton block around the bank to target quality · T-MIS-12 the bank job staged again there · T-ART-10 quality bar and re-judging of characters, cars, buildings | PLANNED |
| 4 | Carry the base to the rest | district by district, mission by mission | NOT STARTED |

Stage 3 is measured with fixed cameras (`GodotProject/Tests/tools/capture_slice.gd`): the same six views of the block by day
and by night before and after every pass.

## How the work is done
- One engineer (subagent) per fault area in its own working copy, never two in one file area at a time.
- Every fault: measured on the unfixed code first, fixed at the cause, regression test with a negative control
  (`UW_<AREA>_SABOTAGE`), pictures where it is visible on screen.
- A second, independent reviewer per area tries to refute the fix in play-like scenarios the engineer did not cover
  and repairs or reports what it finds. A fix that does not survive goes into a repair round.
- The orchestrator merges `--no-ff`, re-runs the affected suites, runs `RUN_ALL` on a fresh worktree of the exact commit,
  exports the build and only then publishes it.

## What is true and what is not (kept current)
- No picture or measurement in this rework comes from a real GPU. Pictures are a software renderer (lavapipe).
- Nobody has played the reworked build yet. The owner offered a pod with a real GPU for a play test through the browser.
- Results per task: see the handoff notes `Docs/Handoffs/claude-code/T-CAM-01.md`, `T-VEH-08.md`, `T-OW-23.md`, `T-MIS-09.md`, `T-QA-28.md`.
