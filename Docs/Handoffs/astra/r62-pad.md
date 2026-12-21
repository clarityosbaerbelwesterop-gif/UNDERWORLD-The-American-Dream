# T-UI-02 · R62 · Controller in der laufenden Welt

21.12.2026, 08:55 MEZ · In Arbeit · `agents/opencode-astra-r62-pad` ab `03fc8d26`.

SHARED-EDIT `GodotProject/Scripts/player/player_controller.gd`: Y wird am Spieler genau einmal ausgewertet. Vorrang hat eine erfolgreiche Interaktion, sonst bleibt die Fahrzeugtür erreichbar. Die Gruppe `vehicles` bleibt auch im Signal des Auftrags intakt. E und F bleiben getrennt. Danach Pause → Spiel mit A/B, einschließlich des nächsten bewussten Tastendrucks.

Gezielte Godot-Prüfungen mit Geräteereignissen, getrennten Testprofilen und Debug-Gegenproben. Kein Gesamtgate und kein Push.
