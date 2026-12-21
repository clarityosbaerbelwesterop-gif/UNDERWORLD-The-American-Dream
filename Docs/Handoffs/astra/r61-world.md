# Astra 3 · T-OW-13–17 / T-MIS-06 · DRAFT zur Abnahme

Stand 21.12.2026, 08:55 MEZ, `agents/opencode-astra-r61-world` ab `01a2ad9e`, lokal Godot 4.7.2, headless, feste 60 Schritte/s, pro Lauf eigener `UW_SAVE_DIR`. Protokolle und Testexporte im Arbeitsbaum: `Builds/astra-r61-world-local/`. Kein Gesamtgate und keine Sicht- oder Controllerabnahme. Texte, Abzweigungen und Preise sind Entwürfe.

* `555e6984`: Parser und sofortige Markerübergabe repariert. Kurier und Pannenhilfe benutzen erst nach Annahme dasselbe SideJobs-GPS und den gemeinsamen Zahlungsweg. Panne mit vorhandenem geparktem Auto, Werkzeug und Rückkehr. Vorbeifahrt, Fahndung, Ablauf und Entladen geprüft.
* `3ea3cb36`: `WorldRoot._world_data()` kopiert `Story.checkpoint_for_save()` tief, wenn vorhanden und nicht leer. Der nächste Schreibvorgang nach einer Leerung lässt das Feld weg. Nachweise mit Testquelle anstelle der Story: Pause-Speicherweg, Retry, Schreibfehler und Nebenzahlung. Echte M08–16-Checkpoint-Reihe separat mit Story-Zweig prüfen. Keine SaveGame-Änderung.
* `c1ff2edf`: gemeinsamer Y-Druck in Reichweite eines Auftrags gibt der Interaktion Vorrang. Solange der Player den Einstieg zuerst probiert, setzt WorldRoot nur die erreichbaren Autos für diesen Physikschritt aus der Gruppe `vehicles` und meldet sie verzögert wieder an. Falls die Integration die Priorität bereits im Player löst, diese lokale Überbrückung entfernen und die Tür-Gegenprobe auf den zentralen Pfad umlegen. Player, Story, UI und InputMap sind unverändert.
* `5314a847`: ab M06 an der Werkstatt `(91, 0.16, 207.5)` in Brooklyn. Lieferwagen bergen, Pickup provisorisch oder mit Werkzeug reparieren, Coupé über drei Zeitmesspunkte fahren, nach dem Ausstieg Schlüssel übergeben. Im bestehenden Profilspeicher schalten die drei Quittungen beide Buchten frei. RWD-Coupé / AWD-Pickup: vorhandene Karosserien, instanzbezogener Lack, eigene Leistung, Gewicht und Haltbarkeit. Abholung auch nach Totalschaden und Neustart; nach Sitzungsende werden Position und Schaden nicht aufbewahrt. Kein zweiter Bonus. Werkstattfahrt mit echten Aktionen bei statischem Parkbestand, ohne fließenden Zivilverkehr und Passanten. Profilwechsel und lange Rückkehr zur Garage teils über gesetzte Ausgangspositionen. Die öffentliche Story-Markierung bis M07 bzw. M09 wurde geprüft.
* `effda26d` / `ad378572`: `test_bank_escape` fährt beide Fluchten im selben Profil. Ausgangslage je Filiale: zu Fuß am Angebot, eigener Wagen am Bordstein. Danach Y für Zusage, Tasche, Ein- und Ausstieg; Lauf-, Gas-, Lenk- und Bremseingaben ohne Versetzen. Echte Streifen und Schaden, keine fahrende Zivilbevölkerung. Nord 663,6 Rest-HP, Süd 1.000. Zwei getrennte Sperrzeiten; nach dem Neuladen vor Süd 6.100, nach beiden Übergaben 8.500 Dollar und M07 weiterhin verfügbar. Der Überfall findet noch am Vorplatz statt.

## Lokale Prüfungen

