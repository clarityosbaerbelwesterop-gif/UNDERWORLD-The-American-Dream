# Lane L11 Handoff – T-ANIM-01 Teil 2: Animations-Pipeline (Hand-IK, Foot-IK, Carry-Clips, Fußrutsch-Validator)

**Datum:** 2026-12-05 (Europe/Berlin)  
**Branch:** agents/lane-11-anim-pipeline  
**Worktree:** /tmp/lanes/l11  
**Lane-Lead:** AnimAudio  

---

## Auftrag (Master-Prompt §14.2 Task 2 + §6.3 + §8 #7)

**Ziel:** Animations-Pipeline komplettieren ohne Kosten/Mixamo:
- **Foot-IK** (Treppen, Hänge, unebenes Gelände)
- **Hand-IK** (Stützhand am Pistolengriff, Hände am Lenkrad)
- **Carry-Clips** für NPCs (Warnung "missing clips for carry_idle, carry_walk" beseitigen)
- **Fußrutsch-Validator** auf ≤ 1 cm (Gate-Regel)
- **Root Motion** für Ein-/Aussteigen
- **Ein-/Aussteige-Clips** an Fahrzeug-Sockets anpassen
- **Sitz-Clips** `A_Humanoid_Sit_Driver` / `_Sit_Passenger` (Root = Seat-Socket / H-Point)
- `CharacterVisual.set_seated()` – Jason im Fahrersitz, Marco Beifahrer

**Quelle:** Nur CC0/CC-BY-BVH oder CMU (Lizenz prüfen + eintragen) oder Keyframes – **kein Mixamo, keine Kosten**.

---

## Akzeptanzkriterien (Gate)

| Kriterium | Schwelle | Test |
|-----------|----------|------|
| Fußrutschen | ≤ 1 cm | Fußrutsch-Validator im Gate |
| IK-Fehler | < 2 cm | Hand-IK (Pistolengriff, Lenkrad), Foot-IK (Stufen) |
| Clip-Vollständigkeit | pro Ereignis + Dauer getestet | Carry-Clips, Sit-Clips, Enter/Exit, Vault |
| Tests + Sabotage | Normal PASS / Sabotage FAIL | `run_all.sh` + Sabotage-Flags |
| Videos | Software-Render (Forward Plus/lavapipe) | Gehen, Laufen, Sprint-Stop, Zielen im Laufen, Nachladen, Ein-/Aussteigen |

---

## Kontext / Handover aus Task 1 (T-WPN-02)

**Defekt 7 (Finger umschließen Griff nicht) & Defekt 8 (keine Stützhand/Hand-IK)** wurden in Phase-8-Capture bestätigt und **an Task 2 übergeben** – nicht an der Pistole repariert.

→ Hand-IK muss die Stützhand am Pistolengriff (Support Hand) und Finger-Wrap am Griff lösen.

---

## Bestehende Basis (aus T-ANIM-01 Teil 1, PR #25)

- Shared Humanoid Library: `Assets/Characters/Shared/A_Humanoid_Locomotion.glb` (21 Clips)
- NPCs borgen fehlende Clips zur Runtime aus der Library
- Placeholder-Scan in `run_all.sh` aktiv

---

## Erwartete Lieferungen (Commits auf Lane-Branch)

1. **Foot-IK Implementation** – `GodotProject/Scripts/animation/foot_ik.gd` + Tests
2. **Hand-IK Implementation** – `GodotProject/Scripts/animation/hand_ik.gd` (Pistolengriff + Lenkrad)
3. **Carry-Clips** – `carry_idle`, `carry_walk` in Shared Library + NPC-Integration
4. **Sit-Clips** – `A_Humanoid_Sit_Driver`, `A_Humanoid_Sit_Passenger` (Root = Seat Socket)
5. **Enter/Exit Clips** – Root Motion, an `SOCKET_Enter_Left/Right`, `SOCKET_SteeringWheel` angepasst
6. **Fußrutsch-Validator** – Gate-Integration (≤ 1 cm)
7. **CharacterVisual.set_seated()** – Sitz-Logik für Jason (Driver) + Marco (Passenger)
8. **Tests + Sabotage** – `test_foot_ik.gd`, `test_hand_ik.gd`, `test_carry_clips.gd`, `test_sit_clips.gd`, `test_enter_exit.gd`, `test_foot_slip.gd`
9. **Lizenz-Dokumentation** – `Docs/ArtDirection/ANIMATION_SOURCES.md` (CC0/CC-BY/CMU Quellen mit Links)
10. **Lane-Handoff** – Dieses Dokument (aktualisiert mit Commits + Test-Ergebnissen)

---

## Sabotage-Flags (neu)

- `UW_FOOT_IK_SABOTAGE=1` – Foot-IK deaktivieren
- `UW_HAND_IK_SABOTAGE=1` – Hand-IK deaktivieren
- `UW_FOOT_SLIP_SABOTAGE=1` – Fußrutsch-Validator auf 0 cm setzen (immer FAIL)

---

## Dateien, die voraussichtlich geändert/neu erstellt werden

```
GodotProject/Scripts/animation/foot_ik.gd           (neu)
GodotProject/Scripts/animation/hand_ik.gd           (neu)
GodotProject/Scripts/animation/character_visual.gd  (Erweiterung: set_seated)
GodotProject/Scripts/animation/anim_pipeline.gd     (neu: Pipeline-Koordination)
GodotProject/Tests/test_foot_ik.gd                  (neu)
GodotProject/Tests/test_hand_ik.gd                  (neu)
GodotProject/Tests/test_carry_clips.gd              (neu)
GodotProject/Tests/test_sit_clips.gd                (neu)
GodotProject/Tests/test_enter_exit.gd               (neu)
GodotProject/Tests/test_foot_slip.gd                (neu)
Assets/Characters/Shared/A_Humanoid_Locomotion.glb  (Erweiterung: Carry, Sit, Enter/Exit Clips)
Docs/ArtDirection/ANIMATION_SOURCES.md              (neu: Lizenz-Nachweise)
Docs/Handoffs/lanes/l11-anim-pipeline.md            (dieses Dokument, finalisiert)
```

---

## Gate-Lauf (von Lane-Lead auszuführen)

```bash
cd /tmp/lanes/l11
flock /tmp/uw_gate.lock Tests/run_all.sh
```

**Erwartung:** `RUN_ALL: PASS` (rc=0), alle Sabotage-Flags machen die entsprechenden Checks rot.

---

## Status an Regie

**Lane L11: IN PROGRESS**  
Branch: `agents/lane-11-anim-pipeline`  
Lane-Lead: AnimAudio  
Nächster Schritt: AnimAudio startet Implementation, erste Commits auf Lane-Branch.