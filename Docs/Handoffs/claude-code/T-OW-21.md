# T-OW-21 – yards behind the houses · PARTIAL

- Every block of both cities has a yard. `Scripts/tools/yard_sets.gd` holds nine scenes (pool, cookout, garden, laundry, basketball hoop, tyres, sitting corner, containers, pallets) and which district gets which. `build_world_la.gd` places them with its own random numbers, so nothing else in the cities moved.
- 13 props in `props/yard.py`, own geometry and own pictures. `SM_LA_Container` replaces a plain box; `SM_LA_ContainerOpen` stands open and hides something inside.
- Pool walls and floor are glazed mosaic from the generator (`own_mosaic`).
- 191 finds in Los Angeles, 192 in Brooklyn. A flood fill from the pavement drops every find nobody can walk to. Mission places stay free.
- A neighbour stands at the grill while the player is near and hands out a hot dog (+35 health). Finds do not restock at once. Runtime: `interior_system.gd` (a yard is a site without a shell).
- Checks: `test_yards` 16 PASS; `UW_YARD_SABOTAGE=1` FAIL (2), `UW_INTERIOR_SABOTAGE=nostream` FAIL (1), `=free` FAIL (2). `test_world_collision` PASS after 13 props got colliders that match what is drawn (first run: 373 + 1,752 wrong rays, now 2 + 2, limit 2).
- Pictures: `Tests/tools/capture_yards.gd`, Forward+ on lavapipe (CPU).
- PROPOSED, owner review: the neighbours' lines (`barks.json`, `cook_serves`), container numbers.
- Open: no independent art review; no frame rate on a real graphics card.
- An old working copy needs `--import` twice when a picture becomes shared between models; fresh checkouts do not.
- Found on the way: racers swerved into cars parked at the kerb (`road_driver.gd`, their side step now ends 2.1 m from the middle). `test_races_and_rosa` 44 PASS, 3 FAIL before.
