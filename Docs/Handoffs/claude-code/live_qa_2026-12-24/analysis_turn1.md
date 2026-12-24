# Analysis of live turn 1 (20 findings)

Source read: `/tmp/claude-0/gate_a` = b2eaa57c. Paths below are relative to `GodotProject/`. Read only: no Godot run, no test run, nothing changed.
Compared by reading: development head ae6fdb86 and the uncommitted diffs of the tracks in `/tmp/claude-0/wt/{cam,drive,traffic,route}`.

Status words: LIVE+CODE = live reproduziert und Ursache im Code belegt; LIVE+GUESS = live reproduziert, Ursache codebasiert vermutet.

## New lead: a passer-by pressed against the car's side (F-1-19 and F-1-13, second case)
- F-1-19: `out/0107_last.jpg` is the picture taken 0.35 s after all inputs were released (18:00:00, game clock 10:16). The car is on the crosswalk and a passer-by stands against its left side. In the clip at 12 pictures/s (from 23.4 s) the car jumps some metres forward between two neighbouring pictures, then runs up onto the sidewalk by 10:17. The next input came about 7 s later. So "without input" is proven.
- F-1-13, second case: passers-by stand against the right side of the car for about 20 s while the nose is at a pole. The car is thrown about 1 s after the reverse input starts, spins, rolls over the street, and the mission fails.
- Suspected: the passer-by is a CharacterBody3D that collides with Vehicles (`Scripts/ai/npc_controller.gd:91`, `:756`), the car collides with Characters (`Scripts/vehicle/vehicle.gd:42`). A kinematic body squeezed against a rigid one can throw it. The pole (concave mesh, `Scripts/world/cell_collision.gd`) may add to it. NOT measured. First job: a headless reproduction with both factors separately.

## Groups with one cause
| Group | Findings | Status | Track |
|---|---|---|---|
| Camera has no or wrong collision, body hidden piece by piece | 1, 14, 11, 12, 10 | LIVE+CODE | T-CAM-01 |
| Handling: weak roll-out, reverse at once | 9 | LIVE+CODE | T-VEH-08 |
| Car thrown by contact, silent damage, no checkpoint | 13, 19 | 13 LIVE+CODE (the throw itself is a guess), 19 LIVE+GUESS | NEW |
| Traffic stuck, bodies inside each other | 8 | LIVE+GUESS | T-OW-23 |
| Police cruiser has no stop, brake at standstill = reverse | 18, 17 | 18 LIVE+CODE, 17 LIVE+GUESS | NEW |
| Dialogue zone: people, foreground, Sam leaves | 3, 16 | 3 LIVE+CODE, 16 LIVE+GUESS | NEW |
| Street remarks | 4, 2 | LIVE+CODE | NEW, mostly solved in ae6fdb86, not in the played build |
| Saving in Los Angeles, clock | 7 | LIVE+CODE | NEW (planned P1) |
| Hard switch to night at 19:30 | 6 | LIVE+CODE | NEW |
| Sam's car on the crosswalk | 15 | LIVE+CODE | NEW |
| Hint "Get in" | 5 | LIVE+CODE | T-MIS-09, in its branch |
| Repeated fronts, no headlight cone, control list | 20 | LIVE+CODE | NEW, lamps and hints partly solved |

## Key places
- F-1-13: `vehicle.gd:434-443` counts every speed change over 3 m/s per tick (40 HP per m/s, 1000 HP), no smoke because `CarFire.update` is only called at `:415`; `mission_manager.gd:642-662` fails; `CH1_World_LA.json` has its only checkpoint on the last step, and it is written when that step is DONE (`mission_manager.gd:330-341`). `_restore_checkpoint` (708-749) does not reset `_prev_velocity`.
- F-1-7: `story_missions.gd:164-170, 398-421` save and resume only for New York; `world_root.gd:191-201` saves no clock; `time_of_day.gd:55` starts at 17:36.
- F-1-1/14: `camera_rig.gd:178-181` arm starts at the shoulder; `:214-229` hides single meshes; `Player.tscn:76` mask World + Vehicles.
- F-1-11/12/10: `vehicle.gd:726-753` no collision query.
- F-1-9: `vehicle.gd:316-322`, `vehicle_data.gd:23,30,40,41`.
- F-1-8: `traffic_system.gd:334-337, 348-402, 416-433`.
- F-1-18: `wanted_system.gd:231-275`: never less than 6 m/s towards the player's car; `:245, :249` brake 1 at standstill = reverse.
- F-1-3: `pedestrian_system.gd` knows no scene; `dialogue_director.gd:12, 168-184` tests only walls between face and lens.
- F-1-16: `npc_controller.gd:251, 623-645`: Sam is a civilian and runs from a shot (hearing 25 m). Jason fired one shot right after the forced restart (ammo 12 to 11), 15 m from him. `story_missions.gd:627-667` films wherever he is.
- F-1-6: `time_of_day.gd:15-19, 135-147`: LA golden 18.6 to night 20.4, middle = 19.5 = 19:30, sky and LUT are swapped there.
- F-1-5: `control_hints.gd:64-67, 97-98`. F-1-15: `CH1_World_LA.json` Car_Sam (-242, 172), crossing edge at x = -245.
- F-1-2/4: `bark_system.gd:57-79`, `world_hud.gd:66-68, 320-325`.

## Gaps in the running tracks (seen in their diffs)
- T-VEH-08 changes reverse only for the player's hands. `set_controls(0,1,0)` at standstill still reverses: that is what the police cruiser does.
- T-OW-23 does not touch `wanted_system.gd`; its test does not cover cruisers.
- T-CAM-01, T-VEH-08 and T-OW-23 do not touch crash damage or the passer-by/car contact.

## Not verified
Contact forces, the throw, Sam's exact whereabouts, whether the track branches really fix the live picture. About ten evidence pictures were not opened (list in the structured answer).
