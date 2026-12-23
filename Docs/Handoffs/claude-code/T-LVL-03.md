# T-LVL-03 / T-LOOK-11 – garage of Dead Drop, ground between the houses · PARTIAL

## Garage
- The shell always had its own room (9.4 x 11.4 m, workbench, rack, tyres, sign over the bay). Grey walls and boxes of the first blockout stood inside and in front of it. They are now built only when the kit is missing (`_greybox_garage`).
- `_dress_garage`: red Muscle, oil drums on pallets, pallet stack with toolbox, two columns with steel guards, three lamps, real dumpster. Every cover keeps a simple collision box, drawn by models (`_dressed_box`). Same six cover names. The package stands on the workbench.
- **B-LVL-06 solved:** the second gunman of wave 2 stood on the garage roof above the door, unseen from inside, and the fight stopped there. He now stands on the roof across the lane and is in view from 20 of 24 places in the front of the garage. The input-only run finishes with seeds 1, 2, 3 and 4 (before: only 2).

## Ground
- `lot_ground.gdshader`: slabs, seams with weeds, cracks, oil, or grass and soil; one per district in both cities, for the outskirts and for the Dead Drop block. Average colour as before. Wet in the rain and simpler on low quality through `StreetSurfaces`.
- Brooklyn's cells were rebuilt with the current generator: bus stops 1.45 m off the kerb and a few more yard pieces, as Los Angeles already had. No house moved.

## Evidence
- `test_lot_ground` 11, sabotage `UW_SURFACE_SABOTAGE=1` FAIL (2). `test_level` 32, `test_mission` 126, `test_playthrough` with four seeds.
- Pictures: `capture_garage_m01.gd` (before/after), `capture_ground.gd`, Forward+ on lavapipe (CPU).

## Open
- Yards are large and rather empty; villas in Crestmont look too stained. No real graphics card, no independent art review.
