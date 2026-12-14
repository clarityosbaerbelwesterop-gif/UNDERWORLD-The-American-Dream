# L9 — Offene Punkte aus dem Audit (Runde 61/62) & Delegationsplan

**Branch:** `agents/lane-9-docs` | **Worktree:** `/opt/uw/lanes/l9`  
**Quelle:** `AUDIT_LA_KIT_T6_R61.md` + eigene Convex-Vertex-Prüfung  
**Erstellt:** 2026-12-14 | **Status:** Task 6 (T-ART-03 + T-LVL-01b) ist COMPLETED & gate-clean; offene Punkte sind bekannte Abweichungen, keine Blocker.

---

## 1. Zusammenfassung

Es gibt **keine kritischen Defekte**. Alle 39 LA-Kit-Assets bestehen die technische Validation (0 Errors, 0 Warnings).  
Die offenen Punkte sind **Budget-/Qualitäts-Abweichungen** (Hoch & Mittel), die vor dem P3-Release geklärt werden sollten. Sie sind delegiert an die zuständigen Lane-Kollegen (siehe §4).

| Schwere | Offener Punkt | Betroffen | Status |
|---------|---------------|-----------|--------|
| 🟠 Hoch | LOD2-Ratio 25% > Budget 20% | 37 auto-LOD Assets | Offen (Delegation: Asset3D) |
| 🟠 Hoch | Convex-Vertex-Count > 64 | **SM_LA_Bush** (18× 240 vtx) | **Verifiziert via Skript** (Delegation: Asset3D) |
| 🟡 Mittel | Texel-Dichte Trim-Sheets 26–45 px/m (< 128) | 5 Trim-Sheets | Offen (Delegation: LookDev/3D) |
| 🟡 Mittel | Texel-Dichte Buildings 12–90 px/m (< 128) | GarageM01, ShopStucco, Road_Straight, Sidewalk_Curb, Awning | Offen (Delegation: LookDev/3D) |
| 🟡 Mittel | Texel-Dichte Terrain 117 px/m (knapp) | TR_LA_SanArdo | Offen (Delegation: LookDev/3D) |
| 🟡 Mittel | 2-m-Raster nicht verifiziert | Alle 39 Assets | Offen (Delegation: TD) |
| 🟢 Niedrig | Offene Kanten (OPEN_BOUNDARY) | 22 Assets | Dokumentiert, typisch für Architektur |
| 🟢 Niedrig | Hand-made LODs (LOD_SKIP) | Road_Straight, Sidewalk_Curb | Info nur |

---

## 2. Convex-Collision-Vertex-Count (CONVEX-VERTS) — VERIFIZIERT

Das Budget `convex_max_vertices: 64` (Config/asset_budgets.json) wurde mit dem neuen Wiederhol-Prüfskript
`Tools/underworld_pipeline/tests/check_convex_verts.py` über **alle LA-GLBs** geprüft.

**Ergebnis:**
- Geprüfte GLB-Dateien: alle unter `Assets/Environment/LA/`
- convcolonly-Objekte insgesamt: 61
- Innerhalb Budget (<= 64 vtx): 43 (alle außer Bush)
- **ÜBER Budget: 18 Objekte, alle in `SM_LA_Bush.glb`**, jeweils 240 Vertices (Budget 64)

Das Skript endet mit Exit-Code 1 (FAIL) solange `SM_LA_Bush` nicht korrigiert ist. Es kann künftig vor jedem Gate-Lauf erneut ausgeführt werden:

```bash
$BLENDER -b -P Tools/underworld_pipeline/tests/check_convex_verts.py
```

**Ursache:** Die authored Convex-Hüllung der Busche wurde mit zu feiner Auflösung (240 vtx pro Hull) erstellt.  
**Abhilfe:** In Blender (`SM_LA_Bush.blend`) die Konvex-Hüllen neu generieren/dezimieren auf <= 64 Vertices pro Hull, dann `Tools/uwp export --profile gate` erneut laufen lassen und den `SM_LA_Bush.validation.json` regenerieren.

---

## 3. Übrige offene Punkte (kurz)

