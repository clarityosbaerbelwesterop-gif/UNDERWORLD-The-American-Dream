# Bericht T-TERR-01 – Terrain: San-Ardo-Vorgebirge (erste Kachel)

**Autor:** Claude Code · **Datum:** 2026-11-24 · **Status:** READY FOR REVIEW (Blockout+, nicht PRODUCTION-READY)

## 1. Was gebaut ist
- **`Tools/uwp build-terrain`** (`terrain/build_terrain.py`) erzeugt das Höhenfeld in numpy und vermascht es in Blender:
  - Ridged-fbm mit Domain-Warp, Potenzkurve für breite Täler und scharfe Grate.
  - Thermische Erosion mit 220 Iterationen, Böschungswinkel 33°.
- **`TR_LA_SanArdo`:**
  - 512 × 512 m, 45 000 Dreiecke, Höhe 0–105 m.
  - 25 % Fels, maximale Hangneigung 57°.
  - LOD-Kette bis 3 km, per neuer Objekt-Überschreibung `uw_lod_distances_m`. Die Standardkette für Umgebungs-Assets endet bei 300 m, damit verschwand das Tile.
- **Splat-Map** `T_TR_LA_SanArdo_Splat.png`: R = trockener Boden (nach Höhe), G = Fels (nach Neigung), B = Gras. Gewichte summieren sich zu 1.
- **Höhenkarte** `T_TR_LA_SanArdo_Height.png` mit 16 Bit in R/G.
  - `TerrainTile.setup()` baut daraus eine `HeightMapShape3D`, exakt auf 2 cm.
  - Die grobe Trimesh-Hülle im GLB bleibt nur als Fallback im Kollisionsbudget.
- **`terrain_splat.gdshader`** mischt drei gekachelte CC0-PBR-Sets: Gras `aerial_grass_rock`, Boden `dry_ground_01`, Fels `aerial_rocks_02`.
  - Höhenbewusste Übergänge, Tönung je Schicht.
  - `MaterialPass` setzt den Shader auf `*_TerrainSplat`.
- **Validator und Config:** Präfix `TR_` für Environment (TD-005-Nachtrag), Budget `Environment/TR` = 60 000.

## 2. Unterwegs gefunden und behoben
| Befund | Lösung |
|---|---|
| Erstes Höhenfeld: 84 % Fels, bis 79° steil | Persistenz gesenkt, Erosion verstärkt, Höhe 115 m |
| Vertex-Farben kamen in Godot weiß an. Der glTF-Exporter schreibt für Farben ohne Material-Bezug ein weißes COLOR_0. | Splat-Map-Textur statt Vertex-Farben |
| Trimesh-Kollision ≤ 5000 Dreiecke weicht an Graten bis 2,2 m ab | `HeightMapShape3D` zur Laufzeit, exakt |
| Terrain aus 380 m unsichtbar (LOD-Ende 300 m) | `uw_lod_distances_m` 250/700/3000 m |
| Fels-Scan grün-moosig, Boden-Scan fast weiß | `aerial_rocks_02` als Fels, Tönung je Schicht |

## 3. Tests
- **`test_terrain.gd` (neu):**
  - Größe und Ursprung.
  - Splat-Map: Summe 1, alle drei Schichten vorhanden.
  - Shader mit 7/7 Maps gebunden.
  - Heightfield-Kollision gegen das Render-Mesh: 0 Fehlschüsse, maximal 0,018 m.
- **Negativkontrolle** `UW_LOOK_SABOTAGE=1`: Shader-Check FAIL.

## 4. Bild
- `Docs/Reports/renders_terrain/TR_LA_SanArdo_aerial_ground.jpg`

## 5. Ehrlich offen
- **Kahl:** keine Chaparral-Büsche, Bäume oder Grasbüschel. Der Vegetations-Scatter ist der nächste Schritt.
- **Einzelne Kachel:** Die Kante ist sichtbar. Für die Welt fehlen ein Kachelraster mit Nahtausgleich und ein Fernfeld (Horizont-Silhouette).
- **Golden-Hour-Dunst:** Für Fernsichten ist er zu dicht. Ein höhenabhängiger Nebel fehlt.
- **Ohne GPU** gibt es keine Aussage zu den Kosten des Shaders.
