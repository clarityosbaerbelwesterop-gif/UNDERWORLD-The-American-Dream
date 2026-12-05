# Bericht T-OW-02 – Kapitel 1 als Story-Kette in der offenen Welt

**Autor:** Claude Code · **Datum:** 2026-11-30 · **Status:** READY FOR REVIEW · **Basiert auf:** #54 (T-OW-01)

## Was
- **`StoryMissions`** (`Scripts/world/story_missions.gd`):
  - Ein roter Marker zeigt die nächste offene Mission, auch auf der Minimap.
  - Beim Betreten wird das Missions-Set am Ort aufgebaut: Zonen, Figuren (Sam, Käufer, Kontakt, FBI), Autos, Stash-Kiste.
  - Es läuft der **gleiche `MissionManager` wie M01**, auf generierten `MissionData`.
  - Erweiterungen pro Ziel: Fahndungslevel setzen, „Feds abhängen“ (fertig bei 0 Sternen), Paket abgeben.
  - Story-Fortschritt und Geld liegen im Welt-Speicherstand.
- **M01 Dead Drop** ist als Level-Mission angebunden. `GameBoot.return_scene` holt den Spieler nach dem Sieg zurück in die Welt.
- **`MissionManager`, zwei kleine Änderungen:**
  - Das Missionsauto kommt aus der Gruppe `mission_car` (in der Welt sind alle Autos in `vehicles`).
  - DELIVER prüft das Auto, in dem das Paket tatsächlich liegt.
  - M01 bleibt unverändert; `test_mission` (125 Checks), `test_playthrough`, `test_boot` und `test_save` sind grün.
- **Fahndung:** Streifen suchen an der **letzten bekannten Position**. Vorher kannten sie immer die Live-Position, Abhängen war unmöglich; der Test hat das gefunden.
- Missionsdesigns als DRAFT: `Docs/Missions/CH1_WORLD_DRAFT.md`.

## Tests
- `test_story_world.gd`: **21/21 PASS.** Arrival, The Route mit Kiste tragen, einladen und liefern, Dead-Drop-Übergabe, The Raid mit Verwundung, 5 FBI, Flucht, 3 Sterne und Abhängen.
- `test_world` 20/20 und `test_world_systems` 17/17 weiter grün.
- Gegenprobe `UW_STORY_SABOTAGE=1`: siehe PR.

## Ehrlich offen
- M05 „Wings“ (Flugmodell) fehlt; Kapitel 1 ist damit noch nicht bis New York spielbar.
- Keine Zwischensequenzen mit Kamera (nur Untertitel-Dialoge). Keine Sprachausgabe (M8).
- Sam und das FBI nutzen die vorhandenen Figuren: REJECT/WIP-Qualität laut Quality Gate.
