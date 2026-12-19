# T-PERF-05 / P9 · Einstellbare 3D-Auflösung

19.12.2026, 23:28 MEZ · `agents/astra-systems-948aa62e` ab `948aa62e` · Teilprüfung C

**Bedienung:** Hauptmenü oder Pause → Settings → Display → 3D resolution, direkt nach Graphics. Native (100 %), 85 %, 75 % oder 67 % je Achse. Der gemeinsame `UWSettings`-Weg übernimmt die Wahl sofort und speichert den Prozentwert als Ganzzahl. Ohne Schlüssel, bei unbekanntem Wert und nach „Restore default settings and bindings“ gilt 100 %.

`GodotProject/Scripts/ui/uw_settings.gd` setzt den 3D-Pass des Haupt-Viewports. Bei Verkleinerung nutzt Forward+ räumliches FSR, bei 100 % den normalen 1:1-Pfad. Für den Kompatibilitätsrenderer ist bilinear vorgesehen. Die 2D-Ebene bleibt in Ausgabeauflösung. Die bestehende Graphics-Auswahl steuert weiter MSAA, TAA und Umgebungsdetails. `AudioDirector` lädt die Datei beim Start, auch wenn der Benchmark das Hauptmenü überspringt.

## Lokale Belege

Godot 4.7.2 headless, `--fixed-fps 60`, `taskset -c 4,5`, je Suite eigener leerer `UW_SAVE_DIR`. Nach Zeitlimit beim Kaltimport (480 s) lief der zweite Import fehlerfrei. Protokolle im Arbeitsbaum unter `Builds/render-scale-56/` (`import2.log`, `positive.log`, `hud.log`, `bench.log`). Die drei Normalläufe bestanden **162/162** Prüfungen.

| Suite | Normal | Debug-Gegenprobe | Exit / FAIL |
|---|---:|---|---:|
| `test_settings` | 70/70 | `UW_RENDER_SCALE_SABOTAGE=native` | 1 / 5 |
| `test_settings` | | `UW_SETTINGS_SABOTAGE=1` / `UW_QUALITY_SABOTAGE=high` | 1 / 23 · 1 / 4 |
| `test_hud_scale` | 53/53 | `UW_HUD_SABOTAGE=scale` / `layout` | 1 / 21 · 1 / 8 |
| `test_perf_bench` | 39/39 | `UW_BENCH_SABOTAGE=low` / `route` / `warmup` | 1 / 4 · 1 / 3 · 1 / 2 |

`GodotProject/Tests/test_settings.gd` prüft Altprofil, ungültigen Wert, Speichern, Laden, Tastaturwahl im Hauptmenü, übernommene 85 % nach Presetwechsel und die aktive LA-Kamera in der Pause. Die Auswahl öffnet per Eingabe; für das Steuerkreuz wird der Tastenzustand über `Input.parse_input_event` mitgeführt. Im Fehlerlauf zeigt die Auswahl 75 %, der Viewport bleibt bei 1,00 (`native.log`). Im Normallauf folgen 75 % mit FSR, 67 % mit High-AA und gleichen Fahrzeug-/Passantenbudgets, dann Rücksetzen auf 100 %. Ausgaberechteck, Minimap und Gesundheitsanzeige behalten ihre Pixelmaße. Separater Start des Debug-Programms mit isoliertem `XDG_DATA_HOME` und leerem `UW_SAVE_DIR` las das Beispiel unten als `mode=1 scale=0.75 preset=2` (`xdg.log`).

Offen: tatsächliche Bildschärfe, physische Eingabegeräte, GPU-Leistung und Vergleichs-PC. Gesamtgate und Release-Messung liegen bei der Regie.

## GPU-Auftrag an die Regie

Linux-Release, isoliertes `user://saves/settings.cfg` je Lauf (Standard: `$XDG_DATA_HOME/godot/app_userdata/UNDERWORLD - The American Dream/saves/settings.cfg`, ohne `XDG_DATA_HOME` unter `~/.local/share/`). `UW_SAVE_DIR` greift ausschließlich bei Debug-Builds. Beispiel für High und 75 % (1440×810 intern bei 1920×1080 Ausgabe):

```ini
[settings]
quality=2
render_scale=75
```

Gleicher Export, Seed, Workerzahl und Treiber, Forward+ / Vulkan / RTX 4090. Für den Vergleich nur `render_scale` auf `100`, `85`, `75` bzw. `67` setzen. Start z. B. `./Underworld.x86_64 --resolution 1920x1080 -- --uw-bench --uw-bench-secs=60 --uw-bench-out=/absoluter/pfad/high75`. Datei je Lauf zum JSON legen: Version 2 protokolliert die **Ausgabe** und die Qualitätsstufe, aber keinen internen Prozentwert. Tag und Regen bei Nacht getrennt vergleichen (je 960 m, Mittel, 1-%-Low, p99, Spitzen, Zeichenaufrufe). Zusätzlich gleiche Kamera mit HUD und Untertiteln aufnehmen und Kanten, Flimmern sowie Lesbarkeit im Stand und in Bewegung vergleichen. Native Messung gesondert ausweisen.
