# Request: Task 3 – T-ART-01b Jason neu (Hybrid-Pipeline §14.2 Task 3)

**An:** Asset3D (Lane L12, `agents/lane-12-jason-art`) + AnimAudio (Lane L13, `agents/lane-13-jason-anim`)
**Von:** Regie
**Datum:** 2026-12-13
**Priorität:** P0 – Nächster offener Task nach Master-Prompt §14.2

## Kontext
Master-Prompt §14.2 Task 3: **T-ART-01b Jason neu** – Hybrid-Pipeline (Sculpt/Hair-Cards/Bart + prozeduraler Basis-Build). Ziel: Jason als **PRODUCTION-READY** Hero-Charakter.

**Worktrees:** `/opt/uw/lanes/l12` (L12), `/opt/uw/lanes/l13` (L13)
**Branches:** `agents/lane-12-jason-art`, `agents/lane-13-jason-anim`
**Basis:** `agents/team-1` HEAD `7d642a2` (main #52–#66 gemergt)

---

## Teilaufgabe A – Asset3D (Lane L12): SK_Jason Mesh + Materialien + LODs

### Ziel
`SK_Jason.glb` Export, der `Tools/uwp export --profile gate` **PASS** liefert (0 Fehler, 0 Warnungen).

### Akzeptanzkriterien (alle müssen erfüllt sein)

| Kriterium | Soll | Gate-Prüfung |
|-----------|------|--------------|
| Dreiecke LOD0 | ≤ 40 000 | `uwp validate` + `--profile gate` |
| LODs | LOD1 (≤ 50 % = 20k), LOD2 (≤ 20 % = 8k) | `gate_profile.lod_required` |
| Clipping | 0 Vertices (offene Kanten) | `gate_profile.clipping_max_vertices = 0` |
| Materialien | ≤ 10 | `max_materials.Characters = 10` |
| Texturen | Hero ≤ 2048² (Skin), ≤ 1024² (Rest) | `max_texture_size.hero = 2048` |
| Bone-Einflüsse | ≤ 4 pro Vertex, normiert 1.0 ± 0.02 | `max_bone_influences = 4` |
| Sockets | `SOCKET_RightHand_Weapon` an Bone `RightHand` (Ursprung = Griff-Wickelpunkt) | `uwp validate` |
| Kollision | **Keine** Mesh-Kollision (Charaktere nutzen Kapsel + Bone-Hitboxen in Godot) | `collision_required` exkludiert Characters |
| Export | `.glb` + `.manifest.json` + `.validation.json` + Cycles-Vorschauen (front, 3q, side, back, face, face_side, aim) + `silhouette_report.json` | Pipeline §8.2 Schritt 11–13 |

### Inhaltliche Vorgaben (Master-Prompt §4.4 verbindlich)
- **Aussehen:** Latino-Amerikaner, Anfang 30, 1,82 m, athletisch-schlank
- **Haar:** Skin-Fade-Haarschnitt (Hair Cards, keine Strähnen-Geometrie)
- **Bart:** Kurzer, gepflegter Bart (Hair Cards oder Sculpt)
- **Narbe:** Über **linker** Augenbraue
- **Kleidung:**
  - Abgetragene dunkelbraune Leder-Bomberjacke mit Rippbündchen (Sculpt/Retopo + gemaltes PBR, Falten, Abnutzung)
  - Graues Rundhals-T-Shirt (Stoff-Sheen Material)
  - Dunkle Indigo-Jeans (Nähte, Abrieb an Knien/Gesäß, Stoff-Sheen)
  - Braune geschnürte Lederarbeitsstiefel (Sculpt/Retopo, Schnürsenkel als Geometrie oder Alpha)
- **Accessoires:** Armbanduhr links
- **Waffe:** Führt Pistole mit sauberem Griff (nur Referenz, nicht Teil des Charakter-Assets)

### Technische Pipeline
1. **Sculpt/Retopo** für Head, Hands, Jacket, Boots, Jeans-Details in Blender (`Blender/Source/Characters/SK_Jason/SK_Jason.blend`)
2. **Hair Cards** für Hair + Beard (Generator `hair_beard.py` oder manuell)
3. **Clothing** (`clothing.py`): Getrennte Kleidungsmeshes in A-Pose, Gewichtsübertragung Bone-Regionen, Culling verdeckter Körperteile, Cycles-Bake
4. **PBR Texturen** (`pbr_textures.py`): Gemalt, nicht nur prozedural. Bake 2048² im `.blend`, Export 1024²/2048² ins glb (TD-036)
5. **LODs** manuell oder via Decimate (LOD1 50 %, LOD2 20 %), `_LOD1`/`_LOD2` Suffixe
6. **Validierung:** `Tools/uwp validate Blender/Source/Characters/SK_Jason/SK_Jason.blend` → 0 Fehler
7. **Export:** `Tools/uwp export Blender/Source/Characters/SK_Jason/SK_Jason.blend --profile gate` → PASS
8. **Godot-Import:** `$GODOT --headless --path GodotProject --import` → `.import` Sidecar committen
9. **Review-Sheet:** `Tools/uwp review-sheet SK_Jason` → mit Commit

### Lieferung
- Gezielte Commits auf `agents/lane-12-jason-art` (keine Autosaves, keine fremden Dateien)
- Lane-Handoff `Docs/Handoffs/lanes/l12.md` aktualisieren
- Gate-Beleg: `flock /tmp/uw_gate.lock Tests/run_all.sh` auf Lane-HEAD (frischer Worktree)

---

## Teilaufgabe B – AnimAudio (Lane L13): Skelett + Clips + Blendshapes + Vault-Clip

### Ziel
`SK_Jason.glb` mit **53-Bone-Skelett**, **21 Locomotion-Clips** + **20 ARKit/Visem-Blendshapes** + **`A_Jason_Vault`** Clip, die im Godot-Setup funktionieren.

### Akzeptanzkriterien

| Kriterium | Soll | Prüfung |
|-----------|------|---------|
| Skelett | 53 Bones (Root → Hips → 22 Humanoid-Pflichtknochen + 30 Fingerknochen) | `uwp validate` + `manifest.json` |
| `SOCKET_RightHand_Weapon` | An Bone `RightHand`, Ursprung = Griff-Wickelpunkt (null Versatz zu `SOCKET_Grip` der Waffe) | `uwp validate` |
| Locomotion-Clips | 21 Clips (`A_Jason_Idle`, `Walk`, `Run`, `Sprint`, `Jump_Air`, `Jump_Land`, `Crouch_Idle`, `Crouch_Walk`, `Aim_*`, `Carry_*`, `Sit_Driver`, `Sit_Passenger`, `Death`, `Enter/Exit_Car_L/R`) | `manifest.json.animations[]` |
| Blendshapes | 20 ARKit/Visem (eyeBlink, jawOpen, mouthSmile, etc.) | `manifest.json.blendshapes[]` |
| `A_Jason_Vault` | **Neuer Clip** für Vault-lite (T-GP-01b), ca. 1.0–1.2 s, in-place, Root-Motion-fähig | `test_vault.gd` + `REQ_SK_Jason_Controller.md` |
| Clip-Namen | **Kein `_Loop`/`-Loop`/`-Cycle` Suffix** (Godot würde Loop erzwingen) | `uwp validate` → `NAME_ACTION_LOOP` |
| Frame-Rate | 30 fps, Frame 0 = Start, in-place | Pipeline §9 |
| Lizenz | **Kein Mixamo**. Quellen: CC0/CC-BY/CMU/Keyframes. Eintrag in `Docs/ArtDirection/ANIMATION_SOURCES.md` | Review |
| Sabotage-Flags | `UW_FOOT_IK_SABOTAGE`, `UW_HAND_IK_SABOTAGE`, `UW_FOOT_SLIP_SABOTAGE` in Tests verdrahtet | `test_foot_ik.gd` etc. |

### Abhängigkeiten
- Nutzt **dasselbe** `SK_Jason.glb` wie L12 (L12 liefert Mesh, L13 liefert Rig/Animation). Koordination über gemeinsamen Worktree oder Sync via `agents/team-1` Basis.
- `A_Jason_Vault` wird von `PlayerController._update_vault()` via `CharacterVisual.VAULT_CLIP` abgespielt (bereits in `character_visual.gd:43-46` verdrahtet).

### Lieferung
- Gezielte Commits auf `agents/lane-13-jason-anim`
- Lane-Handoff `Docs/Handoffs/lanes/l13.md` erstellen
- Gate-Beleg: `flock /tmp/uw_gate.lock Tests/run_all.sh` auf Lane-HEAD (frischer Worktree)
- `test_player_controller.gd`, `test_weapon.gd`, `test_mission.gd`, `test_vault.gd` müssen PASS sein

---

## Integration & Gate

**Regie merged erst nach:**
1. L12 Lane-HEAD: `uwp export --profile gate` PASS + Godot-Import-Test PASS
2. L13 Lane-HEAD: Animation-Tests PASS + `test_vault.gd` PASS (mit `A_Jason_Vault`)
3. **Beide Lanes**: `flock /tmp/uw_gate.lock Tests/run_all.sh` → `RUN_ALL: PASS` (der `test_playthrough`-Fehler auf team-1 ist bekannt, nicht lane-verursacht; Lanes müssen ihre eigenen Tests grün haben)
4. Unabhängiges Art-Gate (Abschnitt 12) ≥ 4 in allen Kategorien
5. Phase-8-Shots in Godot (Spiel-Licht, Spiel-Kamera, Renderer nennen)

---

## Nächster Schritt
Asset3D (L12) + AnimAudio (L13) starten parallel. Erste Lane-Stände mit Gate-Beleg bis **nächste Iteration** liefern.