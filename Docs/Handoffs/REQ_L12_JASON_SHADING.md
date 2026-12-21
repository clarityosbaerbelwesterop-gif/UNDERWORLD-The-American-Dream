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

---

## Original request (13 December, before the L12 changes)

**An:** L12 (Jason-Art), über die Regie
**Von:** Claude Code (GPU-Abnahme C1)
**Datum:** 2026-12-13
**Priorität:** P2. Kein Blocker, aber sichtbar auf jedem Spielerkamera-Bild.

## Befund
Quellen:
- `Tests/tools/capture_gpu_acceptance.gd`, Bilder `01` (Tag), `02` (Zielen, Nahansicht Rücken/Hände) und `05` (Nacht/Regen).
- Renderer: forward_plus-lavapipe. Das ist die CPU, aber derselbe Shader-Pfad wie auf einer GPU.
- Stand: Jason-Asset aus team-1 43a8ab9.

1. **Jacke:** Die Oberfläche wirkt wie Teppich oder Krokodilleder, mit starkem, grobem Rauschen über die ganze Jacke. Vermutung: Normal-Map-Stärke zu hoch oder falsche Kachelung. Eine Bomberjacke liest sich so nicht als Stoff.
2. **Haare:** Am Hinterkopf laufen deutliche parallele Streifen (Banding oder Moiré). Vermutung: Haarkarten-Alpha oder Anisotropie ohne Mipmaps / mit falschem Filter.
3. **Kragen:** Am Nacken sitzt ein schwarzer, rechteckiger Block zwischen Hals und Jacke. Er sieht aus wie fehlende Geometrie oder eine falsch zugewiesene Materialzone.

## Bitte
- Normal-Map-Stärke und Kachelung der Jacke prüfen; Ziel: Stoff, kein Teppich.
- Haarkarten mit Mipmaps und Alpha-to-Coverage oder Alpha-Hash prüfen.
- Kragen-Zone prüfen.
- Danach bitte ein Bild von `capture_gpu_acceptance.gd` Shot 02 in den Lane-Bericht legen.
