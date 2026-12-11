# Bericht T-OW-04 – Kapitel 2, Stationen 7–9 in Brooklyn (Brooklyn, Production, The Bank Job)

**Autor:** Claude Code · **Datum:** 2026-11-30 · **Status:** READY FOR REVIEW · **Basiert auf:** T-OW-03

## Was
- **Drei Kanon-Stationen als Missionen** in `Data/Missions/CH2_World_NY.json` (DRAFT, `Docs/Missions/CH2_WORLD_DRAFT.md`):
  - M07 Brooklyn: Stash-Überfall und Verkauf.
  - M08 Production: der 80/20-Deal mit den Kings of Flatbush.
  - M09 The Bank Job: Crew, Geldtransporter, Polizei, zwei Tote aus der Crew, Flucht mit 4 Sternen.
- **`StoryMissions` erweitert:**
  - Verbündete (`"ally"`, die Marco-KI `AllyCompanion` mit anderen Körpern).
  - Gegner, die erst beim Start eines Ziels erscheinen (`"spawn"`).
  - Geskriptete Tode (`"kill"`).
- **Bugfix, auch für M04 „The Raid“:** Der `MissionManager` schaltete beim Missionsstart alle `MissionEnemy` der M01-Wellen 1/2 schlafend. Die Story-Gegner (FBI, Wächter) waren damit unsichtbar und inaktiv.
  - Die Tests merkten das nicht, weil sie die Gegner direkt per Schaden töteten.
  - Story-Gegner bekommen jetzt Welle 0.
  - Beide Story-Tests prüfen ab jetzt, dass die Gegner **wach und sichtbar** sind.

## Tests
- `test_world_ny.gd`: **37/37 PASS**, 0 Fehler. Brooklyn, M06, Taxi-Schicht, M07, M08 und M09 komplett.
- `test_story_world.gd`: mit der neuen Prüfung „FBI wach“; Ergebnis im PR.
- Test-Helfer: Vor dem Aussteigen parkt das Auto auf einer freien Kreuzung. Ein blockierter Ausstieg ließ den Spieler vorher still im Auto sitzen.

## Ehrlich offen
- Die Gefechte sind headless getestet; die Gegner sterben dort per Schaden. Wie es sich spielt (Deckung, Treffer, Schwierigkeit), ist ohne GPU-Spieltest unbestätigt.
- Die Verbündeten folgen dem Spieler nicht ins Auto; die Crew bleibt am Tatort.
- Stationen 10–16 fehlen noch: Farm, Rache, Entführung, Gold-Depot, Enthüllung, Finale, Epilog.
