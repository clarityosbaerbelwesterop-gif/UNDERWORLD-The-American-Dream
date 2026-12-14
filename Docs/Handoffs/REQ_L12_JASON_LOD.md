# Request: Jason weiß mit schwarzen Flecken – LOD-Meshes ohne UVs/Material, LOD0 ohne Sichtweite

**An:** L12 (Jason-Art), Kopie Regie
**Von:** Claude Code (GPU-Abnahme C1)
**Datum:** 2026-12-14
**Priorität:** P0. Die Hauptfigur sieht auf jedem Spielbild kaputt aus. Die Gate-Tests fangen das nicht ab, `RUN_ALL` bleibt dabei grün.

## Befund (Bild)
`Docs/Reports/renders_gpu/T-UI-04/jason_lod_bug_fwdplus_lavapipe.jpg` zeigt Jason auf der Straße in LA, mittags, aus `Tests/tools/capture_hud_scale.gd`. Renderer: Forward Plus / Vulkan / lavapipe (CPU), also derselbe Shader-Pfad wie auf einer GPU.

Zu sehen:
- Jacke, T-Shirt und Jeans sind weiß mit schwarzen Flecken.
- Um Kopf und Schultern stehen weiße Splitter ab.

Im Abnahmebild vom 13.12. (`renders_gpu/T-BUILD-02/la_acceptance_fwdplus_lavapipe.jpg`) war Jason noch normal texturiert.

## Ursache (im Asset gemessen)
Gemessen an `Assets/Characters/SK_Jason/SK_Jason.glb`, eingebracht mit `348af03 [agents] autosave 05:59 (agents/lane-12-jason-art)`, per team-1 35b4222:

1. Jedes Teil hat jetzt `_LOD1` und `_LOD2` (36 statt 13 Meshes). Die LOD-Primitive haben **kein `material`** und **kein `TEXCOORD_0`** (und kein TANGENT). Godot zeichnet sie mit dem weißen Standardmaterial.
2. Die Sichtweiten aus den glTF-Extras (`uw_visibility_range`, umgesetzt von `uw_lod_post_import.gd`):
   - LOD1 `[0, 50]`, LOD2 `[50, 150]`;
   - das Basis-Mesh (LOD0) hat **keine** Extras, also keine Sichtweite, und wird immer gezeichnet.

   Ergebnis:
   - Von 0 bis 50 m liegen das texturierte LOD0 und das weiße LOD1 übereinander (Z-Fighting: weiß/schwarz gefleckt).
   - Ab 50 m liegen LOD0 und LOD2 übereinander.
   - Die Splitter sind vermutlich dezimierte Haar-/Bart-LODs.

Nachweis mit dem neuen Werkzeug `Tests/tools/audit_lods.gd`, das jede .glb unter einem Ordner prüft:
```
godot --headless --path GodotProject --script res://Tests/tools/audit_lods.gd -- res://Assets/Characters
[LOD-AUDIT] SK_Jason.glb: SK_Jason_Body LOD0 is drawn at every distance (no range end) although LOD1 exists
[LOD-AUDIT] SK_Jason.glb: SK_Jason_Body LOD1 surface 0 is untextured, LOD0 is textured (draws flat / white)
[LOD-AUDIT] SK_Jason.glb: SK_Jason_Body LOD1 surface 0 has no UVs
... (je Teil gleich, 12 Teile)
[LOD-AUDIT] 1 of 22 .glb under res://Assets/Characters have LOD problems
```
Die anderen 21 Figuren sind sauber.

## Auftrag
1. LODs **mit UVs und Material** exportieren: Beim Dezimieren UV- und Material-Slots erhalten, Tangenten für Normal-Maps mitnehmen.
2. **Basis-Mesh mit `uw_lod: 0` und `uw_visibility_range: [0, X]`** exportieren und die LODs nahtlos anschließen: LOD1 `[X, Y]`, LOD2 `[Y, Z]`.
   - Abstände z. B. wie bei den anderen Figuren oder laut `Config/asset_budgets.json`.
   - Alternative: LODs vorerst ganz weglassen (wie vor 348af03). Jason ist immer nah an der Kamera.
3. Export über `uwp build-character`. Danach `uwp export --profile gate`, Review-Sheet, und `audit_lods.gd` muss mit „0 of N“ und Exit 0 enden.
4. Bitte die Blendshapes (21 Ziele auf `SK_Jason_Body`) und die 26 Clips unverändert lassen. Die sind korrekt.

## Danach
Claude Code macht aus `audit_lods.gd` einen Gate-Test (`test_character_lods.gd`, mit Sabotage). Heute geht das nicht, weil der Test sofort rot wäre und das Gate zusätzlich blockiert.

## Nachtrag 2026-12-14 12:23 MEZ – die Splitter reichen über das ganze Bild
Bei Straßenaufnahmen steht die Kamera dort, wo Jason steht (Kopfhöhe 1,6 m). Dann laufen Jasons kaputte LOD-Teile als große weiße Balken quer durch das ganze Bild:
`Docs/Reports/renders_gpu/T-BUILD-02/jason_lod_shards_at_street_camera_fwdplus_lavapipe.jpg` (Forward Plus, lavapipe, NY Flatbush).
Nicht geprüft: ob die Balken auch im Spiel auftauchen, wenn die Kamera nah an Jason rückt (Wand hinter ihm, Zielen über die Schulter, Dialogkamera). Die weiß/schwarz gefleckte Figur selbst ist im Spiel sichtbar (GPU-Bericht Punkt 18).
Übergangslösung bei Claude Code: Die Aufnahme-Werkzeuge `capture_world_ny.gd`, `capture_haze.gd` und `capture_street_life.gd` blenden Jason aus. Das ändert nichts am Spiel; der Fehler bleibt bei L12.
