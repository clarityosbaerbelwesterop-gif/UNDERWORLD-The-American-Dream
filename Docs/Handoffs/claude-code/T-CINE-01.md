# T-CINE-01 - a filmed talk has a clear stage

Branch `wt-voice`, from `fb266776`. Live findings F-1-3, F-1-15, F-1-16, F-2-7, F-2-9 and two of our own review.

## What the player gets
- Nobody walks through a talk or stands in a close-up. Passers-by leave the mark when he comes within 30 m; traffic waits in
  front of the stage while a talk is filmed; the street keeps quiet.
- Whoever speaks shows his face. The lens takes the next free place of a small set and never films the other one instead.
- A speaker who is off his mark, or Jason standing too far away or behind something, is brought to the mark in the frame of
  the cut. A talk does not start behind the black after Retry, nor while the street he stands in is still loading.
- The car he sits in brakes for a film moment and is his again afterwards, also when he cuts the film.
- Arrival needs Sam's car. On foot the objective says "Take the car Sam left for you." (existing text) and the marker leads there.

## Cause
- `PedestrianSystem`, `TrafficSystem` and the walkers knew no scene. The sidewalk loop runs through Sam's mark (z 174.8, Sam 175.6).
- `DialogueDirector` tested only walls, and fell back to filming the other person's face, which is the speaker's back.
- The first line was sent before the picture was there: `_advance` plays the lines, the camera came later, after Retry behind the black.

## How it works
- `Scripts/world/talk_stage.gd`: hull of the two heads, the places of the lens and 2 m behind each head, plus 1.3 m.
  Walkers inside go to the nearest free edge, walkers outside wait. Drivers stop in front of it, those already on it drive off.
- `MissionManager.line_gate` / `waiting` / `say_now()`: lines and clock of a talk wait for its picture (at most 4 s for people on
  the stage, 6 s for loading streets). Failure checks go on meanwhile.
- Whoever has found no way out in 4 s stands beside the stage from the cut on. At the start of a film moment everybody on its
  stage is moved like that, in the frame of the cut; there is no waiting because enemies are already awake.

## Red before (test_talk_stage on the code of fb266776): 29 of 107 checks
Sam's talk: a passer-by in the picture for 450 of 453 ticks and in front of a face for 150. Dre 341 / 72, Crew_A 278 / 96,
Whitlock 420 / 211. (Six of the 29 were films my first test version could not start.)

## Cars the story parks
| car | was | now |
|---|---|---|
| M07 Car_Brick | against the traffic | turned round |
| M08 Car_Supplies | against the traffic | turned round |
| M09 Armored | x 184, 1 m in the lane | x 186.5, at the kerb |
| M09 Car_Getaway | x 168: in the middle of the junction | x 179.5, at the kerb behind the truck |
| M11 Car_Shipment, M13 Car_Gold | against the traffic | turned round |

Sam's car (F-1-15) was moved from x -242 to -235 before this task (T-OW-23); it is legal: kerb, 14.6 m from the junction centre.

## Sabotage (`UW_STAGE_SABOTAGE`)
open, back, loose, curtain, mark, foot: each makes test_talk_stage fail. Failed checks: open 4, back 1, loose 4, curtain 2, mark 1, foot 3.

## Changed tests (rule changed on purpose)
- `test_mission_checkpoints`: a talk is looked for once the black has lifted (up to 6 s), Arrival is finished in Sam's car.
- `test_car_held`: the cut talk is left first, then he gets back in and drives.
- `Tests/tools/ny_m06_walk.gd`: the walker went straight down the road and pushed against a car waiting at the junction. With talks
  starting 1-2 s later this happened in 4 of 9 runs of `test_ny_m06_restart` (0 of 3 on fb266776). He now steps round a car, only a
  car; walls and props still stop him and the checks are the same. 8 of 8 runs pass, he met a car in 5.

## Open
- No human played it and no real GPU showed it. A pipe or sign without collision is still invisible to the lens test.
- In a car the talk stays one two-shot; faces behind the windscreen are not checked.
- The wide shot of Sam's talk still depends on where Jason stands; a loading dock may fill part of it.
- The end of Arrival has no picture and no line of its own. That needs a story decision.
- The old objective text (F-2-9) was already cleared at fb266776 (`NYManager._finish_mission`); the suite now checks it.
