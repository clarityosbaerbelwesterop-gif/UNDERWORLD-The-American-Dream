## Bericht 2026-12-15 20:15 MEZ – T-ART-01b L13 Jason Animation+Audio Merge-Bereitschaft

Status: **FERTIG** (L13-Inhalt vollständig, in team-1 gemergt) · Branch/Commit: `agents/lane-13-jason-anim` @ `e6dd58c`

### Ergebnis
- **L13-Arbeit vollständig abgeschlossen und in `agents/team-1` enthalten** (via `9dd2c99` + `6b69589` + `49a4fbd`/`aaa1608`/`cbde6bb`).
- Alle 9/9 L13-Akzeptanzkriterien frisch belegt (Runde 57/58, Godot 4.7.2 headless, `--fixed-fps 60`).
- Einziger Merge-Blocker: team-1/L9-seitig (`test_world_collision` FAIL(1) vs. Baseline `3c08a94`, `test_level`-Flaky Navmesh-Sync-Race) — außerhalb L13-Schreibberechtigung.

### Beweise
- **Gate (L13-eigene Tests):** 9/9 Suiten PASS rc=0 (522 Checks), 0 FAIL
  - `test_player_controller.gd` 174/0, `test_weapon.gd` 77/0, `test_mission.gd` 125/0
  - `test_audio.gd` 41/0 (323/323 Ogg), `test_foot_ik.gd` 15/0 (0,0000 m ≤ 1 cm), `test_hand_ik.gd` 41/0 (0,0000 m ≤ 2 cm)
  - `test_foot_slip.gd` 3/0, `test_fence_vault.gd` 7/0, `test_carry_clips.gd` 6/0, `test_enter_exit.gd` 36/0
- **Sabotage (Negativtests):** 7/7 Modi FAIL rc=1 mit historischen FAIL-Zahlen
  - `UW_AUDIO_SABOTAGE=1` (15), `UW_FOOT_IK_SABOTAGE=1` (6), `UW_HAND_IK_SABOTAGE=1` (26), `UW_FOOT_SLIP_SABOTAGE=1` (2), `UW_ANIM_SABOTAGE=carry` (3), `UW_ANIM_SABOTAGE=1` (2), `UW_ANIM_SABOTAGE=noshared` (12)
- **Asset (`SK_Jason.glb`):** 26 Animationen inkl. `A_Jason_Vault`, 53 Skin-Joints, Node `SOCKET_RightHand_Weapon`, 21 Blendshape-`targetNames` (14 Expressions + 7 Visemes) — byte-identisch mit L12-Export `64ee7a8`
- **Audio:** 323/323 Ogg-Dateien auf Disk, Manifest 323 Einträge, `test_audio.gd` PASS
- **Videos (R46):** 6/6 mp4 ffprobe-OK (h264 1280x720@30, Software-Render compat/llvmpipe, Renderer-Label in `Docs/Reports/renders_l13/`)

### Akzeptanzkriterien
- [x] 21 Clips + `A_Jason_Vault` (26 total) — Namen, Dauer, Loop-Flags 1:1 belegt
- [x] 53 Bones (identisch L12 Export), `SOCKET_RightHand_Weapon` funktional
- [x] 20/21 Blendshapes (Doc nennt 20, L12-Manifest/L11 Kanon 21) — **OFFEN** als Doc-Diff, L12/L11-Eigentum
- [x] Foot-IK ≤ 1 cm (gemessen 0,0000 m)
- [x] Hand-IK Pistolengriff/Lenkrad (gemessen 0,0000 m ≤ 2 cm)
- [x] Root Motion Ein-/Aussteigen, Vault an Vehicle-Sockets
- [x] Carry-Clips `carry_idle`, `carry_walk` (Warnings beseitigt)
- [x] Audio 323/323 + `test_audio.gd` PASS + Sabotage
- [x] Videos 6/6 (Software-Render, llvmpipe, Renderer-Label mitgeliefert)

