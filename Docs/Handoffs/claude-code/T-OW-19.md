# T-OW-19 – walk-in shops with things to find (LA) · PARTIAL

Names, prices and texts are **PROPOSED / DRAFT** (owner review). Status of the art: WIP, no independent review, no real GPU.

## What changed
- Three building types are open in Los Angeles: liquor store, cleaners (`ShopStucco`), garage. Shells from `props/buildings.py`, furniture from `props/interiors.py`, placed by `build_world_la.gd`.
- `Scripts/world/interior_system.gd` + `Data/World/interiors.json`: a shop is furnished when Jason comes near and cleared behind him. Clerk, food (heals), till, safe, hold-up with alarm, medkits, ammo.
- 24 cassettes are hidden in the city, saved in the campaign slot. Loot refills only after a while.
- `city_occlusion.gd`: a building one can walk into has no occluder, otherwise the room disappears from inside.
- `build_level_calloway.gd`: two shutters on M01 doorways, so the mission block stays closed where nothing is behind it.

## Evidence
- `test_interiors.gd` 51 checks PASS. Sabotage `UW_INTERIOR_SABOTAGE=nostream|free|noalarm|regrow` fails with 5, 3, 1, 1 FAIL.
- `test_city_occlusion.gd` was red after the change; its rule "all shells are closed" now leaves out walk-in types and demands that they have no occluder. PASS.
- Forward+ capture on lavapipe (software renderer), looked at by the author only.

## Open
- Brooklyn (bodega, bar) has no open buildings yet. Homes and offices stay closed.
- The clerk does not greet (line exists, not used). His face does not move.
