# Private Linux-Demo · 21.12.2026 · Teilprüfung

## Kampagnenbilder `ed3b418b`

Godot 4.7.2.stable.official.ed1daf0bf, Linux, Vulkan 1.4.329, Forward+ / NVIDIA GeForce RTX 4090 / 595.112.13. PNG, 1920×1080. Der Fotomodus blendete HUD, Marker und Beschriftungen aus und nutzte eine eigene Kamera im Spiel. Ausgabe direkt aus dem Viewport, ohne nachträgliche Bearbeitung. Alle drei Bilder wurden geöffnet und mit dem Kameraprotokoll und den SHA-256-Prüfsummen im lokalen Pod-Archiv `results/` verglichen. Die Auswahl zeigt den Entwicklungsstand. Eine Art-Freigabe steht aus.

| In `Docs/Kickstarter/screenshots/` | Original im Archiv | Motiv und Grenzen |
|---|---|---|
| `01_mission.png` | `r61missionC/m01_05_wide.png` | M01, Jason zielt aus der Garage auf zwei Gegner. Schlichte Wände und Deckung. |
| `02_openworld.png` | `r61cityA/LA0_night.png` | LA bei Nacht, Gegenverkehr, Palmen, Fenster und Ampel. Das Protokoll zählt 10 Autos und 18 Passanten in der Simulation. Die Fassaden wiederholen sich. |
| `03_hero.png` | `r61heroA/portrait_186_door.png` | Jason neben dem Wagen im Abendlicht. Porträt mit angeschnittenen Beinen und Wagenfront. |

## Stand des Spiels

`a565f398`: privater Spieltest. Bei aktiver Verbindung in LA 3.360 Spielbilder in 274,36 s, 12,25 FPS, Minimum 0,63, 1%-Low 1,24. 242 Bilder über 100 ms. Erneute Verbindung mit Chrome und Pause über simuliertes Start-Signal: 145 dekodierte Bilder und 247 Tonpakete mit Signal. Die Bildzeiten des Spiels werden vor der Übertragung gemessen. Die ursprüngliche Übertragung war auf 30 FPS begrenzt. Zugang und Spielstände bleiben privat.

`03fc8d26`: separater Linux-Export mit Menü- und Speicheränderungen, Brooklyn M08–16, Werkstatt und Fluchten. Frischer Import, 300 Bilder Starttest, beide Build-Prüfsummen lokal und auf dem Pod gleich. 392 Prüfungen in neun lokalen Suiten ohne Fehler und Warnungen: `ped_repath` 6, `perf_bench` 48, `story_ny_pause` 13, `activity_state` 31, `story_ny_checkpoint` 49, `garage_jobs` 82, `street_encounters` 28, `bank_escape` 33, `story_ny_return` 102. Gegenproben (Exit 1): `UW_PED_REPATH_SABOTAGE=burst` 1 Fehler, `UW_BENCH_SABOTAGE=trace/low/warmup/route` 6/4/4/3 Fehler. Wege und Kämpfe werden in diesen Tests teilweise vorgegeben. Story und Preise sind Entwürfe, siehe `r61-story.md`. Durchgehender Spieltest per physischem Controller und Gesamtprüfung des neuen Stands offen.

## Diagnose auf der RTX 4090

EPYC 7B13, 128 sichtbare logische CPUs, CPU-Zeit für 17,85 Kerne im Container. Linux-Export über Xvfb, sechs Godot-Worker, Hoch, nativ 1920×1080, VSync aus, Seed 2. Feste LA-Strecke mit Verkehr und Fußgängern, Tag und Nachtregen je 160 m nach je 3 s Einlauf. Mindest-FPS = 1000 / längste Bildzeit in ms. 1%-Low = Kehrwert der mittleren Dauer der langsamsten 1 % der Bilder. Keine Langstreckenabnahme. Lokale Belege unter `Builds/pod-results/`.

* `perf61live/high1_w6` und `perf62control/high_w6`: derselbe Export `a565f398` erreicht zu verschiedenen Zeiten 24,2 bzw. 44,5 FPS. Der Unterschied lässt sich keiner Codeänderung zuschreiben. `perf62probe` zeigt Aussetzer in Gruppen, bis 423 ms im Physikfenster, Median der GPU-Zeit 2,86 ms. Die Fenster können sich überlappen.
* `perf62new/high_w6`: `03fc8d26` erreicht 45,3 FPS, Minimum 6,22, 1%-Low 10,6. `perf62ready` mit Profilierung: bei 174,75 m fällt ein 121-ms-Bild mit dem dritten Zelleinbau zusammen. Gleichzeitig verbrauchen viele Threads das CPU-Kontingent. Der GPU-Median liegt bei 2,60 ms, die Zeit zwischen Beginn und Ende der Bildausgabe bei 12,54 ms.
* `perf62render/sep_w6` und `perf62new/sep_w6`: der experimentelle Grafikthread meldet beim Beenden einen Fehler in `RenderingDevice::finalize`, Prozessabsturz. Beide Messwerte verworfen, Einstellung bleibt aus.

