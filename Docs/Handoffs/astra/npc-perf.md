# T-PERF-04 · Passanten und Wegpunkte · 19.12.2026, 19:11 MEZ

**Teilprüfung.** In beiden Städten bleiben Fußwege, Modellgewichte, Spawnabstände und Personenzahl unverändert. Die Route merkt sich die Reihenfolge ihrer direkten räumlichen Kinder, liest deren Weltposition bei Bedarf und erneuert die Liste nach Hinzufügen, Umordnen und Löschen. Die Suche nach dem nächsten Punkt kann weiterhin alle Positionen abfragen. Jede geladene Welt hält die zivile Szene, die drei Körper und die gemeinsame Animationsbibliothek bis zum Entladen.

## Messung mit Zeitmessern im Skript

Lokale Protokolle `Builds/pod-results/<Lauf>/run.log`: Godot 4.7.2, Forward+ / Vulkan / RTX 4090 / 595.112.13, Xvfb 1920 × 1080, CPUs 0–11, sechs Worker, Seed 2, 55 Sekunden je Abschnitt. In `profile36` sind gegenüber `profile31` nur die drei instrumentierten NPC-Skripte ausgetauscht. Die Intervalle von etwa 300 Physikschritten wurden nach Schrittzahl gewichtet, der letzte unvollständige Rest fehlt. Messpunkte sind verschachtelt; nur Vorladung und Erzeugung werden addiert, da sie nacheinander laufen.

| Lauf | Route µs/Schritt | Vorladung + Erzeugung im ersten Intervall (ms) | Langsamste Erzeugung (ms) | ab zweitem Intervall (ms) | FPS |
|---|---:|---:|---:|---:|---:|
| profile31 | 244,8 | 1.869,5 | 711,6 | 6,5 | 10,6 |
| control32 | 247,6 | 1.821,0 | 729,7 | 7,2 | 9,4 |
| repeat32 | 258,8 | 1.853,7 | 734,2 | 8,8 | 9,0 |
| control34a | 279,5 | 1.771,5 | 685,1 | 6,1 | 8,5 |
| control34b | 251,3 | 1.826,8 | 735,2 | 6,2 | 10,0 |
| ref36c | 238,7 | 1.848,2 | 731,8 | 6,8 | 10,8 |
| prof36a | 47,4 | 707,9 + 77,6 | 19,2 | 5,3 | 10,5 |
| prof36b | 45,4 | 641,7 + 82,4 | 17,7 | 5,1 | 9,1 |
| prof36d | 45,8 | 649,9 + 81,8 | 18,1 | 4,7 | 11,1 |

Das Vorladen blockiert den Welteinstieg für etwa 0,64–0,71 s. Im Vergleich `ref36c`/`prof36d` wurden jeweils 13 Passanten im ersten Intervall erzeugt; selbst mit Vorladung sank die Summe von 1.848,2 auf 731,7 ms. Das ist keine Messung der gesamten Ladezeit. `get_points()` wurde im normalen Streckenlauf 86.439 → 0 Mal aufgerufen. Die nächste Zellanbindung kann während der Fahrt weiterhin bis zu 70,5 ms dauern (`prof36d`).

## Linux-Release, Streckentest Version 2

`candidate30` = `531ec5b4`. `candidate38` = Zwischenstand `278ecec0` plus Sitzkorrektur und NPC-Änderungen, vor den Brooklyn-Änderungen. 565 Eingaben in `release38build/inputs.sha256`, Export und Start bis zum Hauptmenü grün. Je zwei Abschnitte zu 960 m, 60 s Engine-Zeit, hohe Qualität, gleiche GPU, CPU-Auswahl und Auflösung. Prüfsummen der vier Serien `release38a`–`d` jeweils 16/16 lokal bestätigt. Angaben je Zelle: FPS / 1%-Low / p99 in ms.

| Serie | Stand | 6 Worker | 8 Worker |
|---|---|---|---|
| a | 30 | 13,9 / 5,3 / 131,42 | 12,9 / 4,9 / 151,83 |
| b | 38 | 13,9 / 4,9 / 134,52 | 11,2 / 4,0 / 197,93 |
| c | 30 | 14,4 / 4,5 / 151,85 | 14,0 / 4,4 / 144,26 |
| d | 38 | 14,2 / 5,0 / 132,18 | 15,0 / 5,2 / 137,60 |

Die Ladeprotokolle zeigen je Lauf 174–182 → 1 Ladevorgang für die zivile Szene und 27 → 1 für die Animationsbibliothek. Weiterhin 220–234 Ladevorgänge der Sedan-Szene. **Kein verlässlicher FPS-Gewinn.** In `gpu39` mit zusätzlichem `--gpu-profile` liegen die gemeldeten GPU-Zeiten im Mittel bei 19,3 bzw. 18,2 ms (118 bzw. 120 Berichte ≥ 5 ms, Einlauf ausgefiltert). Der größte benannte Teil ist das Zeichnen undurchsichtiger Flächen mit 6,6 bzw. 6,4 ms. Die gesamte Bildzeit liegt deutlich darüber. Beim Laden meldet der Treiber RGB8 → RGBA8. Weitere Ursachen und native Bildausgabe offen.

## Regressionen und Gegenproben

`test_ai` 109/109, `test_world` 28/28, `test_world_ny` 38/38, `test_street_life` 16/16 je Seed 99, 42, 2. Godot headless, 60 feste Schritte/s, frischer Speicherordner. Protokolle unter `/tmp/opencode/astra-{routes36-T15W1Q,routes37-FgL0IK,street36-WRZ5hc,traffic38-knWpMh,ai38-GhkzO4}`.

| Schalter | Modus | Exit | Fehler |
|---|---|---|---|
| UW_NPC_ROUTE_SABOTAGE | reverse | 1 | 3 |
| UW_AI_SABOTAGE | incar | 1 | 4 |
| UW_WORLD_SABOTAGE | stream | 1 | 1 |
| UW_PEDS_SABOTAGE | cold / 1 / spot / uniform / popin | jeweils 1 | 2 / 2 / 1 / 5 / 1 |
| UW_TRAFFIC_SABOTAGE | lights / approach / uniform / popin | jeweils 1 | 1 / 4 / 4 / 1 |
