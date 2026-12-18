# Asset review — `WPN_Pistol_01` v2 — REVIEW-ANFRAGE (T-WPN-02-Abschluss, Task 1, Master-Prompt §14.2), 2026-12-05 08:15 MEZ

Anfrage der Regie (Lead) an die unabhaengigen Reviewer, Vorlage `Docs/Reviews/TEMPLATE_ASSET_REVIEW.md`.

- **Date:** 2026-12-05 08:15 Europe/Berlin
- **Phase claimed by creator:** 8 Godot (v2 mesh/materials = Phase 2/3, bereits 2026-11-28 gegated, Commit `1f9f3b7`; echtes glb im Gameplay = Phase 8, Commit `c7dbcd6`)
- **Creator:** Asset3D (Mesh/Materials v2) + Gameplay (Engine-Integration, T-WPN-02)
- **Art reviewer (unabhaengig, Bot-1-Rolle):** Asset3D — noch offen
- **Engine reviewer (unabhaengig, Bot-3-Rolle):** Gameplay — noch offen
- **Reference board:** `Docs/ArtDirection/References/WPN_Pistol_01/` (siehe Review v1 `2026-11-28_WPN_Pistol_01_v1_Bot1.md`)
- **Review sheet:** `Docs/Reviews/sheets/WPN_Pistol_01_v2_ref_compare.png` (bestehend) + neue Phase-8-Shots unten
- **Renders inspected (Phase 8, 2026-12-05, alle PNGs liegen im Repo):**
  - `Docs/Reviews/sheets/WPN_Pistol_01_v2_phase8_ots.png` (Over-the-Shoulder, Jason zielt, Pose `A_Jason_Aim_Pistol_Idle`)
  - `Docs/Reviews/sheets/WPN_Pistol_01_v2_phase8_hand_close.png` (Nahaufnahme Griff in der Hand)
  - `Docs/Reviews/sheets/WPN_Pistol_01_v2_phase8_solo_left.png`, `..._solo_q3.png` (Waffe solo auf Sockel)
  - **Renderer-Angabe:** Forward Plus / Vulkan / Mesa lavapipe (CPU), NICHT GPU — `Tools/godot_phase8_capture.sh --renderer fwdplus --res 1280x720 --fixed-fps 30 --script res://Tests/tools/capture_pistol.gd` (Godot 4.7.2.stable, llvmpipe LLVM 20.1.2). Keine FPS-Aussage moeglich.
- **Phase 8 in-engine shot:** siehe oben, 4 PNGs
- **`uwp validate` / `export`:** `uwp export --profile gate` PASS 0/0, 5270 tris (LP, Budget 8000), glb 2.08 MB, 1024² shipped (2048-Bake im .blend) — Messwerte aus `2026-11-28_WPN_Pistol_01_v2.md`
- **Triangle count / budget:** 5270 / 8000 (LP); HP 32920 (nur .blend)

## Was seit v1 neu ist (Commit `c7dbcd6`, T-WPN-02)

- `Data/Weapons/WPN_Pistol_01.tres` + `Config/.../combat.json` zeigen auf den echten glb `res://Assets/Weapons/WPN_Pistol_01/WPN_Pistol_01.glb` (nicht mehr `PT_Pistol.tscn`).
- `Scripts/combat/weapon.gd`: rekursive Suche nach `SOCKET_Muzzle` / `Magazine` / `Slide` / `SOCKET_Grip` / AnimationPlayer (liegen unter `WeaponRig` im echten glb); importierte UCX-Kollision wird gestrippt (waere StaticBody3D auf World-Layer und haette eigene Schuesse gefressen); Modell-Clips `A_WPN_Pistol_01_Fire/Reload/Empty` laufen bei fired/reload_started/dry_fired.
- `Tests/test_weapon.gd`: assertet rekursive Suche, UCX-Entfernung, Clips + Reload-Clip == reload_time, SOCKET_Grip am Weapon-Ursprung (< 2 cm), Muzzle auf Handhoehe. Sabotage-Negativkontrolle siehe `[T-WPN-02-01]` (UW_WEAPON_SABOTAGE).

## Ehrliche Hand-Fit-Befunde aus den Phase-8-Shots (Defekte 7/8 — NOTIERT, nicht repariert; Wandern nach Task 2 / T-ANIM-01 Teil 2)

1. **Defekt 7 (bestätigt):** In `..._hand_close.png` umschließen die Finger der rechten Hand den Griff **nicht sichtbar** — die Hand liegt auf/behind dem Griff auf, das Griffstück ragt unten aus der Faust heraus. Zeigefinger liegt über dem Abzugsbügel, nicht sichtbar auf dem Abzug.
2. **Defekt 8 (bestätigt):** **Keine Stützhand** am Griff — die linke Hand fehlt in der Zielpose vollständig (kein Hand-IK; Stützhand am Pistolengriff ist explizit Task 2).
3. Positiv: Maßstab Waffe/Hand passt (AABB 0.031×0.131×0.199 m, SOCKET_Grip am Ursprung laut Test < 2 cm), kein Clipping in die Handfläche sichtbar, OTS-Gesamtbild im Spielausschnitt korrekt, Silhouette/Materialien (charcoal Polymer) in den Solo-Shots sauber.

## Gate-Belege

- `run_all` PASS auf `c7dbcd6` (Hermes Iteration 19, Journal `bbb4f49`) und frische Baseline `RUN_ALL: PASS` (1335 Checks) auf `336da44` (Task 0, Journal `dbc3132`).
- Frischer Gate-Lauf auf dem Task-1-Commit: siehe `Docs/Handoffs/AGENTS_TEAM1_JOURNAL.md` (Eintrag Task 1).

## Was die Reviewer tun sollen

- Art review (Asset3D-Rolle): Silhouette/Proportionen/Geometrie/Materialien/Texturen gegen das Reference Board, Phase-8-Shots oben, Scores 0–5 je Kategorie (Pass ≥ 4).
- Engine review (Gameplay-Rolle): Sockets nach Import, Maßstab in Jasons Hand, `test_weapon.gd` auf dem echten glb grün, UCX-Clip-Verhalten, Clips; Scores 0–5.
- Defekte nummeriert und gegen konkrete Shots referenzieren. Hand-Fit-Mängel (1–2 oben) sind **bekannt und an Task 2 übergeben** — kein Grund, das Mesh neu zu bauen (`HERMES_CURRENT.md`).

## Verdict

**OFFEN** — steht nach beiden unabhaengigen Reviews. Nur ein PASS beider Reviewer mit allen applicable Scores ≥ 4 darf den Registry-Status auf `PRODUCTION-READY` setzen.
