# R61 · Performance und Demo-UI · Teilprüfung 20.12.2026, 21:46 MEZ

`agents/opencode-astra-r61-perf` ab `01a2ad9e`. `1224c468` separat: abgestimmter Einrückungsfix zum Weltstart. Godot 4.7.2 headless, zwei logische CPUs. Kein eigener RTX-Lauf, kein Gesamtgate.

* `979f1b70`: V2-Strecke unverändert. Für Diagnose zusätzlich `--uw-bench-profile`: Messreihe `trace` mit Spaltennamen, Metern, Wandzeit, Physikfenster, Prozess-/Zeichenzeit, Viewport-CPU/GPU, sichtbaren und Schatten-Primitiven, Zeichenaufrufen, Population und Streaming. Zeitfenster überlappen; GPU-Werte können nachlaufen. Abnahme ohne Profiloption. `test_perf_bench` 46/46; `UW_BENCH_SABOTAGE=trace/low/route/warmup` Exit 1 mit 4/4/3/4 FAIL.
* `45b3f26e`: Zellen außerhalb der Mitte vor dem Einhängen in zwei Schritten vorbereiten. Lokal 2 × 960 m, `Builds/perf61/{before,staged}`: teuerster Einzelschritt 40,51 → 21,43 ms (inkl. Vorbereitung), vier Entladungen bei 588/1932 m auf je vier Bilder verteilt. Die größte gemessene Wandzeit stieg von 53,78 auf 69,42 ms, davon 64,77 ms im Physikfenster. Kein gesicherter Gesamtgewinn. `world/world_ny/city_occlusion/perf_bench/activity_state/stream_budget` 30/39/12/46/23/11 grün; `UW_STREAM_SABOTAGE=burst` 1/2, `UW_WORLD_SABOTAGE=stream/fleet` 1/1 je Modus (Exit/FAIL).
* `957666f4`: Zellgebundene Regenmaterialien und Straßenlampen. Lokale Stichprobe `Builds/perf61/probe.gd`, je vier `Weather.apply_wetness()` nach 300 Schritten: 25.143 → 82 µs/Aufruf. `weather/time_of_day/stream_budget/look` 9/11/12/35 grün. `UW_STREAM_SABOTAGE=dry`, `UW_WEATHER_SABOTAGE=1`, `UW_TOD_SABOTAGE=1`, `UW_LOOK_SABOTAGE=1` Exit 1 mit 1/7/2/5 FAIL.
* `4c61395b`: Pause und Neubelegung DE/EN, Bildzeit im HUD optional (headless als nicht verfügbar markiert). `settings/hud_scale` 81/53 grün. `UW_UI_LOCALE_SABOTAGE=english` und `UW_HUD_SABOTAGE=timing` Exit 1 mit 6/2 FAIL. Demo-Hinweise verwenden Live-Belegung und reagieren auf Tastatur, Pad, Mission und Fahrzeugwechsel. Übersetzt sind Bedienhinweise; Missionsdaten und Dialoge bleiben unverändert. Physisches Pad, lesbare Ausgabe und Übergang Pause → erster Physikschritt bei der Regie prüfen.

* `5dd4d3fc`: `control_hints/hud_scale/hud/settings` 15/53/43/81 grün. `UW_HUD_SABOTAGE=keyboard` Exit 1, 8 FAIL. Die neue Suite nutzt Eingabeereignisse und gezielt ausgelöste Missions- und Fahrzeugsignale in der LA-Welt. Eine vollständige Fahrt per Pad bis New York steht aus.

## Repro

```bash
source /opt/uw/kit/env.sh
R=/tmp/opencode/astra-r61-perf
export UW_SAVE_DIR=$(mktemp -d "$R"/Builds/perf61/run.XXXXXX)
nice -n 15 taskset -c 2,3 "$GODOT" --headless --fixed-fps 60 --path "$R/GodotProject" --script res://Tests/test_control_hints.gd
# Je Lauf neuer UW_SAVE_DIR; Gegenprobe UW_HUD_SABOTAGE=keyboard. CPU-Diagnose:
UW_SAVE_DIR=$(mktemp -d "$R"/Builds/perf61/run.XXXXXX) nice -n 15 taskset -c 2,3 "$GODOT" --headless --fixed-fps 60 --path "$R/GodotProject" -- --uw-bench --uw-bench-secs=60 --uw-bench-profile --uw-bench-out="$R/Builds/perf61/check"
```

## Einordnung für die Regie

Nur Altstand `dd627b60`, `/opt/uw/runpod-backup/results/perf60game/high{1,2}_w6`: Linux-Release, Xeon Gold 6133, RTX 4090, Vulkan Forward+, Xvfb 1920×1080, High, sechs Worker, Seed 2, Dummy-Audio, VSync aus, `-- --uw-bench --uw-bench-secs=60`. Beide 13,5 FPS / 4,8 Low, p99 168,61/160,43 ms. Tag 2.008/2.038, Nacht 2.736/2.753 Zeichenaufrufe. Kein Kandidatenvergleich auf RTX oder RX 6700 vorhanden. Profil `stages31` normal: 29,77 ms Physik bei 4,34 Schritten, Renderfenster 35,15 ms. `prof36d`, 6.954 Schritte: NPC 1.656 µs/Schritt (davon Bewegung 914, Stufenprüfung 359), Verkehr 527, Audio 578. Nächste Messpunkte: NPC-Bewegungsabfragen, Verkehrsstrahlen, Renderfenster inkl. Präsentation, Schatten- und LOD-Kosten. Dichte, Kameradistanzen und Physiktakt bleiben erhalten.
