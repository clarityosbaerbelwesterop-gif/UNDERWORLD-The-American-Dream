# T-LOOK-08 – Jason dressed from real garments, new head

**State (2026-12-22):** shipped in `SK_Jason.glb`; full `RUN_ALL` still outstanding (see journal).

| | before | now |
|---|---|---|
| Triangles (LOD0) | 38,446 | 39,521 (budget 40,000) |
| Clothes | generated shells | MakeHuman boots, jeans, tee (`wardrobe.py`), own leather bomber (`build_bomber.py`) |
| Head | procedural skin, hair cap | CC0 photo skin regraded to the concept, painted hairs, 857 hair + 634 beard cards, own eye map (`head_groom.py`) |
| Hair LODs | edge collapse (splinters, dropped) | every n-th card kept and widened (`generate.thin_cards`) |

- Spec: `Config/Characters/SK_Jason.json` (`wardrobe`, `skin.photo`, `hair`, `eyes.iris_rgb`). Specs without these keys build exactly as before.
- Sources: `fetch_sources.py --groups characters,wardrobe,mocap`; licences in `Docs/ASSET_LICENSES.md`. **CC-BY credit (Mindfront) must be shown in the game credits: open, T-UI-05.**
- Test: `Tools/underworld_pipeline/tests/test_wardrobe.py`, sabotage `UW_WARDROBE_SABOTAGE=winding|skin|licence|labels`.
- Captures: `GodotProject/Tests/tools/capture_characters.gd` (Forward+, lavapipe software renderer, no real GPU).

**Known limits**
- `SILHOUETTE_MATCH` is reported as below its threshold: mean IoU 0.611 (before 0.613), proportion delta 0.088 (before 0.077, limit 0.08): the wider trouser legs touch in the front view at calf height.
- The walk clip is now informed by the CC0 mocap file (the previous build machine did not have it); foot sliding 0.34 cm.
- At a full run the raised thigh slightly cuts into the jacket's hem. Independent art review (≥ 4/5) not done.
