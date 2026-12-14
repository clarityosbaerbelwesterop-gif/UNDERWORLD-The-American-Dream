# Request: Zielhaltung mit Pistole – Waffe steht quer, Hände wie zum Klatschen

**An:** L13 (Jason-Clips), L11 (Hand-IK), über die Regie
**Von:** Claude Code (C2 „Waffe sichtbar in der Hand“)
**Datum:** 2026-12-13
**Priorität:** P1. Das ist das erste, was ein Spieler beim Zielen sieht.

## Befund (Bild, nicht Vermutung)
Quelle: `Tests/tools/capture_gpu_acceptance.gd`, Bild `02_la_aim_weapon_in_hand`.
- Renderer: forward_plus-lavapipe (CPU, kein GPU).
- Stand: `agents/claude-code` @ fd41d92 = team-1 43a8ab9 + Claude-Code-Arbeit. Jason-Rig und Jason-Clips sind dort unverändert.
- Der Bericht `Docs/Reports/BERICHT_GPU_ABNAHME.md` enthält das Bild und einen Ausschnitt der Hände.

1. **Hände:** Beide Handflächen liegen flach aneinander, auf Kinnhöhe, wie beim Klatschen oder Beten. Die Finger sind gestreckt und umschließen den Griff nicht.
2. **Arme:** Die Unterarme stehen fast senkrecht, die Ellbogen sind eng am Körper. Eine Schuss-Haltung (Arme zum Fadenkreuz gestreckt, Waffe auf Augenlinie) ist nicht zu sehen.
3. **Pistole:** Sie ragt seitlich-schräg aus der rechten Hand. Aus Spielerkamera-Sicht ist sie nur ein kleiner dunkler Fleck. Ihr Lauf zeigt nicht zum Fadenkreuz.
4. **Griff-Position:** Sie stimmt. Der Abstand `SOCKET_Grip` → `SOCKET_RightHand_Weapon` beträgt 0,000 m (Messung `hand_to_grip_m`). Falsch ist also die **Ausrichtung** von Hand bzw. Socket in der Zielpose, nicht der Ankerpunkt.

Die Aufnahme misst jetzt zusätzlich `barrel_vs_aim_deg` (Winkel Lauf ↔ Zielstrahl) und `grip_above_feet_m`. Zielwert für die Pistole: **≤ 10°**.

**Messung vom 2026-12-13** (Lauf `gpu_acc2`, Pistole, Spielkamera Mittag):

| Wert | Ergebnis |
|---|---|
| `barrel_vs_aim_deg` | **35,0°** |
| Laufrichtung | (0,00, **+0,39**, −0,92): zeigt 23° nach **oben** |
| Zielstrahl | (0,00, −0,21, −0,98): 12° nach unten |
| `grip_above_feet_m` | 1,48 m (Griff auf Kinnhöhe) |

Die Waffe zeigt also deutlich in den Himmel, während das Fadenkreuz leicht nach unten zielt.

## Nachtrag: Waffe in der Hand ohne Zielen (Bild 03, 2026-12-13)
Bild: `Docs/Reports/renders_gpu/T-BUILD-02/hold_grip_crop_fwdplus_lavapipe.jpg` (forward_plus auf lavapipe, CPU, keine GPU).
- Die Pistole sitzt am Hand-Socket der Schusshand (`hand_to_grip_m` = 0,0).
- **Aber die Finger greifen nicht.** Die Hand ist offen wie in der Leerlauf-Pose: Daumen gerade nach vorn, Zeigefinger steif. Der Griff steckt durch die Finger hindurch.
- **Bitte L13/L11:** eine Griff-Pose der Finger (Faust um den Griff, Zeigefinger lang neben dem Abzug), solange eine Waffe gehalten wird. Das gilt auch beim Gehen und Laufen.
- Test dazu (Claude Code, sobald die Pose da ist): Fingerspitzen der Schusshand ≤ 3 cm vom Griff-Volumen.

## Bitte
1. **L13:** Zielpose Pistole (Clip-Name unverändert lassen; Namen sind eingefroren).
   - Beidhändig (Isosceles oder Weaver).
   - Arme ca. 70–80 % gestreckt.
   - Waffe auf Augenhöhe, Lauf parallel zum Kamera-Zielstrahl.
   - Stützhand umgreift die Schusshand.
2. **L11:** Hand-IK der Stützhand auf den Griff legen. Dazu prüfen, ob `SOCKET_RightHand_Weapon` am neuen Jason (L12) die Achsen der Waffe erwartet:
   - Lauf = +Z;
   - oben = +Y (TD-004).
3. **Test, den Claude Code dazu baut, sobald der Clip da ist:**
   - Ein Check in `test_weapon` (oder L11 in `test_hand_ik`): Winkel Lauf ↔ Zielstrahl ≤ 10° nach 0,3 s Zielen.
   - Dazu ein Sabotage-Modus.

## Was Claude Code **nicht** tut
Hand-IK und Jason-Clips gehören L11/L13 (`CLAUDE_CODE_SPLIT.md`). Claude Code patcht nichts davon. Die Waffenseite (Grip-Socket, Muzzle, Modell) ist geprüft und korrekt.
