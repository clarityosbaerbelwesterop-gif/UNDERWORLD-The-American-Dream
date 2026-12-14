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
| `Scripts/world/pedestrian_system.gd` | Dasselbe für Fußgänger: 80 % nach Blicklage, nah ab 15 m nur ungesehen, im Bild ab 70 m, Wiederverwertung über 40 m. 85 % laufen auf die Kamera zu statt weg. Gleiches Budget (`max_peds`). |
| `Scripts/world/wanted_system.gd` | Folgefix Polizei: Jede Fahrspur 90–190 m entfernt wird bewertet: Wie weit fährt der Streifenwagen auf der Straße, bis er 22 m an Jason heran ist (dort hält er, und die Polizisten steigen aus)? Er startet auf einer der schnellsten Spuren (bis 15 % über der besten, Zufall unter diesen), in Fahrtrichtung zur ersten Kreuzung. Vorher stand er an einer zufälligen Stelle quer zum Block und fuhr erst 42 m seitwärts. Gegenprobe `UW_WANTED_SABOTAGE=spawn` (alte Platzierung). |
| `Tests/test_street_life.gd` (neu) | 8 Prüfungen im laufenden Spiel, Bild 1920×1080 in einem SubViewport (headless ist das Fenster sonst 64×64). |
| `Tests/test_world_systems.gd` | Neue Prüfung „Streifenwagen startet auf seiner Spur Richtung erste Kreuzung“. |
| `Tests/tools/capture_street_life.gd` (neu) | Vorher-Nachher-Bilder. Jason steht auf dem Gehweg und ist ausgeblendet. Gespeichert wird die Stichprobe, die dem Mittel am nächsten liegt, also kein Rosinenpicken. |

## Nachweis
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
  - `UW_TRAFFIC_SABOTAGE=uniform UW_PEDS_SABOTAGE=uniform` (alte Gleichverteilung) → **FAIL (4)**: LA 0,0/1,4 · umgedreht 1,2/2,0 · NY 0,0/2,4.
  - `=popin` (Abstandsregel aus) → **FAIL (2)**: Auto taucht bei 40 m im Bild auf, Fußgänger bei 14 m.
- Polizei-Folgefix: `test_world_systems` war mit T-OW-11 rot. Die Fußgänger stehen jetzt woanders, also stand Jason woanders, und der Streifenwagen kam in 8 s nur 91 → 78 m näher (Grenze: 40 m). Ursache war der quer gestellte Wagen, nicht der Verkehr (Protokoll: Er fuhr erst 42 m seitwärts zur nächsten Kreuzung).
  - Nach dem Fix: **PASS (18)**, eine Prüfung mehr („Streifenwagen startet auf seiner Spur Richtung erste Kreuzung“). Der Wagen kommt 104 → 25 m näher, sein Straßenweg ist 1,01× die Luftlinie.
  - Mit der alten Fußgänger-Verteilung (Jason steht dann woanders): ebenfalls PASS, 108 → 30 m, 1,02×.
  - Gegenprobe `UW_WANTED_SABOTAGE=spawn` → **FAIL (2)**: Wagen quer (Ausrichtung 0,17), Straßenweg 1,85×, nur 91 → 78 m. Das ist genau der Fehler von vorher.
- **Regression** (Hauptbaum, je 0 Engine-Fehler): `test_world` 21, `test_world_ny` 38, `test_weather` 6, `test_world_audio` 23, `test_story_world` 31, `test_respawn` 16, `test_minimap` 18, `test_camera_b010_independent` 70, `test_settings` 49, `test_time_of_day` 8, `test_weapon_pickup` 35, `test_look_haze` 10, `test_story_ny_finale` 22 – alle PASS. `test_world_systems` siehe oben.
- **Bilder:** `Docs/Reports/renders_gpu/T-OW-11/street_life_before_after_fwdplus_lavapipe.jpg` – links alte Gleichverteilung, rechts neu; LA zwei Blickrichtungen, NY Brownstones und Flatbush. Forward Plus / Vulkan / lavapipe (CPU), Versandrenderer, **keine** GPU-Leistung.

## Ehrliche Grenzen
- Gesehen nur auf lavapipe (CPU), 1280×720. Auf einem echten Monitor hat es noch niemand angeschaut.
- Gemessen wird „im Sichtkegel und nicht verdeckt“. Ob ein Fußgänger mit 70 m Abstand im Bild noch als Mensch lesbar ist, misst der Test nicht.
- Der Streifenwagen ist noch nicht blickbewusst: Er kann ab 90 m im Bild erscheinen. Die Platzierung achtet nur auf Spur und Weg.
- Die Tankstellen-Kollision verdeckt eventuell Sichtlinien über den offenen Vorplatz (Kollision ≠ Bild). Ungeprüft.
- Ein Debug-Lauf zeigte einmal Fußgänger 2–4 m über dem Boden bei Tankstelle/Motel. In späteren Läufen nicht wieder gesehen (0 Fälle). Der Test meldet Fußgänger über 1,2 m als INFO.
- Offen aus Punkt 9: In Brooklyn stehen kalifornische Eichen statt Straßenbäumen (C12-Asset + L9-Auswahl, T-VEG-02).