## 21.12.2026 · RTX 4090 · zweite Messreihe

Gleiche GPU, Treiber, Betriebssystem und Renderer, acht Worker, Hoch, 100 % Rendergröße. Alle Werte aus dem Linux-Export. Der Render-Viewport blieb bei 1920×1080; `down_w8` nutzt das auf der GPU verkleinerte 1280×720-Fenster. `run.log` protokolliert Fenster und Textur. Der Browser-Test lief getrennt vom ursprünglichen Zugang mit einem kopierten LA-Spielstand. Die Fahrstrecke lief ohne Übertragung, je 160 m Tag und Nachtregen, 3 s Einlauf je Abschnitt. Belege: lokales Archiv `r62-final/`, 14 Prüflisten mit 130 Einträgen in drei lokalen Kopien nachgeprüft.

| Export · LA · Quelle | Bilder | Ø FPS | Minimum | 1%-Low | >100 ms |
|---|---:|---:|---:|---:|---:|
| `34bca22d` · nach Laden · `browser34`, erste zwei Zeilen | 151 | 45,78 | 7,18 | 7,41 | 3 |
| `34bca22d` · Fortsetzen mit Browser · `browser34`, folgende sieben Zeilen | 809 | 54,44 | 1,84 | 7,40 | 3 |
| `34bca22d` · Fahrt · `native/high_w8` | 797 | 39,6 | 4,70 | 8,9 | 3 |
| `34bca22d` · Fahrt · `native/down_w8` | 902 | 39,6 | 2,10 | 2,5 | 10 |
| `939620df` · Fahrt · `release9396/high_w8` | 937 | 46,9 | 11,11 | 16,4 | 0 |
| `939620df` · Fahrt · `release9396/down_w8` | 1148 | 57,3 | 6,12 | 18,4 | 1 |

**Spiel und Übertragung:** 809 neue Spielbilder in 14,861 s bei aktiver Browser-Verbindung, simuliertem Controller, Laufen, Kamera und Zielen. Aussetzer 146,0 / 543,6 / 350,5 ms. Chrome zeichnete 958 Videobilder in einem eigenen Zeitfenster (60,01/s, größte Lücke 116,5 ms). Die Übertragung kann Bilder wiederholen. Die ursprüngliche Live-Version blieb `a565f398`. Zum letzten Zugriffsversuch um 18:15 MEZ war der private Zugang unerreichbar. Keine bestätigte Abschaltung oder Ursache.

**CPU und GPU:** `profile/down_w8` mit zusätzlicher Aufzeichnung: 31,5 / 0,77 / 1,5 FPS, GPU-Median 2,63 ms. 3 von 20 Bildern über 100 ms mit Zelleinbau. Beim längsten Bild (1.297,48 ms) dauerte der Einbau 140,7 ms, die Bildausgabe 661,6 ms und das Physikfenster 438,0 ms. Die Fenster überlappen teilweise. Ohne Verdeckungsprüfung (`profile/noculldown_w8`) 39,0 / 1,81 / 2,1 FPS, 12 Bilder über 100 ms ohne Zelleinbau. Einstellung beibehalten. In `proc.csv` bei `34bca22d` 78/365 bzw. 33/333 Messpunkte unter 500 MHz in den Profilen und 52/356 bzw. 53/352 bei der normalen und verkleinerten Ausgabe. Ein unabhängiger Rechenversuch dauerte in Phasen um 400 MHz im Median 25,7–28,0 ms CPU-Zeit gegenüber 1,9–2,1 ms bei über 2 GHz. Bei `939620df` 0/301 bzw. 0/302 Messpunkte unter 500 MHz. Die Stichproben sind keine Einzelbildzuordnung. Die schwankende CPU-Leistung begrenzt den Vorher-Nachher-Vergleich. Das Ziel von 60 FPS bei mindestens 50 FPS im 1%-Low und die Messung am Vergleichs-PC bleiben offen.

**Export und Tests:** `34bca22d` frischer Gesamtlauf 13:48:18 MEZ `RUN_ALL: PASS` 3.636/79. `939620df` 17:13:01 MEZ `RUN_ALL: PASS` 3.673/81, Baum unverändert. Frischer Import, Linux-Export und 300-Bilder-Starttest auf dem Pod. Beide Linux-Exporte lokal gesichert und SHA-256 nachgeprüft. `939620df`-PCK `c742863b628c78b1d1fc376eb4c623ef4ef8f6d331cf36a0ac1606a323054fa2`. Controller: siehe [r62-pad.md](r62-pad.md).

**Bildprüfung, Godot 4.7.2 Forward+ Vulkan / RTX 4090 / 595.112.13, 1920×1080:**

