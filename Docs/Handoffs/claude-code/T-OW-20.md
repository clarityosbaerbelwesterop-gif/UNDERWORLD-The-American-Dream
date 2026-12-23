# T-OW-20 – people in the cars, cars that can be shot · PARTIAL

- Every car in traffic was empty. Now each has a driver, three in ten a passenger, cruisers two officers, the van of Rosa's jobs and the cars of the title screen a driver. They are the pedestrians of the street (same bodies, same colours), posed once with the driving clip and skinned to one static mesh of about 4,600 triangles, drawn up to 42 m (`Scripts/world/car_crew.gd`). The mesh is built on demand, no file added.
- Taking a car puts the very same person on the street, who runs; that is one star. A round through the window kills the driver (two stars) and the car rolls out.
- **Bug found:** the player's rounds never damaged a car. `weapon.gd` now calls `Vehicle.apply_hit_damage`.
- New `Scripts/vehicle/car_fire.gd`: smoke below half, fire below a quarter, shot to pieces four seconds until the blast (260 damage at the centre, 7 m), then a black shell that is cleared away out of sight. A car wrecked by driving only stops, so missions cannot blow up on the player.

## Evidence
- `test_car_crew` with real rounds in the real city. Sabotage: `UW_CREW_SABOTAGE=empty` and `=bulletproof` FAIL.
- Pictures: `capture_car_crew.gd`, Forward+ on lavapipe (CPU).

## Open
- Occupants do not move (no steering hands). Shot glass does not break. No sound of its own for the blast. No real graphics card.
