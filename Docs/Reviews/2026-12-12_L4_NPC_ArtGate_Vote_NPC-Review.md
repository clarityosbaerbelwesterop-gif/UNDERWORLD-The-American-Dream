# Asset review — NPC-Review-Votum: Art-Gate L4, 8 NPCs (T-ART-06, Lane L4)

- **Date:** 2026-12-12 16:15 Europe/Berlin
- **Reviewer:** NPC-Review (NPC-Art-Review L4), unabhängig vom Asset-Ersteller (NPC-Artist / Lead L4)
- **Basis:** Docs/QUALITY_GATE (§1 Reference-first, §4 Scoring, §5 Character-Checklist), Docs/Handoffs/lanes/l4.md, Docs/Reviews/2026-12-05_SK_NPC_L4_8_NPCs_ArtGate_REEVAL.md, frische Eigenprüfung `check_npcs.gd` (PASS 8/8, rc=0)

## 1. Votum

**NEIN.** Die 16 shared `A_Humanoid_*` Clips (Idle, Walk, Run, Sprint, Crouch_*, Jump_*, Aim_Pistol_*, Shoot_Pistol, Reload_Pistol) werden **nicht** als NPC-spezifische Animations-Referenz akzeptiert.

Art-Gate bleibt bei **REJECT für `PRODUCTION-READY`** (Animation quality = 3 < 4). Technischer Sub-Gate bleibt PASS. Die 8 NPCs sind technisch einsatzbereit als WIP/Stand-in (pedestrian_system.gd, combat.json, Szenen), aber **nicht merge-ready**.

## 2. Begründung (QUALITY_GATE §4 / §5)

- **QUALITY_GATE §4:** Pass erfordert ≥ 4/5 in **jeder** anwendbaren Kategorie. "Eine einzelne 3 fällt durch." Scores dürfen nicht zu Gunsten eines Assets manipuliert werden.
- **QUALITY_GATE §5 (Character-Checklist):** "Natural animations" gilt für jeden wichtigen Charakter → die Kategorie **Animation quality ist für NPCs anwendbar** (kein N/A).
- **Ist-Zustand (belegt):** Die 16 shared Clips spielen auf allen 8 NPC-Skeletten ohne Retargeting-Fehler, max. Foot-Sliding 0,92 cm (Budget 1 cm), uwp-Export-Gate 0 errors / 0 warnings, Godot-Import PASS 8/8. Das sind technisch saubere **Shared-Bibliothek-Clips**, aber sie sind **generisch** — nicht NPC-spezifisch.
- **Referenzlage:** Alle Referenzartefakte sind vorhanden, aber ausschließlich **statisch** (Turnaround- + Head-Boards, SOURCES.md, Review-Sheets, Einzelbild-Phase-8-Captures). Es existiert **keine NPC-spezifische Animations-Referenz** (kein Motion-Capture-Clip, kein Video, keine animierten Review-Sheets) für die Hauptclips (Idle, Walk, Aim_Pistol). Animation quality kann daher ehrlich nicht ≥ 4 bewertet werden → §4 greift, Gate fällt durch.

## 3. Was für PRODUCTION-READY nötig wäre

1. NPC-spezifische Animations-Referenz erstellen für die Hauptclips (mind. Idle, Walk, Aim_Pistol) aller 8 NPCs — Format: Mocap-Clip, Video-Referenz oder animierte Review-Sheets (Domäne Anim-Dev / Lane L11 Animation-Pipeline, Abnahme durch NPC-Artist als Asset-Owner).
2. Die Referenz im Art-Gate neu bewerten lassen; erst bei Animation quality ≥ 4 (und allen anderen Kategorien ≥ 4, die bereits bei 4 liegen) ist PRODUCTION-READY erreicht.
3. Alternativ: **Regie-Entscheidung** über eine QUALITY_GATE-Ausnahme (shared humanoid Clips als Referenz akzeptieren) — das wäre eine Ausnahme, keine Gate-Erfüllung; Entscheidung dokumentieren.

## 4. Unabhängig offener Blocker (nicht L4-Ursache)

- Voller Gate `Tests/run_all.sh`: **RUN_ALL: FAIL (1)** — allein `test_mission` (M01, "driving into Area_GarageArrival completed objective 2"; Ziel-2-Finish nach dem Drive flackert). Beleg: `Tests/logs/gameplay_test_mission.log`. Ursache liegt in Fahrzeug-/Ziel-Signalisierung (Fahrzeug-Physics / GP-Test Domain, seit Merge d34f7e3 im Base), nicht in L4-Dateien (§6.2 Dateieigentum). Muss durch Fahrzeug-Physics / GP-Test gefixt und erneut ge-gatet werden, bevor die Lane merge-ready ist.

## 5. Commits

Ich committe nicht (Standing Instruction: Lane-Lead committet). Diese Review-Notiz liegt im Lane-Worktree und ist vom Lane-Lead (NPC-Artist) gezielt auf `agents/lane-4-npc` zu committ (`[T-ART-06-11]`, nur diese Datei). Regie merged nach grünem Gate in `agents/team-1`.
