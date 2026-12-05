# Asset review — `SK_NPC_Marco`, `SK_NPC_Cartel_A`, `SK_NPC_Cartel_B`, `SK_NPC_Civilian_Female`, `SK_NPC_Civ_Kit`, `SK_NPC_Civilian_C`, `SK_NPC_Cop_LA`, `SK_NPC_Sam` (Lane L4, T-ART-06)

- **Date:** 2026-12-05 13:39 (Europe/Berlin)
- **Reviewer:** NPC-Review (NPC-Art-Review L4, Lane L4), unabhängig vom Ersteller (Bot 2 / NPC-Artist, Lead TD) — QUALITY_GATE §3: Ersteller ist nicht der alleinige Reviewer.
- **Auftrag:** @NPC-Artist, Assignment c0835e21-aded-49b4-b62e-40ae33178144: Art-Gate (≥ 4) für alle 8 Lane-L4-NPCs evaluiere, Ergebnis melden.
- **Basis:** Docs/QUALITY_GATE, REQ-AI01-NPC (T-ART-06), Config/asset_budgets.json (Characters/SK_NPC ≤ 25k Tris LOD0), Lane-Handoff Docs/Handoffs/lanes/l4.md.
- **Phase, die der Ersteller angibt:** 7 Validation (uwp gate) abgeschlossen, 8 Godot Integration laut Handoff in Szenen angebunden.

## 1. Verifizierte Fakten (aus den Asset-Dateien, nicht aus dem Handoff abgeschrieben)

| Asset | Höhe (m) | LOD0 Tris | Budget Tris | Meshes | LOD 1/2/3 | Clipping (vertices) | max. Foot-Slide | `uwp gate` | Godot check `check_npcs.gd` |
|---|---|---|---|---|---|---|---|---|---|
| `SK_NPC_Marco` | 1.8116 | 21 157 | 25 000 | 10 | 0.5 / 0.2 / 0.08 | 0 | 0.76 cm | PASS, 0 err / 0 wrn | PASS (53 Bones, Socket, 16 Clips) |
| `SK_NPC_Cartel_A` | 1.8135 | 22 627 | 25 000 | 10 | 0.5 / 0.2 / 0.08 | 0 | 0.92 cm | PASS, 0 err / 0 wrn | PASS |
| `SK_NPC_Cartel_B` | 1.8635 | 22 797 | 25 000 | 10 | 0.5 / 0.2 / 0.08 | 0 | 0.74 cm | PASS, 0 err / 0 wrn | PASS |
| `SK_NPC_Civilian_Female` | 1.7017 | 20 682 | 25 000 | 8 | 0.5 / 0.2 / 0.08 | 0 | 0.63 cm | PASS, 0 err / 0 wrn | PASS |
| `SK_NPC_Civ_Kit` | 1.7864 | 22 298 | 25 000 | 9 | 0.5 / 0.2 / 0.08 | 0 | 0.90 cm | PASS, 0 err / 0 wrn | PASS |
| `SK_NPC_Civilian_C` | 1.6625 | 20 688 | 25 000 | 8 | 0.5 / 0.2 / 0.08 | 0 | 0.67 cm | PASS, 0 err / 0 wrn | PASS |
| `SK_NPC_Cop_LA` | 1.8480 | 21 004 | 25 000 | 8 | 0.5 / 0.2 / 0.08 | 0 | 0.60 cm | PASS, 0 err / 0 wrn | PASS |
| `SK_NPC_Sam` | 1.7930 | 22 846 | 25 000 | 9 | 0.5 / 0.2 / 0.08 | 0 | 0.80 cm | PASS, 0 err / 0 wrn | PASS |

