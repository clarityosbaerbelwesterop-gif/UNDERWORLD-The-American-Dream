# Lane L10 Handoff – Ragdoll-lite (T-GP-02b) & Vault-lite (T-GP-01b)

**Datum:** 2026-12-13 (Europe/Berlin)  
**Branch:** agents/lane-10-vault-ragdoll  
**Worktree:** /opt/uw/lanes/l10  
**Lane-Lead:** Vault-Dev  

---

## Commits auf Lane-Branch

| SHA | Nachricht | Autor |
|-----|-----------|-------|
| fc95c64 | [agents] autosave 09:33 (agents/lane-10-vault-ragdoll) | Autosave |
| bb9de6c | [T-GP-02b-01] Ragdoll-lite repair after first compile ... test PASS rc=0, UW_RAGDOLL_SABOTAGE=1 FAIL rc=1 | Vault-Dev |
| ad23809 | [T-GP-01b-01] Vault-lite behavior change ... | Vault-Dev |
| 7a8133c | [T-GP-02b] Restore per-bone collapse impl: rigid-rotation rewrite broke test_ragdoll collapse checks (pelvis/spine/chest) in headless runs | Agents |
| 1af7d77 | [T-GP-02b] Update lane handoff: regression 50d70d9 fixed in 7a8133c, all 4 lane tests PASS | Agents |
| 16f57ae | [T-GP-02b] Remove leftover debug prints from RagdollPoseModifier | Agents |
| 79fb9c1 | [T-GP-02b] Update lane handoffs: collapse fix verified, ready for merge | Doc-Writer |

*Reparatur committed. Verifiziert am Lane-HEAD `79fb9c1` (13:17 Europe/Berlin, sauberer Worktree): `test_ragdoll.gd` NORMAL PASS (28 Checks, rc=0), `UW_RAGDOLL_SABOTAGE=1` FAIL (7), rc=1.*

---

## Test-Ergebnisse (lokal verifiziert)

### test_ragdoll.gd – Normalmodus
```bash
d=$(mktemp -d); UW_SAVE_DIR=$d /opt/uw/tools/bin/godot --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_ragdoll.gd
```
**Ergebnis:** `[GPTEST] RESULT: PASS` | **Exit code:** 0  
**28 Checks:**
- Setup: DamageReceiver, Skeleton3D, HumanoidHitboxes, RagdollLite, Bones, REST mode, Health
- Flinch Head: Pose changed + blended back
- Flinch Body: Pose changed + blended back
- Flinch Limb: Pose changed + blended back
- Death Collapse: Pelvis dropped 1.00 → 0.15 m, settled near floor (y=0.15), Spine/Chest pitched forward (~1.26 / ~1.73 rad)
- No Flinch After Death: Pose unchanged
- Sabotage Check: Function exists (debug build)

### test_ragdoll.gd – Sabotage (UW_RAGDOLL_SABOTAGE=1)
```bash
d=$(mktemp -d); UW_SAVE_DIR=$d UW_RAGDOLL_SABOTAGE=1 /opt/uw/tools/bin/godot --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_ragdoll.gd
```
**Ergebnis:** `[GPTEST] RESULT: FAIL (7)` | **Exit code:** 1  
**7 Fehlschläge (erwartet):**
- Head bone pose changed after head hit (flinch) – **blocked by sabotage**
- Chest bone pose changed after body hit (flinch) – **blocked by sabotage**
- LeftUpperArm bone pose changed after limb hit (flinch) – **blocked by sabotage**
- Pelvis dropped during collapse (1.00 → 1.00) – **blocked by sabotage**
- Pelvis settled near floor (y=1.00) – **blocked by sabotage**
- Spine pitched forward (0.00 rad) – **blocked by sabotage**
- Chest pitched forward (0.00 rad) – **blocked by sabotage**

→ **Sabotage funktioniert korrekt: Flinch und Collapse werden komplett deaktiviert.**

### test_vault.gd – Normalmodus (nur lesen, nicht geändert)
```bash
d=$(mktemp -d); UW_SAVE_DIR=$d /opt/uw/tools/bin/godot --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_vault.gd
```
**Ergebnis:** `[GPTEST] RESULT: PASS` | **Exit code:** 0  
**25 Checks (Re-Run 13:17):**
- Fence 1.0 m: Vaulted with jump input, vault signal, height 1.0 m, A_Jason_Vault clip played, crossed to far side
- Wall 2.0 m: No vault, normal jump, apex < 2.0 m, blocked at wall face
- Open ground: Jump stays jump, no phantom vault

