# T-VEH-09 – Cars are not thrown, small bumps cost nothing, damage can be read

Status: **ready for independent review**. Headless evidence and software-renderer pictures only; not verified on a real GPU, not played by a human.
Live findings: F-1-13, F-1-19, F-2-1, F-2-5, F-3-2, F-3-5, F-4-2 (car side only, see "Needs other owners").

## What the player gets
- A passer-by or Jason standing against a car can no longer move, throw or stop it. A moving car pushes people aside; from 18 km/h it
  hurts them when Jason drives (50 km/h kills). They are still solid for people on foot.
- Parking bumps and any contact below 25 km/h cost nothing. One crash never takes more than 35 % of a full car.
- Damage shows: below 60 % light smoke, below 40 % dark smoke with 60 % engine force and misfires, below 25 % the engine burns and eats the
  rest in about 12 s, then the car is dead and blows up 4 s later. Crashes and bullets take the same road.
- On fire, dead or blocked is one line above the driving controls. A dead car shows no driving controls any more, only "Get out", and is not
  offered for getting in again.
- Under gas against a pole the engine strains, the tyres squeal and the line says that something blocks the car.
- Bins, barrels, lawn chairs, grills, newspaper boxes, tyre piles, picnic tables and bushes give way to a car. Hydrants, meters, poles,
  fences, dumpsters and air conditioners stay solid.

## Cause and proof
The people are kinematic bodies: for the solver they have infinite mass, and one pressed into the car jumps out of it. Measured in the Los
Angeles street with the real sedan, hardest speed change of one tick, before -> after (`max_dv`, probe logs of 2026-12-24):

| Situation | played logic | now |
|---|---|---|
| nose at a pole, reverse, nobody there | 3.1 m/s | 3.1 m/s (braking contact with the pole) |
| the same with passers-by at its side | **8.4 / 10.5 / 11.3 m/s**, spin 3.1 rad/s, 210 to 330 of 1000 health | 3.1 m/s, no damage |
| traffic car creeping in at 1.5 m/s, Jason behind | **13.9 m/s**, spin 8.1 rad/s, 438 health | 0.7 m/s, no damage |
| driving into a person at 12 / 20 m/s | stopped dead, 626 / 1000 health (car destroyed) | 0.17 m/s, no damage |
| person walking against a standing car, getting in and out | 0.0 m/s | 0.0 m/s |
| car set 0.5 m deep into a wall and a pole | 4.4 m/s, 111 health | still pushed out, costs nothing |

Full gas from a standstill against small street things: chair, bin, barrel, grill, bush, tyres, table, newspaper box stopped 1.4 t after
0.0 to 0.6 m; now the car has gone 17.6 m after 3 s, as on an empty road.

Fix: `Vehicle.BODY_MASK` is World | Vehicles; `vehicle_people.gd` deals with whoever is touched. Damage (`vehicle_damage.gd`) comes from the
closing speed along the normal of reported contacts, not from "the speed changed". There is no velocity clamp; `VehicleDamage.jolts` only counts
speed jumps no contact explains, and the suite wants 0.

Health lost at a wall (of 1000): 11, 18, 24 km/h 0; 36 km/h 63; 50 km/h 163; 72 km/h 313; 108 km/h 350. The same crash at 30 / 60 / 120
ticks: 212.7 / 212.9 / 212.9. Two cars head-on at 65 km/h: 264 each. 14 parking bumps at 12 to 17 km/h: 0.

A car without input stays within 2 mm for 15 s with three people against it; rolling at 3 m/s it stops after 6.5 s and stays. (From 8 m/s it
coasts for more than 8 s. That is roll-out, T-VEH-08.)

## Tests
`GodotProject/Tests/test_vehicle_damage.gd`: 47 checks, 0 fail (plain floor, then the real streets with real input actions). Negative controls
`UW_VEHDMG_SABOTAGE`, debug builds only:

| mode | restores | FAIL |
|---|---|---|
| `raw` | damage from any speed jump, as played | 12 |
| `shove` | people push cars (hardest jump 31 m/s, spin 9 rad/s, car pushed 4.7 m without input) | 8 |
| `silent` | no smoke, fire, weak engine or line | 13 |
| `solid` | street furniture is built into the ground | 1 (all eight kinds listed in it) |
| `wreck` | a dead car can be entered again | 1 |

Picture tool: `Tests/tools/capture_vehicle_damage.gd` (`UW_SHOTS=light,dark,fire,shell,props`).

Pictures (software renderer lavapipe, plain floor, `Tests/tools/capture_damage_stages.gd`): light grey wisps, thick dark smoke, flames with light on
the ground and the black burning shell are clearly different from behind the car. The version in the Los Angeles street with the HUD could
not be rendered: the machine ran out of memory twice. So the warning line, the light smoke against a bright street and the knocked over bins have
not been seen in a picture.

Neighbours, each once on the final code, all 0 fail (checks): test_vehicle 148, vehicle_kerb 10, vehicle_fleet 61, vehicle_greenhouse 37, car_crew 21,
car_radio 14, ai 109, world_systems 21, traffic_jam 6, respawn 18, story_world 52, mission 126, aircraft 8, control_hints 15, audio 50,
street_encounters 28, garage_jobs 84, enter_exit 36, pad_use 24, bank_escape 33, races_and_rosa 44, hud_scale 53. The full gate was not run here.