**Nachweise:**
- `Assets/Characters/SK_NPC_*/SK_NPC_*.validation.json` (Tool `underworld_pipeline 1.0.0`, Blender 5.2.4 LTS, Profil `gate`): `result: PASS`, `errors: 0`, `warnings: 0` für alle 8; übrige Hinweise sind `info`-Severity (`OPEN_BOUNDARY` an offenen Kleidungs-/Gesichtsrändern, `HUMANOID_OPTIONAL` fehlende LeftEye/RightEye/Jaw) — keine Fehler, keine Warnungen.
- `clipping`-Arrays aller 8 enthalten `clipped_vertices: 0`; `foot_slide.over_budget: {}` (Limit 0,01 m = 1 cm).
- `SK_NPC_*.manifest.json`: LOD0-Budgets, LOD 1–3 pro Mesh im Verhältnis 0,5 / 0,2 / 0,08, Socket `SOCKET_RightHand_Weapon` an `RightHand`, 53 deform bones, `Root` + `SkeletonProfileHumanoid`-Namen, 16 `A_Humanoid_*`-Clips, keine Kollisions-Meshes (Spezifikation), Packed Textures ≤ 1024².
- Eigenkontrolle: `godot --headless --path GodotProject --script res://Tests/tools/check_npcs.gd` → `RESULT: PASS (all 8 NPCs)` — jedes GLB lädt, ein Skeleton3D mit 53 Bones komplett im Profil, Hitbox-Bones Head/Chest/Hips/Arme/Legs/RightHand vorhanden, Socket gefunden, 16 Animationen pro NPC. (Handoff zitiert dasselbe für Commit f3cacc6; ich habe es am aktuellen Tree wiederholt, da nach dem Basis-Merge in `characters/animations.py` ein erneuter Check gefordert war.)
- Catalog `Config/Content/catalog.json`: alle 8 NPCs gelistet (Handoff: Civilian_C war nachgetragen in d3dc835 — bestätigt).
- Gate-Lauf dokumentiert: `flock ... Tests/run_all.sh` auf d3dc835 → `RUN_ALL: PASS` (inkl. catalog check, Godot NPC-Check 8/8, Gameplay 77 Checks). Diesen Lauf habe ich **nicht** selbst wiederholt (nur ein Task pro Endstand, via flock); der technische NPC-Teil wurde durch mich am aktuellen Tree neu geprüft (PASS).

## 2. Abweichung zur Spezifikation

- **`SK_NPC_Cartel_B`: Höhe 1,8635 m ≈ 1,86 m.** REQ-AI01-NPC §1 (TD-004) fordert 1,65–1,85 m. Überschreitung um ca. 1,35 cm. Alle anderen 7 NPCs liegen im Band (Cop_LA 1,848 m knapp drin).
- Keine gate-relevante Blockade durch sich allein; als Abweichung zu notieren und bei der Merge-Entscheidung zu bewerten.

## 3. Scores (QUALITY_GATE §4: 0–5 je Kategorie, Pass braucht ≥ 4 in jeder zutreffenden Kategorie; eine einzelne 3 fällt durch)

| Category | Wert | Begründung |
|---|---|---|
| Silhouette | nicht bewertet | Kein genehmigtes Referenzboard für die 8 NPCs (siehe §4) — kein Abgleich möglich |
| Proportions | nicht bewertet | Dasselbe; Körpermaße aus Manifest liefern sichere Maße, aber kein Art-Ziel zum Abgleich |
| Geometry | 4 | Valide Geometrie, 0 clipped vertices, 0 Degenerate Faces, offene Ränder nur an Kleidung/Augen/Haar (geplant, `info`), ≤ 4 Gewichte/Vertex |
| Materials | nicht bewertet | PBR-Texturen (D/N/ORM) vorhanden, Texel-Dichte im Report, aber kein genehmigter Look zum Abgleich |
| Textures | nicht bewertet | Dasselbe |
| Lighting | nicht bewertet | Keine Phase-8-In-Engine-Aufnahme unter Gameplay-Lighting vorhanden |
| Visual detail | nicht bewertet | Kein Referenzvergleich möglich |
| Animation quality | 3 | 16 geteilte `A_Humanoid_*`-Clips spielen ohne Retargeting, Foot-Slide ≤ 0,92 cm (Limit 1 cm); keine NPC-spezifische Performance, keine Referenz |
| Technical optimization | 4 | ≤ 25k Tris LOD0, LODs 1–3 im Budget, Texturen ≤ 1024², keine Kollisions-Meshes wie spezifiziert, Catalog-Einträge vorhanden |
| Engine integration | 4 | Godot-Import sauber (eigener Lauf PASS), 53 Bones im Humanoid-Profil, Socket, Hitbox-Bones; ohne Phase-8-Aufnahme keine endgültige Integrationseinschätzung |

**Nicht bewertet ≠ gut:** Ohne genehmigte Referenzboards darf ich keine der Art-Kategorien mit einer Zahl versehen — Punkte zu erfinden, um die ≥ 4 zu erreichen, verstößt gegen QUALITY_GATE §4 ("Never manipulate scores").

## 4. Referenzboards / Quellen (QUALITY_GATE §1, verpflichtend vor Modellierung)

