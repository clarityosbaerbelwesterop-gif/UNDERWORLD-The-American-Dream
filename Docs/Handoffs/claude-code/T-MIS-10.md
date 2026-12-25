# T-MIS-10 – A failed, quit or reloaded mission goes on at the step reached · partial until merged and reviewed, look not verified on a real GPU, not played by a human

**What the player gets**
- **Every step reached is a checkpoint** at all 16 stations (15 in the open world, Dead Drop in its own level). After a failure he goes on at the start of that step: the cars of the mission whole and at the kerb, the car he came in beside him, the load in his hands or at its place, partners at their places, money, rounds and clock as at the checkpoint, no stars unless the step itself sets them.
- **A failure is a screen:** slow motion and pale picture, "MISSION FAILED" with the reason in plain words, then "Retry from checkpoint" / "Quit mission", keyboard and gamepad. Nothing restarts by itself. WASTED and BUSTED on the street now also say why.
- **What he still holds does nothing** after a failure, a death or an arrest until he let go of it once.
- **Los Angeles saves the running mission**: quit to the title, Continue, and he is at the same step with text, partners and clock. The slot line names the mission.
- **Sam and the others stay for their talk.** If one is dead or gone the mission fails with "Sam is gone." and the checkpoint brings him back. Lost while nobody is near: he is put back without a word. Everybody else still runs from shots.
- **Paid once**, also when the disk refuses the last save or he quits between the delivery and the reward.

**Two steps are no checkpoint, with the reason in the data (`no_checkpoint`):** M05 "Steal the plane" done = he sits in the plane, "Take off" done = he is in the air. A failure there goes back to boarding.

**Live findings**
| Finding | Reproduced headless on the unfixed code (`red_probe`, 8 red) or by a sabotage mode | Now |
|---|---|---|
| F-1-7, F-2-16 Los Angeles forgets the mission | save has no running mission, clock 21.5 -> 17.63 | table part "saved, loaded" |
| F-1-13, F-2-5 back to the first step | step 0 instead of 3 | table part "fail, retry" |
| F-1-13 held trigger fires | stick walked 3.15 m; `hot_input`: 20 rounds | input part |
| F-1-16 Sam runs, talk without him | 15.2 m away, talk filmed | partner part |
| F-4-5 death in The Route | `first_step`: back at step 0 | screen instead of WASTED (no hospital during a mission), stars cleared |
| F-4-9 red line stays | the line was never cleared in code; no own red run | HUD line cleared with the next step, checked in Dead Drop |
| OK-4-2 Dead Drop checkpoint | kept, every step now | Dead Drop part |

**Found on the way and fixed**
- A mission car put back while it had been moving measured the stop as a crash: 120 of 1000 health left (red: M00, M11). `Vehicle.roll_on`.
- Continue in M08 after the delivery: Jason is moved out of the place of the van in the same physics step, the van flew off at 100 m/s and fell out of the world. `CheckpointWorld.hold` (`loose_car` = red).
- `ragdoll_lite.gd` blended slightly unnormalised bases: an engine error per frame.

**How**
- `NYManager` now runs all 15 open-world stations. `Scripts/mission/checkpoint_world.gd` (cars, clock, money), `Scripts/ui/fail_screen.gd`, `Scripts/game/input_gate.gd` are new. `StoryMissions` keeps the partners; `GameBoot` uses the same screen for Dead Drop.
- Old saves without the new part stay valid. Set cars moved out of the way: `Car_Sam` and `Car_Escape` to x -235.

**Shared files touched (small):** `player_controller.gd` (getter of `input_enabled`), `npc_controller.gd` (`steady`), `respawn_system.gd`, `world_root.gd` (clock in the save), `world_hud.gd`, `hud.gd`, `main_menu.gd`, `pause_menu.gd`, `uw_settings.gd`, `aircraft.gd`, `ragdoll_lite.gd`, `story_shots.gd`.

**Proof**
- `test_mission_checkpoints` @@FULL@@
- Negative controls `UW_CHECKPOINT_SABOTAGE`: @@SAB@@
- Older modes: @@OLD@@
- Suites green on this state: @@SUITES@@
- Changed checks, because the behaviour changed: suites answer the screen (`Tests/tools/fail_answer.gd`) and expect the step reached instead of an earlier one (`test_story_ny_return` M15 and M16, `test_finale_camera_retry`, `test_save`: index 7 is the one that is no checkpoint, the delivery writes a checkpoint; `test_campaign_slots`: Los Angeles writes the running mission).
- Red on the base and green now: `test_la_story_raid`, `test_story_ny_return`, `test_gps`. The suites dealt a death or asked for the map during a film moment of T-MIS-08.
- Pictures: @@PIC@@

**Texts, DRAFT for the owner (English and German in `uw_settings.gd`):** `fail_title`, `fail_retry`, `fail_quit`, `fail_hint_keys`, `fail_hint_pad`, ten reasons `fail_*`, eight names `who_*`, `mission_left`, `wasted_why`, `busted_why`. The mission name in the slot line is the English title of the data.

**Open / not claimed**
- Travel in the table test is by placing him; the run with nothing but inputs is T-QA-29.
- No arrest during a story mission (F-4-4), and the car's damage model is T-VEH-09.
- M06 ends on the marker of the cab garage: the side job starts by itself and hides the marker of M07 until it is over. Found by the table test, not changed.
- `test_mission_checkpoints` is long; the coordinator should look at the time limit of a suite in the gate.
