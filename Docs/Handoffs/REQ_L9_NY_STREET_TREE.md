# Request: Brooklyn-Straßenbäume – Platane statt kalifornischer Eiche

**An:** L9 (Besitzer von `GodotProject/Scripts/tools/build_world_la.gd`, der NY-Zellen und `Tests/Data/world_collision_baseline.json`), über die Regie
**Von:** Claude Code (C12 Vegetation, C1 GPU-Abnahme)
**Datum:** 2026-12-14
**Priorität:** P2 (Look). Es ist der offene Rest von Punkt 9 der GPU-Abnahme (`Docs/Reports/BERICHT_GPU_ABNAHME.md`: „Pinien statt Straßenbäume“).

## Befund
- Die Baumscheiben an den Brooklyn-Bordsteinen sind mit `SM_Veg_OakTree_01` besetzt, der **kalifornischen Küsten-Eiche** aus T-VEG-01. Sie hat einen schiefen Stamm und eine breite, flache Krone. Bei Maßstab 0,55–0,75 ist sie 3,7–5,0 m hoch.
- Im Bild liest sie sich wie eine Pinie oder ein Schirm. Siehe die Reihe „NY brownstone street“ in `Docs/Reports/renders_gpu/T-OW-11/street_life_before_after_fwdplus_lavapipe.jpg`.
- Der typische Brooklyner Straßenbaum ist die **London-Platane**. Sie hat einen geraden, gefleckten Stamm (creme, oliv und grau) und eine hohe, runde Krone.
- Stellen in `build_world_la.gd` (Stand `agents/claude-code`):
  - Zeilen 428–435: Straßenbäume, 3 je Seite, je 75 %, Maßstab `randf_range(0.55, 0.75)`.
  - Zeile 390: Hinterhöfe `park_slope` mit `["SM_Veg_OakTree_01", 2]`.

## Was ich geliefert habe (C12, T-VEG-02)
**`SM_Veg_PlaneTree_01`** in `Assets/Environment/Vegetation/`, gebaut mit `Tools/uwp build-vegetation --only SM_Veg_PlaneTree_01`.

Gebaut für die Brooklyner Straße. Alle 801 NY-Gebäude stehen mit der Fassade genau 9 m von der Straßenmitte, die Baumscheiben 6 m. Zur Fassade bleiben also nur 3 m. Die Krone hängt deshalb über die Straße und ist zur Hauswand hin zurückgeschnitten, so wie echte Straßenbäume wachsen. Die **Vorderseite** (glTF/Godot +Z) zeigt zur Straße.

| Eigenschaft | Maßstab 1 (gemessen in Godot, alle LODs) | bei Maßstab 0,8–0,9 |
|---|---|---|
| Höhe | 11,4 m | 9,1–10,3 m |
| Krone ab | 4,7 m (Stamm frei, gerade) | 3,8–4,2 m, über Fußgängern und Autos |
| Krone zur Fassade (hinter dem Stamm) | 2,90 m (LOD1/LOD2 2,94 m: die Vereinfachung schiebt Punkte 4 cm nach außen) | höchstens **2,84 m** mit ±0,17 rad Drehung, also **16 cm vor der Fassade** (3,0 m) |
| Krone über die Straße | 5,9 m | 4,7–5,3 m; tiefster Teil über der Fahrbahn 3,97 m (Lieferwagen `VH_Van_01` 2,42 m) |
| Krone längs der Straße | ±4,6 m | ±3,7–4,1 m (Bäume alle 22 m) |
| Dreiecke | 4.288 (LOD1 2.134, LOD2 1.055; Budget 10.000) | |
| Materialien | 2 (`M_Prop_BarkPlane`, `M_Prop_PlaneLeaves`) | |
| Kollision | nur der Stamm: zwei Boxen 0,5 × 0,5 × 3,4 m, die zweite um 45° gedreht (`UCX_…_00`, `_01`). Sie liegen ±4 cm um die Rinde (Stamm-Radius 0,31 m). Die Krone hat keine Kollision. | höchstens 0,37 m von der Stammachse |
| Export-Gate | `uwp export --profile gate` PASS (0 Fehler, 0 Warnungen) | |
| Rinde | Poly Haven `bark_platanus` (CC0, in `ASSET_LICENSES.md`); die Tarnflecken werden in `vegetation.py` erzeugt | |

