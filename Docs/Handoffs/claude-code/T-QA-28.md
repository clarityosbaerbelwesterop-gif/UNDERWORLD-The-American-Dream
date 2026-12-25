# T-QA-28 – the historically open technical items, checked on ae6fdb86 · PARTIAL (no GPU, no human play test)

**What the player gets:** nobody falls out of the world any more. The land around both cities stops after 1.4 km. Whoever crossed that edge fell for ever: no death, no way out of the car. Now it is WASTED and the hospital like any other death; in a mission the checkpoint; his own car stands at home again.

| # | Item | State | Evidence |
|---|---|---|---|
| 1 | Three collider exports | OK, was already fixed in b2d479ae | gate export PASS 0/0 for all three, GLBs byte-identical (only time stamp and preview field change), `validate-all` and `export-all` PASS, `test_world_collision` PASS |
| 2 | Facade / export CI | facade OK, was already fixed in 34854833; **CI itself OPEN** | see below |
| 3 | LFS | OK, two notes | `git lfs fsck` and `--pointers` OK; every glb, blend, png, jpg, ogg, mp4, mesh is a pointer |
| 4 | Water | there is none; **the edge of the land was broken, fixed** | `test_world_edge` |
| 5 | Story run | inventory below | |
| 6 | Import on an empty cache | **OPEN** – not run: the engineer was cut off by the usage limit before this step | – |

## 1 Colliders
- Fence: collision = the drawn mesh (376 triangles). Newspaper box: post and case, not wider than the picture. Wall sign: one box, 3.0 x 0.63 m.
- `test_kit_colliders` (new, keys only): Jason is stopped at three places of the fence and by the box, runs past the box 0.8 m beside it and under the sign. The sedan is stopped by the fence at 56 and 82 km/h and by the box at 56 km/h. `UW_KITCOL_SABOTAGE=ghost` FAIL 8, `wall` FAIL 3.
- Looks odd, not a bug: a newspaper box stops a car dead. PROPOSED: light street furniture that breaks loose.

## 2 CI
- `ci.yml` runs for pull requests, pushes to `main` and by hand. **`agents/claude-code` has no pull request to main and never had a run** (0 runs via the API). "Red" was `agents/team-1` (PR 67), last on 052a16f1, 2026-12-18: exactly two FAIL lines.
- Facade: the test ran with the runner's `python3`, which has no NumPy (`ModuleNotFoundError`, reproduced here with a bare Python). The current script looks for a Python that has it and passes in the same bare environment.
- Export: the three pieces of item 1.
- Found on the way: `Tests/run_level_manifest_tests.py` (first step of `run_lane.sh levels`, not part of the gate) was red: it did not know the set pieces `bank_lobby` and `action`. It also checked the old M11–M16, not the pack files the game plays. Fixed, two more negative controls.
- `catalog check` PASS (146), `test_build_linux` 9, `test_build_windows` 5, `test_play_folder` 7, `test_run_lane` PASS.
- OPEN: one real CI run of this branch. Not started from here: it is a public action and loads 0.95 GB of LFS on an empty cache. Job limit is 75 minutes; the suite has more than doubled since the last run, so that limit may be too short.

## 3 LFS at HEAD
- 1448 files, 1412 objects, **949 MB**. CLAUDE.md asks for the owner above about 700 MB. Largest: `SK_Jason.glb` 23.4 MB, `SK_Jason.blend` 19.7, `SK_NPC_Kings_B.glb` 11.9, `SK_NPC_Civ_Senior_M.glb` 10.5, `SK_NPC_Marco.glb` 10.0, `SK_NPC_Kings_B.blend` 9.7, `SK_NPC_Civ_Senior_M.blend` 9.6, `SK_Boss_Hermandad_Patron.glb` 9.3, `SK_NPC_Civ_Hoodie_M.glb` 9.2, `TR_LA_SanArdo.glb` 9.2. Nothing near 100 MB.
- One binary outside LFS: `Assets/UI/UW_Icon.ico` (41 KB). PROPOSED: `*.ico` in `.gitattributes` (protected, owner) and one normal commit, no history rewrite. `.scn` has no rule either; no such file exists.

