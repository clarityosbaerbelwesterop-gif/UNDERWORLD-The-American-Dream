# T-UI-02 · R62 · Controller in der laufenden Welt

21.12.2026, 08:55 MEZ · In Arbeit · `agents/opencode-astra-r62-pad` ab `03fc8d26`.

SHARED-EDIT `GodotProject/Scripts/player/player_controller.gd`: Y wird am Spieler genau einmal ausgewertet. Vorrang hat eine erfolgreiche Interaktion, sonst bleibt die Fahrzeugtür erreichbar. Die Gruppe `vehicles` bleibt auch im Signal des Auftrags intakt. E und F bleiben getrennt. Danach Pause → Spiel mit A/B, einschließlich des nächsten bewussten Tastendrucks.

In `5aa7e448` übernommen und mit `939620df` auf `agents/opencode-astra` gesichert. Die Pausensteuerung verbraucht A/B, bevor die Spielfigur darauf reagiert. Ein späterer bewusster Tastendruck erreicht wieder das Spiel. Godot 4.7.2, headless: `pad_pause` 12, `pad_use` 24, `dealer_jobs` 196 und `garage_jobs` 84, zusammen 316/316. Frischer Gesamtprüflauf `939620df` 17:13:01 MEZ: `RUN_ALL: PASS` 3.673/81. Geräteereignisse sind simuliert, die Prüfung am physischen Pad steht aus.

| Gegenprobe | Suite | Exit | Fehler |
|---|---|---:|---:|
| `UW_PAD_SABOTAGE=resume` | `pad_pause` / `pad_use` | 1 / 1 | 9 / 1 |
| `UW_PAD_SABOTAGE=range` | `story_world` | 1 | 1 |
| `UW_ACTIVITY_SABOTAGE=door` | `pad_use` | 1 | 3 |
| `UW_PLAYTHROUGH_SABOTAGE=1` | `pad_use` | 1 | 3 |
| `UW_LIVE_SABOTAGE=drop` | Browser-Brücke (`34bca22d`, normal 10/10) | 1 | 7 |
