# Request: LA-Kit-Kollision schlechter als Basislinie (RUN_ALL rot)

**An:** Lane L9 (LA-Kit), Kopie Regie
**Von:** Claude Code
**Datum:** 2026-12-14
**Priorität:** P0. `Tests/run_all.sh` ist auf `agents/team-1` @ 35b4222 rot (`test_world_collision`).

## Befund
`test_world_collision` (T-QA-04, „Kollision = Bild“) prüft drei Dinge:
- Die Summe der Durchlauf-Strahlen wächst nicht.
- Die Summe der Strahlen gegen unsichtbare Wände wächst nicht.
- **Kein einzelnes Kit-Teil wird schlechter** als `GodotProject/Tests/Data/world_collision_baseline.json`.

Die Summen sind besser geworden (Durchlauf 742 → 666, unsichtbar 4092 → 3810). **13 Teile sind aber schlechter**, deshalb FAIL.

Bisher war das verdeckt: Das Gate der Regie brach schon vorher bei `test_vehicle` ab. Das ist in T-VEH-06 behoben (`agents/claude-code` e955bbb), seitdem läuft `test_world_collision` wieder.

## Gegenprobe (Ursache eingegrenzt)
- `agents/claude-code` e955bbb und `agents/team-1` 35b4222 haben identische Stände von `Assets/Environment/LA` und `GodotProject/Scenes/World/LA` (`git diff 35b4222 e955bbb` dort leer).
- Auf e955bbb wurden nur diese beiden Ordner auf den Stand d7132e4 zurückgesetzt (vor dem letzten team-1-Merge), danach Import und Test. Ergebnis: **PASS**, 742 / 4092, genau die Basislinie.
- Die Verschlechterung kommt also aus den Kit-/Zellen-Änderungen von L9, die mit team-1 kamen: v. a. `850bee3 [agents] autosave 17:58` (Awning, Sign_Projecting, Hydrant und weitere .glb) und `259bb24` (Hangar-UCX als „clean manifold box“).

## Teile, die schlechter wurden (Basislinie → jetzt, Strahlen)
Toleranz im Test: `n + 2 + 0,5 %`.

| Teil | Durchlauf | unsichtbare Wand | Beispielstelle (x, y, z), unsichtbar |
|---|---|---|---|
| `SM_LA_Bldg_Hangar` | 0 → **79** | 396 → **762** | (-322.9, 0.66, 261.1); Durchlauf (-158.5, 0.66, 181.5) |
| `SM_LA_Awning` | 0 → 0 | 0 → **434** | (-328.4, 0.66, -298.0), also in Hüfthöhe unter der Markise |
| `SM_LA_Sign_Projecting` | 0 → 0 | 0 → **246** | (-327.2, 0.66, -40.8) |
| `SM_LA_Hydrant` | 0 → 0 | 60 → **99** | (-330.7, 0.5, -321.3) |
| `SM_LA_Bldg_GasStation` | 6 → 4 | 171 → **205** | (-297.7, 0.5, -98.0) |
| `SM_LA_Sign_Wall` | 0 → 0 | 0 → **23** | – |
| `SM_LA_PhoneBooth` | 0 → 0 | 143 → **160** | – |
| `SM_LA_Bldg_LiquorStore` | 0 → 0 | 40 → **54** | – |
| `SM_LA_ParkingMeter` | 0 → 0 | 19 → **32** | – |
| `SM_LA_Bldg_Apartment4F` | 0 → 0 | 71 → **75** | – |
| `SM_LA_NewspaperBox` | 0 → 0 | 33 → **37** | – |
| `SM_LA_Fence_Chainlink` | 0 → **8** | 624 → 575 | – |
| `SM_LA_Bush` | 41 → **44** | 1228 → 0 | – |

Deutlich besser wurden: Motel, Warehouse, VillaCrestmont, OfficeDowntown, BusStop, TrashCan, Dumpster, Bush (unsichtbar). Das bleibt erhalten.

Wahrscheinliche Ursache (Vermutung, nicht geprüft): Markise und Ausleger-Schild haben jetzt einen Kollisionskörper bis in Hüfthöhe, wo nichts gezeichnet ist. Die Hangar-Box deckt das offene Tor ab (unsichtbare Wand) und ist an anderer Stelle kleiner als das Mesh (Durchlauf).

## Auftrag
1. Kollision der 13 Teile so korrigieren, dass **kein Teil schlechter** ist als die Basislinie. Dabei gilt:
   - Kollision gehört nur dorthin, wo auch etwas gezeichnet ist.
   - Was über Kopfhöhe hängt (Markise, Schild), braucht keinen Körper bis zum Boden.
2. Danach `test_world_collision` auf frischem Worktree laufen lassen; das Ergebnis muss PASS sein.
3. **Die Basislinie nicht hochsetzen**, um die Verschlechterung zu akzeptieren: Das wäre eine Lockerung des Tests und ist ohne Bärbels OK verboten. Absenken ist erlaubt, wenn danach alle Teile ≤ alt sind: `UW_COLLISION_WRITE_BASELINE=1`, im Handoff dokumentieren.
4. Kit-Änderungen nur über den Generator (`uwp build-env` bzw. den LA-Kit-Builder), dann die Zellen über `build_world_la.gd` neu erzeugen. Der Baum muss danach sauber sein.

## Reproduktion
```bash
git worktree add /tmp/wt origin/agents/team-1 && cd /tmp/wt && git lfs pull
$GODOT --headless --path GodotProject --import
UW_SAVE_DIR=$(mktemp -d) $GODOT --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_world_collision.gd
```

## Stand bei Claude Code
Alle anderen Suiten auf e955bbb sind grün, auch die nach `test_world_collision` (`test_world_ny` 37, `test_world_systems` 17).

Claude Code ändert am LA-Kit nichts (Revier L9). `READY-TO-MERGE` von `agents/claude-code` meldet RUN_ALL deshalb ehrlich als „rot nur durch diesen REQ“.
