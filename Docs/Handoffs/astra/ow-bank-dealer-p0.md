# T-OW-14 / T-OW-15 · P0-Teilphase: Bankbeutel und bestehende Dealer-Prüfung

2026-12-20 · Basis `dd627b603636767ac5383ade5177e1c17d43dc8b` · Branch `agents/opencode-astra-ow-bank-dealer`.

## Umfang

Kleine, reviewbare Bank-Phase innerhalb T-OW-14. Der vorhandene Duffel-Beutel erhält in der Welt einen schwebenden, goldfarbenen `CASH`-Hinweis. Der optionale zweite Beutel bleibt bis zum Aufnehmen des ersten verborgen und ist danach sichtbar und per vorhandener Interaktion erreichbar. Auftragsdaten, Belohnungen, Fahndungsstufen, Dealer-Logik und Hauptmissionen blieben unverändert. Es wurde keine GPU-Arbeit gestartet.

Die Dealer-/Labor-Suite ist als angrenzende Regression gelaufen; in dieser Phase wurde daran keine Gameplay- oder Storylogik ergänzt. Die bestehenden Dealer-Inhalte bleiben DRAFT. B-012 hält fest, dass Texte, Käuferwahl und Beträge nicht als genehmigter Kanon gelten; die vorgeschlagene Garagenreihe bleibt offen.

## Änderungen

- `GodotProject/Scripts/world/bank_job.gd`: Weltmarker auf Beuteln, verzögerte Sichtbarkeit des Bonusbeutels; Debug-Gegenprobe `UW_BANK_SABOTAGE=unmarked` lässt den Marker aus.
- `GodotProject/Tests/test_bank_jobs.gd`: prüft Marker, anfängliche Zurückhaltung des Bonusbeutels und dessen Sichtbarkeit nach der ersten Aufnahme.
- Task-Board, B-012, Journal und dieses Handoff dokumentieren Status und Grenzen.

## CPU-Nachweise

Godot `4.7.2.stable.official.ed1daf0bf`, Headless, fixe 60 Schritte/s. Der gezielte Runner importierte das Projekt vor dem Testlauf.

| Suite | Ergebnis |
|---|---:|
| `test_bank_jobs` | PASS · 38 Checks |
| `test_dealer_jobs` | PASS · 194 Checks |
| `test_activity_state` | PASS · 23 Checks |
| `test_gps` | PASS · 32 Checks |
| `test_world_ny` | PASS · 39 Checks |
| `test_world_systems` | PASS · 18 Checks |

Zusammen: 344 Gameplay-Checks über sechs Suiten. Der Banktest wurde normal und mit Sabotage jeweils in isolierten `UW_SAVE_DIR`s ausgeführt.

## Gegenproben

| Modus | Exit | FAIL | Beobachtung |
|---|---:|---:|---|
| `UW_BANK_SABOTAGE=unmarked` | 1 | 1 | Neuer Marker-Check schlägt rot fehl. |
| `UW_BANK_SABOTAGE=silent` | 1 | 1 | Vorhandener Alarm-Check schlägt fehl. |
| `UW_BANK_SABOTAGE=clock` | 1 | 1 | Vorhandener Bonuszeit-Check schlägt fehl. |
| `UW_PLAYTHROUGH_SABOTAGE=1` | 1 | 1 | Vorhandener Interaktions-/Annahme-Check schlägt fehl. |

## Offen / nicht behauptet

- Die normale Fluchtfahrt per Fahrzeug und die Bank-Innenräume sind nicht umgesetzt oder nachgewiesen.
- Kein GPU-Capture: Lesbarkeit, Platzierung und Bildwirkung des neuen 3D-Hinweises sind visuell unbestätigt.
- Die Garage-/Sonderwagen-Reihe von T-OW-15 bleibt offen.
- Keine Owner-Freigabe für Dealer-Story, Dialog, Käuferwahl, Beträge oder Laborfolgen; siehe B-012 und den DRAFT-Abschnitt in `Handoffs/astra/ny-m07.md`.
- `RUN_ALL.sh` wurde für diese Teilphase nicht ausgeführt. Kein `READY-TO-MERGE` und keine Aussage, T-OW-14/15 seien abgeschlossen.
