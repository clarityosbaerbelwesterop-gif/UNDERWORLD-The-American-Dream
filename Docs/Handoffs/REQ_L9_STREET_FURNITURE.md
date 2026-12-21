# Request: Straßenmöbel – Hängeschild steht am Boden, U-Bahn-Eingang und Haltestelle auf der Gehlinie

**An:** L9 (Besitzer von `GodotProject/Scripts/tools/build_world_la.gd`, der LA- und NY-Zellen und `Tests/Data/world_collision_baseline.json`), über die Regie
**Von:** Claude Code (C6 Fußgänger)
**Datum:** 2026-12-14
**Priorität:** P2 (Bild + Welt-Physik). Punkt 1 ist ein sichtbarer Fehler; Punkt 2 ist nur ein Hinweis, er blockiert nichts mehr.

## Wie ich darauf gestoßen bin
`test_street_life` hat seit 14.12. eine zehnte Prüfung: „niemand steht über 1,2 m über dem Gehweg“. Mit dem ersten T-OW-11-Stand standen Fußgänger aufeinander (mein Fehler, behoben, siehe `Docs/Handoffs/claude-code/T-OW-11.md`). Eine Probe mit Strahlen von oben hat an den beiden Fundstellen aber auch Kollision von Straßenmöbeln gezeigt:

| Fundort | Kollider (Pfad im Spiel) | Oberkante | Was dort stand |
|---|---|---|---|
| LA, Zelle 1_2, (-136,0 / 8,0) | `Cell_1_2/Props/Sign_Projecting/SM_LA_Sign_Projecting/UCX_SM_LA_Sign_Projecting_00` | 1,26 m, über mehr als 1,2 × 1,2 m | ein Fußgänger **oben auf dem Schild** (Füße auf 1,3 m) |
| NY, Zelle 1_2, (-65,5 / 6,8) | `Cell_1_2/Props/…/SM_NY_SubwayEntrance/UCX_SM_NY_SubwayEntrance_00` | 1,16 m, 0,3–0,6 m neben dem Gehweg-Punkt | drei Fußgänger übereinander (mein Fehler) |

## 1. `SM_LA_Sign_Projecting` steht am Boden und ist eine Rampe (Bitte: beheben)
- Das Modell ist ein **Hängeschild** (Ausleger-Schild): Wandplatte, Arm, Schildtafel – gedacht für die Fassade in etwa 3 m Höhe, quer zur Wand. Siehe `Assets/Environment/LA/SM_LA_Sign_Projecting/SM_LA_Sign_Projecting_preview.png`.
- `build_world_la.gd` Zeilen 461–470 stellt es aber wie Mülltonne und Zeitungskasten **auf den Gehweg** (`y = 0,16`, 0,6 m vor der Fassade) und dreht es **zufällig** (`rng.randf() * TAU`). Im Bild steht damit eine schwarze Platte mit Arm etwa 1,3 m hoch mitten im Weg, in beliebiger Richtung.
- Die Kollision ist **eine** konvexe Hülle über das ganze Kreuz. Ihre Seiten sind schräg, darum wirkt sie wie eine Rampe: ein Fußgänger, der dagegen gedrückt wurde, ist hinaufgerutscht und blieb oben stehen.
- Bitte eins von beiden:
  - **a) (empfohlen)** an die Fassade hängen: Unterkante ≥ 2,5 m (Durchgangshöhe), Wandplatte an der Fassadenlinie (9 m von der Straßenmitte), Arm zur Straße. Drehung aus der Fassadenrichtung statt zufällig. Dann ist die Kollision über Kopfhöhe und blockiert niemanden.
  - **b)** falls es ein Aufsteller am Boden bleiben soll: ein anderes Modell (Gehweg-Aufsteller), Drehung parallel zur Fassade, und die Kollision als Boxen je Teil statt einer Hülle (keine schrägen Flächen, an denen man hochrutscht).
- Danach bitte die Zellen neu erzeugen und `Tests/Data/world_collision_baseline.json` nachziehen (beides deins).

## 2. U-Bahn-Eingang und Bushaltestelle stehen auf der Gehlinie (nur Hinweis)
- Die Fußgänger laufen die Linie `WorldLayout.sidewalk_loop` 6,8 m von der Straßenmitte (Gehweg 5–9 m). `SM_NY_SubwayEntrance` steht 2,0 m vom Bordstein (7,0 m), `SM_LA_BusStop` 1,6 m (6,6 m) – also **auf** dieser Linie.
- Das ist auf echten Gehwegen auch so, und es blockiert **nichts mehr**: seit dem Fix legen die Fußgänger ihre Wegpunkte auf das Navmesh (das die Möbel mit 0,45 m Abstand ausspart), weichen also aus, und wer trotzdem festsitzt, dreht nach 2,5 s um (`NPCController.route_blocked`, Test in `test_ai`).
- Optional für ein besseres Bild: den U-Bahn-Eingang mit der Längsseite **an den Bordstein** stellen (in New York stehen sie meist direkt an der Bordsteinkante) und zur Fassade mindestens 1,5 m Gehweg frei lassen.

## 3. Ampelmasten an den Blockecken (nur Info)
- Die Masten stehen bei (±6,4 / ±6,4) neben der Kreuzung, 0,57 m vom Eckpunkt der Gehlinie. Das ist in Ordnung. Ich hatte die Wegpunkte der Fußgänger kurz nach außen versetzt; dann lagen die Ecken auf den Masten und drei Leute verkeilten sich (`test_world`). Die Ecken bleiben jetzt auf der alten Linie. Nichts zu tun.

## Was ich nicht anfasse
`build_world_la.gd`, die Zellen, `kit.py`/`buildings.py` und die Kollisions-Basis sind deine. Ich habe nur gemessen und meine Fußgänger robust gemacht.
