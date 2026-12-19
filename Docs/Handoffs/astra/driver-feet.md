# T-ANIM-01 · Jason am Steuer · 19.12.2026, 16:42 MEZ

## Nachmessung Spritzwand · 17:13 MEZ · ab 8d1cd6c3

`UW_FOOT_IK_SABOTAGE=1 probe --both-seats` (Funktion unten), Exit 0, 72 Stichproben. Jason in zwei getrennten Szenen je Auto, Beifahrer über `enter_passenger` und `set_seated` ohne gestartete Mission. Rohdaten `/tmp/opencode/uw-footwell-8d1cd6c3-diI1zs/both.log`. **In allen sechs Autos treffen beide Fahrerschuhe die Spritzwand. Die Beifahrerschuhe bleiben frei.**

`profiles.py:PROFILES` → `interior.py:150–157`: Vorderkante des Armaturenbretts = 56 cm vor dem Sitz plus Tiefe (hier immer Mindesttiefe 30 cm), Innenfläche der Spritzwand weitere 4 cm zurück. Die breiten vertikalen Dreiecke von `Interior` ergeben denselben 4-cm-Quader wie die Profile. Lokale Z-Werte der Innenfläche: Sedan/Polizei/Taxi 0,92 m, Muscle 0,56 m, Pickup 1,12 m, Van 1,92 m. Die Prüfung zählt Punkte **im** Wandvolumen und misst zusätzlich den Überstand ab Innenfläche. `--require-fit` bewertet weiterhin nur Boden und Straße.

| Position | Überstand Sohle L/R | Überstand ganzer Schuh L/R | Sohlenpunkte in Wand L/R | Schuhpunkte in Wand L/R |
|---|---:|---:|---:|---:|
| Fahrer | 27 / 57 mm | 30 / 60 mm | 23 / 17 | 65 / 61 |
| Beifahrer | 40 / 40 mm frei | 35 / 35 mm frei | 0 / 0 | 0 / 0 |

Sohle = unterste 10 mm in Bindepose, 109 Vertices je Seite. Ferse/Spitze = tiefste Stelle im hinteren/vorderen Fünftel. Der rechte Fahrerschuh reicht sogar rund 20 mm durch die Wand. Auch im Van mit vollständig über der Platte liegenden Sohlen besteht die Kollision. Die Länge Knie–Knöchel bleibt ohne Gelände-IK bei 438,89/438,90 mm.

### Fertigungsvorschlag für die nächste Generatoriteration (ungeprüfter Entwurf)

1. `build_interior` Boden und Wand **ersetzen**, alte Flächen in den Ausschnitten entfernen. Lokale Achsen: vorwärts = Godot +Z = Blender −Y. Fahrerseitig eine gestufte Tasche unter dem Armaturenbrett: ab 82 cm vor H-Punkt Öffnung über die beiden Schuhe (X von Sitz-X −22 bis +22 cm, oben Sitzhöhe −4 cm). Rückwand innen bei 90 cm vor H-Punkt, 4 cm tief, seitlich und oben mit Rücksprüngen an vorhandene Wand anschließen. Damit nominal 20 mm vor dem vordersten Schuh. Beifahrerseite bei 82 cm belassen. Boden bis an beide Innenflächen führen. Radkasten und Motorraum dabei vor Freigabe prüfen.
2. Zwei getrennte Fußraumeinsätze, hintere Kante 44 cm vor H-Punkt, bis zur jeweiligen Wand. Fersenauflage aus gemessener Sitztiefe: Fahrer Sitz-Y −253,62 mm, Beifahrer −237,94 mm. Höhen in mm relativ zum Fahrzeugursprung, Klammer = Änderung zur vorhandenen Oberseite:

| Profil | Fahrer | Beifahrer |
|---|---:|---:|
| Sedan, Polizei, Taxi | 266,38 (−33,62) | 282,06 (−17,94) |
| Muscle | 206,38 (−33,62) | 222,06 (−17,94) |
| Pickup | 526,38 (+46,38) | 542,06 (+62,06) |
| Van | 546,38 (+146,38) | 562,06 (+162,06) |

3. **Keine durchgehende 60-mm-Platte absenken.** Sedan: Unterkante dann 206 mm, `Body` beginnt bereits bei 240 mm. Muscle: 146 statt mindestens 180 mm. Dünne, seitlich und vorn ansteigende Mulden für die niedrigen Autos; erhöhte Podeste für Pickup und Van. Boden für jeden Eckpunkt an tatsächlicher `Body`-Innenseite begrenzen, auch bisherigen Plattenrand beschneiden: am Van bei Z≈1,78 m liegt der eingezogene Radkasten bei X≈±0,70 m auf Y≈0,49 m, bisherige Platte bis ±0,87 m. Beifahrerschuh außen bis X=−0,697 m. Keine pauschale Freigabe für eine rechteckige Wanne.
4. Vor Bau: aus LOD0-`Body` mit vertikalen und seitlichen Schnitten Innenkontur bestimmen, Einsätze einschließlich Rand und Unterseite mindestens 2 mm innen halten. Alle Einsätze gegen Karosserie-Dreiecke auf Schnitt und gegen Schuhmesh auf Freiheit prüfen. Bei zu kleinem Platz Kontur lokal verengen oder Entwurf verwerfen. Keine bestätigte Wandstärke oder Kollisionsfreiheit des Entwurfs. Sitz, Lenkrad und Clips unverändert. Das Messwerkzeug erkennt die aktuelle ebene Platte und durchgehende Wand; nach Umbau getrennte Flächen auswerten.