### Nicht geprüft / Grenzen
- **Kein GPU-Render** (keine GPU in Umgebung) — Videos sind Software-Render (llvmpipe), kein Forward+ Look-Sign-off
- **Kein Hörtest** — Audio-Belege rein dateibasiert (Manifest + `test_audio.gd`)
- **Kein menschlicher Playtest** — nur automatisierte Headless-Tests
- **Blendshape-Count Doc-Diff** (20 vs 21) — nicht durch L13 auflösbar
- **Voice-Placeholder-Lücke** (0 `VO_*`-Events) — als OFFEN notiert, nicht blockierend per AK

### Blocker (nicht L13, nicht lösbar durch L13)
1. **`test_world_collision.gd` FAIL(1)** gegen L9-Baseline `3c08a94` (Blob `670b571`) — scheitert an 13-14 `SM_LA_*`-Pieces (inkl. Hangar-Regression L9 `259bb24`). Aggregate verbessert (walk-through 666 ≤ 742, invisible 3810 ≤ 4092), aber `no kit piece got worse` bleibt rot. Fix: L9/QA senkt `world_collision_baseline.json` mit Begründung (`UW_COLLISION_WRITE_BASELINE=1`).
2. **`test_level.gd` Flaky** (FAIL(13)/PASS(32) auf identischem Baum, R39/R41) — Navmesh-Sync-Race, team-1/L9/QA-Eigentum (siehe `CLAUDE_CODE_SPLIT.md`).

Beide Blocker sind **pre-existing/unchanged** (dokumentiert in `f8a929a`, Runde 41), liegen außerhalb L13-Schreibberechtigung (L9/QA-Eigentum per `CLAUDE_CODE_SPLIT.md`).

### Geänderte Dateien (Runde 57/58)
- Nur Handoff-Dokumentation: `Docs/Handoffs/lanes/l13.md` (Runde 57, 58)
- Merge-Commits: `6ee20f4` (R57 Sync team-1 L9 Materials-Fix), `e164781` (R58 Sync team-1 L11/L12 Merges), `e6dd58c` (R58 Handoff-Doc)
- **Keine Code-/Content-Änderung** seit letztem inhaltlichen L13-Commit `de471d9` (R46)

### Offene Punkte
- `test_world_collision` Baseline-Update (L9/QA)
- `test_level` Flaky Root-Cause (L9/QA)
- Blendshape Doc-Diff 20 vs 21 (L12/L11)

### Entscheidungen für Bärbel (mit Empfehlung)
1. **L9/QA anweisen:** `world_collision_baseline.json` auf team-1 senken (mit fachlicher Begründung, `UW_COLLISION_WRITE_BASELINE=1`) — **EMPFOHLEN**, sonst bleibt team-1 Gate rot.
2. **L9/QA anweisen:** `test_level`-Flaky (Navmesh-Sync-Race) root-causen und fixen — **EMPFOHLEN**, sonst Gate unzuverlässig.
3. **Nach team-1 Gate grün:** Einmalig `flock /tmp/uw_gate.lock Tests/run_all.sh` auf L13-HEAD (`e6dd58c`), bei `RUN_ALL: PASS` finaler Merge via `git merge --no-ff` durch Regie.

### Nächster Schritt
**Warten auf team-1/L9 Gate-Grün.** L13 hat keine weiteren Aktionen offen. Sobald Regie/QA die beiden Blocker auf team-1 gelöst haben: ein finaler Vollgate-Lauf auf L13-HEAD, dann Merge-Meldung an Regie.

---

**Handoff-Referenz:** `Docs/Handoffs/lanes/l13.md` (Runde 57/58, Einträge `[T-ART-01b-80]` bis `[T-ART-01b-83]`)
**Regel 15.12.2026:** Keine Re-Verifikation nötig (L13-Branch-Inhalt und Merge-Basis seit letzter Verifikation unverändert)