- `brooklyn/`: vier Ansichten, je 7–10 Autos und 9–18 Passanten in der Simulation. Gleichförmige Dächer, wenig Tiefe in der Luftaufnahme, repetitive Fassaden und sehr helle Reflexe am Lieferwagen.
- `dealer/`: elf Bilder, drei Aufträge mit vorgegebenen Ortswechseln. 14 Schüsse, 11 Treffer, normaler Schaden, 82,48 HP, Geldstand von $4.500 auf $6.450, Käuferwahl und Freischaltung im Profil. Kein durchgehender Fahrtest.
- `m07/`: sechs Bilder aus dem Eingabelauf mit Seed 56. Wand vor der Dre-Kamera, Schild vor Jason bei der Paketaufnahme. Tod, Wiederholung, Revolver, drei Treffer, Paket und Taxi belegt. Bei `(-88,88 / 0,08 / 50,45)` blieb die Testfahrt vor dem Käufer stehen, keine Auszahlung. `dre/dre.png` zeigt im separaten, nachgestellten Kameratest beide Figuren von der Straßenseite. Die Bildläufe mit festem Zeitschritt sind keine Leistungsmessung. Keine Freigabe für Grafik, physisches Pad oder durchgehenden Kampagnenlauf.

## Lokale Korrekturen · 25.12.2026

`1e5747dd` verlegt die verdeckte M07-Dre-Kamera automatisch auf die Gegenseite, wenn die drei Sichtlinien der ursprünglichen Position blockiert sind. `world_ny` 45/45; `UW_DIALOGUE_SABOTAGE=wall` 43/45, Exit 1 (beide Gesichter verdeckt). Bestehende Gegenproben bleiben wirksam: `UW_TRAFFIC_SABOTAGE=spawn` 44/45, `UW_PEDS_SABOTAGE=1` 44/45, `UW_JOBS_SABOTAGE=1` 10/12; jeweils Exit 1 mit dem beabsichtigten Straßenleben- bzw. Taxiauftragsfehler.

`a8d2d9d1` stellt einen gültigen Welt-Spielstand jetzt vor den `_ready()`-Aufrufen der Kindknoten her. So starten LA und NY schon im gespeicherten Gebiet, mit passendem 6-Zellen-Ring und Kamerapivot, statt erst nach dem Laden dorthin zu springen. `stream_budget` 24/24; Tests bestätigen Profile 3/2, gespeicherte Waffenmunition und stabile erste zwei Frames. `UW_STREAM_SABOTAGE=resume` 18/24, Exit 1 mit sechs echten Fehlern. Bestehende Save- und Menüregressionen: `save` 115/115, `campaign_slots` 32/32. Diese Ergebnisse stammen aus lokalen headless-Prüfungen, nicht aus einer neuen GPU-Sitzung. Ein frischer vollständiger Gesamtlauf auf dem neuen Commit steht noch aus.

Zugriffsprüfung 25.12.2026, 20:27 MEZ: SSH `connection refused`, privater Zugang HTTP 404. Keine neue RTX-Messung; keine Aussage zum Pod- oder Guthabenstatus. Letzter bestätigter GPU-Stand bleibt der 21.12. im Abschnitt oben.

`a319dff8` hält den Verkehr bei Rot im Stillstand mit der Handbremse. Lokale reale Welt-Suite `world` 32/32; `UW_TRAFFIC_SABOTAGE=reverse` Exit 1 / 2 FAIL und `UW_TRAFFIC_SABOTAGE=lights` Exit 1 / 1 FAIL. Ein frischer Gesamtlauf dieses Commits wurde im frischen Worktree bis zur Suite `test_story_ny_checkpoint` durchgeführt und nach 20 Minuten Harness-Laufzeit beendet, ohne `RUN_ALL: PASS`; kein grüner Gesamtnachweis.

Arbeitsstand `0da081cd`: geparkte Fahrzeuge je Zelle werden über die Prozessframes verteilt (höchstens ein Fahrzeug je Frame); die Zellgeometrie bleibt sofort verfügbar. `stream_budget` 32/32, `activity_state` 31/31, `world` 32/32, `city_occlusion` 12/12, `world_ny` 45/45. `UW_STREAM_SABOTAGE=park_burst` Exit 1 / 5 FAIL; der ältere `UW_STREAM_SABOTAGE=resume` bleibt Exit 1 / 6. Das ist ausschließlich lokaler Headless-Nachweis. Neue Spalten `parked_spawn_count`, `parked_spawn_us` und `parked_queue` sind für die nächste echte RTX-Messung vorgesehen. Ein frischer Gesamtgate-Lauf für `0da081cd` steht aus. Keine FPS-Verbesserung behauptet.

Zugriff erneut geprüft 25.12., 21:21 MEZ: SSH `connection refused`, Link HTTP 404, lokales `nvidia-smi` nicht vorhanden. Keine RTX-Messung an diesem Datum.
