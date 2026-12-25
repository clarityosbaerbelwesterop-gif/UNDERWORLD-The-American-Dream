# T-OW-23 - traffic keeps its distance, gives room, and does not lock a crossing

Branch `wt-traffic`, base `ae6fdb86`. Status: work in progress until the last section says otherwise. Not judged on a real GPU, not played by a human.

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
S1 van in the lane 90 s, S2 van across both lanes, S3/S3b backing out of a queue (with and without room behind), S4 traffic with the player at the kerb, S5 twelve cars at a crossing, S6 van in the lane right behind a crossing, S7 nose to nose, S8/S8b empty car in the lane, S9 exit shut, S9b dead car in the crossing.

@@NUMBERS@@
