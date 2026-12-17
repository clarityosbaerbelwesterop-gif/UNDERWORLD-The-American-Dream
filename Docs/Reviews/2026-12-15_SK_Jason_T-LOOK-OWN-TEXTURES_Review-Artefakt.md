# Review-Artefakt — SK_Jason / T-LOOK-OWN-TEXTURES §4 (Lane L12)

- **Datum:** 2026-12-15 19:34 (Europe/Berlin, MEZ)
- **Branch:** `agents/lane-12-jason-art` (Worktree `/opt/uw/lanes/l12`)
- **HEAD:** `d8bafb0` — enthält Runde 105 `f6b7fd2` (T-LOOK-OWN-TEXTURES §4 Code) + frische Gate-Export-Assets (Autosave)
- **Basis (Regie Iteration 31):** `origin/agents/team-1` @ `49a4fbd` (enthält nur Runden ≤ 91)
- **Ahead von team-1:** 6 Commits, linear, kein Rebase/Force: `27f4ec9`, `260bc5f`, `71be0f8`, `539e07b`, `f6b7fd2`, `d8bafb0`
- **Artefakt-Typ:** own-texture Nachweis + `uwp export --profile gate` + 4 Lane-Tests
- **Review-fähig:** Ja (merge-tree erhalten, Working Tree sauber)

---

## 1. own-texture Nachweis (T-LOOK-OWN-TEXTURES §4)

**Behauptung:** Jason-Haut/-Stoff/-Leder/-Haar bestehen ausschließlich aus eigen gemachten (prozeduralen) Texturen; es fließen keine Poly-Haven- oder sonstigen Drittanbieter-Shipping-Pixel in das gelieferte Asset.

**Generator:** `Tools/underworld_pipeline/characters/procedural_assets.py` (`PROC.fabric_maps` / `PROC.skin_maps`) + `pbr_textures.py` (`build_garment_material` liest `ph_id = FABRIC_PRESETS`-Schlüssel, keine Poly-Haven-Micro-Texturen).

**Runde 105 (`f6b7fd2`):** `cotton_jersey` (Jersey-Strick) und `denim_fabric_04` (Köper/Webung) zu `FABRIC_PRESETS` hinzugefügt, sodass T-Shirt und Jeans eigene Baumwoll-/Denim-Muster erhalten statt des generischen `_default`-Strick-Fallbacks.

**Generator-intern verifiziert:**
- Deterministisch (gleicher Seed → gleiche Maps), nahtlos (FFT-gefiltertes White Noise, perfekt tiling)
- Analytische Gewebe/Grane/Zell-Grate + abgeleitete Normal-Maps
- Kein Zugriff auf `files2.makehumancommunity.org` (nicht erreichbar); AGPL-/LHS-kopierte Assets nicht verwendet (siehe `Docs/ASSET_LICENSES.md`)

**Exportierte Texturen (23, alle prozedural, in `SK_Jason.glb` gepackt, Quellpfade unter `/tmp/uwp_tex_*` — keine Drittanbieter-Dateien):**

| Textur | Material | Größe | Quelle |
|--------|----------|-------|--------|
| `T_Jason_Skin_D/N/ORM` | `M_Jason_Skin` | 2048/1024/2048 | `PROC.skin_maps` (eigen, seed-getrieben) |
| `T_Jason_TShirt_D/N/ORM` | `M_Jason_TShirt` | 1024/512/1024 | `PROC.fabric_maps["cotton_jersey"]` (Runde 105) |
| `T_Jason_Jeans_D/N/ORM` | `M_Jason_Jeans` | 1024/512/1024 | `PROC.fabric_maps["denim_fabric_04"]` (Runde 105) |
| `T_Jason_Jacket_D/N/ORM` | `M_Jason_Jacket` | 1024/512/1024 | `PROC.fabric_maps["bomber_nylon"]` (gebürstet, Grain 0.30, `normal_strength` 0.95) |
| `T_Jason_Boots_D/N/ORM` | `M_Jason_Boots` | 1024/512/1024 | prozedural (Leder-Ersatz) |
| `T_Jason_Hair_D/N`, `T_Jason_BrowsLashes_D`, `T_Jason_Eyes_D`, `T_Jason_Teeth_D`, `T_Jason_Watch_D/N/ORM` | diverse | 512–1024 | prozedural (Hair-Stipple, Narbe beidseitig Runde 75) |

**Nachweis:** Kein Manifest-Eintrag verweist auf Poly-Haven (`ph_id` dient nur als lokaler Preset-Name, nie gefetcht); `use_cc0_photo`=False; alle Texturen sind `packed: True` im GLB.

---

## 2. Gate-Evidenz (`uwp export --profile gate`)

**Lauf:** 2026-12-15 19:19 MEZ, frisch ausgeführt auf `Blender/Source/Characters/SK_Jason/SK_Jason.blend`, Blender 5.2.4 LTS.

