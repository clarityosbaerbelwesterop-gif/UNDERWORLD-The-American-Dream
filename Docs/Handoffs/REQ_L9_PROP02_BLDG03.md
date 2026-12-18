# Request: Übergabe T-PROP-02 (Hero-Bake Requisiten), T-BLDG-03 (Laden/Garage) und T-LVL-03 an L9

**An:** Lane L9 (LA-Kit + Fassaden) über die Regie
**Von:** Claude Code
**Datum:** 2026-12-13
**Priorität:** P2 (Kunst-Qualität, kein Blocker)

## Warum
Diese Arbeiten hat Claude Code vor dem 50/50-Split (2026-12-13) begonnen. Laut `CLAUDE_CODE_SPLIT.md` §1 gehören Straßen-Requisiten, `props/{buildings,recipes,kit}.py`, LA-Gebäude und `Scenes/Levels/**` jetzt L9.
Claude Code fasst diese Dateien deshalb nicht mehr an und übergibt den fertigen Stand.

## Was es gibt
1. **T-PROP-02 Hero-Bake, 21 Requisiten.** Branch `agents/claude-code-t-prop-02-archive` @ 3b44833.
   - Basis ist das alte `main`. Ein Merge von `agents/team-1` ist nötig.
   - Stand: 21/21 `uwp export` PASS; `Tests/run_all.sh` auf frischem Worktree des exakten Commits: **RUN_ALL: PASS**.
   - Bericht mit Vorher/Nachher-Bögen: `Docs/Reports/BERICHT_T-PROP-02.md`, `Docs/Reports/renders_prop02/`.
   - Pipeline-Fix: `scene.py uv_overlap_ratio` überspringt `uw_keep`-Label-Materialien. Der Stempel des Goldbarrens wird absichtlich doppelt auf dieselbe Atlas-Zelle gelegt.
   - **Ehrlich:** Der sichtbare Gewinn ist klein. Folgende Mängel stehen im Bericht unter T-QA-05:
     - Rautenblech scheint durch alle `paint_*`-Materialien in `props/kit.py` (Hydrant, Mülltonne, Container, Werkzeugkiste);
     - Spalt am Container vorne links;
     - der Goldstempel wirkt wie ein grauer Aufkleber;
     - die Rostflecken am Fass sind zu groß;
     - die Ampelköpfe sind zu klein.
2. **PR #72** (`arena/4e4066a9…`, Draft): eine zweite, unabhängige Fortsetzung desselben Tasks durch eine andere Sitzung, mit CI-Gates aller 21 Props und einer anderen Gold-Bar-Lösung. **Bitte nur eine der beiden Varianten übernehmen.** Empfehlung von Claude Code: die Pipeline-/CI-Teile aus #72 und die gegateten Assets aus 3b44833 vergleichen und dann entscheiden.
3. **T-BLDG-03** (`SM_LA_Bldg_ShopStucco`, `SM_LA_Bldg_GarageM01` in der Fassaden-Grammatik neu gebaut). Liegt nur im WIP-Commit 35079ca auf `claude/t-prop-02-hero-bake` und ist **nicht gegated**.
   - Dateien:
     - `Assets/Environment/LA/SM_LA_Bldg_{GarageM01,ShopStucco}/**`
     - `Blender/Source/Environment/LA/…`
     - `props/buildings.py`
     - `environment/build_la_kit.py`
     - `Docs/Reports/BERICHT_T-BLDG-03.md` (Gameplay-Geometrie-Tabelle: Tor 4,8 × 3,48 m unverändert)
   - Achtung: Wer zuletzt mergt, muss `Tests/Data/world_collision_baseline.json` neu schreiben.
4. **T-LVL-03** (offen, nicht begonnen): Der Level-Builder zeichnet in M01 eigene 10 × 8 m Innenwände über das 12 × 10 m Garagen-GLB. Die Personaltür in der Nordwand führt in eine geschlossene Tasche von 1,55 m.
   - Vorschlag: Innenraum = GLB, echte Tür, Navmesh-Test durch beide Türen.

## Erwartetes Ergebnis
L9 entscheidet über Übernahme oder Verwerfen und trägt das Ergebnis in die eigene Lane-Datei ein. Claude Code braucht nichts zurück.
