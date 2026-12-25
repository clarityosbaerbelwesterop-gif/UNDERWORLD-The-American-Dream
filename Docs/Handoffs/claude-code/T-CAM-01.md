# T-CAM-01 · The camera stays out of walls, cars, people and Jason himself

State: implemented and tested headless, not reviewed independently, **not verified on a real GPU, not played by a human**.
Two engineers worked on it in turn (the first was cut off by a usage limit). Branch `wt-cam`, base `ae6fdb86`.

## What the player gets now
- **On foot** the lens goes from Jason's head sideways to the shoulder and then back, and stops before the first wall, car, post or
  counter. It used to start beside his head, so with a shoulder at a facade it began inside the house.
- It comes in at once and goes out softly: it waits 0.45 s, then eases. Along fence posts it no longer pumps in and out.
- A wall right on his shoulder: the lens changes to the other shoulder, or straight behind him, instead of sitting in his neck.
- **Jason is whole in the picture or not in it at all** (live find F-5-4). The older guard B-010 took away single pieces of him:
  a hollow jacket, loose hair, two eyes. It did that even in the open street, when aiming upwards. Now all of him goes when the lens
  is closer than 0.95 m and a piece would be cut; his shadow stays. In the open street he is always in the picture.
- **People** at the lens fade out and come back. They never push the camera.
- **In cars** the chase camera looks for walls and other cars (it never did), comes closer and higher, eases back, and stands high
  enough to see the road over the roof of a van. Mouse and right stick turn it round the car; it swings back once he drives.
- **The plane** has the same rule on the ground.
- Getting out of a car sets the camera on foot at once, without a picture from the old place.

## Files
`Scripts/player/lens_guard.gd` (new, the shared rule) · `Scripts/player/camera_rig.gd` · `Scripts/vehicle/chase_rig.gd` (new) ·
`Tests/test_camera_clip.gd` (new) · `Tests/tools/capture_camera_clip.gd` (new).
Shared files: `vehicle.gd` (only the chase camera section, now three calls), `aircraft.gd` (camera), `player_controller.gd` (one line in `leave_vehicle`).

## Proof
`test_camera_clip` finds its own places (facades of every kind of building, corners, fences, poles, signs, parked cars, walk-in rooms, the garage of Dead Drop
with its open side door), turns the lens all round with look input in explore and aim over both shoulders, drives every vehicle type with the
real keys, and measures every physics frame: a ball of 12 cm at the lens touches nothing, the line from his head to the lens is free,
Jason is whole or gone. It does not use the camera's own code for that.

| Part | Cameras as they were | Now |
|---|---|---|
| Garage of Dead Drop, 35 places, 11,891 frames | 114 inside, 256 behind a wall, **31 places failed** | 0 / 0, all pass |
| ... F-5-2: he turns round at the wall with the side door | 61 to 63 of 400 frames behind the shell, 3.2 m from him | 0 |
| Brooklyn, on foot, 24 to 26 places | 477 inside, 248 behind (11,816 frames) | 0 / 0 of 8,336 |
| Brooklyn, in vehicles | 2,573 inside, 219 behind (8,711 frames), 29 places failed | 0 / 0 |
| Back to the wall, aiming (F-5-4), 1,260 frames | 126 behind, 899 show him in pieces | 0 / 0 |
| Way back after a wall | 2.43 m in one frame | at most 0.08 m a frame |
| 7 fence posts | 7 times out and in | once |

The first engineer's red runs ("as they were" on foot and in vehicles) were made with an earlier version of the same suite, so the frame counts differ.
LA on foot 31 checks, LA in vehicles 50, Brooklyn on foot 24, in vehicles 38, garage 36, motion and people 16 per city: all pass.

Negative controls (debug builds, `UW_CAMERA_SABOTAGE`):

| Mode | What comes back | FAIL |
|---|---|---|
| `arm` | the arm that starts beside the shoulder | 18 (Brooklyn on foot + motion), 12 (garage) |
| `chase` | the chase camera without collision | 12 (Brooklyn, vehicles) |
| `people` | nobody at the lens fades | 2 |
| `body` | only pieces of Jason are hidden | 31 (garage) |
| `old` | all four | 31 (garage) |
| `1` (B-010, old mode) | no near-plane guard at all | 8 in `test_camera_b010_independent` |

Suites run again on the final state, all pass: player_controller 175, camera_b010 70, weapon 77, weapon_arsenal 47, gun_hold 69, hand_ik 62,
vehicle 148, vehicle_fleet 61, enter_exit 36, aircraft 8, bank_camera_return 8, finale_camera_retry 10, dialogue 21, story_shots 33, scene_look 15, hud 43,
interiors 51, mission_opening 13, la_wings_pad 12, settings 81, car_crew 21. Two of them were red at first while other jobs filled the machine:
`test_story_shots` counts lamp changes in 2 real seconds (red with 2 to 3 changes under load, green later), `test_car_crew` once
("runs 2.4 m in 2.5 s", green on the next run). The full gate was not run here.

Pictures (software renderer, `/tmp/claude-0/wtlogs/cam/evidence/`, not in the repo), before and after at the same place in Brooklyn:
- Shoulder at the facade: before, the lens stood in the wall and Jason was not in the picture; now he stands on the pavement in front of the house.
- Back to the wall, aiming: with only B-010 two bare forearms with a pistol hung in the air (the jacket was gone); now there is only the street and the crosshair.
- Taxi backed up to a shop: before, one looked through the shop from the inside; now the lens is over the boot, under the awning. The awning
  covers the upper half of the picture, and a white glare (a lamp or reflection on the taxi's rear window) sits in the middle: free, but not pretty.
- A van right behind the taxi: before, one sat in the van's cab behind its steering wheel; now one sees the taxi and the street.
- Passer-by and van beside the facade: no visible difference in those two places.

One existing check changed: `test_player_controller` "full arm length in open space" now waits 2.5 s instead of 10 frames, because the lens
is meant to ease back out.

The suite takes long (about 20 to 25 minutes in all on this machine under load). While working: `UW_CLIP_CITY=LA|NY|M01`,
`UW_CLIP_PART=foot|car|motion|people`. By default each vehicle type is driven once (four in LA, three in Brooklyn); `UW_CLIP_ALL=1` drives all seven in both.

## Open
- Not seen on a real GPU and not played. Pictures are from the software renderer (lavapipe).
- With his back flat to a wall there is no room behind him: Jason is then out of the picture while he aims, one sees only the street and the crosshair.
- `VH_Motorcycle_01` has no wheel nodes and does not roll under its own power. Its camera was measured standing and getting on and off, not riding.
- Dialogue and story cameras were not touched; only the hand-back to the player was re-run (bank, finale, opening, dialogue suites).
- LensGuard casts a few more shapes per frame for the one active camera; the cost was not measured on a real machine.
