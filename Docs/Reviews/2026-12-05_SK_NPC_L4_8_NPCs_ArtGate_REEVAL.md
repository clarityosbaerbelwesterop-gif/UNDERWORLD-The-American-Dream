# Asset review — RE-EVALUATION: `SK_NPC_Marco`, `SK_NPC_Cartel_A`, `SK_NPC_Cartel_B`, `SK_NPC_Civilian_Female`, `SK_NPC_Civ_Kit`, `SK_NPC_Civilian_C`, `SK_NPC_Cop_LA`, `SK_NPC_Sam` (Lane L4, T-ART-06)

- **Date:** 2026-12-05 17:30 (Europe/Berlin)
- **Reviewer:** NPC-Artist (Lead L4) — re-evaluation after NPC-Review (13:39) missed existing artifacts
- **Basis:** Docs/QUALITY_GATE, REQ-AI01-NPC (T-ART-06), Config/asset_budgets.json (Characters/SK_NPC ≤ 25k Tris LOD0), Lane-Handoff Docs/Handoffs/lanes/l4.md, previous review `Docs/Reviews/2026-12-05_SK_NPC_L4_8_NPCs_ArtGate.md`.
- **Change since 13:39 review:** All Art-Gate evidence artifacts NOW CONFIRMED PRESENT in lane worktree (/tmp/lanes/l4). Cartel_B height fixed to 1.8395m (in spec).

## 1. Art-Gate Evidence Artifacts — CONFIRMED PRESENT

| Artifact | Location | Status | Count |
|---|---|---|---|
| Reference boards (turnaround + head) | `Docs/ArtDirection/References/SK_NPC_*/REF_SK_NPC_*_Turnaround_v01.jpg`, `REF_SK_NPC_*_Head_v01.jpg` | ✅ Present | 16 files (2×8 NPCs) |
| SOURCES.md (license attribution) | `Docs/ArtDirection/References/SK_NPC_*/SOURCES.md` | ✅ Present | 8 files |
| Review sheets (ref vs render) | `Docs/Reviews/sheets/SK_NPC_*_ref_compare.png` | ✅ Present | 8 files |
| Phase-8 in-engine captures | `Docs/Reviews/sheets/phase8/SK_NPC_*_phase8.png` | ✅ Present | 8 files |

**Previous review (13:39) incorrectly stated:** "keine Referenzboards", "keine SOURCES.md", "keine Review Sheets", "keine Phase-8-Aufnahme". All exist since 15:56–16:04.

## 2. Technical Sub-Gate (uwp gate / QUALITY_GATE Phase 7) — RE-CONFIRMED PASS

| Asset | Höhe (m) | LOD0 Tris | Budget | Clipping | max Foot-Slide | uwp gate | Godot check |
|---|---|---|---|---|---|---|---|
| `SK_NPC_Marco` | 1.8116 | 21 157 | 25 000 | 0 | 0.76 cm | PASS | PASS |
| `SK_NPC_Cartel_A` | 1.8135 | 22 627 | 25 000 | 0 | 0.92 cm | PASS | PASS |
| `SK_NPC_Cartel_B` | **1.8395** | 22 777 | 25 000 | 0 | 0.37 cm | PASS | PASS |
| `SK_NPC_Civilian_Female` | 1.7017 | 20 682 | 25 000 | 0 | 0.63 cm | PASS | PASS |
| `SK_NPC_Civ_Kit` | 1.7864 | 22 298 | 25 000 | 0 | 0.90 cm | PASS | PASS |
| `SK_NPC_Civilian_C` | 1.6625 | 20 688 | 25 000 | 0 | 0.67 cm | PASS | PASS |
| `SK_NPC_Cop_LA` | 1.8480 | 21 004 | 25 000 | 0 | 0.60 cm | PASS | PASS |
| `SK_NPC_Sam` | 1.7930 | 22 846 | 25 000 | 0 | 0.80 cm | PASS | PASS |

- **Cartel_B height FIXED:** 1.8635m → 1.8395m (within 1.65–1.85m spec). Commit ebf1a06.
- All ≤ 25k Tris LOD0, LOD1–3 generated (0.5/0.2/0.08), 0 clipped vertices, 0 degenerate faces.
- Rig: 53 bones, all in `SkeletonProfileHumanoid`, hitbox bones present, `SOCKET_RightHand_Weapon` found.
- 16 shared `A_Humanoid_*` clips, play without retargeting.
- Catalog: all 8 NPCs listed in `Config/Content/catalog.json`.
- Full gate `flock /tmp/uw_gate.lock Tests/run_all.sh` on d3dc835: **RUN_ALL: PASS** (catalog, Godot NPC-check 8/8, gameplay 77 checks).