`test_activity_state` 31, `test_street_encounters` 28, `test_bank_jobs` 39, `test_bank_escape` 33, `test_dealer_jobs` 196, `test_garage_jobs` 84, `test_gps` 32, `test_world_ny` 39, `test_world_systems` 18: 500/500 PASS, ohne Fehler oder Warnungen. `15a376b8`: M07 nach der Garage und M09 nach den Laboren im selben Profil gestartet; Speichern während der Story behält Geld, Quittungen bzw. Lagerbestand und Käufer. Bank/Dealer: lange Wege und Kampfergebnisse teils vorgegeben. Echte `InputEventJoypadButton`-Ereignisse über Godot, kein physischer Controller. Garage: 4.500 → 4.950 → 5.850 → 7.100; bei blockierter `.tmp` keine Freischaltung, alter Dateihash bleibt gleich. Import ohne Fehler.

Debug-Gegenproben, **alle Exit 1**, Zahlen = fehlgeschlagene reguläre Prüfungen. Präfix `UW_`, Suffix `_SABOTAGE`:

| Suite | Modus → FAIL |
|---|---|
| activity_state | ACTIVITY checkpoint/duplicate → 3/3 |
| street_encounters | ACTIVITY door → 1; ENCOUNTER spawn/reward/tools → 1/4/4; PLAYTHROUGH 1 → 1 (ein ObjectDB-Hinweis beim frühen Abbruch) |
| bank_jobs | BANK silent/clock/unmarked → 1/1/1; PLAYTHROUGH 1 → 1 |
| bank_escape | ACTIVITY door / BANK silent → 1/1 |
| dealer_jobs | TRADE early/stock → 1/1; STORY 1 → 1 |
| garage_jobs | ACTIVITY door → 1; GARAGE repair/stock/duplicate → 1/2/2; PLAYTHROUGH 1 → 1; STORY 1 → 1 |

## P3/P5 · Blender-Vorbereitung `56a055d7`, nur lokale Testexporte

Eigene deterministische Oberflächen für Bank, Pickup und Coupé, keine externen Texturen. `build-buildings --only SM_NY_Bldg_Bank` und `build-vehicles --only VH_Muscle_01,VH_Pickup_01` mit leerem `UWP_CACHE` und separatem `--repo` (Budget und Katalog des Projekts), danach `export-all --repo <Testordner> --profile gate --no-preview`: 3/3 PASS mit Blender 5.2.4. Bank: Säulenkappen trianguliert, zwei Distanzstufen aus der Fassadengeometrie gebaut. 1.676 / 349 / 157 Dreiecke. Die Meldungen zu fehlenden Tangenten und ungültigen LOD-Meshes sind weg. Der Blender-Exporter meldet noch gemeinsam genutzte Textur-Sampler. `Tools/underworld_pipeline/tests/test_brooklyn_pbr.py` 5/5, `check_brooklyn_exports.py <Testordner>/Assets` 2/2, `test_facade_albedo.py` PASS. `UW_BROOKLYN_PBR_SABOTAGE=flat` bei der Materialprüfung und `caps` beim Bankbau mit anschließendem GLB-Test: je Exit 1, ein Fehler. Keine Produktionsbinärdateien ersetzt. Vor Übernahme die drei Testexporte samt LOD-Sprüngen und Glanz unter Spiellicht prüfen.

## Offene Abnahme

Forward+ mit normalem Verkehr: Garage, Schalter und Türen, Lack und Sitzposition, Timer und Kamera bei der Flucht, beide Banken (`capture_bank_jobs.gd`, `UW_BANK_BRANCH=south` für Süd), Verkauf und Panne im Straßenbild. Begehbare Bankhallen benötigen geänderte Kollision und eine Anpassung des geschlossenen Verdeckungsvolumens in `city_occlusion.gd` beim Streaming-Team. Unabhängige Art-Prüfung, echter Pad-Durchlauf und frisches Gesamtgate stehen aus. Keine externe Ausführung.
