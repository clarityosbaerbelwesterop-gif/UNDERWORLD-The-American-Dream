# Bericht T-OW-05 – Kapitel 2, Stationen 10–16: Die Story ist bis zum Ende spielbar

**Autor:** Claude Code · **Datum:** 2026-11-30 · **Status:** READY FOR REVIEW (DRAFT-Designs) · **Basiert auf:** #58

## Was
- **Sieben Missionen** in `Data/Missions/CH2_World_NY.json`: The Farm, Revenge, Taken, Gold Depot, Revelation, Finale, Four Years Later. Designs: `Docs/Missions/CH2_WORLD_DRAFT.md`.
- **Neu in `StoryMissions`:**
  - Set-Typ `prop` (Kit-Gebäude als Farm).
  - Ziel-Extras `notice` („DREI WOCHEN SPÄTER“, „VIER JAHRE SPÄTER“), `teleport` (Entführung, Zeitsprung), `player_health`, `fx` (Feuer und Rauch auf der Farm).
  - Missions-Flag `game_end`: „THE END“ und das Signal `game_finished`.
- **Fairness:** Bei „Taken“ und „Gold Depot“ erscheinen die Gegner erst mit dem Kampf, nicht während des Dialogs.
- **Damit ist die ganze Geschichte als Missionskette spielbar:**
  - Kapitel 1 in LA (M00, M02, M01-Level, M04, M05 Flug).
  - Kapitel 2 in Brooklyn (M06–M16).

## Tests
- `test_story_ny_finale.gd`: **22/22 PASS**, 0 Fehler. Ein generischer Autopilot spielt jedes Ziel über den echten `MissionManager`.
- Jeder Kampf prüft, dass die Gegner **wach und sichtbar** sind (4, 3+4, 3, 4, 6).
- Ende mit „THE END“; keine Mission bleibt übrig.

## Ehrlich: Abstand
- **Inszenierung:** nur Dialog-Untertitel und Texteinblendungen, keine Kameras, keine Zwischensequenzen, keine Sprachausgabe.
- **Orte:** Die Farm ist aus Stadt-Kit-Teilen gebaut; das Gold-Depot ist eine Bankfassade; es gibt keine Innenräume.
- **Figuren:** WIP-Qualität (Bosse, Whitlock, Sam). Kein Kind-Modell für den Epilog.
- **Kampf:** headless getestet, das Gefühl ist ohne GPU unbestätigt.
