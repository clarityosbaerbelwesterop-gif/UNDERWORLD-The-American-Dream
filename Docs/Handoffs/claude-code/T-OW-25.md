# T-OW-25: police that arrests before it shoots, patrol cars that drive like cars

Live findings F-4-4, F-1-18, F-1-17 (`live_qa_2026-12-24/README.md`) and the stuck patrol cars from T-MIS-10.
Headless only. No human has played it, no real GPU, no pictures.

## What the player gets
| Stars | Police |
|---|---|
| 1 and 2 | They come, get out (officers from their car 9.5 m behind a standing car, 22 m from a man on foot), say "Police! Hands where I can see them!", the screen says to stand still, they walk up. Slow (< 2.5 m/s) with an officer within 2.2 m (of him, or of a door of his car) for 1.6 s = BUSTED. |
| 1 and 2, threat | They fire while he is one: 5 s after a shot or a hurt officer, 2 s after aiming at one (40 m, about 23 degrees) or running (> 3 m/s) with a gun in his hand. |
| 3 and more | They fire at sight, as before. |

- Hurting an officer is at least two stars (the crime was in the table, nobody reported it). New crime `fled_by_car`: more
  than 5 m/s for 1.5 s, less than 40 m from officers who had got out for him: two stars.
- In a story mission an arrest fails the mission ("You were arrested."); Retry goes on from the checkpoint without stars and
  without officers. No bail. No arrest while a talk is filmed. Outside a mission BUSTED is unchanged.
- Patrol cars: `PatrolDriver` on a call (round corners, round obstacles, backs out of walls, never stops in a crossing);
  without a call they are ordinary traffic (`TrafficSystem.adopt`) and follow its rules. A car whose officers are out does
  not move: they walk back first (at most 9 s). Officers dead: the car stays, a new one comes after 15 s at the earliest.

## Causes
- F-4-4: `RespawnSystem` returned at once while a story mission ran, so nobody told the officers to arrest.
- F-1-18: `_drive_cruiser` knew only a suspect on foot; at a car it drove on into it for ever, and officers never got out.
- F-1-17: at zero stars the car was held on the brakes wherever it was.
- Stuck cars: aimed at the middle of the next crossing at 8 m/s, cut the corner, had no reverse. `route_to` also named the same
  crossing twice when both ends lay near it: the car drove back to the crossing behind it.

## Numbers (test_police_ladder, unfixed fb266776 -> now)
| | before | now |
|---|---|---|
| story mission, standing still | first shot 0.9 s after the officer got out, 34 shots in 15 s | no shot, arrested after 5-6 s |
| on foot, no mission | no shot, but no arrest within 15 s | arrested after 3-6 s |
| in a standing car | pushed 19 m, nobody got out | 0.00 m, officer out after 1.0 s, arrested after 5 s |
| nose at a wall (3 places) | never got away (14 s) | 12 m away and driving after 7.6 / 5.9 / 6.0 s |
| chase over, car in a crossing | stands there | none stands in one after 10 s |

The unfixed run did not kill him in the story part (the shots missed or hit things). With `UW_WANTED_SABOTAGE=shoot` he dies.
Negative controls `UW_WANTED_SABOTAGE` -> FAIL: shoot 4, no_story 2, passive 2, no_car 2, push 4, wedge 3, box 4.
Added after the full test on 20d07d4e went red in `test_car_takeover` (`473316f2`): the arrest clock ran while he was still getting into a car, so he was caught with one leg in the door.
It now starts at the wheel. Negative control `grab`: red. The mode `box` is the crossing that a patrol car blocks after a chase.
Old ones still fail: `1` 3, `spawn` 2, `UW_RESPAWN_SABOTAGE=1` 13. `test_bank_escape` passes on both legs without a change.

## Open
- The queue behind Sam's car (first half of F-1-17) was not looked at; only the patrol car across the crossing is fixed.
- Cars already in the crossing when a chase ends drive out as traffic does; a crossing that is jammed all round was not tested.
- The officer aims his pistol while he arrests; there is no handcuff animation.
- No escalation for running away on foot at one star: they run after him.
