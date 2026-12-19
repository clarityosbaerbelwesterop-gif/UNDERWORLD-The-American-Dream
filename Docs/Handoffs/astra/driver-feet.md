# T-ANIM-01 · Jason am Steuer · 19.12.2026, 16:42 MEZ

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