`_load_kit()` lädt jeden Ordner `SM_Veg_*` automatisch. Es fehlt also nur die Auswahl.

## Bitte (nur L9 darf das ändern)
1. Zeilen 429–435 (Baumscheiben am Bordstein):
   - `SM_Veg_OakTree_01` durch `SM_Veg_PlaneTree_01` ersetzen, in `kit.has(...)` und in `_prop(...)`.
   - Drehung **`rot_road + rng.randf_range(-0.17, 0.17)`** statt `rng.randf() * TAU`, also zur Straße wie die Laternen, ±10°. Sonst ragt die Krone in die Fassaden.
   - Maßstab **`rng.randf_range(0.8, 0.9)`**.
   - Die Baumscheiben (1 m hinter dem Bordstein, alle 22 m) bleiben, wie sie sind.
2. Zeile 390 (`park_slope`-Höfe): Dort steht kein Haus 3 m daneben, die Eiche kann bleiben. Wer tauscht, nimmt Maßstab 0,8–0,9 und prüft den Abstand zu den Häusern.
3. Die NY-Zellen mit dem Generator neu bauen und die Kollisions-Baseline nachziehen. Beides gehört L9.
   - Der Stamm (0,50–0,56 m) ist praktisch so breit wie bisher (Eiche 0,44–0,60 m).
   - Die Fußgänger gehen 0,8 m neben der Stammmitte (Gehweg-Route 1,8 m hinter dem Bordstein). Das bleibt frei: Der nächste Teil der Platane unter Kopfhöhe ist 0,40 m von der Laufline entfernt, ein Fußgänger braucht 0,35 m.
   - Danach muss `test_street_tree.gd` grün bleiben. Er prüft dann eure echten Platzierungen.

## Der Test prüft die echte Straße: `GodotProject/Tests/test_street_tree.gd` (im Gate)
Er lädt alle 16 NY-Zellen und findet 443 Baumscheiben und 801 Häuser. An jede Scheibe stellt er die Platane mit genau der Platzierung aus Punkt 1, in 10 Extremlagen (Maßstab 0,8 und 0,9, Drehung −0,17 … +0,17 rad), also 4.430 Platzierungen. Er prüft:

- keine Krone im Haus oder näher als 10 cm daran;
- nichts tiefer als Lieferwagen + 0,5 m über der Fahrbahn;
- die Laufline der Fußgänger bleibt frei;
- Kollision nur am Stamm;
- das Budget.

Sobald ihr Platanen in die Zellen setzt, prüft er **eure** echten Transformationen statt meiner Annahmen. Ein Abweichen von Punkt 1 fällt dann sofort auf.

**Heutige Eichen, so wie die Zellen sie setzen** (`UW_TREE_SABOTAGE=oak`, gemessen 14.12.):

| Prüfung | Ergebnis |
|---|---|
| Fassade | 44 von 443 Bordstein-Eichen stecken bis zu **0,35 m in der Hauswand**, 54 kommen ihr näher als 10 cm |
| Fahrbahn | Äste hängen bis **2,31 m** über die Fahrbahn: Der Lieferwagen (2,42 m) fährt durch die Krone |
| Gehweg | Stamm bzw. Kollision der Eiche stehen **auf der Laufline** der Fußgänger (0,00 m; die Platane hält 0,40 m) |

Der Tausch behebt also drei Fehler, nicht nur den Look.

## Nachweis
- Vorher/Nachher an denselben Brooklyn-Kameras, im selben eingefrorenen Bild. Die Bordstein-Eichen werden dafür zur Laufzeit genau wie oben beschrieben durch die Platane ersetzt, ohne Generatorlauf.
  - Bild: `Docs/Reports/renders_gpu/T-VEG-02/street_tree_before_after_fwdplus_lavapipe.jpg`
  - Werkzeug: `GodotProject/Tests/tools/capture_street_tree.gd`
- Ehrlich: Das Asset ist **Blockout (ca. 3/5)**. Die Krone besteht aus Blattmassen, Blatt-Karten mit Alpha gibt es noch nicht. Ein unabhängiges Review fehlt; Status READY FOR REVIEW.