### test_vault.gd – Sabotage (UW_VAULT_SABOTAGE=1)
```bash
d=$(mktemp -d); UW_SAVE_DIR=$d UW_VAULT_SABOTAGE=1 /opt/uw/tools/bin/godot --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_vault.gd
```
**Ergebnis:** `[GPTEST] RESULT: FAIL (4)` | **Exit code:** 1  
**4 Fehlschläge (erwartet):**
- vaulted signal emitted exactly once (0) – **vault disabled**
- vault height = fence top 1.0 m (got []) – **no vault**
- a vault is not a normal jump (jumped=1) – **became normal jump**
- A_Jason_Vault one-shot played on vault ([]) – **no clip**

→ **Sabotage funktioniert korrekt: Vault wird deaktiviert, Input bleibt normaler Jump.**

---

## Offene Punkte / Ungetestet

1. **Zone→Bone-Mapping in BONE MODE**  
   Das Mapping in `_zone_to_bones()` (HEAD → Head/Neck, BODY → Chest/Spine/Hips, LIMB → UpperArm/UpperLeg) ist gegen das **echte SK_Jason-Skelett** (GLB-Asset, LFS) noch ungetestet. Der Test nutzt ein programmatisches Minimal-Skelett im REST MODE. Echte Bone-Namen und Hierarchie können abweichen.

2. **A_Jason_Vault kommt von Bot 2 (NPC-Artist / Asset3D)**  
   Der Vault-Clip `A_Jason_Vault` wird in `REQ-GP01-JASON` (REQ_SK_Jason_Controller.md) als Anforderung eingetragen. Lieferung und Integration in das echte Charakter-Setup steht aus.

3. **HumanoidHitboxes BONE MODE**  
   `HumanoidHitboxes.mode == "bone"` (BoneAttachment3D an Skelett) ist im Test nicht durchlaufen (Test nutzt REST MODE). Integration mit echtem SK_Jason + BoneAttachment3D-Hitboxes offen.

4. **Gate-Lauf (Tests/run_all.sh)**  
   Nicht gestartet (CPU knapp, 2 Kerne für 15 Bots). Lane-Lead (Vault-Dev) macht den einen flock-Lauf am Ende.

---

## Dateien im Lane-Branch (geändert seit Baseline)

- `GodotProject/Scripts/combat/ragdoll_lite.gd` – Ragdoll-lite Implementation (bb9de6c)
- `GodotProject/Tests/test_ragdoll.gd` – Headless Tests + approx_basis Helper (bb9de6c)
- `GodotProject/Tests/test_vault.gd` – Vault-lite Tests (ad23809, unverändert durch Ragdoll-Dev)
- `Docs/Handoffs/lanes/l10-ragdoll.md` – Dieses Dokument (neu)

---

## Status an Regie

**Lane L10 bereit zum Merge**  
Branch: `agents/lane-10-vault-ragdoll`  
Lane-HEAD bei Verifikation: `79fb9c1` (13:17 Europe/Berlin; darauf dieser Handoff-Commit)  
Tests: **Alle lokal PASS (Normal, rc=0) / FAIL (Sabotage, rc=1 wie gefordert) verifiziert**  
`test_ragdoll.gd`: 28 Checks PASS (Normal, rc=0) / 7 Checks FAIL (Sabotage, rc=1) — Collapse: Pelvis 1.00→0.15 m, Spine −1.26 rad, Chest −1.73 rad  
`test_vault.gd` 25 / `test_fence_vault.gd` 7 / `test_respawn.gd` 16 Checks PASS (Re-Run 13:17)  
Scratch-Dateien (`_probe_*.gd`, `_r45_vault_asset_probe.gd`, `debug_pose.gd`) bleiben getrackt — Regie filtert sie beim Merge heraus  
Gate-Lauf: **Ausstehend** (wird von Lane-Lead via `flock /tmp/uw_gate.lock Tests/run_all.sh` ausgeführt; lane-spezifische Tests bereits grün)

---