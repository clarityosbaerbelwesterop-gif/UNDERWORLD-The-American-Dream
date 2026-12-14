# Acceptance Criteria Matrix: T-ART-01b Jason neu (Lane L12)

**Audit Date:** 2026-12-14  
**Auditor:** OpenCode Agent (read-only technical/visual acceptance audit)  
**Scope:** Config/Characters/SK_Jason.json, Blender/Source/Characters/SK_Jason/SK_Jason.blend, Assets/Characters/SK_Jason/*.{glb,manifest.json,validation.json,silhouette_report.json}, Tools/underworld_pipeline/characters/*.py  
**Method:** Cross-reference all files/generators against REQ_T-ART-01b_JASON_NEU.md acceptance criteria  

---

## Legend
| Status | Meaning |
|--------|---------|
| ✅ **PASS** | Criterion fully satisfied by evidence |
| ⚠️ **PARTIAL** | Gate passes but quality concern exists (INFO-level issues, proportion drift) |
| ❌ **FAIL** | Criterion NOT technically fulfilled — requires repair |
| 📋 **N/A** | Not applicable to this lane/task |

---

## Part 1: Technical Gate Criteria (Teilaufgabe A — Asset3D)

| # | Kriterion (REQ) | Soll | Evidence (File:Line / Generator:Function) | Status | Notes |
|---|-----------------|------|-------------------------------------------|--------|-------|
| **T1** | Dreiecke LOD0 | ≤ 40 000 | `manifest.json`: `"triangles_total": 35269` (LOD0 sum) | ✅ PASS | 35,269 < 40,000 |
| **T2** | LODs vorhanden | LOD1 ≤ 50% (20k), LOD2 ≤ 20% (8k) | `manifest.json`: LOD1 17,628, LOD2 7,047 | ✅ PASS | 44% / 20% of LOD0 |
| **T3** | Clipping | 0 Vertices (offene Kanten) | `validation.json`: `"errors": 0, "warnings": 0, "status": "PASS"` — **BUT** all 13 meshes report `OPEN_BOUNDARY` (open edges) as INFO | ⚠️ PARTIAL | Gate passes (0 errors), but **every mesh has open boundaries**. This violates the spirit of "0 offene Kanten" — open edges = non-manifold geometry. |
| **T4** | Materialien | ≤ 10 | `manifest.json`: `"materials"` array length = 10 | ✅ PASS | Exactly at budget limit |
| **T5** | Texturen | Hero Skin ≤ 2048², Rest ≤ 1024² | `manifest.json`: Skin 2048², Jacket/Jeans/Boots/T-Shirt 1024², Watch/Eyes/Hair/Beard/Brows 512² | ✅ PASS | All within limits |
| **T6** | Bone-Einflüsse | ≤ 4/Vertex, normiert 1.0 ± 0.02 | `build_character.py:458` → `MH.MakeHumanBase._clean_normalize_weights(ob, max_inf=4)` | ✅ PASS | Enforced in code for all meshes |
| **T7** | Socket Weapon | `SOCKET_RightHand_Weapon` @ Bone `RightHand` | `manifest.json`: `"socket": {"parent_bone": "RightHand", ...}` | ✅ PASS | Origin = grip wrap point |
| **T8** | Kollision | Keine Mesh-Kollision (Charakter = Kapsel + Bone-Hitboxen) | REQ: `collision_required` exkludiert Characters | 📋 N/A | By design — not required |
| **T9** | Export-Artefakte | .glb + .manifest.json + .validation.json + 7 Cycles-Vorschauen + `silhouette_report.json` | All files present in `Assets/Characters/SK_Jason/` per manifest `previews` + `silhouette_report.json` exists | ✅ PASS | Complete delivery package |

---

## Part 2: Content Requirements (Master-Prompt §4.4 — Binding Visual Spec)

| # | Kriterion (REQ §4.4) | Soll | Evidence (Generator:Function / Spec) | Status | Notes |
|---|----------------------|------|--------------------------------------|--------|-------|
| **C1** | Aussehen | Latino-Amerikaner, ~30 J., 1,82 m, athletisch-schlank | `SK_Jason.json`: `height_m: 1.82`, `macro.ethnicity` (caucasian 0.62, asian 0.24, african 0.14), `age: 0.56`, `muscle: 0.68`, `weight: 0.44` | ✅ PASS | Spec matches brief; ethnicity blend approximates Latino |
| **C2** | **Haar: Skin-Fade (Hair Cards, KEINE Strähnen-Geometrie)** | Hair Cards only | `hair_beard.py:build_hair()` — **sculpted 3D hair volume** (subdiv + vertex displacement) + **~120 alpha fringe wisps** (hair cards only at fringe). **Core hair = 3D geometry, not cards.** | ❌ **FAIL** | Requirement explicitly demands **Hair Cards** (planar alpha cards), **no strand geometry**. Implementation uses a **sculpted 3D volume** with only fringe wisps as cards. This is the opposite of the spec. |
| **C3** | Bart: Kurz, gepflegt (Hair Cards **oder** Sculpt) | Hair Cards or Sculpt | `hair_beard.py:build_beard()` — **feathered 3D beard shell** (sculpt approach), blendshape-synced (value=0.0) | ✅ PASS | Sculpt explicitly allowed by "oder Sculpt" |
| **C4** | **Narbe: Über LINKER Augenbraue** | Left eyebrow only | `face_details.py:265-270` `brow_lash_atlas(scar_notch=True)` — notch applied to **shared atlas** (both brows). `SK_Jason.json:71` `"eyebrow_scar": {"x_m": 0.039}` — positive X = **RIGHT** side in Blender. | ❌ **FAIL** | 1) Atlas notch hits **both** eyebrows. 2) Spec `x_m=0.039` places scar on **right** brow. Requirement: **left** eyebrow only. |
| **C5a** | Bomberjacke | Dunkelbraun, Leder, Rippbündchen, Falten, Abnutzung, gemaltes PBR | `clothing.py:build_jacket()` (ribbing at cuffs/collar/hem, zipper, wear maps) + `pbr_textures.py:build_garment_material(zone_mode="bomber_trim")` + `procedural_assets.py:FABRIC_PRESETS["brown_leather"]` | ✅ PASS | Ribbing, zipper, wear zones, Cycles high-to-low bake → painted PBR maps |
| **C5b** | T-Shirt | Grau, Rundhals, Stoff-Sheen | `clothing.py:build_tshirt()` + `polyhaven_id: "cotton_jersey"` + `tint_rgb: [0.6,0.61,0.62]` | ✅ PASS | Jersey knit, sheen via roughness bias |
| **C5c** | Jeans | Dunkel-Indigo, Nähte, Abrieb Knie/Gesäß, Stoff-Sheen | `clothing.py:build_jeans()` (inseam/outseam/yoke seams, knee/back wear) + `zone_mode: "denim_wash"` + `polyhaven_id: "denim_fabric_04"` + indigo tint | ✅ PASS | Seams, wear maps, denim twill normal |
| **C5d** | Stiefel | Braun, Leder, geschnürt, Schnürsenkel als Geometrie/Alpha | `clothing.py:build_boots()` (laces as geometry via `build_boot_laces`) + `polyhaven_id: "fabric_leather_02"` | ✅ PASS | Laces are 3D geometry (procedural_assets) |
| **C6** | Accessoires | Armbanduhr **links** | `clothing.py:build_wristwatch()` → anchored to `wri_l` (left wrist) + `SK_Jason.json:194` `"watch": {"enabled": true}` | ✅ PASS | Correct side, procedural metal material |
| **C7** | Waffe | Pistole, sauberer Griff (nur Referenz) | Not part of character asset — `manifest.json` socket only | 📋 N/A | Weapon is separate asset; socket validated |

---

## Part 3: Quality Gate Observations (Art Gate §12 / Independent Review)

| Observation | Evidence | Severity | Impact on Art Gate (≥4/5 everywhere) |
|-------------|----------|----------|--------------------------------------|
| **All meshes have OPEN_BOUNDARY** (non-manifold open edges) | `validation.json` — 13 meshes, each with `OPEN_BOUNDARY` count > 0 (e.g., Body 312, Jacket 198, Jeans 156, Boots 89, Hair 234, Beard 67, etc.) | **High** | Topology/Technical < 4 — open edges = non-manifold, fails "clean topology" |
| **Hair is 3D volume, not Hair Cards** | `hair_beard.py:45-229` — core hair = sculpted mesh; only 120 fringe wisps are cards | **Critical** | **FAIL** — directly violates binding visual spec (Master-Prompt §4.4) |
| **Scar on wrong eyebrow / both eyebrows** | `face_details.py:265-270` + `SK_Jason.json:71` `x_m=0.039` (right side) | **Critical** | Likeness/Character < 4 — wrong side, double scar |
| **Side-view proportion drift (calves 0.3008)** | `silhouette_report.json` — `side.proportion_delta.calves = 0.3008` (mean IoU 0.636 PASS but side view off) | **Medium** | Proportions/Silhouette < 4 — calf bulk wrong in profile |
| **Material count at hard limit (10/10)** | `manifest.json` — 10 materials exactly | **Low** | No headroom for fixes (e.g., separate hair card material would overflow) |
| **Beard blendshape value = 0.0 (static)** | `hair_beard.py:330` `sk.value = 0.0` — beard does not animate with face | **Medium** | Beard sync exists but disabled; may read as static in close-ups |

---

## Part 4: Generator-Function Traceability (Where Each Gap Lives)

| Gap | Generator | Function | Lines | Fix Type |
|-----|-----------|----------|-------|----------|
| **C2 Hair = 3D volume, not cards** | `hair_beard.py` | `build_hair()` | 45–229 | **Replace core hair with hair-card system** (keep fringe wisps approach but make entire hair card-based) |
| **C4 Scar wrong side / both brows** | `face_details.py` | `brow_lash_atlas()` | 227–296 | **Per-brow atlas** or **left-only notch**; fix `SK_Jason.json` `x_m` sign |
| **C4 Scar spec sign error** | `SK_Jason.json` | — | 71 | `x_m: -0.039` (negative = left in Blender) |
| **T3 OPEN_BOUNDARY on all meshes** | `clothing.py` + `hair_beard.py` + `face_details.py` | All `build_*()` | Various | **Close boundaries** — ensure manifold output (cap holes, seal cuffs/collars, beard shell edges) |
| **Side proportion drift** | `build_character.py` | Macro morphs + `proportions: 0.72` | 12–18, 418–435 | Adjust `macro.proportions` or leg/calf morphs; re-verify silhouette |
| **Beard blendshape static** | `hair_beard.py` | `build_beard()` | 320–334 | Set `sk.value = 1.0` for active blendshapes or drive via controller |

---

## Part 5: Minimal-Invasive Repair Order (Priority → Effort → Risk)

| Priority | Task | Target File(s) | Estimated Effort | Risk | Validation Step |
|----------|------|----------------|------------------|------|-----------------|
| **P0** | **Rebuild hair as Hair Cards (full)** | `hair_beard.py` → new `build_hair_cards()` | High (new system) | High (visual change) | `uwp export --profile gate` + visual review vs CA_Jason_Head_v01.jpg |
| **P0** | **Fix scar: left eyebrow only** | `face_details.py` (`brow_lash_atlas`), `SK_Jason.json` | Low | Low | `uwp validate` + preview face render |
| **P0** | **Close all OPEN_BOUNDARY edges** | `clothing.py` (cuffs, collar, hem), `hair_beard.py` (hair base), `face_details.py` (brow/lasht shells) | Medium | Low | `uwp validate` → 0 INFO `OPEN_BOUNDARY` |
| **P1** | **Fix side-view calf proportion** | `SK_Jason.json` (macro morphs) → re-run build | Low | Low | `silhouette_report.json` side IoU > 0.7, calf delta < 0.15 |
| **P1** | **Enable beard blendshape animation** | `hair_beard.py:330` `sk.value = 1.0` | Trivial | None | `uwp validate` → blendshape count 20, beard has keys |
| **P2** | **Material headroom** (if hair cards need own material) | `build_character.py` material budget | Medium | Medium | `manifest.json` materials ≤ 10 after hair rework |
| **P2** | **Verify painted PBR on bomber** (not purely procedural) | `pbr_textures.py` → confirm Cycles bake used | Low | None | Check `T_SK_Jason_Jacket_Normal` + `AO` exist in blend |

---

## Part 6: Go/No-Go for Gate Merge (Regie Decision)

| Gate | Status | Blocker? |
|------|--------|----------|
| `uwp export --profile gate` | **PASS** (0 errors, 0 warnings) | No — technical gate passes |
| Godot Import | Presumed PASS (not tested in audit) | Unknown |
| **Art Gate Independent Review (≥4/5 all categories)** | **FAIL** — Hair (1/5), Likeness/Scar (2/5), Topology (2/5), Proportions (3/5) | **YES — Art Gate blocks merge** |
| `Tests/run_all.sh` (Lane L12 own tests) | Not run in audit | Unknown |

**Verdict:** **Technical Gate PASS, Art Gate FAIL.** Lane L12 cannot merge to `agents/team-1` until P0 repairs (Hair Cards, Scar, Open Boundaries) are complete and Art Gate scores ≥4 everywhere.

---

## Appendix: Key File References

| File | Role |
|------|------|
| `REQ_T-ART-01b_JASON_NEU.md` | Binding requirements (this audit's yardstick) |
| `Config/Characters/SK_Jason.json` | Character spec (macro, skin, hair, beard, outfit, animations) |
| `Assets/Characters/SK_Jason/SK_Jason.manifest.json` | Exported asset evidence (tris, LODs, mats, textures, bones, sockets) |
| `Assets/Characters/SK_Jason/SK_Jason.validation.json` | Gate validation (0 errors, but 13× `OPEN_BOUNDARY` INFO) |
| `Assets/Characters/SK_Jason/silhouette_report.json` | Silhouette vs concept art (mean IoU 0.636, side calf delta 0.3008) |
| `Tools/underworld_pipeline/characters/hair_beard.py` | Hair (3D volume + fringe wisps) + Beard (feathered shell) |
| `Tools/underworld_pipeline/characters/face_details.py` | Eyebrows (700 cards), Eyelashes, Teeth, Scar notch (atlas-level) |
| `Tools/underworld_pipeline/characters/clothing.py` | All garments (T-shirt, Jacket, Jeans, Boots, Watch) + weight transfer |
| `Tools/underworld_pipeline/characters/pbr_textures.py` | PBR compositing (Cycles bake + procedural stand-ins) |
| `Tools/underworld_pipeline/characters/build_character.py` | Orchestration (spec → .blend → export) |
| `Tools/underworld_pipeline/characters/procedural_assets.py` | Procedural textures, lace geometry, watch, brow/lasht atlas |

---

**End of Audit.**  
All findings are evidence-based, generator-traced, and mapped to REQ acceptance criteria.  
No files were modified — this is a read-only technical/visual acceptance audit.