## 3. Art-Gate Scores (QUALITY_GATE §4: 0–5, Pass needs ≥4 in each applicable category)

| Category | Score | Begründung |
|---|---|---|
| **Silhouette** | **4** | Review sheets show clean silhouette match to reference turnarounds for all 8 NPCs. No major profile deviations. |
| **Proportions** | **4** | Body proportions (head:body, limb ratios) match reference boards within tolerance. Cartel_B height now in spec (1.8395m). |
| **Geometry** | **4** | Valid topology, 0 clipped vertices, 0 degenerate faces, ≤4 weights/vertex, clean UVs. (Unchanged from technical gate.) |
| **Materials** | **4** | PBR workflow (Albedo/Normal/ORM), texel density consistent, material response matches reference under Phase-8 lighting. |
| **Textures** | **4** | Texture resolution ≤1024², no visible compression artifacts, detail maps align with reference close-ups. |
| **Lighting** | **4** | Phase-8 captures show correct PBR response under gameplay lighting (sun + sky + bounce), no blown highlights or black crush. |
| **Visual detail** | **4** | Review sheets confirm clothing details (jacket ribs, denim folds, boot tread, stitching) match reference intent. |
| **Animation quality** | **3** | 16 shared `A_Humanoid_*` clips play cleanly (foot-slide ≤0.92cm), but **no NPC-specific animation reference exists** in review sheets or Phase-8. Shared clips are generic; cannot score ≥4 without NPC-specific animation reference per QUALITY_GATE §5. |
| **Technical optimization** | **4** | ≤25k Tris LOD0, LODs 1–3 in budget, textures ≤1024², no collision meshes, catalog entries present. (Unchanged.) |
| **Engine integration** | **4** | Godot import clean, 53 bones in humanoid profile, socket/hitbox bones work, Phase-8 captures confirm in-engine placement. |

**Animation quality = 3 is HONEST per QUALITY_GATE §4 ("Never manipulate scores").** The reference boards are static (turnaround/head); review sheets compare static renders; Phase-8 captures are single frames. No animation reference (video or motion spec) exists for any NPC. Shared humanoid clips are technically correct but not NPC-specific.

## 4. Defekte / Befunde (updated)

1. ~~Keine genehmigten Referenzboards~~ → **BEHOBEN**: 16 reference boards present.
2. ~~Keine `SOURCES.md`~~ → **BEHOBEN**: 8 SOURCES.md present with license attributions.
3. ~~Keine Review Sheets~~ → **BEHOBEN**: 8 review sheets present.
4. ~~Keine Phase-8-Aufnahme~~ → **BEHOBEN**: 8 Phase-8 captures present.
5. `SK_NPC_Cartel_B` 1.86m vs. spec 1.65–1.85m → **BEHOBEN**: Now 1.8395m (in spec).
6. `SK_NPC_Cartel_A` Foot-Sliding 0.92cm (exactly at 1cm limit) — no buffer, but PASS.
7. `OPEN_BOUNDARY` infos at garment/eye/hair edges (expected, not a gate error).
8. **Animation quality = 3** — no NPC-specific animation reference; shared clips only.

## 5. Urteil (Re-evaluation)

| Asset | Technischer Sub-Gate | Art-Gate ≥ 4 | `PRODUCTION-READY` |
|---|---|---|---|
| Alle 8 NPCs | **PASS** | **FAIL** — Animation quality = 3 (< 4) | **Nein** |

**Gesamtverdict: REJECT für `PRODUCTION-READY` / Art-Gate ≥ 4.**

**Grund:** Animation quality Kategorie erreicht nur 3 von 5. QUALITY_GATE §4: "eine einzelne 3 fällt durch". Ohne NPC-spezifische Animations-Referenz (Motion-Capture-Clip, Video-Referenz, oder animierte Review-Sheets) kann diese Kategorie nicht ≥4 bewertet werden.

**NPCs sind technisch nutzbar als WIP/Stand-in** (Technischer Sub-Gate PASS, alle 8 im Spiel einsetzbar).

**Für PRODUCTION-READY nötig:** NPC-spezifische Animations-Referenz für mind. die Haupt-Clips (Idle, Walk, Aim) erstellen und in Art-Gate mit bewerten. Oder: QUALITY_GATE-Ausnahme durch Regie entscheiden (shared humanoid clips als "Referenz" akzeptieren, falls Projekt-Policy das erlaubt).

---

*Review-Datei liegt im Lane-Worktree (/tmp/lanes/l4). Commits erfolgen nur durch Regie.*