## For other owners
- **T-MIS-10**: the checkpoint writes `mission_car.health` back. If it was saved burning (below 25 %) the retry starts in a burning car: use
  `car.repair(maxf(saved_share, 0.7))` or similar. Available on the car: `is_wrecked()`, `condition()`, signals `condition_changed(stage)`,
  `wrecked`, `held_changed(held)`, `repair(share)`.
- **T-MIS-09 / T-MIS-10**: a crate loaded in a dead car that is not the `mission_car` (F-4-2 / F-4-3 soft lock) still needs a rule: unload it or fail.
  Not changed here.
- **T-MIS-09 merge**: `control_hints.gd` got a branch before the driving rows, `_car_changed` and signal connections; the rest of it is theirs.

## Shared files touched
`vehicle.gd` (mask, damage and stage functions, `get_enter_distance`, `_update_audio`), `vehicle_data.gd` (crash numbers), `npc_controller.gd`
(a body does not collide with cars), `audio_director.gd` (squeal while held), `control_hints.gd`, `build_audio.py` + `audio.json` (light crash
sound from 1.5 m/s instead of 3).

## Texts (DRAFT for the owner)
"Engine on fire: get out!" / "Motor brennt: raus aus dem Wagen!"; "Engine dead: this car is finished." / "Motor tot: Der Wagen fährt nicht
mehr."; "Something is blocking the car." / "Etwas blockiert den Wagen."

## Open
- No dents: the body does not deform and glass does not break in a crash. Smoke, fire, sound and the line carry the message.
- A knocked over bin stands again when its cell is streamed in the next time.
- People who are hit slide aside; there is no stumble animation, and only Jason's driving hurts them.
- The New York cells were not searched for small solid things.

## Repair round on the merged state, 2026-12-25
**What the player gets**
- The customer's pickup in "Second Shift 2/3" no longer blows up 4 s after a scratch. Only a dead car (0 health) has a fuse.
- He no longer sticks for good at a toolbox, an ammo box, a medkit or a pallet: whatever is lower than a step (0.35 m) he runs over.
- What a car knocks away stays on this side of a wall when the car crushes it against that wall.

**Causes**
- `CarFire._show()` lit the fuse for every `is_wrecked()` car; the pickup is that by design (`wreck_health_fraction` 0.24). Now stage DEAD only.
  The garage job, the collected car, the race start and the breakdown helper mend cars with `Vehicle.repair()`.
- `PlayerController._try_step_up` looked for the top of an obstacle with one ray 6 cm behind the contact point. At a corner or a board edge
  the ray went past it, so no step. In the garage job it was the toolbox he is sent to fetch (91, 232). The fault is older than b2eaa57c: there he
  hit the same box at x 91.48 and slid round it; today he comes 20 cm further west and stood still for 25 s. What moved his line by that much was not traced.
  Now it looks into the obstacle, beside that point too, and sets the whole body down if something beside it is higher.
- A lawn chair crushed at 99 km/h against a wall 0.3 m thick lay 10 m behind it. `LooseProps.Thing` watches its own middle.

**The rule for street things** (`test_kit_colliders`): people and bullets are stopped. A car at 95 km/h
- knocks away, without health lost and with at most 5 % of its speed (keys, newspaper box): lawn chair, trash can, barrel, grill, newspaper box, tyre pile, picnic table, bush
  (a bush only lets the car through);
- is stopped dead, -350 of 1000 health: hydrant, parking meter, power pole, street light, traffic light, street sign, sign pole, dumpster, air
  conditioner, phone booth, bus stop, palm tree, basketball hoop, chain-link fence, wood fence, clothesline, raised bed, shed, container
  (closed and open), workbench.
A new piece in `Assets/Environment/LA` that nobody has put into a list makes the suite fail.
The old check "newspaper box stops the sedan at 95 km/h" is gone on purpose; the wall behind the box stops the sedan now.

**Sabotage** (FAIL count): test_kit_colliders 70 checks: `UW_KITCOL_SABOTAGE=ghost` 39, `=wall` 12, `UW_VEHDMG_SABOTAGE=solid` 17, `=through` 1,
`UW_STEP_SABOTAGE=corner` 1. test_vehicle_damage 50 checks: `raw` 12, `shove` 6, `silent` 15, `solid` 1, `wreck` 1, `design` 1.
test_garage_jobs 86 checks: `UW_STEP_SABOTAGE=corner` 1, `UW_VEHDMG_SABOTAGE=design` 1, `UW_GARAGE_SABOTAGE=repair` 1, `=stock` 2.

**Open**
- A thing that was knocked over is on no layer: people walk through it and bullets pass. It should become solid for people once it lies still.
- Street signs, parking meters and a clothesline stop a car like a wall. Real ones bend; that needs an owner decision and a bent model.
- No pictures were taken in this round; headless only, not seen on a real GPU, not played by a human.
