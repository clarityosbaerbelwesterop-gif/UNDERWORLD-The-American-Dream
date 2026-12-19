# T-SAVE-02 · Gesundheit am Missionskontrollpunkt · 19.12.2026, 16:39 MEZ

`MissionManager` übergibt die gespeicherte Gesundheit beim Zurücksetzen an `DamageReceiver`. Bei M04 startet der Kampf nach tödlichem FBI-Beschuss mit 65 HP und genau einem `health_changed`-Signal. Das Eingabegerät bleibt aktiv, Raid und Wings bleiben offen. In M01 ist die Wunde mit 47,5 HP am Paket für den Test gesetzt; Tod, Laden und ein eigener zweiter Godot-Prozess stellen sie wieder her. Ohne Gesundheitsfeld gilt der Höchstwert. Negative, leere, nicht numerische, nicht endliche und Nullwerte werden abgewiesen, zu hohe Werte begrenzt. Der Krankenhausaufruf ohne Parameter heilt vollständig.

Godot 4.7.2, headless, 60 feste Schritte/s, eigene Speicherverzeichnisse. Einzelprüfungen: Raid 4, Save 86, Mission 126, Respawn 16, Story World 51, Playthrough 15, Profile 32. Vorheriges Gesamtgate `be06830b` rot beim zweiten Krankenhausaufenthalt. Gesamtprüfung des neuen Stands offen. Kein Nachweis für einen Sieg im Raid oder einen kompletten Kampagnendurchlauf.

| Umgebungsvariable | Test | Exit | Fehlgeschlagene Prüfungen |
|---|---|---:|---:|
| `UW_CAMPAIGN_SABOTAGE=refill` | la_story_raid / save | 1 / 1 | 1 / 3 |
| `UW_CAMPAIGN_SABOTAGE=stray` | story_world | 1 | 1 |
| `UW_CAMPAIGN_SABOTAGE=mixed` | save | 1 | 3 |
| `UW_CAMPAIGN_SABOTAGE=depleted` | mission | 1 | 1 |
| `UW_SAVE_SABOTAGE=1 / 2 / 3` | save | 1 / 1 / 1 | 30 / 10 / 2 |
| `UW_MISSION_SABOTAGE=1 / 2 / 3` | mission | 1 / 1 / 1 | 6 / 3 / 2 |

Lokale Protokolle unter `/tmp/opencode/`: `astra-health32-MTX54e`, `astra-health32-neg-E46uOi`, `astra-mission32-neg-akfZ4G`, `astra-depleted32-vWaVDq`, `astra-health33-gcH1mC`. Bei den Gegenproben für fehlende Dateien und den Abbruch vor der Paketaufnahme entstehen nach der Korrektur keine Skript- oder Enginefehler mehr.