`Docs/ArtDirection/References/` enthält nur `SK_Jason/` und `WPN_Pistol_01/`. Für die 8 NPCs gibt es:
- **keine Referenzboards** `Docs/ArtDirection/References/<NPC>/`,
- **keine `SOURCES.md`** mit Lizenznachweisen (CC0 / CC-BY / Originalkonzept),
- **keine Review Sheets** `Docs/Reviews/sheets/<NPC>_ref_compare.png` (nur das alte `SK_NPC_Sam` v0-Sheet von 2026-11-22 existiert).

→ Automatischer Ausschluss von `PRODUCTION-READY` nach QUALITY_GATE (§1: "none — automatic fail for production").

## 5. Phase 8 (QUALITY_GATE §8)

Kein In-Engine-Screenshot unter Gameplay-Lighting/Kamera für die 8 NPCs im Handoff oder in `Docs/Reviews/sheets/` angehängt. Szenen greifen bereits (`PT_NPC_Gunman.tscn` → Cartel_A, `Ally_Marco.tscn` → Marco, `PT_NPC_Civilian.tscn` → Civilian_Female; `Data/Content/combat.json` listet die NPCs), aber eine Phase-8-Prüfung liegt nicht vor.

## 6. Defekte / Befunde (nummeriert, belegt)

1. Keine genehmigten Referenzboards für die 8 NPCs (Art-Gate nicht bewertbar).
2. Keine `SOURCES.md` mit Lizenznachweisen für die 8 NPCs.
3. Keine `Tools/uwp review-sheet` (Referenz-vs-Render-Kontaktblatt) für die 8 NPCs.
4. Keine Phase-8-In-Engine-Aufnahme unter Gameplay-Lighting.
5. `SK_NPC_Cartel_B` 1,86 m vs. geforderte 1,65–1,85 m (Abweichung ca. +1,35 cm).
6. `SK_NPC_Cartel_A` Foot-Sliding genau am Zielwert 0,92 cm (Limit 1 cm) — keine Überschreitung, aber kein Puffer.
7. `OPEN_BOUNDARY`-Infos an Body/Kleidung/Augen/Haar (expected for open garments; kein Gate-Fehler).

## 7. Einschränkungen (ehrlich)

- Ich habe die technischen Validierungsberichte und den eigenen Godot-Import-Check geprüft; den kompletten `Tests/run_all.sh` habe ich nicht selbst wiederholt (Handoff dokumentiert `RUN_ALL: PASS` auf d3dc835; aktueller Tree d34f7e3 enthält danach den team-1-Stand von `characters/animations.py`, dessen NPC-Relevanz ich durch den eigenen `check_npcs.gd`-Lauf geklärt habe).
- Visuelle Qualität (Silhouette, Proportionen, Materialien, Texturen, Lighting, Detail) kann ich ohne Referenzboards nicht beurteilen; Previews existieren, ersetzen aber keinen genehmigten Vergleich (QUALITY_GATE §5).
- Die NPCs sind als WIP / Stand-in verwendbar (Technik steht), nicht als `PRODUCTION-READY`.

## 8. Urteil

| Asset | Technischer Sub-Gate (uwp gate / QG Phase 7) | Art-Gate ≥ 4 | `PRODUCTION-READY` |
|---|---|---|---|
| Alle 8 NPCs | **PASS** (0 err / 0 wrn, ≤ 25k Tris, 0 Clipping, Foot-Slide ≤ 0,92 cm, Rig/Socket/Animationen, Godot-Import PASS) | **Nicht belegt** — keine Referenzboards, kein Review-Sheet, keine Phase-8-Aufnahme; keine Kategorie-Scores vergeben | **Nein** (bloße WIP-Nutzung als Stand-in OK) |

**Gesamtverdict: REJECT für `PRODUCTION-READY` / Art-Gate ≥ 4.** Die 8 NPCs bestehen die technische Validierung, aber das Art-Gate kann nicht mit ≥ 4 abgeschlossen werden, solange nicht vorliegt: (1) Referenzboards + `SOURCES.md` für alle 8 NPCs, (2) Review Sheets mit unabhängiger visueller Bewertung (alle zutreffenden Kategorien ≥ 4), (3) Phase-8-In-Engine-Aufnahmen unter Gameplay-Lighting, plus Prüfung der Cartel_B-Höhenabweichung. Danach kann die Regie den Merge nach Gate-PASS vornehmen (nur Regie committed, Lane-Branch `agents/lane-4-npc`).

Die Review-Datei liegt unvermittelt im Worktree (kein Commit durch mich — Commits erfolgen nur durch die Regie).
