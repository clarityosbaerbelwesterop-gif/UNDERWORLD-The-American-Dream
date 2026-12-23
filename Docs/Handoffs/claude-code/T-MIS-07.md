# T-MIS-07 / T-LVL-04 – conversations, faces, the opening of Dead Drop, the city around its block · PARTIAL

## Faces
- Ten speaking characters rebuilt with 15 mouth, lid and brow shapes and front teeth: Sam, Civ_Kit (buyer, landlord), Cartel_B, Kings_A (Dre), Kings_B, Kings_Lieutenant, Dana Whitlock, Civilian_Female (partner), Marco, the Patrón. Spec switch `"face_shapes": true`. `head_groom.py` lifts the shapes off before the decimation and lays them back on; the lips keep their loops; the lower teeth follow the jaw. All `uwp export --profile gate` PASS, 21.3–24.9 k triangles (limit 25 k).
- `FaceTalk` (`Scripts/character/face_talk.gd`): one node per skeleton, only while somebody speaks. Mouth shapes from the letters of the line, blinking, brows, head turned to the other one, nods, a hand now and then. There are **no voices**; the mouth follows the subtitle.

## Conversations
- `DialogueDirector` (`Scripts/game/dialogue_director.gd`) replaces the one fixed two-shot: both people, over the shoulder, close-up, a cut with every line, slow push, blurred background, 180-degree rule. Each place is tested with rays and moved when a wall or sign is in the way (Astra's note: wall in front of Dre). While Jason sits in a car the old two-shot stays.
- New scenes with camera: M07 sale to the buyer, M08 pay-out. Lines stand in the lower bar.
- Every story mission shows its name on a card (`MissionOpening.card`).

## Dead Drop
- `MissionOpening`: street, Marco in the car, Jason, during the 8 s call. Any playing key ends it; the mission clock is unchanged. The game now starts behind Jason, not in front of his face.
- **T-LVL-04:** twelve kit houses between the two streets, motel and warehouse instead of two blank boxes (`build_level_calloway.gd`). `LevelSurroundings` puts eight pieces of the open-world city, land and hills around the block, with collision and shut shops, loaded behind black.

## Traffic jam before the buyer (M07, Astra's note)
- Cause: two ambient cars met in a junction and each waited for the other; the street behind them filled up (Los Angeles, seed 56, 4 minutes: longest wait 116 s, cars stood 34 % of the time without a red light). Now they feel their way past, back up if that fails, and go round a car nobody drives when the other lane is free; for people they always wait. After: 10 s and 5 %. `test_traffic_jam` 6, sabotage `UW_TRAFFIC_SABOTAGE=jam` FAIL (3).

## The first day
- A new campaign used to begin at Jason's flat, 200 m from the scene in which he lands and is told where that flat is. An empty slot now opens on the marker of Arrival, Jason and the camera look at Sam (`CampaignSlots.first_day`, `WorldRoot._land`).
- Between missions the next station is named once, with the key for the city map (EN / DE).

## Evidence
- `test_first_day` 8 PASS through the real slot launch; sabotage `home` FAIL (2), `mute` FAIL (1). Seen in Forward+ on lavapipe.
- `test_dialogue` 21, sabotage mute / stiff / still / blind each FAIL. `test_mission_opening` 13, sabotage stay FAIL. `test_level_surroundings` 7, sabotage empty FAIL.
- Pictures with `Tests/tools/capture_dialogue.gd` (`UW_CITY`, `UW_MISSION`) and `capture_opening.gd`, Forward+ on lavapipe (CPU).
- Test changes: `test_bank_camera_return` measures the way back from where the last cut stood; `test_level` waits for the navigation map and steps round people (never round walls).

## Open
- Frame rate of the eight extra city pieces on a real graphics card unknown. No independent art review. Only M00, M07 and Dead Drop were looked at as pictures.
- M07: the sign in front of Jason at the pick-up. The way to the buyer was not driven again from start to end after the traffic fix.
