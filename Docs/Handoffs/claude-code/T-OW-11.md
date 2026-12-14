# T-OW-11 – Leben dort, wo die Kamera hinschaut (GPU-Bericht Punkt 9)

**Paket:** C6 (Verkehr, Fußgänger, Polizei) · **Stand:** READY FOR REVIEW · **Datum:** 2026-12-14

## Warum
GPU-Abnahme Punkt 9: Die Straßen in New York wirkten leer, ohne Autos und Fußgänger.

Meine erste Korrektur (T-BUILD-02b) hieß „nur ein Aufnahmefehler“. **Das war nur halb richtig:**
- Die Systeme laufen. Um Jason fahren 10 Autos und gehen 18 Fußgänger, in LA wie in NY.
- Im Bild sind davon aber kaum welche. Sie verteilen sich gleichmäßig auf rund 4 km Straße um Jason, die Kamera sieht etwa 150 m davon.
- Dazu stand Jason in den alten Aufnahmen auf der Fahrspur und hielt genau die Autos auf, die ins Bild gefahren wären.

Gemessen mit der alten Verteilung (Kamera auf Augenhöhe, 16:9, Mittel aus 24 Stichproben):

| Straße | Autos im Bild | Fußgänger im Bild |
|---|---|---|
| LA, Blick die Straße hinunter | 0,0 | 1,2–1,4 |
| LA, umgedreht | 0,6–1,2 | 2,0 |
| NY, Brownstones | 0,0 | 1,9–2,4 |

## Was sich geändert hat
| Datei | Änderung |
|---|---|
| `Scripts/world/street_view.gd` (neu) | `StreetView`: Sieht die Kamera einen Punkt (Sichtkegel plus 4 Sichtstrahlen gegen die Welt-Kollision, damit Laternen und Palmenstämme nicht täuschen)? Wie gut liegt ein Punkt zur Blickrichtung (Nähe zur Blickachse, Fahrtrichtung)? |
| `Scripts/world/traffic_system.gd` | 75 % der neuen Autos entstehen am besten von 14 Plätzen nach Blicklage, der Rest zufällig. Nah (ab 35 m) nur, wo es niemand sieht. Im Bild erst ab 110 m. Autos hinter der Kamera, ungesehen und über 60 m weg, werden wiederverwertet (nach 10 s Mindestlebenszeit). An Kreuzungen biegen Autos eher Richtung Blick ab. Gleiches Budget (`max_cars`). |
| `Scripts/world/pedestrian_system.gd` | Dasselbe für Fußgänger: 80 % nach Blicklage, nah ab 15 m nur ungesehen, im Bild ab 70 m, Wiederverwertung über 40 m. Gleiches Budget (`max_peds`). **Nachbesserung 14.12. abends:** Ein neuer Fußgänger wird danach bewertet, wo ihn die nächsten 36 m seiner Gehweg-Runde hinführen, nicht nur nach seinem Startpunkt (`route_view`). 85 % gehen in die Richtung, deren nächste 36 m besser im Bild liegen, zum Beispiel an der Querstraße um die Ecke in die Blickstraße. |
| `Scripts/world/wanted_system.gd` | Folgefix Polizei: Jede Fahrspur 90–190 m entfernt wird bewertet: Wie weit fährt der Streifenwagen auf der Straße, bis er 22 m an Jason heran ist (dort hält er, und die Polizisten steigen aus)? Er startet auf einer der schnellsten Spuren (bis 15 % über der besten, Zufall unter diesen), in Fahrtrichtung zur ersten Kreuzung. Vorher stand er an einer zufälligen Stelle quer zum Block und fuhr erst 42 m seitwärts. Gegenprobe `UW_WANTED_SABOTAGE=spawn` (alte Platzierung). |
| `Tests/test_street_life.gd` (neu) | 9 Prüfungen im laufenden Spiel, Bild 1920×1080 in einem SubViewport (headless ist das Fenster sonst 64×64). Die neunte (14.12. abends): nach 220 m Ortswechsel (Brownstones → Flatbush) muss die neue Straße 10 s später belebt sein. |
| `Tests/test_world_systems.gd` | Neue Prüfung „Streifenwagen startet auf seiner Spur Richtung erste Kreuzung“. |
| `Tests/tools/capture_street_life.gd` (neu) | Vorher-Nachher-Bilder. Jason steht auf dem Gehweg und ist ausgeblendet. Gespeichert wird die Stichprobe, die dem Mittel am nächsten liegt, also kein Rosinenpicken. |

