# T-MIS-05 · 19.12.2026 15:19 MEZ · Teilprüfung

Basis 531ec5b4. Godot 4.7.2, headless, 60 feste Schritte/s, eigene Spielstände. `test_story_world.gd` PASS: Ausstieg, freie Bewegung und M02-Start an beiden Zugängen per Eingaben, 500 Dollar erhalten. Abholung per Interaktion. `UW_STORY_SABOTAGE=1` und `UW_PLAYTHROUGH_SABOTAGE=1`: jeweils Exit 1, ein Fehler. Ankunft in der Zielzone und Hafenweg sind gesetzt; M01-Rückkehr und bisherige Kampfaufstellung simuliert.

`test_la_story_raid.gd` (Seed 2): nach vorbereitetem M01-Stand zum Marker laufen, offen stehen bleiben. Erster Lauf PASS: 65 → Tod → 100 HP bei erneutem Kampf ohne Missionsabschluss. `mission_manager.gd:663,699–700` speichert Gesundheit, setzt sie beim Neustart auf Maximum. Verwundung beim Neustart klären. Kein Sieg belegt. Zusatzläufe mit Diagnose und Gegenprobe je ein Kern: Timeout 60 s, Diagnose entfernt, Endstand ungeprüft. Gesamtprüfung bei Regie.
