# T-MIS-05 · M07-Taxifahrt · 20.12.2026

## Ergebnis

Der bisherige M07-Eingabetest blieb mit seinem geraden Weg über die Ost-West-Straße an wechselndem Verkehr hängen. Die Testfahrt folgt jetzt der Parallelstraße im Norden und hält die rechte Ostspur bei `z=2`:

`(-166.5, 85.5) → (-84, 85.5) → (-82, 2) → (252, 2) → (250, 20)`.

Der Test fährt mit normalen Spielereingaben und aktiver Verkehrssimulation. Der Spielstand wird nach M06 aus einer unveränderten Profilkopie geladen.

## Belege

- Zwei getrennte frische Saves, `UW_RNG_SEED=56`, Godot 4.7.2, `--headless --fixed-fps 60`.
- Beide Läufe: **29/29 PASS**, Exit 0. Tod und automatischer Neustart, drei Wachen mit drei bestätigten Treffern, Paketaufnahme, reguläres Einsteigen und Laden ins Taxi, Fahrt durch die Käuferzone, genau `$3000` Auszahlung, Profilstand `$7500` und M08-Angebot.
- Der zweite Lauf unter `/tmp/opencode/astra-m07-detour5-2fze4X/run.log` wurde anschließend in einem separaten Godot-Prozess geprüft: `--verify-sale` **4/4 PASS**, Exit 0; M08-Marker und verbrauchte Revolvermunition werden fortgesetzt.
- Erster Lauf: `/tmp/opencode/astra-m07-detour4-VOmCfx/run.log`.
- Gegenproben aus einem dritten frischen Save: `UW_PLAYTHROUGH_SABOTAGE=1` → Exit 1, 1 Fehler am Paket-Interakt; `=2` → Exit 1, 1 Fehler beim Laden des Pakets ins Taxi. Der separate vorgesehene M01-Lauf für `=3` besteht mit **14/14 PASS**, Exit 0, Seed 2; M01 über Eingabe in 147,3 Spielsekunden abgeschlossen (`/tmp/opencode/astra-m01-sabotage3-z3d5wF/run.log`).

## Grenzen

Keine RTX-Aufnahme oder Sichtprüfung in diesem Nachweis. Der Lauf ist ein automatisierter Eingabetest, keine menschliche Spielabnahme. `ny_m07_stash.gd` liegt außerhalb der automatisch ausgeführten `test_*.gd`-Suiten; der Gesamtgate für den neuen Stand steht noch aus. Der M07-Kernablauf ist zweimal reproduzierbar, der übergreifende Kampagnen- und GPU-Abnahmestatus bleibt offen.