## Nachweis der ersten Fassung (14.12. nachmittags)
Aktueller Stand mit 9 Prüfungen und 7 Startwerten: Abschnitt „Nachbesserung 14.12. abends“ unten.
- `test_street_life` – **PASS (8)**, 0 Engine-Fehler:
  - Bild ist 16:9.
  - LA: 4,6 Autos und 8,7 Fußgänger im Bild (Grenze 2 / 3).
  - Gleiches Budget: höchstens 10 Autos und 18 Fußgänger lebend.
  - Umgedreht: 5,2 / 4,8.
  - NY Brownstones: 3,9 / 7,3.
  - Nichts taucht im Bild auf: das nächste sichtbare neue Auto bei 118 m (Grenze 100 m), der nächste Fußgänger bei 72 m (Grenze 60 m).
  - Kein Flackern durch Wiederverwertung: 15 neue Autos und 10 neue Fußgänger pro Minute (Grenze 40 / 60).
- Andere Startwerte (`UW_STREET_SEED`): 11 → LA 5,8/8,5, umgedreht 5,2/6,0, NY 6,8/5,5; 23 → 3,4/4,5, 3,9/5,0, 6,1/3,7. Alle über den Grenzen.
- **Gegenproben** (nur Debug-Builds):
  - `UW_TRAFFIC_SABOTAGE=uniform UW_PEDS_SABOTAGE=uniform` (alte Gleichverteilung) → **FAIL (4)** von 8: LA 0,0/1,4 · umgedreht 1,2/2,0 · NY 0,0/2,4. Mit der neunten Prüfung FAIL (5), siehe unten.
  - `=popin` (Abstandsregel aus) → **FAIL (2)**: Auto taucht bei 40 m im Bild auf, Fußgänger bei 14 m.
- Polizei-Folgefix: `test_world_systems` war mit T-OW-11 rot. Die Fußgänger stehen jetzt woanders, also stand Jason woanders, und der Streifenwagen kam in 8 s nur 91 → 78 m näher (Grenze: 40 m). Ursache war der quer gestellte Wagen, nicht der Verkehr (Protokoll: Er fuhr erst 42 m seitwärts zur nächsten Kreuzung).
  - Nach dem Fix: **PASS (18)**, eine Prüfung mehr („Streifenwagen startet auf seiner Spur Richtung erste Kreuzung“). Der Wagen kommt 104 → 25 m näher, sein Straßenweg ist 1,01× die Luftlinie.
  - Mit der alten Fußgänger-Verteilung (Jason steht dann woanders): ebenfalls PASS, 108 → 30 m, 1,02×.
  - Gegenprobe `UW_WANTED_SABOTAGE=spawn` → **FAIL (2)**: Wagen quer (Ausrichtung 0,17), Straßenweg 1,85×, nur 91 → 78 m. Das ist genau der Fehler von vorher.
- **Regression** (Hauptbaum, je 0 Engine-Fehler): `test_world` 21, `test_world_ny` 38, `test_weather` 6, `test_world_audio` 23, `test_story_world` 31, `test_respawn` 16, `test_minimap` 18, `test_camera_b010_independent` 70, `test_settings` 49, `test_time_of_day` 8, `test_weapon_pickup` 35, `test_look_haze` 10, `test_story_ny_finale` 22 – alle PASS. `test_world_systems` siehe oben.
- **Bilder:** `Docs/Reports/renders_gpu/T-OW-11/street_life_before_after_fwdplus_lavapipe.jpg` – links alte Gleichverteilung, rechts neu; LA zwei Blickrichtungen, NY Brownstones und Flatbush. Forward Plus / Vulkan / lavapipe (CPU), Versandrenderer, **keine** GPU-Leistung.