```
[UWP] RESULT: PASS (exit 0) errors=0 warnings=0
```
- `SK_Jason.validation.json`: `result: PASS`, `exit_code: 0`, `errors: 0`, `warnings: 0`, `infos: 24`, Laufzeit 426.16 s
- Silhouette-MATCH: PASS (mean IoU 0.612, Delta 0.0771)
- Round-Trip Verify: OK (64 Objekte, 26 Aktionen)
- Regenerierte Assets (via Autosave `d8bafb0`): `SK_Jason.validation.json` + 8 Preview-PNGs (`front`, `3q`, `side`, `back`, `face`, `face_side`, `aim`, `default`)

**Budgets (aus `SK_Jason.manifest.json`):**

| Metrik | Wert | Budget | Status |
|--------|------|--------|--------|
| LOD0 Triangles | 38.446 | ≤ 40.000 | ✅ PASS |
| LOD1 / LOD2 / LOD3 | 18.165 / 7.474 / 3.004 | — | ✅ PASS |
| Materialien | 10 | ≤ 10 | ✅ PASS |
| Texturen | 23 (alle prozedural) | — | ✅ PASS |
| Clipping (Interpenetration) | 0 | 0 | ✅ PASS |
| Deform Bones | 53 | 53 | ✅ PASS |
| Blendshapes | 21 | 20 | ✅ PASS |
| Animationen | 26 | 21 + Vault | ✅ PASS |
| `SOCKET_RightHand_Weapon` | vorhanden | Required | ✅ PASS |
| LODs | LOD0–LOD3 (alle 12 Meshes, UVs+Material+Tangents) | 3+ LODs | ✅ PASS |

**Asset-Blob:** `SK_Jason.glb` deterministisch byte-identisch (LFS-Pointer `64ee7a8`), kein neuer Blender-Build nötig.

---

## 3. 4 Lane-Tests (headless, Godot 4.7.2, 60 FPS fixed)

Alle frisch ausgeführt 2026-12-15 19:3x MEZ, `rc=0`, Logs in `Tests/logs/`:

| Test | Checks | Ergebnis |
|------|--------|----------|
| `test_player_controller.gd` | 174 | ✅ PASS |
| `test_weapon.gd` | 77 | ✅ PASS |
| `test_mission.gd` (M01 Dead Drop) | 125 | ✅ PASS |
| `test_fence_vault.gd` (T-GP-01b, `A_Jason_Vault` 1:1) | 7 | ✅ PASS |

Godot-Import: `rc=0`, keine fehlenden Clips.

---

## 4. Review-Sheet (unabhängiger Art-Vergleich)

- `Docs/Reviews/sheets/SK_Jason_ref_compare.png` (3 Referenzen `CA_Jason_*` vs. 8 aktuelle Preview-Renders), erzeugt via `Tools/uwp review-sheet SK_Jason`

---

## 5. Merge-Status

- Lane ist **merge-reif** (alle 3 Kit-Punkte: LOD-P0 Runde 100 `260bc5f`, Art-Gate Runde 10 `25c477f`+75 `cd96075`, T-LOOK-OWN-TEXTURES §4 Runde 18 `de5b977`+105 `f6b7fd2`)
- **Merge-Blocker liegt team-1-seitig** (nicht L12, nicht durch L12 behebbar): Gate HEAD rot wegen `test_world_collision` + `test_vehicle` (L9-Baseline); `origin/agents/team-1` @ `49a4fbd` enthält die L12-Ahead-Commits noch nicht
- Anweisung: kein Rebase/Force; bei Merge `SK_Jason.blend` Lane-Version behalten (`git checkout --ours`)

---

## 6. Artefakt-Pfade (Review-Evidenz)

| Artefakt | Pfad |
|----------|------|
| own-texture Generator | `Tools/underworld_pipeline/characters/procedural_assets.py` |
| Jacke-Shading-REQ | `Docs/Handoffs/REQ_L12_JASON_SHADING.md` |
| Character Spec | `Config/Characters/SK_Jason.json` |
| Gate-Validierung | `Assets/Characters/SK_Jason/SK_Jason.validation.json` |
| Manifest | `Assets/Characters/SK_Jason/SK_Jason.manifest.json` |
| Exported GLB | `Assets/Characters/SK_Jason/SK_Jason.glb` |
| Preview-Renders | `Assets/Characters/SK_Jason/SK_Jason_preview_*.png` |
| Review-Sheet | `Docs/Reviews/sheets/SK_Jason_ref_compare.png` |
| Source Blend | `Blender/Source/Characters/SK_Jason/SK_Jason.blend` |
| Lane-Handoff | `Docs/Handoffs/lanes/l12.md` |

**Fazit:** T-LOOK-OWN-TEXTURES §4 belegt — eigene Texturen sind effektiv in den generierten Jason-Asset/Generator (Generator → Asset, keine Drittanbieter-Shipping-Pixel). Gate PASS, 4 Lane-Tests PASS. Lane L12 ist review-fähig und merge-reif.