### 3.1 LOD2-Ratio 25% vs. 20% Budget (Hoch)
Alle 37 auto-generierten LOD2-Stufen liegen bei Ratio 0.25, das Budget (`lod_triangle_fraction_max.LOD2`) fordert max. 0.2.  
Der Validator meldet dies nicht als Error/Warning (alle PASS), aber es ist eine Budget-Abweichung.  
**Optionen:** (a) Pipeline `build_la_kit.py` Decimate-Ratio LOD2 von 0.25 auf 0.2 ändern + alle 37 Assets re-exportieren, oder (b) Budget in `asset_budgets.json` auf 0.25 anheben (wenn 25% gewollt). Entscheidung obliegt der Regie/Asset3D.

### 3.2 Texel-Dichte (Mittel)
Ziel: ≥ 128 px/m (default_min).  
- Trim-Sheets (alle 5): 26–45 px/m auf 512-px-Texturen → deutlich unter Ziel.  
- Große Buildings (GarageM01 12.8, ShopStucco 16.6, Road_Straight 23.6, Sidewalk_Curb 46.6, Awning 89.8) → unter Ziel.  
- Terrain TR_LA_SanArdo: 117 px/m auf 1024px → knapp unter Ziel.  
**Abhilfe:** Textur-Auflösung erhöhen (1024/2048) oder UV-Layout optimieren (LookDev/3D).

### 3.3 2-m-Raster (Mittel)
Nicht automatisiert im Validator verifizierbar. Erfordert Blender-Inspektion der Source-Dateien (Origin bei 0,0,0; Bounding-Box-Dimensionen Vielfache von 2 m; Pivot an Grid-Snap-Punkten).  
**Empfohlene Stichprobe:** Apartment4F, Motel, OfficeDowntown, Road_Straight, Road_Intersection, Road_Crosswalk, Sidewalk_Curb (TD).

---

## 4. Delegationsplan (an Lane-Kollegen)

| # | Aufgabe | Kollege / Rolle | Priorität | Input |
|---|---------|-----------------|-----------|-------|
| 1 | SM_LA_Bush Convex-Hüllen auf <= 64 vtx reduzieren + re-export | Asset3D (3D-Artist) | 🟠 Hoch | `check_convex_verts.py`, `SM_LA_Bush.blend`, `asset_budgets.json` |
| 2 | LOD2-Ratio auf 0.2 bringen (Pipeline-Änderung `build_la_kit.py` + Re-Export aller 37 auto-LOD Assets) **ODER** Budget auf 0.25 anheben | Asset3D + Regie (Entscheidung) | 🟠 Hoch | `build_la_kit.py`, `asset_budgets.json`, Audit §3.2 |
| 3 | Texel-Dichte Trim-Sheets + große Buildings auf ≥ 128 px/m heben | LookDev / 3D-Artist | 🟡 Mittel | `kit.py` (TEX_SIZE=512), UV-Layout, Audit §3.4 |
| 4 | 2-m-Raster Stichprobe ≥ 5 Buildings + 4 Road-Tiles in Blender prüfen | TD | 🟡 Mittel | Blender Source, Audit §3.6 |
| 5 | Convex-Check-Skript künftig vor Gate-Läufen ausführen (Wiederholung) | Alle (Pipeline) | 🟢 Niedrig | `check_convex_verts.py` |

---

## 5. Was in diesem Commit enthalten ist

- `Tools/underworld_pipeline/tests/check_convex_verts.py` (neu): wiederholbarer Convex-Vertex-Check für alle LA-GLBs.
- `Docs/Reports/L9_Audit_Offene_Punkte.md` (neu): dieser Bericht mit Delegationsplan.

**Nicht in diesem Commit:** die eigentlichen 3D-Remediations-Arbeiten (Bush-Hüllen, LOD2-Re-Export, Texel-Dichte, 2-m-Raster). Diese erfordern Blender-Source-Arbeit und werden von den zuständigen Kollegen ausgeführt (siehe §4).

---

**Nächster Schritt:** Kollegen übernehmen §4; sobald CONVEX-VERTS (Bush) und LOD2 geklärt sind, kann L9 zur Regie gemeldet werden (Task 6 ist bereits COMPLETED & gate-clean).
