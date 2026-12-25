# T-VEH-10 - a car the player takes is his

Status: implemented and tested headless; not played by a human, not seen on a real GPU, no pictures taken.
Live findings F-2-14 and F-2-15 (2026-12-24, RTX 4090), addition to F-1-5.

## What the player gets
- A car Jason takes from the traffic, from the police or from a script (a job's van, a mission car that is still waiting
  for its cue) obeys gas, brake, steering and "Get out" at once. With no input it rolls out and stands.
- The driver before him is out for good. The car is not taken back while Jason sits in it, nor after he has left it.
- A car that drives past cannot be entered and is not offered. A standing car beside him wins over a moving one.
- He can always get out of a standing car. Out of a car on its side or roof, or a wreck between two walls, he climbs at
  once; out of a sound car with both doors blocked at the second press within 4 seconds.
- A police cruiser whose officers have got out stands. Before, it rolled backwards at 2 m/s, because "brake" becomes
  "reverse" once a car stands. His own car on the grid of a street race did the same (4 m/s in the measurement).

## The rules (one place: `GodotProject/Scripts/vehicle/car_takeover.gd`)
- **The wheel:** `Vehicle.enter()` calls `CarTakeover.take()`. If somebody was driving, `Vehicle.driver_out` is set and
  `set_controls()` no longer has any effect on that car. Pedals and steering are cleared at entering and at leaving.
  Only `Vehicle.hold_still(true/false)` may hold a car (race grid, dismounted cruiser); it never turns into reverse.
- **Getting in:** nearest door within 2.5 m (unchanged `VehicleData.enter_distance`), car at 2.0 m/s or less and upright.
  2.0 m/s is a brisk walk: Jason keeps up with the door (he walks 1.4, runs 3.5), and it is the speed at which he may
  get out. Traffic cruises at 11 m/s and turns at 6. All wheels brake while he gets in or out.
- **Hint = button:** hint, mission line and button all ask `PlayerController.enterable_vehicle()`, which asks
  `CarTakeover.reach()`.
- Wanted level: taking an occupied car stays at one star. That is plausible and was not changed.

## Reproduced on the unfixed code (logs in `/tmp/claude-0/wtlogs/take/evidence/`, not in the repo)
| Case | Unfixed |
|---|---|
| Car driving past, Y beside it | 5 of 5 offered, 5 of 5 entered at 6.2 to 10.2 m/s |
| Standing car beside him, other one passing at 4 m/s | gets the wrong car or none |
| Cars from the traffic (van, sedan, muscle, pickup, taxi) | 5 of 5 drive on by themselves; getting out dead in all 5 |
| Mission car before its cue; a job's van | dead gas, steering, getting out; the van drives on |
| Cruiser with its officers out | rolls backwards at 2.1 m/s |
| Passenger door of a standing car (F-1-5) | **not reproduced**: hint and button agreed at 28 of 28 spots round Sam's car |

F-1-5 at the passenger door did not occur on this base, which already contains T-MIS-09; the live check OK-3-1 agrees.
The rule is now guarded by a test, but no cause for the three dead presses of the live play was found.

## Tests
New suite `GodotProject/Tests/test_car_takeover.gd`: **57 pass, 0 fail** on the final state. It takes 42 cars out of the
running Los Angeles traffic (five types; driving, turning, braking, waiting, in a queue; both doors; pad and keyboard),
two cruisers, script cars, a race start, the crate of The Route, and five ways out. During the driving part the road is
cleared: in two earlier runs other cars turned into the test car and one car was already wrecked before Jason got in.
Such a wreck now counts as "got away" (at most a third may).

`UW_TAKEOVER_SABOTAGE` (debug builds only; each run on the parts it concerns, `UW_TAKEOVER_ONLY`):

| Mode | FAIL | What fails |
|---|---|---|
| `ai_stays` (sweep 4 cars, scripts) | 5 (6 printed) | 4 of 4 cars, 2 of 2 cruisers, waiting mission car, van of a job; the sixth is only the short sweep |
| `moving` (passing) | 3 | passing cars offered and entered, wrong car taken |
| `far_car` (passing) | 4 | the moving car wins over the standing one |
| `deaf_door` (arrival) | 4 | hint at the passenger door, button dead |
| `prisoner` (out) | 5 | stays locked in on the roof, on the side, between walls |

Regression, one run each: test_vehicle 148/0, test_car_radio 14/0, test_world_systems 21/0, test_traffic_jam 6/0,
test_ai 109/0, test_respawn 18/0, test_story_world 52/0, test_mission 126/0, test_delivery_guidance 65/0,
test_crate_carry 65/0, test_carry_clips 14/0, test_races_and_rosa 44/0.
test_car_crew 21/0 in 3 of 4 runs; once "a car wrecked by driving just stops" failed (20/1). That check puts its car between
Jason and officers who may still be shooting (reading of the code, not traced); a run in another working copy (cam) failed
at the same check. Whether the standing cruiser makes it more frequent is not known.

## Open
- Nobody is pulled out: the driver appears beside his car at once. A real animation needs a paired clip (Jason and
  driver, both sides), a driver figure that leaves the seat, and a hold in `Vehicle.State.ENTERING`.
- At the first press with both doors blocked nothing is shown on screen (`exit_blocked` has no listener). A short notice
  would need a text from the owner.
- Tests put Jason in front of a car and at its door; the buttons are real pad and keyboard events, his walk there is not.
- Only Los Angeles was swept, not Brooklyn.