## Nachbesserung 14.12. abends: Fußgänger liefen oft vom Bild weg
**Befund:**
- In der Lavapipe-Aufnahme war Flatbush (220 m nach der Brownstone-Straße) mit der neuen Logik leerer als vorher: 1,5 statt 3,5 Fußgänger im Bild.
- Ein Diagnose-Lauf ohne Bild in derselben Reihenfolge zeigte 5–6 von 18. Den Unterschied zur Aufnahme habe ich nicht vollständig geklärt (Physik und Laden laufen beim Rendern mit anderem Takt).
- Mit einem anderen Startwert (`UW_STREET_SEED=99`) fiel dann auch der Test durch: LA 1,3 Fußgänger, Flatbush 1,1.

**Ursache:** Bewertet wurde nur der Startpunkt. Fußgänger um die Ecke an der Querstraße liefen zur Hälfte von der Kreuzung weg. Ihre Richtung hing nur an der Reihenfolge der Gehweg-Runde. Ein Protokoll mit Seed 99 zeigt 4 von 5 an der Querstraße auf dem Weg weg von der Blickstraße.

**Fix:** Ein neuer Fußgänger wird danach bewertet, wohin ihn die nächsten 36 m führen (`PedestrianSystem.route_view`: mittlere Blicklage mit Laufrichtung, alle 4 m, ohne Raycasts), und geht dann in diese Richtung. Die Sichtregeln bleiben, wie sie sind.

**Nachweis:** `test_street_life` mit der neuen neunten Prüfung, 7 Startwerte (Standard, 1, 2, 3, 5, 42, 99), alle **PASS (9)**, 0 Engine-Fehler. Im Bild:

| Blick | Autos | Fußgänger |
|---|---|---|
| LA, die Straße hinunter | 2,6–4,6 | 3,4–8,9 |
| LA, umgedreht | 2,9–6,4 | 5,1–9,7 |
| NY Brownstones | 3,9–6,6 | 5,8–8,5 |
| Flatbush 10 s nach 220 m Ortswechsel | 2,7–6,0 | 4,2–8,7 |

- Nichts taucht im Bild auf: Fußgänger frühestens bei 72 m, Autos bei 110 m.
- Kein Flackern durch Wiederverwertung: höchstens 32 Autos und 12 Fußgänger pro Minute.

**Gegenproben:**
- `UW_PEDS_SABOTAGE=spot UW_STREET_SEED=99` (die erste T-OW-11-Version) → **FAIL**, LA 1,3 Fußgänger.
- Alte Gleichverteilung (`uniform`) → **FAIL (5)**: LA 0,0/1,4 · umgedreht 1,2/2,0 · NY 0,0/2,3 · Flatbush nach dem Sprung 0,0/1,9.
- `popin` (Abstandsregel aus) → **FAIL (2)**: Auto taucht bei 40 m im Bild auf, Fußgänger bei 14 m.

**Regression mit der Nachbesserung** (Hauptbaum, je 0 Engine-Fehler): `test_world_systems` 18, `test_world` 21, `test_world_ny` 38, `test_respawn` 16, `test_story_world` 31, `test_story_ny_finale` 22, `test_world_audio` 23, `test_minimap` 18 – alle PASS.

## Ehrliche Grenzen
- Gesehen nur auf lavapipe (CPU), 1280×720. Auf einem echten Monitor hat es noch niemand angeschaut.
- Gemessen wird „im Sichtkegel und nicht verdeckt“. Ob ein Fußgänger mit 70 m Abstand im Bild noch als Mensch lesbar ist, misst der Test nicht.
- Der Streifenwagen ist noch nicht blickbewusst: Er kann ab 90 m im Bild erscheinen. Die Platzierung achtet nur auf Spur und Weg.
- Die Tankstellen-Kollision verdeckt eventuell Sichtlinien über den offenen Vorplatz (Kollision ≠ Bild). Ungeprüft.
- Ein Debug-Lauf zeigte einmal Fußgänger 2–4 m über dem Boden bei Tankstelle/Motel. In späteren Läufen nicht wieder gesehen (0 Fälle). Der Test meldet Fußgänger über 1,2 m als INFO.
- Offen aus Punkt 9: In Brooklyn stehen kalifornische Eichen statt Straßenbäumen (C12-Asset + L9-Auswahl, T-VEG-02).
