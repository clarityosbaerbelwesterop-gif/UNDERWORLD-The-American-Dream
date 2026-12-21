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
