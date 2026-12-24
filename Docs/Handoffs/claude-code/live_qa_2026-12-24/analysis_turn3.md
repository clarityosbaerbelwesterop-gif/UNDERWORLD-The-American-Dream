# Analysis of live turn 3 (8 findings)

Source: `/tmp/claude-0/gate_a` = b2eaa57c, paths relative to `GodotProject/`. The track branches in `/tmp/claude-0/wt/*` were read, not run. No Godot, no tests, no repo edits.
LIVE+CODE = live reproduziert und Ursache im Code belegt. LIVE+GUESS = live reproduziert, Ursache codebasiert vermutet.

| Finding | Pictures | Cause | Status | Track |
|---|---|---|---|---|
| F-3-8 gridlock | show it | drivers enter a crossing without checking exit or cross traffic; the ways out of a jam do not fire | LIVE+CODE (exact first jam not recorded) | T-OW-23 |
| F-3-3 car pushes | show it | ray starts 2.6 m from the middle, bumper is at 2.46 m: a car closer than 0.14 m is invisible, driver gives gas | LIVE+CODE for the pushing; why full gas loses is open | T-OW-23 |
| F-3-6 crate | show it | crate follows the player ROOT, which never turns; collision off; hint from objective kind | LIVE+CODE | T-MIS-09, crate against people is a gap |
| F-3-4 camera in house | show it | chase camera has no collision query | LIVE+CODE | T-CAM-01 |
| F-3-5 stands under gas | unclear in part | lamp pole at the front bumper; 35 deg lock at walking speed | LIVE+GUESS (contact), LIVE+CODE (swing) | T-VEH-08 / T-CAM-01, contact feedback NEW |
| F-3-2 right turn | unclear | passer-by = immovable body, or kerb | LIVE+GUESS | T-VEH-09 (running, not in the list given) |
| F-3-9 row of people | show it | palm in the walking line, no avoidance, no way out of a standstill | LIVE+GUESS | NEW |
| F-3-1 plates | show it | plate is a hash of the model name | LIVE+CODE | NEW |

## Key places
- F-3-8: `Scripts/world/traffic_system.gd:301` only the light counts, `:317-318` blocked = want 0, `:334-337` rescue needs want > 3 and > 45 m distance, so a blocked car never gets it; `:357-384` only nose to nose pairs, `:379` no backing up when somebody stands behind. Light cycle 26 s (`world_layout.gd:107-114`), so about 49 s is not a normal red phase.
- F-3-3: `traffic_system.gd:423-426`; hull z = 2.46 m (VH_Sedan_01.glb). `:326-327` gives up to 0.9 gas.
- F-3-6: `Scripts/mission/carried_item.gd:166-170, 151-159`, `Scripts/ui/control_hints.gd:97-98`.
- F-3-4: `Scripts/vehicle/vehicle.gd:726-753`.
- F-3-5: `Scripts/vehicle/vehicle_data.gd:45, 48, 51, 115-117`, `vehicle.gd:321-332`. 4 m/s x tan(35 deg) / 2.86 m = 56 deg/s: this is the reported swing. Lamp poles stand 0.6 m from the kerb (`Scripts/tools/build_world_la.gd:736-738`).
- F-3-2: `vehicle.gd:42`, `Scripts/ai/npc_controller.gd:91`. wt/dmg takes people out of the car's mask, not committed yet.
- F-3-9: palm at (-265.04, 162.0); walking line z = 161.2 +- 0.45 (`world_layout.gd:117-121`, `pedestrian_system.gd:29, 288`). Outer lane is 0.35 m from the trunk middle, needed 0.73 m. Past the palm both lanes are squeezed to about 0.35 m apart, two people need 0.7 m. `npc_controller.gd:718-744` has no avoidance and no stuck timer; `Scenes/NPC/PT_NPC_Civilian.tscn` agent has no avoidance. About 15 of max 18 people stood in the two rows, so other streets get empty.
- F-3-1: `Tools/underworld_pipeline/vehicles/profiles.py:294`. Recomputed: Sedan UW 8632, Pickup UW 4405, Muscle UW 4294, Taxi UW 6181.

## Corrections
- F-3-3: clip 184620 shows only slow creeping forward; the push back is in 184648 alone. So it is 1 clip, not 2 of 2. It is fast in the first second and nearly stopped after about 2.5 s. The start of the push is not in the clip.
- F-3-5: the lamp pole IS in the picture, right in front of the left half of the bonnet; what is hidden is the contact. In clip 184950 the car moves about 1 m and then stands.
- F-3-9: both rows have a pole or palm in them. For the south-west corner the obstacle is not identified (power pole at (-272, 173.6) is a candidate).
- F-3-2: the claim "right was still held" cannot be read from the clip.

## Extra, not reported by the player
Clip 185405 at about 0.55-0.65 s: walking past the power pole the camera jumps through Jason; for some pictures only hair, eyes, inside of the mouth and grey sleeves are drawn. Same cause as F-1-1/F-1-14 (`Scripts/player/camera_rig.gd:178-181, 214-229`), T-CAM-01.

## Not verified
Whether any track branch really fixes the live picture; contact forces; where the first two cars of the jam met; the walkers' exact positions.
