# T-LOOK-09 – own surface maps for the LA kit · PARTIAL

## Why
Most metal, wood and concrete of the kit came from colour scans that were multiplied by a tint in the wrong colour space (see `props/albedo.py`). Result: near-black lamp posts, benches, roof units, poles, bus stops. This also breaks `T-LOOK-OWN-TEXTURES` (own maps for world surfaces).

## What changed
- `props/own_surfaces.py`: tiling generators (steel, galvanised, paint, planks, worn planks, corrugated sheet, plywood, cast concrete, rubber, leather, plaster, veneer, powder coat). Base colours are the wanted colours, not multipliers.
- `kit.py`, `build_la_kit.py`, `build_la_kit_missing.py` use them. Clay roof tiles keep the scan's relief but lose its orange.
- About 45 props and buildings rebuilt and exported. Outer dimensions are unchanged.
- **Collision:** T-QA-27 had written exact colliders only into the `.blend` files, so a rebuild lost them (`test_world_collision` red: 8 walk-through, 906 invisible-wall rays). They are now part of the generator (`Prop.col_exact()`).

## Evidence
- `uwp export --profile gate` PASS for every rebuilt asset.
- `test_own_surfaces.py`: maps tile, show the colour they are given, none of 235 checked kit materials is black. Sabotage `UW_SURFACE_SABOTAGE=linear` fails. Both run in `run_tests.sh`.

## Open
- Independent art review, real GPU. Status WIP.
- Fabric scan `hessian_380` (canvas) is still a scan.