Diagnose auf `968f0b0b`, Godot 4.7.2 headless, 60 Hz. Anlass: brauner Schuh unter der Fahrertür im RTX-Bild `astra-seated31.jpg`. **Die Gelände-Fuß-IK zieht beide Schuhe im Sedan um 30 cm nach unten.** Ohne sie bleibt eine zweite Abweichung von 3,36 cm im Innenboden.

## Reproduktion

Ab Repo-Wurzel mit importiertem Projekt, jeder Lauf in einem eigenen Prozess:

```bash
source /opt/uw/kit/env.sh
probe() {
  UW_SAVE_DIR=$(mktemp -d /tmp/opencode/feet.XXXXXX) taskset -c 2,3 "$GODOT" --headless --fixed-fps 60 --path GodotProject --script res://Tests/tools/measure_driver_feet.gd -- "$@"
}
probe
UW_FOOT_IK_SABOTAGE=1 probe
probe --require-fit
```

`Tests/tools/` ist ein Diagnosewerkzeug außerhalb des Gates. Normal und mit dem vorhandenen Debug-Schalter: Exit 0, jeweils 36 Einzelmessungen (6 Autos × 2 Füße × 3 Zeitpunkte), keine Engine-Fehler. `--require-fit` ohne Schalter: Exit 1 wie erwartet bei mehr als 5 mm Durchdringung des Innenbodens oder negativer Straßenfreiheit. Unvollständige Messung: Exit 2. Lokale Rohdaten: `/tmp/opencode/uw-measure-feet-968f0b0b-vsbSyN/{live-final,off-final,strict}.log`.

## Ergebnisse im Stand

Abstand der tiefsten Schuhstelle in **cm**, negativ = darunter. Straßenwerte links/rechts, letzte Messung. Innenbodenwerte bei allen drei Messungen auf beiden Seiten gleich.

| Fahrzeug | Sitz / Innenboden Y | Innenboden normal → ohne IK | Straße normal → ohne IK |
|---|---:|---:|---:|
| Sedan, Polizei, Taxi NY | 52 / 30 | −33,36 → −3,36 | −3,06 / −3,05 → +26,94 / +26,95 |
| Muscle | 46 / 24 | −33,36 → −3,36 | −9,21 / −9,19 → +20,79 / +20,81 |
| Pickup | 78 / 48 | +4,64 → +4,64 | +52,82 / +52,84 → +52,82 / +52,84 |
| Van | 80 / 40 | +14,64 → +14,64 | +55,97 / +55,99 → +55,97 / +56,00 |

Bei den vier tiefen Fahrzeugen: Knie–Knöchel links/rechts 70,82/70,16 cm, ohne IK 43,89/43,89 cm. Pickup und Van jeweils 43,89 cm. Unterhalb der Straße: normal 24/36, ohne IK 0/36. Im Innenboden jeweils 24/36.

## Messung und offene Punkte

- Sedan in `LA_CallowayAve` wie `capture_seated.gd`, weitere Wagen über `WorldStreamer.make_car` auf `PT_VehicleTestRange`. Echter Einstieg und `A_Jason_Sit_Driver`. Bei `skeleton_updated` nach den Modifikatoren: alle 2.555 LOD0-Vertices von `Skeleton3D/SK_Jason_Boots` mit Skin-Bindematrizen und Gewichten auf CPU verformt. Knöchel gegen `FootIK.get_applied_foot_positions()` geprüft. Gleichnamiger LOD-Container unter Armature ist ungeeignet.
- Fahrzeuglokal +X links, +Y oben, +Z vorwärts. Oberseite der 6-cm-Platte aus horizontalen Dreiecken des importierten `Interior`-Meshes. Straßenhöhe per Welt-Ray (Layer 1) am tiefsten Punkt. `outside` zählt alle Schuhvertices außerhalb des Plattengrundrisses, auch oberhalb der Sohle. Keine Prüfung von Pedalen, Spritzwand, bewegtem Fahrzeug oder GPU-Bild.
- `test_sit_clips.gd` 30/30 und `test_vehicle.gd` 143/143 bestanden (inklusive absichtlicher Warnung zum falschen Radradius). Sitzstatus, Becken, Kopf und Hände sind dort erfasst, die Sohlenfreiheit fehlt.
- Vorschlag: In `CharacterVisual.set_seated` Gelände-Fuß-IK während des Sitzens aussetzen, beim Aufstehen vorherigen Status wiederherstellen und Glättung neu initialisieren. `foot_ik.gd` sucht bis 50 cm ab 5 cm über dem Knöchel nach Boden und versetzt nur den Fuß um bis zu 30 cm. Danach Fußraum separat abgleichen: `animations.py:sit_pose` und `vehicles/interior.py:check_fit` rechnen mit 22 cm unter dem Sitz; am Schuh gemessen sind es 25,36 cm. Ziel: mindestens −5 mm Innenbodenfreiheit, keine Straßendurchdringung, unveränderte Unterschenkellängen. Keine Änderung an Spiel oder Assets.
