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
- `test_mission_checkpoints` (new): 94 checks, 0 failures, whole suite in one run: 75 steps of 15 stations with 154 failures, Dead Drop with 16 failures, every fail reason each step can have (death, car, load destroyed, load left behind, partner, plane), every step saved and loaded into a new world, Los Angeles to New York with money and progress.
- Negative controls `UW_CHECKPOINT_SABOTAGE`: `first_step` 2 failures, `no_la_save` 1 (M00 alone), `hot_input` 4, `runaway` 3, `double_pay` 3, `loose_car` 1 (M08 alone).
- Older modes: `UW_CH2_SABOTAGE` reach 1, share 1, lobby 1, resume 1, crew 1, replay 1, credits 2, captors 1, commit 2; `UW_CAMPAIGN_SABOTAGE=refill` 1. `replay` had stopped biting, because the death at the bank fell into a film moment; the test waits for it now.
- Suites green on this state: test_mission 126, _mission_opening 13, _dialogue 21, _story_world 51, _la_story_raid 4, _story_ny_checkpoint 50, _story_ny_pause 13, _story_ny_return 102, _story_ny_packs 16, _story_ny_finale 22, _story_shots 33, _save 116, _respawn 19, _delivery_guidance 65, _crate_carry 65, _carry_clips 14, _world_systems 21, _campaign_slots 32, _gps 32, _finale_camera_retry 10, _settings 81, _hud 43, _first_day 8, _aircraft 8, _ragdoll 39, _pad_use 24, _control_hints 19, _playthrough 15, _barks 11. After the last merge of wt-route (barks and a capture tool) only the new suite, _delivery_guidance, _story_world and _barks ran again. The full gate was not run here.
- Changed checks, because the behaviour changed: suites answer the screen (`Tests/tools/fail_answer.gd`) and expect the step reached instead of an earlier one (`test_story_ny_return` M15 and M16, `test_finale_camera_retry`, `test_save`: index 7 is the one that is no checkpoint, the delivery writes a checkpoint; `test_campaign_slots`: Los Angeles writes the running mission).
- Red on the base and green now: `test_la_story_raid`, `test_story_ny_return`, `test_gps`. The suites dealt a death or asked for the map during a film moment of T-MIS-08.
- Pictures: `Tests/tools/capture_mission_checkpoints.gd`, software renderer (lavapipe), 1280x720: the screen in English with keys and in German with the pad, the car at the kerb with Jason beside it after Retry, the same step after Continue. Seen: the small key hint is hard to read over a bright background (here the bumper of the car). The slot line with the mission name was not caught in a picture (the title was still fading in); it is checked by the suite through `CampaignSlots.inspect`.

**Texts, DRAFT for the owner (English and German in `uw_settings.gd`):** `fail_title`, `fail_retry`, `fail_quit`, `fail_hint_keys`, `fail_hint_pad`, ten reasons `fail_*`, eight names `who_*`, `mission_left`, `wasted_why`, `busted_why`. The mission name in the slot line is the English title of the data.

**Open / not claimed**
- One fail reason is not in the table: "The cash has to leave in the getaway car" (M09, cash put into another car). It takes the same way as the others.
- Travel in the table test is by placing him; the run with nothing but inputs is T-QA-29.
- No arrest during a story mission (F-4-4), and the car's damage model is T-VEH-09.
- M06 ends on the marker of the cab garage: the side job starts by itself and hides the marker of M07 until it is over. Found by the table test, not changed. **Solved 2026-12-25 by T-MIS-11** (`Docs/Handoffs/claude-code/T-MIS-11.md`).
- `test_mission_checkpoints` takes about 18 minutes on this loaded machine; the coordinator should look at the time limit of a suite in the gate.

## After the merge (2026-12-25): death, world edge, bank escape, a mission car on its roof

**What the player gets:** when the mission car, or the car that carries the load, lies on its roof or side and Jason stands outside for 4 s, the mission fails with its own reason and Retry gives him the car back on its wheels, whole. Before, Dead Drop went on forever: he could not get in, nothing failed, nothing offered Retry.

| Red after the merge | Cause | Side fixed |
|---|---|---|
| `test_world_edge`, hospital (4 checks) | Place and money were right. A key held over a death does nothing until it is let go (`InputGate`, this task); the suite checked in the very frame the keys went up. | test, stricter: the held key moves him nowhere, let go and pressed again he walks |
| `test_world_edge`, The Route | A failed mission asks first (`FailScreen`, this task); the suite never answered and measured him in the frozen picture (y -24). | test: Enter on Retry, then the old check |
| `test_bank_escape`, southern bank (2 checks) | All stars were still on. Until the merge the three cruisers hung on house walls; now one works itself free and stays 5 to 50 m behind a driver who goes straight to the drop at 8 to 14 m/s. He is not paid while he is chased, which is right. Which of the merged tracks tipped it was not isolated. | test: he shakes them off round the block at full speed and comes to the drop from the other side; no check changed |

**The car on its roof** (`mission_manager.gd`, `_check_rolled_over`)
- Same limit as for getting in (`CarTakeover.UPRIGHT`). No count while he sits in it, nor in a step that runs by itself (a talk, the outro). A car that comes down on its wheels in time is no failure.
- A checkpoint can be reached while the car lies there (it slides into the garage on its roof). Retry then set it back as it lay; now it stands on its wheels at that place. The same for his own car with the load in it.
- `test_mission_rollover` (new, 20 checks): on the old code 2 red and the rest not reached. `UW_CHECKPOINT_SABOTAGE`: `lying` 2, `lying_back` 2.

- `UW_EDGE_SABOTAGE=crash` had lost its bite (0 red): since T-VEH-09 a jump in speed costs a car nothing, only a contact does. The mode now wrecks the car it puts back; 3 red again.

**Texts, DRAFT for the owner:** `fail_car_rolled_over` "The car you need has rolled over." / "Das Auto, das du brauchst, hat sich überschlagen."; `fail_cargo_car_rolled_over` "The car with the load has rolled over." / "Das Auto mit der Ladung hat sich überschlagen."

**Open**
- Police cruisers still hang on house walls after a turn: two of three at the southern bank, both at the northern one. Not changed here.
- Side jobs (garage, race, cab, Rosa) have their own failure rules; a rolled car there was not looked at.
- Not played by a human, no pictures: the screen is the known one with another line of text.
