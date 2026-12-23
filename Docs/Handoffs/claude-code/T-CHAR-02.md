# T-CHAR-02 - real clothes, skin and hair for everybody else (2026-12-23)

Owner directive 2026-12-22: MakeHuman for Jason **and** the NPCs. Scope: 24 NPCs + 2 bosses (18+2 rebuilt, 6 new civilians).

## What changed
- `Config/Characters/SK_*.json`: garments, skin, hair, face morphs per person. Gang colours, heights and builds of existing people unchanged.
- `characters/head_groom.py`: `groom` block (scalp, beard, hairline), modelled MakeHuman hairstyles next to the strand cards, skin tone taken only from skin (`grade_from: "skin"`).
- `characters/wardrobe.py`: `clean_mesh` (no edges with > 2 faces after the reduction), mirrored UVs for suits, `tuck_rounds`.
- New civilians: Office_M, Hoodie_M, Sweater_F, Senior_M, Blazer_F, Tank_M.
- `Scripts/world/ped_looks.gd` + `Data/World/ped_looks.json`: 9 bodies x clothing tints = **143 looks**; tinted materials are shared, no extra texture; nobody returns within 12 people.
- `Data/credits_characters.json`: author/licence of every garment and hairstyle, source for the credits page (CC-BY needs it). `Docs/ASSET_LICENSES.md` has the same rows.
- `Tests/test_ped_repath.gd`: samples a revision while at least 7 walkers are mid-leg (it failed at random, also without this change; the requirement itself is unchanged).

## Evidence
- `uwp export --profile gate`: 26 of 26 PASS, 17,997 to 24,857 triangles (budget 25,000; bosses 30,000).
- `test_ped_looks.gd` PASS; `UW_PEDLOOKS_SABOTAGE=clones|repeat` fail as intended. `test_wardrobe.py` PASS, 5 sabotage modes fail (new: `credits`).
- 15 gameplay suites around people, streets and missions PASS; `run_tests.sh`: one failure (six new civilians missing in `catalog.json`), fixed, that step re-run PASS. **No full gate yet.**
- Engine capture (Forward+, lavapipe software renderer) of the nine civilians looked at by the author only.

## Open
- No independent art review, no real GPU: status stays WIP, not production-ready.
- Collar edge of `Civ_Kit` (polo) and `Civ_Hoodie_M` is ragged at portrait distance.
- Faces do not move when people talk; police have no badge or duty belt.
