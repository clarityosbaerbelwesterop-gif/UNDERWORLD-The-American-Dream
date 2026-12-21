# T-LOOK-05 – Grafikqualität im laufenden Spiel

C12 · 15.12.2026 · Teilstand auf Basis von `eb9c2d4d`

Das Grafikmenü steuert jetzt die Kantenglättung des Hauptfensters und die Spiegelungen der aktuellen Szene. Die Zuordnung folgt Abschnitt 5 von `T-LOOK-OWN-TEXTURES.md`. Für TAA ist als erste Einstellung ausschließlich High vorgesehen.

| Menü | MSAA 3D | TAA | SSR |
|---|---|---|---|
| Low | aus | aus | aus |
| Medium | 2× | aus | aus |
| High (Standard) | 4× | an | an |

`UWSettings.apply_environment` setzt die Effekte auch beim Laden eines Levels über `GradedWorld` und bei jedem Presetwechsel in `TimeOfDay`. Dadurch gelten die Einstellungen auch für eine zwischengespeicherte Lichtstimmung, die beim Umschalten gerade unsichtbar war. Die Projektdatei und die Lichtvorlagen bleiben unverändert.

## Prüfung

`test_settings.gd` prüft über das Auswahl-Signal des Pausenmenüs die drei Stufen, das erneute Laden der Einstellungen, den Wechsel zum Mittag und die Rückkehr zum Abendlicht. Die Gegenprobe `UW_QUALITY_SABOTAGE=high` erzwingt im Debug-Build die höchste Stufe. Die bisherige Gegenprobe `UW_SETTINGS_SABOTAGE=1` bleibt erhalten.

Die vier geänderten Skripte wurden mit `gdparse` geprüft. Die Godot-Läufe und Gegenproben folgen im integrierten Worktree. Die Beurteilung von Bildqualität und Leistung auf echter GPU bleibt offen.
