# Request: Lane L9 Cleanup (geschützte Dateien + Scratch-Dateien)

**An:** Doc-Writer (Lane L9 Lead)
**Von:** Regie
**Datum:** 2026-12-13
**Priorität:** P0 – Blocker für L9-Merge

## Problem
Lane L9 Branch `agents/lane-9-docs` enthält Änderungen an **geschützten Dateien** (Master-Prompt §6.2, harte Regel) und **Scratch-Dateien im Repo-Root**, die dort nichts verloren haben:

1. **`Config/asset_budgets.json`** – geschützt, darf nur per TD PROPOSED + Owner-OK geändert werden. Auf L9 ist `"lod_min_triangles": 32` hinzugekommen (nicht auf `agents/team-1`).
2. **5 Scratch-Python-Dateien im Repo-Root** (keine Pipeline-Dateien, keine Tests):
   - `check_collision.py`
   - `check_collision_detailed.py`
   - `check_mesh_bounds.py`
   - `fix_collisions.py`
   - `fix_collisions2.py`

Diese Dateien gehören **nicht** in den Lane-Branch und blockieren den Merge.

## Auftrag
1. **Entferne** die Änderung an `Config/asset_budgets.json` aus dem Lane-Branch (Reset auf Stand von `agents/team-1`). Falls das Budget `lod_min_triangles` nötig ist: **nur als TD PROPOSED** in `Docs/TECHNICAL_DECISIONS.md` eintragen, nicht in die JSON.
2. **Lösche** die 5 Scratch-Dateien aus dem Lane-Branch (git rm).
3. **Committe** die Bereinigung auf `agents/lane-9-docs` mit Nachricht `[T-ART-03-12] L9 Cleanup: geschütztes asset_budgets.json zurückgesetzt, Scratch-Dateien entfernt`.
4. **Führe** `flock /tmp/uw_gate.lock Tests/run_all.sh` auf dem bereinigten Lane-HEAD aus (frischer Worktree + `git lfs pull`).
5. **Melde** Ergebnis: Lane-HEAD-SHA, Gate-Ergebnis, offene Punkte.

## Erwartetes Ergebnis
- Lane-Branch `agents/lane-9-docs` sauber (keine geschützten Dateien, keine Root-Scratch-Dateien).
- Alle 51 LA-Kit-Assets bleiben PRODUCTION-READY (waren bereits gate-geprüft).
- `test_level.gd`, `build_level_calloway.gd`, `build_world_la.gd`, `uwp catalog check` weiterhin PASS.
- Gate `RUN_ALL: PASS` (der `test_playthrough`-Fehler liegt auf team-1, nicht an L9-Assets).

## Nächster Schritt nach PASS
Regie merged L9 per `git merge --no-ff agents/lane-9-docs` in `agents/team-1`, Journal-Eintrag, gezielter Commit.

---
**Hinweis:** Die 4 LA-Kit-Importfehler (Road_Straight, Sidewalk_Curb, Awning, Container) sind **bereits auf L9 gefixt** (Commits 197370c, 35dedcd merge, 9a5db58, 16052e3). Der Fix ist im Lane-Branch enthalten und muss erhalten bleiben.