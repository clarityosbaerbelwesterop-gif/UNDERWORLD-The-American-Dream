# T-MIS-05 · Wings vor dem Stadtwechsel verlassen · 19.12.2026, 16:14 MEZ

Basis `33ce571f`. `Tests/manual/checkpoint_to_m06.gd` lässt den automatischen Stadtwechsel durchlaufen. `test_campaign_slots.gd` gibt den Wings-Abschluss im Spielstand vor. Der neue Test verknüpft den erflogenen Abschluss mit einer Unterbrechung während der viersekündigen Kapitelanzeige.

**Einzige Vorgabe:** Profil 2 nach The Raid, 4.500 Dollar, zu Fuß 5,5 m südlich des Markers. Ab dem Hauptmenü steuern Tastaturereignisse und Spielaktionen den Ablauf. Normaler Schaden, kein direktes Setzen der Flugsteuerung. Beim Steigflug fehlt der Abschluss noch. Nach Überflug der Ostgrenze speichert LA die Flugposition `(700,71; 224,87; 336,00)` und alle fünf Missionen. Pause → Hauptmenü, bevor eine NY-Datei existiert. Story → Profil 2 öffnet Brooklyn zu Fuß mit aktiver Kamera, M06-Marker und 4.500 Dollar. Der neue NY-Spielstand enthält alle fünf LA-Missionen und keine Flugkoordinaten.

Godot 4.7.2 headless, fester 60-Hz-Schritt, CPU 0–1, je Lauf leeres `UW_SAVE_DIR`. Zweiter Import erfolgreich nach Zeitlimit beim ersten. Aufruf ab Projektwurzel: `taskset -c 0,1 "$GODOT" --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_la_wings_resume.gd`.

| Modus | Exit | PASS / FAIL | Beobachtung |
|---|---:|---:|---|
| Normal | 0 | 12 / 0 | Profil 2 in Brooklyn fortgesetzt |
| `UW_AIR_SABOTAGE=1` | 1 | 5 / 1 | Höhenruder ausgefallen, Neigung 0,00 |
| `UW_SLOTS_SABOTAGE=city` | 1 | 10 / 1 | Fortsetzen führt in die falsche Stadt |

Grenzen: Rückkehr über das Menü im selben Prozess. Kein Prozessabbruch, kein Raid-Durchlauf, keine M06-Abnahme, keine Gesamtprüfung. Nur Test, UID und diese Übergabe neu.
