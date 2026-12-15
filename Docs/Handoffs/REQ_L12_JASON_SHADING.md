# REQ_L12_JASON_SHADING — Jason jacket shading ("jacket like carpet")

**Status:** open (fix implemented in code, REQ document created this round)
**Lane:** L12 (Jason art)
**Related:** `Docs/Handoffs/T-LOOK-OWN-TEXTURES.md` §4 (Ownership split, Team-1 L12 scope)

## Problem

Jason's bomber jacket read as carpet pile: the nylon bomber material used a strong normal/grain pattern that looked like thick carpet rather than smooth, subtly brushed bomber nylon. The jacket shading needed to be flattened to a fine brushed detail so the jacket reads as nylon, not carpet.

## Fix (implemented in code)

`Tools/underworld_pipeline/characters/procedural_assets.py`, `FABRIC_PRESETS["bomber_nylon"]`:

- `family`: `"brushed"` (was a denser weave/knit that read as carpet pile)
- `grain`: `0.30` (was `0.45` — normal map too strong, caused carpet-pile read)
- Comment added documenting the carpet-pile → brushed nylon rationale

`Config/Characters/SK_Jason.json`, `outfit.jacket`:

- `normal_strength`: `0.95` (was `1.15` — reduced jacket normal strength so the weave doesn't dominate)

The `build_garment_material` compositor in
`Tools/underworld_pipeline/characters/pbr_textures.py` already uses `PROC.fabric_maps`
(ph_id = `PROC.FABRIC_PRESETS` key, not a Poly Haven asset) per T-LOOK-OWN-TEXTURES §4,
so no Poly Haven micro-textures are used for Jason's clothing.

## Files touched

- `Tools/underworld_pipeline/characters/procedural_assets.py` (FABRIC_PRESETS bomber_nylon)
- `Config/Characters/SK_Jason.json` (outfit.jacket normal_strength)
- `Tools/underworld_pipeline/characters/pbr_textures.py` (build_garment_material uses PROC.fabric_maps — already converted, no PH micro-textures)

## Verification

Gate `uwp export --profile gate` must PASS on the next export (regenerates Jason
`.glb`/`.blend`/manifest/validation with the brushed jacket material). LOD audit
(`res://Tests/tools/audit_lods.gd`) must end "0 of N", exit 0. Lane tests
`test_player_controller.gd`, `test_weapon.gd`, `test_mission.gd`, `test_fence_vault.gd`
must be green.