## 4 Water and the edge
- No sea, harbour basin or river exists in either city. "Harbor" and "waterfront" are yards; behind them lies open land. The only water is the garden pool prop. So: no swimming, nothing to drown in.
- Measured before the fix, keys only, 20 s: leaving the yards on foot and by car, solid ground (fine). Over the land's edge at z = 1200: 669 m deep on foot, 648 m in the car, alive, no way out. Same during The Route.
- Dead Drop was worse: 2800 m of land drawn, only the inner 900 m solid. He sank through the picture 450 m from the block. Now as large as the picture.
- `Scripts/world/world_edge.gd` catches at 12 m depth. A lost mission car fails the mission ("Sedan destroyed"); any other car is removed.
- `UW_EDGE_SABOTAGE`: `fall` 15 FAIL, `car` 5 FAIL, `land` 1 FAIL (logs of 24.12., each run ended FAIL); the test on the code before the fix: 16 FAIL
- PROPOSED: a real sea or river with a shore, or a road block before the edge; today the land simply ends.

## 5 Story coverage – work list for the next round
How: **input** = only keys / pad from a prepared save; **mixed** = pad for doors and pick-ups, but Jason and cars are teleported and enemies die by script; **API** = teleports, `enter()`, `try_interact()`, kills by script; **debug** = `debug_complete_current`.

| Station | Start | Objectives | Death / retry | Quit and continue | End, money | Not covered |
|---|---|---|---|---|---|---|
| Arrival | first_day (new campaign), API story_world | all API; debug first_day | – | open city only | $500 | any objective by input, death |
| The Route | walked in, story_world | pick-up by input, rest API | forced `fail()` before the pick-up; over the edge, world_edge | – | $1500 | the drive, the buyer, death with the stash, quitting mid-mission |
| Dead Drop | menu by input, playthrough | **all by input**, keyboard and pad; API mission | mission, save | save (new process) | outro | the way from the city into the level and back in one session |
| The Raid | walked in, la_story_raid | API story_world | **real** FBI fire, la_story_raid | – | – | winning the fight, reaching the car and losing the feds by input |
| Wings | **input**, wings_pad / resume | **all by input** | real crash, story_world | **input**, pause, title, Continue | Brooklyn loads by itself | – |
| M06 New York | **input**, ny_m06_restart | **walked**, ny_m06_restart; API world_ny | – | new process | – | death |
| M07 Brooklyn | API world_ny; input tools only | API; `tools/ny_m07_walk`, `ny_m07_stash` by input, **not in the gate** | tool only | – | $3000 | put the two tools into a suite |
| M08 Production | walked, ny_checkpoint | mixed; walking real, van teleported | yes, 2 | yes, 2, also from Pause (ny_pause) | $2000, once, write error | the drive |
| M09 Bank Job | mixed, ny_checkpoint | mixed; API world_ny | yes, alarm and car | yes | $25000 only API | the fight, the getaway by input |
| M10 The Farm | mixed, ny_return | mixed; API ny_finale | yes | yes | $0 | farm and hideout on foot, fight |
| M11 Revenge | mixed | mixed; API | yes, with cargo | yes | $8000 | both fights, the drive |
| M12 Taken | mixed | mixed; API | yes | yes | $0 | escape fight at half health |
| M13 Gold Depot | mixed | mixed; API | yes, after the hand-over | yes | $60000 | fight, gold drive, losing three stars |
| M14 Revelation | mixed | mixed; API | yes | – | $0 | quitting mid-mission |
| M15 Finale | mixed, finale_camera_retry | mixed; API | yes | yes | $0 | the boss fight by input |
| M16 Four Years Later | mixed | walk home real | yes, in the credits | yes | credits, THE END once, city playable after | first credit card to last without a press |

- **Gaps that hold for all:** no single run from New Game to the credits exists. No suite wins a gun fight by input except Dead Drop. No suite drives a mission car to its target by input except Dead Drop. LA missions write no checkpoint (only New York does), so quitting inside one starts it again at the marker: works as built, not tested, and worth a decision.
- Los Angeles is played with an invulnerable Jason in story_world; same in world_ny and ny_finale.

## Not verified
Real GPU, human play, a full Linux export (the orchestrator does it at the end), the full gate.
Pictures: none – the picture tool `Tests/tools/capture_world_edge.gd` is written, its pictures were not taken before the engineer was cut off by the usage limit
