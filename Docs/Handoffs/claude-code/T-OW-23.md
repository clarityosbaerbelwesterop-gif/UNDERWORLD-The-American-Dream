# T-OW-23 - traffic keeps its distance, gives room, and does not lock a crossing

Branch `wt-traffic`, base `ae6fdb86`. Status: finished on the task's own tests, not independently reviewed. Not judged on a real GPU, not played by a human.

## What the player gets
- A car that comes up behind the player's car stops about 5 m short of it (bumper to bumper) and does not creep closer.
- When the other lane is free, the queue goes round him, one car at a time, and returns to its lane. When it is not free, it waits. Nobody uses the sidewalk.
- When he backs up, the car behind backs up too if there is room behind it, otherwise it stands still. It does not drive into the gap he opens.
- A car standing bonnet to bonnet with him no longer pushes. On full gas he wins: the other one goes back.
- Drivers enter a crossing only when their way through it and a place behind it are free. If that street stays shut for 5 s they take another one.
- An empty car left in the lane (Sam's car) is an obstacle like the player's, and cars no longer appear 12 m behind it.

## Causes
| Live find | Cause in the played build | Now |
|---|---|---|
| F-3-3 pushed back nose to nose | the look-ahead rays start 2.6 m from the middle, a sedan's bumper is at 2.46 m: anybody closer than 0.14 m does not exist, the driver gives gas | `TrafficPilot.sweep`/`_nose`: the outline of the car is moved along its line and tested against the outline of the others |
| F-2-8 a parked car is rammed | cars were put on the road, rolling at 8.8 m/s, as near as 12 m behind it (middle to middle); they need more than that to stop | `_spot_free`: 22 m, and a parked car whose body is in the lane counts as standing in it |
| F-3-8 gridlock | only the light was asked, never the exit | `may_enter` / `exit_free`: crossings are handed out; whatever stands in the exit lane with any part of its body shuts it |

The first version of `exit_free` in this branch looked at the middle of a car only and missed a van across the road: the new scene S9 locked up for 102 s with it. That is repaired.

## Files
`Scripts/world/traffic_pilot.gd` (new, the driver), `Scripts/world/traffic_system.gd` (spawns, crossings), `Tests/test_traffic_manners.gd` (new), `Tests/tools/capture_traffic_queue.gd` (new). `vehicle.gd`, camera and mission files are untouched. No bound of an existing test was changed.

## Proof: `test_traffic_manners`
Real worlds, real cars; the player really sits in the van and drives it with input actions.
S1 van in the lane 90 s, S2 van across both lanes, S3/S3b backing out of a queue (with and without room behind), S4 traffic with the player at the kerb, S5 twelve cars at a crossing, S6 van in the lane right behind a crossing, S7 nose to nose, S8/S8b empty car in the lane, S9 exit shut, S9b dead car in the crossing, S10/S10b a passer-by at the bonnet or the headlight.

Final state, gate length (75 s soaks), LA and NY, all scenes: no contact with the player's van, van moved at most 0.2 cm, first and smallest gap 5.0 m in S1, all cars past it one by one; S2 nearest car 4.4 m, street flowing 9 s after the van leaves; S3 the car behind backs up 2.1 m, 0 m into the gap; S5 twelve cars through in 31 s; S7 pushed 0 cm; S9 exit shut: all nine away after 54 s, nobody standing in the crossing.
Both full runs: 65 checks, 0 red, on commit `cbf37561`. After that only the S1 scene of the test changed (see "Open", flung car); S1 was then run 12 times in LA and once in NY, all green, nothing flung.

### Ten simulated minutes, up to 10 cars (`UW_MANNERS_SOAK=600`)
| | contacts | on the sidewalk > 2 s | across the lane > 5 s | standing > 30 s without a reason | longest | km driven |
|---|---|---|---|---|---|---|
| LA before, player at the kerb (S4) | 45 | 5 | 4 | 2 | 280 s | 28.2 |
| LA now, S4 | 0 | 0 | 0 | 0 | 5 s | 30.7 |
| NY before, S4 | 33 | 4 | 2 | 0 | 4 s | 31.5 |
| NY now, S4 | 0 | 0 | 0 | 0 | 5 s | 33.4 |
| LA now, van in the lane behind a crossing (S6) | 0 | 0 | 0 | 0 | 18 s | 22.8 |
| NY now, S6 | 0 | 0 | 0 | 0 | 4 s | 20.7 |

S6 was not run for ten minutes on the old code. The long runs found two more faults in this branch, both repaired:
- 2 to 3 slow side touches per ten minutes in Brooklyn. A driver swung out although somebody stood right beside him, or passed although a queue left no place to come back to. Seeds 3 and 11: 3 and 3 before, 0 and 0 after.
- In about one S1 run of five the street stood still for good: a passer-by at the headlight and a driver waited for each other. Now the driver goes back a little and steers clear. S10b is red without that change (1 FAIL).

### Red on the code before (`ae6fdb86`, same test file, LA)
| Scene | Before |
|---|---|
| S1 | first stop 3.8 m, then creeping up to 1.0 m; 1 of 4 cars gets past in 90 s |
| S2 | nearest car 0.8 m, contact while the van drives out |
| S3 | drives 5.2 m into the gap he opens |
| S7 | sedan 8 cm from his bumper pushes him 44 m in 8 s; on full gas he is still pushed back 8.2 m |
| S8b | car appears 12 m behind the parked car and hits it (24 contact frames, 15 cm) |
| S9 | crossing locked, a car stands in it 54 s, 3 of 9 get away in 110 s |
| S5 | clears, but 772 contact frames |

S8 (parked car straight in the lane) was never rammed before either; only the askew one after a close spawn was. The exact course of F-2-8 (it was not filmed) is therefore a reconstruction. S9b was run on the old code only in a first version of the scene that proved nothing; it is judged by the negative control `box`.

### Negative controls (`UW_TRAFFIC_SABOTAGE`, debug builds only)
| mode | brings back | suite (scenes) | FAIL |
|---|---|---|---|
| tailgate | bumper to bumper | test_traffic_manners S1,S3 | 10 |
| push | the player's car stops counting after 3 s | S1,S7 | 6 |
| barge | no room, into his gap | S3 | 3 |
| box | into the crossing in any case | S9 | 4 |
| kerb | past on the right over the sidewalk | S1 | 3 |
| jam | nobody sorts anything out | S1,S9,S10 | 8 |
| jam | | test_traffic_jam | 3 |
| uniform / approach / popin | old modes | test_street_life | 4 / 4 / 1 |
| lights | old mode | test_world | 1 |
| spawn | old mode | test_world_ny | 1 |

### Other suites on the final code
Green: test_traffic_jam 6, test_street_life 16, test_world_systems 21, test_world 30, test_stream_budget 12, test_ped_repath 6, test_car_crew 21, test_street_encounters 28, test_vehicle 148, test_vehicle_fleet 61, test_races_and_rosa 44, test_garage_jobs 84, test_bank_escape 33, test_story_world 52, test_world_ny 40, test_story_shots 33, test_perf_bench 48.
**Red: test_gps 31/1** ("dialogue camera hides the map and clears the old target"). It fails the same way on `ae6fdb86` without this work; not touched here.
test_car_crew failed once on 24.12. ("a car wrecked by driving just stops") while the machine was overloaded and passed twice since. The cause was not found.

## After the merge of 25.12.: scene S9 red in Los Angeles
**Cause.** Not the traffic: the city data. The world builder rolled the dice for each kerb car on its own and never looked whether one stood there already. Three pairs in Los Angeles were placed in or on each other (0.03 m, 0.5 m and 2.2 m from middle to middle; Brooklyn had none). One pair stands 53 m west of the crossing of the test: a van on top of a sedan. Two bodies stuck in each other never come to rest, so the pair crept about 6 m in the minutes of the earlier scenes (5.4 m along the kerb, 2.6 m sideways into the lane). S9 then put an arriving car right onto it (13199 contact frames) or shortly before it (23). That is why it took several earlier scenes: it needed their time. A player who stays in that street gets the same pile in the lane. Why the suite was green before the merge was not measured.
**Fix (game, not test).**
- `build_world_la.gd`: the later car moves along its kerb in steps of 7.5 m until the place is free. The dice stay the same: a rebuild changes these three positions and nothing else (all 16 cells and the world scene compared without the random ids). Only `Cell_0_1`, `Cell_3_1` and `LA_EastHollow.json` are committed. Still 96 kerb cars.
- `world_streamer.gd`: a kerb spot stays empty while a car stands on it. Before, a car the player took and left on its spot got a second one inside it as soon as the cell came back.

**Tests.** test_world has two new checks (no two kerb cars inside each other; a car left on its kerb stays alone). On the old data and with `UW_WORLD_SABOTAGE=stack` both are red (30/2), on the new data the mode gives 31/1. test_stream_budget expected the second car in the place of the kept one; it now expects exactly one car less in that cell, and is red with `stack` too.
**One city per file.** test_traffic_manners plays Los Angeles, test_traffic_manners_ny Brooklyn; `UW_MANNERS_CITY` still chooses by hand.

| Run on the final state | Result |
|---|---|
| test_traffic_manners (LA, all scenes) | 65/0, 226 s |
| test_traffic_manners_ny (all scenes) | 65/0, 200 s |
| box, S9 | 4 red |
| push, S1,S7 | 5 red |
| test_world / with `stack` | 32/0 / 31/1 |
| test_stream_budget / with `stack` | 12/0 / 11/1 |
| test_street_encounters, test_street_life, test_traffic_jam, test_world_systems, test_world_ny, test_world_collision | 28, 16, 6, 21, 40, 7, all green |

The two long runs shared the machine with one other suite each.

## Evidence (not in the repo)
`/tmp/claude-0/wtlogs/traffic/evidence/`: `sheet.jpg` (top-down plots, left before, right now: S1, S2, S9), `queue.jpg` (three frames of the queue behind the van Downtown, software renderer). The frames show the first car waiting, swinging out and gone. The queue is small in the picture, and a street light far down the road blows out into a white disc with a black core; that is not from this work.

## Open
- **A car is flung about, seen in 2 of about 45 LA runs of S1:** a car at the crosswalk in front of the first crossing suddenly spins and slides several metres within a second, once out of the map. It stood or had just moved off at the time. The cause was not found; the vehicle physics (`vehicle.gd`) belong to T-VEH-09. Whether the old build did it too was not checked. S1 reports such a car (more than 3 rad/s), leaves it out of the sidewalk check, and stays green with at most one car lost that way.
- Not played by a human and not seen on a real GPU. The cost per frame of the new look-ahead was not measured (each driver looks every 4th physics frame).
- With the player pressing against it on full gas, the other car is pushed along (contact is his own doing). He gets on 25 m in 5 s.
- When a street behind a crossing is shut, drivers leave for another street after 5 s; behind a stopped car there may then be fewer cars than expected.
- test_garage_jobs is red on the merged state (18/1, "walk blocked at (91.3, 0.2, 231.5) to (91.8, 0.2, 264.0), stage=tools"). It fails the same way with the city data and streamer of `1809e6fc`; not caused by the kerb cars and not touched here.
- Story and job cars (`road_driver.gd`) still use their own driver; not changed.
- The crowd of passers-by at the kerb (F-2-8, F-3-9) is not part of this.
