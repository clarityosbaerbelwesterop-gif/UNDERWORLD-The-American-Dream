# Technical Decisions

Owner: Bot 1. Other agents propose changes via `Docs/HANDOFF_PROTOCOL.md` (decision request); Bot 1 decides and records here.

## TD-001 – Engine: Godot 4 instead of Unreal Engine 5 (2026-11-22, Bot 1)
**Decision:** Godot 4.7.2 stable (standard build, GDScript) is the game engine. `GodotProject/` replaces `UnrealProject/` from the brief.
**Reasons (verified on the box):**
- Box: 8 CPU, 15 GB RAM, **no GPU**, ~14 GB free disk. UE5 needs ~100+ GB for engine + DDC, a GPU for the editor and long C++ build times; it cannot run here. Unity's editor needs a licence login and a GPU, and its Linux headless workflow is weaker.
- The owner explicitly allowed "an open engine or Unity".
- Godot is open source (MIT), ~140 MB, fully headless (`--headless`: import, scripts, physics, tests, exports), native glTF 2.0 importer, built-in `CharacterBody3D`, `VehicleBody3D`, `NavigationAgent3D`, `AnimationTree`, `SkeletonProfileHumanoid` retargeting.
**Consequences:** "Blueprints" -> GDScript + scenes; "C++" -> optional GDExtension in `Source/` for hot paths. Rendering quality is validated later on a GPU machine; on this box we only use the dummy renderer.

## TD-002 – Blender headless as the asset pipeline (2026-11-22)
Blender 5.2.4 LTS (`/workspace/tools/blender/blender`) run with `-b --factory-startup --python-exit-code 1`. All asset generation/validation/export is scripted in Python so it is reproducible. No Blender MCP connector exists in this environment – documented in BLOCKERS (B-001); bpy scripts are the supported alternative.

## TD-003 – Interchange format: glTF 2.0 binary (.glb)
- Blender `export_scene.gltf(export_format='GLB', export_yup=True, export_apply=True)`.
- FBX is optional (only if a specific tool needs it); glTF is the source of truth for Godot.
- Animations: one `.glb` per character containing the skinned mesh + all actions (NLA/actions exported as Godot animations) or separate `A_*.glb` animation libraries sharing the same skeleton – Bot 2 picks per asset and documents it in ASSET_REGISTRY.

## TD-004 – Units, axes, origins
- **1 Blender unit = 1 metre = 1 Godot unit.** Scene unit scale 1.0. Character height reference: Jason 1.82 m.
- **Up:** Blender +Z -> Godot +Y (handled by the exporter, never rotate objects by hand to compensate).
- **Front:** model faces **Blender -Y** -> becomes **Godot +Z** (`Vector3.MODEL_FRONT`). Verified by the smoke test's front marker.
- **Origins:** props/buildings at bottom centre; characters at the feet between the soles; vehicles at the ground contact centre; weapons at the grip.
- All transforms applied before export (scale 1, rotation 0) – the exporter validates this.

## TD-005 – Naming conventions
| Prefix | Meaning | Example |
|---|---|---|
| `SK_` | skinned/skeletal mesh | `SK_Jason` |
| `SM_` | static mesh | `SM_LA_Streetlight_A` |
| `A_` | animation (action / Godot Animation) | `A_Jason_Run`, `A_Humanoid_Aim_Pistol` |
| `M_` | material | `M_Car_Paint_Red` |
| `T_` | texture (`_D` albedo, `_N` normal, `_ORM` occlusion/roughness/metal) | `T_Brick_A_D.png` |
| `VH_` | vehicle asset root | `VH_Sedan_01` |
| `WPN_` | weapon asset root | `WPN_Pistol_01` |
| `PT_` | pipeline test placeholder (never ships) | `PT_PipelineTest_Crate` |
| `UCX_` + Godot hint | collision proxy | `UCX_SM_Box-colonly` |
- Names: `PascalCase` parts separated by `_`, ASCII only, no spaces. LODs: suffix `_LOD0/_LOD1/_LOD2`.
- Godot import hints in node names: `-colonly` (collision only), `-convcolonly` (convex collision only), `-col` (mesh + collision), `-noimp` (skip).
- Sockets/attachment points are Blender empties named `SOCKET_<Name>` (e.g. `SOCKET_Muzzle`, `SOCKET_Grip`, `SOCKET_RightHand`).
- Godot scripts/scenes: `snake_case.gd`, scenes `PascalCase.tscn`.
- **Addendum 2026-11-22 (director decision): no action/animation name may end in `_Loop` (case-insensitive; also `-Loop`, `_Cycle`, `-Cycle`).** Godot's scene importer treats these as loop hints, strips them from the name and forces looping (verified 4.7.2: `A_Jason_Jump_Loop` → `A_Jason_Jump`). Loop mode comes **only** from the uwp manifest (`animations[].loop`, applied by `uw_post_import.gd`). Enforced by `Tools/uwp` as error `NAME_ACTION_LOOP`. First rename: `A_Jason_Jump_Loop` → `A_Jason_Jump_Air`.

## TD-006 – Asset folder conventions
`Blender/Source/<Category>/<AssetName>/<AssetName>.blend` -> `Assets/<Category>/<AssetName>/<AssetName>.glb` (+ `.manifest.json`).
Categories: `Characters`, `Vehicles`, `Weapons`, `Environment/LA`, `Environment/NY`, `Props`, `Test`.
Textures live next to the .blend in `textures/` and are embedded in the .glb (or exported alongside – documented per asset).
`GodotProject/Assets` is a **symlink to `../Assets`** so Godot sees the exports at `res://Assets/...` without duplicating binaries (verified: Godot 4.7.2 imports through it). Godot writes `.import` sidecars next to the .glb – these ARE committed.

## TD-007 – File ownership
| Path | Owner | Others may |
|---|---|---|
| `Docs/*`, `README.md`, `Config/` | Bot 1 | append to `DEVELOPMENT_LOG.md`, `INTEGRATION_LOG.md`, `BLOCKERS.md`, `ASSET_REGISTRY.md` (own rows), update status of own tasks in `TASK_BOARD.md` |
| `Blender/`, `Tools/`, `Assets/` (incl. `.import`, manifests) | Bot 2 | read; Bot 3 may tune `.import` settings only after a handoff note |
| `GodotProject/` (except the `Assets` symlink), `Source/`, `Tests/` (except pipeline smoke), `Builds/`, `Tools/build/` | Bot 3 | read |
| `Tests/run_pipeline_smoke.sh`, `GodotProject/Tests/smoke_test.gd` | shared: Bot 3 maintains, Bot 2 must keep it passing | – |
| `Tools/blender_export.py` | bootstrap by Bot 1, **handed to Bot 2** | – |

## TD-008 – Git workflow on the shared box
- `main` = integrated, always passes `Tests/run_pipeline_smoke.sh`. `/workspace/UNDERWORLD` is the integration checkout (Bot 1), stays on `main`.
- Each bot works in its **own git worktree** so nobody switches branches under someone else:
  `/workspace/UNDERWORLD-bot2` (branch `bot2/dev`), `/workspace/UNDERWORLD-bot3` (branch `bot3/dev`).
- Merge to `main` by pull request (or Bot 1 fast-forward merge) only after the smoke test passes. Never force-push `main`.
- Git LFS 3.8.1 is installed; run `git lfs install` once per user.

## TD-009 – Performance budgets (initial, revise after first GPU test)
Jason ≤ 40k tris, NPC ≤ 25k, car ≤ 60k (LOD0), pistol ≤ 8k, street-kit modules ≤ 10k each; textures 2048² max (hero), 1024² default; 60 fps target on mid-range GPU.

## TD-010 – Gameplay conventions from T-GP-01 (proposed Bot 3, ACCEPTED by Bot 1, 2026-11-22)
**Status: ACCEPTED (Bot 1).** Points 1, 2 and 4 accepted as proposed; point 3 decided as option (c); point 5 → task T-GP-01b. Recorded by Bot 3 on Bot 1's instruction.
1. **Physics layers** (named in `project.godot`): 1 `World`, 2 `Player`, 3 `Characters` (NPC/enemy bodies), 4 `Vehicles`, 5 `Hitboxes`. Player collides with 1|3|4; camera spring arm with 1|4; aim ray with 1|3|4|5. Bot 2 collision proxies (`-col`/`-colonly`) land on layer 1 by default – no change needed.
2. **Input map source of truth:** `GodotProject/Scripts/tools/setup_input_map.gd` (rewrites only `[input]` + `[layer_names]` in `project.godot`). Actions: `move_*`, `look_*`, `sprint`, `walk`, `crouch`, `jump`, `aim`, `fire`, `reload`, `interact`, `enter_vehicle`, `shoulder_swap`, `pause`.
3. **Gamepad conflict in GDD §5:** "E/A interact" and "Space/A jump" both use gamepad A. Options: (a) A = jump, interact on D-pad Right; (b) context-sensitive A (interact when a prompt is shown, else jump); (c) interact = Y shared with enter vehicle (both are "use"). **Decision: (c)** – gamepad A = jump only; Y = `interact` **and** `enter_vehicle`; keyboard keeps E (interact) / F (vehicle). Implemented in `setup_input_map.gd`, asserted by `test_player_controller.gd`.
4. **Gameplay tests:** `GodotProject/Tests/test_*.gd` (SceneTree scripts, `[GPTEST]` output) run by `Tests/run_gameplay_tests.sh` with `--fixed-fps 60`; `Tests/run_all.sh` = pipeline smoke + gameplay = **the merge gate for `main`** (must print `RUN_ALL: PASS`).
5. **Vault-lite** (T-GP-01 description) split into T-GP-01b (P2, BACKLOG); stairs/step-up into T-GP-01c (P1).

## TD-011 – Player collision shape: cylinder instead of capsule (proposed Bot 3, ACCEPTED by Bot 1, 2026-11-22)
**Status: ACCEPTED (Bot 1, PR #1 review).** Recorded by Bot 3 on Bot 1's instruction.
- **Decision:** the player `CharacterBody3D` uses a `CylinderShape3D` (r 0.35 m, h 1.8 m standing / 1.2 m crouched, origin at the feet). The visual stand-in stays a capsule (`PT_Capsule`), later SK_Jason.
- **Why:** with a capsule the round bottom rests on stair nosings with a ~64° contact normal, which is not a floor contact: re-checked with the final step-up code, a capsule goes airborne 44 frames and "lands" 8 times on the 8-step test flight, 27 airborne frames + 1 landing walking down at sprint, and settles at 0.26 m on a 0.3 m step. The flat cylinder base stays grounded on every tread (0 airborne frames, verified in `test_player_controller.gd`, T-GP-01c).
- **Consequences:** step-up (`step_height` 0.35 m) + floor snap 0.4 m handle stairs and step-downs. Steps > 0.35 m need collision ramps. NPCs (T-AI-01/02) should use the same shape for consistency. If a different physics backend makes cylinders jittery, re-evaluate (tests will catch it).
- **Note:** Bot 2's T-PIPE-01 handoff proposes a "TD-011" for LOD/collision budgets; that proposal needs a new number (suggest TD-012) – Bot 1 to assign.

## TD-013 – NPC AI architecture (proposed Bot 3, ACCEPTED by Bot 1, 2026-11-22, T-AI-01)
- **Decision:** one `NPCController` script for every NPC; the archetype is an `AIProfile` .tres (`Data/AI/`) holding the state-machine transition table (`{state: {event: next}}`, `"*"` = any) + timeouts, speeds, perception, accuracy, cover and flee values. Code implements the fixed state set `NPCController.STATES`; `AIStateMachine.validate()` checks every table in the tests.
- **Perception/noise:** LOS raycasts against World|Vehicles only (character bodies don't block sight); noises are broadcast with `AIPerception.emit_noise` to the group `ai_hearing` (no autoload). Weapons emit a gunshot per shot with `WeaponData.noise_radius`.
- **Navigation:** navmeshes are baked headless from StaticBody colliders in group `navigation_geometry` with cell 0.25 m and agent radius 0.5 / height 2.0 / max climb 0.25 (multiples of the cell size, no precision loss); NPCs need `path_desired_distance` ≥ 0.75 because the baked surface sits ~0.5 m above the floor top.
- **Hitboxes:** `HumanoidHitboxes` (Head/Body/Legs/Arm_L/Arm_R on layer 5) for every humanoid incl. the player; on real skeletons they move to BoneAttachment3D (REQ-AI01-NPC).
- **Number:** TD-012 is left for Bot 2's LOD/collision proposal (see TD-011 note); Bot 1 to renumber if needed.


## TD-014 – Vehicle physics: Godot VehicleBody3D, assembled at runtime from the VH_*.glb (proposed Bot 3, ACCEPTED by Bot 1, 2026-11-22, T-GP-03)
**Status: ACCEPTED (Bot 1, 2026-11-22, PR #9 review).** Next free number after TD-013 (TD-012 stays reserved for Bot 2's LOD/collision proposal).
- **Decision:** cars are Godot's built-in raycast vehicle `VehicleBody3D` + `VehicleWheel3D` (not a custom raycast controller). One script `Scripts/vehicle/vehicle.gd` (`class_name Vehicle`), one `VehicleData` .tres per car (`Data/Vehicles/`, all tuning `[DEFAULT]`), scene = body + script + data (`Scenes/Vehicles/VH_Sedan_01.tscn`).
- **Why:** Bot 2's vehicle pipeline (T-ART-04) already exports a VehicleBody3D-shaped hierarchy (wheel-centre origins, UCX hull clearing the wheel rays, wheel radius/wheelbase/track as glTF extras); the built-in vehicle is deterministic headless at a fixed 60 Hz step (2 identical runs) and gives suspension, slip and rolling friction for free. A custom raycast car stays an option if feel testing on a GPU machine (B-003) shows the built-in one can't be tuned.
- **Runtime assembly (no baked scene):** at `_ready` the .glb is instanced and wired by node name, so a re-export by Bot 2 needs no scene edit: `UCX_*` convex shape → the body's `CollisionShape3D` (imported StaticBody3D removed); one `VehicleWheel3D` per `Wheel_FL/FR/RL/RR` at the asset wheel centre (front = steering, `drive` RWD/FWD/AWD = traction); `Door_*` swing around their node origin (vertical hinge, outward sign from the door's side); `SOCKET_*` looked up by name. Mismatches (missing node, data wheel radius ≠ asset radius) go to `Vehicle.assembly_errors` + a warning, and the tests fail on them.
- **Two Godot 4.7.2 quirks, measured and covered by tests:** (1) static suspension compression is `4.0 / suspension_stiffness` m, not the textbook `g / (4 k)` → wheel attach points are raised by that (`Vehicle.STATIC_SAG_K`) so a parked car stands at its design height (test: body origin on the ground ± 1 cm). (2) `VehicleWheel3D`'s own node position is drawn ~1.5/k m too low, so the asset wheel meshes are NOT parented to it: each physics frame they get the wheel's spin/steer basis and a centre one radius above the ground contact (test: parked wheels within 1 cm of the asset positions).
- **Physics layers:** car on layer 4 `Vehicles`, mask World | Player | Characters | Vehicles.
- **Enter/exit:** `enter_vehicle` (F / gamepad Y, TD-010) within `enter_distance` of an exit socket; driver door opens, player is hidden, input/movement off, **collision layer/mask 0** (hitboxes off) and kept on `SOCKET_Seat_Driver`; chase camera becomes current. Exit only ≤ `exit_max_speed`, at `SOCKET_Exit_Left` if a standing player cylinder fits there, else `SOCKET_Exit_Right`, else `exit_blocked`. The player's collision comes back **two physics frames after** it is placed at the exit socket: GodotPhysics applies a kinematic body's new transform at the next step and sweeps it from the old one (the seat, inside the car), which launched the car at ~100 m/s when restored in the same frame.
- **Driving input:** new actions `vehicle_accelerate` (W / RT), `vehicle_brake` (S / LT, reverses below 1 m/s), `vehicle_handbrake` (Space / RB), steering = `move_left/right`; only read while a player drives (RT/LT stay fire/aim on foot). Tests/AI use `Vehicle.set_controls()`.
- **Consequences:** the sedan needs no PT_ stand-in; enter/exit timing (`enter_time` 0.6 s, `exit_time` 0.5 s) is a placeholder until `A_Humanoid_Car_Enter_L/Exit_L` drive it (Jason swap task). NPCs don't see the player as "in a car" yet (AI targets the hidden player at the seat) – **resolved by TD-015** (T-AI-03).

## TD-015 – Enemies vs. a player who is inside a car (proposed Bot 3, 2026-11-22, T-AI-03)
**Status: ACCEPTED (Bot 1, 2026-11-23, review of PR #17)** – the 25 % driver-window rule stays the M1 default; tune per weapon later.
- **The bug:** `NPCController` aimed at the player's capsule unconditionally. While Jason sat in the sedan the two visibility points were still head/chest height *inside* the bodywork, so gunmen shot through the roof at a body they could not see and the damage landed on the player's `DamageReceiver` instead of the car. Fixed by one module, `Scripts/ai/vehicle_targeting.gd` (`class_name VehicleTargeting`), that every AI rule goes through.
- **R1 – substitution:** a seated target is replaced by its `Vehicle` for perception, aim and cover (`VehicleTargeting.resolve()`), re-evaluated every physics frame, so entering/leaving changes the target class on the next frame. The player node itself is remembered (`NPCController._person`); a gunman who loses the car falls back to the human instead of staring at an empty seat.
- **R2 – car damage:** a hit on the car goes to `Vehicle.health` through `Vehicle.apply_hit_damage(amount, hit_position, source)`; `crashed`/`wrecked` fire exactly as in the existing crash path, so there is one health pool, not two.
- **R3 – the driver channel:** the driver only takes damage through the **driver-side window** (hit within 0.75 m of the seat point at window height) and takes `VehicleData.driver_window_fraction` (default **0.25**) of the hit; the car takes the full amount in every case. Once `Vehicle.health` is 0 the window channel closes (a wreck shields nobody). Every other hit on the car is car-only: **the driver cannot be shot through the bodywork.**
- **R4 – getting out:** leaving the seat restores the person target on the next physics frame; no script re-registration needed.
- **LOS to a car:** the AI's sight ray stops on the target's own bodywork, which made parked cars invisible to every gunman. `NPCController.has_los_to(from, to, target)` treats a ray that ends on the target (or its child) as "seen"; walls and other cars still block.
- **Test coverage:** `Tests/test_ai.gd` "T-AI-03" – real gunman + real sedan, Jason seated through the real `Vehicle.enter()` path: aim points on the car (not the capsule), car loses HP, hidden driver takes nothing, window hit transfers exactly the configured fraction, body hit transfers nothing, wrecked car transfers nothing, getting out re-targets the person. Negative control `UW_AI_SABOTAGE=incar` disables R1 (the pre-fix behaviour) and makes 3 of those checks FAIL.
- **Consequences:** the "NPCs don't see the player as in a car yet" line in TD-014 is now obsolete. `Weapon.trigger()` additionally reports `hit_body`/`hit_position`/`hit_normal` in its shot dictionary; `WeaponData.damage_at(distance)` is the public damage-at-range helper the AI uses for non-hitbox targets.

## TD-016 – Character animation wiring (clips, upper-body layer, bone hitboxes) – T-GP-04
**Status: IMPLEMENTED (recorded by Bot 3, 2026-11-22) · ACCEPTED by Bot 1 2026-11-23.**
- **One clip per event:** `Shoot` on every shot the weapon actually fires (`Weapon.fired`, so the weapon's own fire rate is the limiter), `Reload` on `Weapon.reload_started`, `Death` as the last pose, `Carry_Idle/Carry_Walk` blended in while `CarriedItem` is carried, `Car_Enter_L/Car_Exit_L` on the vehicle sequences. All of them are one-shots on a dedicated `oneshot` node chain (`AnimationNodeOneShot`), never a name-suffixed loop clip (TD-005).
- **The vehicle timing comes from the clip:** `Vehicle.enter_duration()` / `exit_duration()` return the driver's `A_Jason_Car_Enter_L` / `A_Jason_Car_Exit_L` length (both 1.5 s) and fall back to `VehicleData.enter_time`/`exit_time` only when the driver has no character model. `VehicleData` values stay as the documented fallbacks; the 0.6/0.5 s constants no longer drive gameplay. Tests must wait for these functions, not for a literal second.
- **Upper-body aim layer = `SkeletonModifier3D`, not an `AnimationTree` filter.** `AimSpineModifier` sits on the Skeleton3D (the only parent type Godot accepts for a modifier) and adds pitch/yaw to `Spine`/`Chest`/`UpperChest` *after* the tree has posed the skeleton; the legs (and the hips) are simply not in its chain, which is the blend mask from the spine up. Weight ramps with the aim state, pitch comes from the camera, softened to 75 %.
  - **Why not a tree filter:** filters are `NodePath` lists; on every re-export the path list would have to be maintained by hand and would silently target nothing. The modifier also carries the semantic ("bend the spine chain, share the rotation") that a filter cannot express.
  - **Godot quirk, measured:** after the modifiers have run, `Skeleton3D` *restores* the animated bone poses (it only keeps the modified pose for the skin). `get_bone_pose_rotation()` therefore shows the unmodified pose - the layer's effect is visible on the skin and on `BoneAttachment3D` children. The tests measure there.
- **Hitboxes are bone-bound:** `HumanoidHitboxes` builds 7 zones (head, chest, hips, 2 upper arms, 2 upper legs) as `BoneAttachment3D` + `Hitbox` on the standard humanoid skeleton, and falls back to the old rest offsets for models without one (`mode == "bone" | "rest"`). Head keeps the headshot multiplier (`WeaponData.zone_multiplier(HEAD)`), limbs ×0.75.
- **Negative control `UW_ANIM_SABOTAGE=1`:** no aim modifier, hitboxes pinned to the Hips bone, one-shot slots mapped to idle → 9 checks FAIL.

## TD-017 – HUD is a pure listener, bound deferred – T-UI-01
**Status: IMPLEMENTED (2026-11-22) · ACCEPTED by Bot 1 2026-11-23.**
- **No polling, no timers:** every HUD element is a signal sink (`health_changed`, `ammo_changed`, `reload_started/finished`, `objective_text_changed`, `subtitle`, `mission_completed`, `mission_failed`). The only per-frame work is projecting the GPS marker and sizing the crosshair from the weapon's bloom.
- **Binding must be deferred.** `HUD` is the first node of `LA_CallowayAve.tscn`, so during its `_ready()` the `MissionManager` has not joined the `mission_manager` group yet and every later connection would silently go to nothing (that is what the first test run showed: 0 connections, empty objective label). `_bind.call_deferred()` after `_build()` fixes the order; the tests wait one **idle** frame (`process_frame`) because a headless `SceneTree` does not flush the message queue on physics frames alone.
- **Camera path:** the chase camera hangs at `CameraRig/Pitch/SpringArm3D/Camera3D`; the HUD resolves it from there (and still honours an explicit `camera_path`).
- **Objective text** is mirrored into `objective_name` so the UI state can be asserted without parsing the label. The PASSED card (`MISSION PASSED` + `+$2500` from `MissionData.reward_cash`) never overwrites the objective text.
- **Marker:** projects the current objective's `marker_path`/`target_path`; hidden when the target is behind the camera (no edge clamping - M01 has no off-screen arrow).
- **Tests:** `Tests/test_hud.gd` against the real level (40 checks): health from real damage, ammo from a real shot + reload, every objective text, the intro subtitle lines, projected marker position (±2 px), PASSED card with $2.500, fail reason. **Negative control `UW_HUD_SABOTAGE=1`** freezes the ammo counter and the objective label → 3 checks FAIL.

## TD-018 – Greybox readability in the generator (T-LVL-01a)
**Status: IMPLEMENTED (2026-11-22) · ACCEPTED by Bot 1 2026-11-23.**
- **Everything happens in `Scripts/tools/build_level_calloway.gd`**, the scene is regenerated. Nothing is hand-edited in the `.tscn`.
- **Found bugs while doing it** (all were silently shipping):
  1. `_building()` returned the kit piece, not the block → the piece was re-parented and **every building was missing from the saved scene** (Godot: "Can't add child ... already has a parent"). The level has been a street without houses.
  2. The kit materials were never touched: `fallback_mat` was only used for the greybox, so road (near-black asphalt texture), sidewalk (light concrete texture) and background were the same grey in the capture — and the asphalt/concrete TEXTURES are `baseColorTexture` only, so the albedo said nothing. `_kit_piece()` now takes `paint = [[material-name-substring, material], ...]`.
  3. Per-surface overrides inside an instanced sub-scene are **not serialised** by `PackedScene` (only the instance root is). The painted surfaces are therefore copied out as level-owned `MeshInstance3D` nodes (`Road_Straight_01_SM_LA_Road_Straight`, …) and the kit instance is hidden — it keeps its exported UCX hull, which is what physics and the navmesh parse.
  4. Engine fallback names (`@Node3D@12`, `@StaticBody3D@3`): fixed at the source (speaking `piece_NN` names, `_name_children()` safety net, named Ground collision shape). The shipped scene contains **0** `@` names.
  5. The navmesh was never baked: the empty `NavigationRegion3D` shipped, `map_get_path()` returned nothing. The generator now bakes it (`NavigationServer3D.parse_source_geometry_data` + `bake_from_source_geometry_data`) **after one idle/physics frame** — the parser reads global transforms, so baking right after `add_child()` yields 0 polygons. Result: 428 polygons covering road **and** sidewalk; the old flat `NavFloor` box (which buried the 0.16 m sidewalk in the road) is gone.
  6. The civilian route crossed the roadway at z = 40, and a pedestrian is a solid 0.56 m obstacle: it stopped the player's sedan dead at z ≈ 37 with no feedback (the M01 drive test went from 26 s to a stall). The route stays on the outer west sidewalk now; civilians also spawn 1.4 m off the kerb line.
- **Materials:** asphalt `0.15` luminance, sidewalk `0.60`, kerb line `0.78` (bright edge strips along every sidewalk) — a 0.45 luminance step where the first capture had 0.00.
- **Tests:** `Tests/test_level.gd` (23 checks): no `@` names, no unused `ext_resource`, building/garage/navmesh really in the file, luminance differences, navmesh reachability probes on road + sidewalk + both closing segments, and a walk from one end of the block to the other with real movement input (44 waypoints). **`UW_LEVEL_SABOTAGE=1`** makes the contrast audit lie (0.02) → FAIL.
- **Honest limit:** this is still a blockout. The fix makes road/kerb/sidewalk distinguishable and the block walkable/drivable; it does not add art. In-engine Phase-8 captures are **not possible on this box** (no X server/Xvfb, no GPU); the report states that instead of faking a screenshot.

## TD-019 – Linux export (T-BUILD-01)
**Status: IMPLEMENTED (2026-11-22) · ACCEPTED by Bot 1 2026-11-23.**
- **Preset** `GodotProject/export_presets.cfg` (platform `Linux`, x86_64, PCK beside the binary, text→binary), **script** `Tools/build/build_linux.sh` → `Builds/linux/Underworld.x86_64`; `Builds/` stays gitignored, no binary is ever committed.
- **Excluded from the export:** `Tests/*` and `Scripts/import/*` (the import post-processors are editor-only). Verified by parsing the PCK directory instead of trusting the log: 657 files, 0 hits for either prefix.
- **Export templates are version-locked** to the engine build. The official `.tpz` (~1 GB) is unreachable from this sandbox, so the template was **compiled from the same `4.7.2-stable` source tree** and installed as `~/.local/share/godot/export_templates/4.7.2.stable/linux_release.x86_64` (47 min, 2 vCPU). `Docs/BUILD.md` has the exact scons line.
- **The template has no renderer** (`vulkan=no opengl3=no`, like the sandboxed editor). It boots `Main.tscn` from the PCK, runs the scene tree and exits cleanly — that is the acceptance criterion — but it cannot present a frame. **A desktop-playable build therefore still requires a Forward+/Vulkan template**, built or downloaded on a machine that has the Vulkan loader.
- **Negative control:** `UW_BUILD_SABOTAGE=1` plants an `ERROR:` line in the smoke log; the script must fail with exit 6 (checked).

### TD-018 addendum (2026-11-22, second pass) – a bug the luminance test could not see
The painted surface copies from the first pass were saved **at the origin**, so all 26 road pieces
and every kerb sat stacked in one place while `test_level.gd` stayed green (it only looked at the
material, never at the transform). Found by `Tests/tools/capture_level_plan.gd`, a headless plan
view drawn from the scene's real AABBs.
- Why: a `--script` `SceneTree` runs `_initialize()` **before** `SceneTree::initialize()` sets the
  tree, so `root.add_child(level)` does not make the level "inside tree"; every `global_transform`
  still reads identity, and setting one on a node outside the tree silently writes the identity.
- Fix: `_own_painted_meshes()` composes `inst.transform * (chain of `.transform` from the instance
  down to the mesh)`. **Never use `global_transform` in this generator** – the same trap applies to
  every other piece of geometry it places.
- Regression guard: `test_level.gd` now asserts 118 painted copies, **0 of them at the origin**, and
  the first road segment at (-24, 0, -79) – read before `free()`, because a freed Object compares
  equal to `null` and returns zero vectors (a second silent trap that made two draft assertions
  always pass/fail for the wrong reason).

## TD-020 – Shipping entry scene and debug-only sabotage switches (Bot 1, 2026-11-23, review of PR #17)
**Status: ACCEPTED.**
- `application/run/main_scene` = `res://Scenes/Game_M01.tscn` (`Scripts/game/game_boot.gd`, `class_name GameBoot`). It instances `LA_CallowayAve.tscn`, waits 3 physics frames and calls `MissionManager.start()`; it prints `UNDERWORLD: GameBoot -> M01 Dead Drop`, which `Tools/build/build_linux.sh` now requires in the smoke log (exit 8 otherwise). Before, the export booted the pipeline smoke scene (PT crate) and nothing outside the tests started the mission.
- `Scenes/Main.tscn` stays the pipeline smoke scene (loaded by path in `smoke_test.gd` and `test_player_controller.gd`).
- Every `UW_*_SABOTAGE` switch is only honoured when `OS.is_debug_build()` – a release export can never be sabotaged through the environment. Tests run the editor binary (debug), so all negative controls still bite.
- Test: `Tests/test_boot.gd` (7 checks) instances whatever `main_scene` points at; `UW_BOOT_SABOTAGE=1` skips `start()` → 2 FAIL.
- When a front-end/main menu exists (M7), it replaces `Game_M01.tscn` as `main_scene`; keep `test_boot.gd` pointing at the real entry.

## TD-023 – Input-only playthrough as a merge gate; deterministic replays (Claude Code, 2026-11-23, T-BUILD-02)
*(Numbered TD-021 in PR #21; renumbered in T-PIPE-06 because the master prompt §5.4 reserves TD-021 for the hybrid pipeline.)*
**Status: PROPOSED** (Bot 1 / owner to accept).
- Every earlier M01 test drove the mission through APIs (`try_interact`, `load_into`, `debug_complete_current`, teleports). They proved the logic, not that a person can play it. `GodotProject/Tests/test_playthrough.gd` boots the shipping entry scene and `Tests/tools/m01_autopilot.gd` plays M01 using **only input actions and camera turns** (it reads the world, it never calls a state-changing game API). Its runs found 20 blockers (bug list in `Docs/Reports/BERICHT_T-BUILD-02.md`).
- **Deterministic replay:** `UW_RNG_SEED=<n>` seeds every NPC/weapon RNG without an explicit seed from `seed + hash(node path)` (`Weapon.replay_seed()`, debug builds only). The test pins seed 2.
- **QA cheat, stated openly:** the gate runs with the player invulnerable – it is a FLOW gate. Every gunman is still killed through aim + fire inputs (≥ 20 hits asserted). Balance is measured separately (`UW_PLAYTHROUGH_MORTAL=1`, several seeds) and reported, never gated by this test.
- Negative controls: `UW_PLAYTHROUGH_SABOTAGE=1` (interact input ignored) → stalls at objective 5; `=2` (package not loaded on boarding) → objective 6; `=3` (released waves not briefed) → objective 4. `UW_MISSION_SABOTAGE=4` (enemies revived in place) → `test_mission` FAIL. `UW_AI_SABOTAGE=nostep` (no NPC step-up) → `test_level` FAIL.
- Movie Maker recording of the same replay in Forward Plus: `Tests/tools/record_m01_playthrough.gd` via `Tools/godot_phase8_capture.sh --renderer fwdplus --movie ...`.

## TD-022 – Difficulty layer: AI damage to the player (Claude Code, 2026-11-23, T-BUILD-02)
**Status: PROPOSED – value unchanged (1.0), owner decides.**
- `Scripts/game/difficulty.gd` (`Difficulty`) + `Data/Game/Difficulty_Normal.tres`: `ai_damage_to_player` multiplies damage an `NPCController` deals to the player (`DamageReceiver.scale_npc_damage`, set on `Player/Health`). Weapon data stays physical (a pistol does 25 to anyone). `UW_AI_DAMAGE_SCALE` overrides it in debug builds for balancing runs.
- Measured with the mortal autopilot over seeds 1–3 (15 min cap each, before the later bot-tactics fixes, so these are upper bounds of difficulty): scale 1.0 → 8–14 deaths and no completion; scale 0.5 → 5–6 deaths. The bot is weaker than a skilled human (no strafing, no headshot preference), so these numbers do **not** settle the value.
- Recommendation: decide after a human GPU playtest of M01 (T-BUILD-02 GPU part). Industry reference for a first combat mission is clearly below raw weapon damage; 0.5 is the candidate to test first.

## TD-021 – Hybrid asset pipeline: hand-authored sources, uwp as the mandatory gate (Claude Code, 2026-11-23, T-PIPE-06)
**Status: PROPOSED** (Bot 1 / owner to accept). Master prompt §5.2–§5.4, audit `Docs/Reports/AUDIT_T-PIPE-06_Pipeline.md`.
- **Hero assets are authored**, not generated: sculpt → retopo → bake → painted PBR, real hair cards, simulated or sculpted cloth, mocap-based animation. Sources live as `.blend` under `Art/Source/<Asset>/` (LFS, budget §9.4). Generators (`Tools/uwp build-*`) stay for blockouts, modular kits, variants and test fixtures.
- **`Tools/uwp` is the mandatory route for every asset**: `validate → export → Godot import test → review-sheet`. An asset may only be marked PRODUCTION-READY in `ASSET_REGISTRY.md` after `uwp export --profile gate` PASS (new release gate, T-PIPE-06) **and** the art review ≥ 4 (QUALITY_GATE). The dev profile stays permissive so WIP can be exported and played.
- Release gate = strict (warnings are errors) + LODs required (≥ `lod_min_triangles`) + collision required (non-characters) + TD-012 LOD/collision budgets + zero layered-clothing clipping. Values in `Config/asset_budgets.json` (`gate_profile`, `lod_triangle_fraction_max`, `collision_budget`).
- Consequence today: 8/17 sources pass the technical gate (all kit pieces, crate, pistol); all 7 characters and the sedan fail it (audit table). Technical PASS is **not** production-ready - every asset is still REJECT in art review.

## TD-012 – LOD, collision and material budgets → applied (Claude Code, 2026-11-23, T-PIPE-05)
**Status: APPLIED, acceptance by Bot 1.** Values now live in `Config/asset_budgets.json`: `lod_triangle_fraction_max` (LOD1 50 %, LOD2 20 %, LOD3 8 % of the category LOD0 budget → characters 40k/20k/8k as in master prompt §5.5), `collision_budget` (convex ≤ 64 vertices - the generator now really meets it, it produced 65 before -, trimesh ≤ 5,000 tris for Environment, 1,500 for Props), `max_materials` unchanged. Checked after generation as `LOD_BUDGET` / `COLLISION_BUDGET` (warning in dev, error in the gate).
## TD-024 – Global illumination and the single look source (Claude Code, 2026-11-23, T-LOOK-01)
**Status: PROPOSED** (owner sign-off). Evidence: `Docs/Reports/BERICHT_T-LOOK-01.md`.
- **One look source:** `Scripts/game/sun_preset.gd` (key light per preset) + `Assets/Environments/ENV_LA_<Preset>.tres` are used by BOTH the look-dev scene and the level generator. No inline environments in generators.
- **GI now:** sky ambient (colour + sky contribution) + SSAO + reflection probes for exteriors; **LightmapGI** for interiors (garage, warehouse) when they get art. **No SDFGI by default:** with the current presets it collapsed the measured fill to near black (9/4/10) and its cost/convergence cannot be measured without a GPU (B-003). Re-evaluate SDFGI on a GPU for the open world with time of day (M4).
- **Calibration targets (proposed):** lit 18 % card sRGB 130–160 by day, 90 % white ≤ 250, day key:fill 4:1–9:1 (linear), cool fill (B ≥ R). Measured by `Tests/tools/capture_lookdev.gd` → `lookdev_metrics.json`.

## TD-025 – Combat database and content catalogue as the single data source (Claude Code, 2026-11-23, T-DATA-01)
**Status: PROPOSED.** Evidence: `Docs/Reports/BERICHT_T-DATA-01.md`.
- **Combat numbers live in one file:** `GodotProject/Data/Content/combat.json` (in `res://` because the game reads it at runtime). It holds weapons, armor, NPC archetypes (civilian, enemy_light/medium/heavy, boss, police_patrol, fbi_tactical, ally) and faction rosters. `Scripts/game/combat_db.gd` (`CombatDB`) builds `WeaponData`, `AIProfile` and armor from it; `CombatDB.apply(npc, archetype)` turns any `NPCController` into an archetype. Hand-made `.tres` files may only mirror the JSON; `test_combat_db.gd` fails if the shipped pistol disagrees.
- **Armor model:** a hit in a covered zone (0 BODY vest, 1 HEAD helmet; limbs never) is reduced by `absorb × (1 − armor_penetration)` until the piece's points are used up; `reset()` restores armor. Balance is expressed as pistol body hits to kill per tier (`design_targets`), simulated with the real `DamageReceiver` and asserted in the gate.
- **Asset list lives in one file:** `Config/Content/catalog.json` lists every chapter 1+2 asset (built and planned) with milestone, generator, source and export path. `Tools/uwp catalog check` (merge gate, via the uwp tool tests) cross-checks catalogue ↔ combat database ↔ `Assets/`: nothing ships uncatalogued, nothing claims a file that is missing, nothing is PRODUCTION-READY without a review record. `catalog build` runs generator + exporter per entry; `catalog status` writes `Docs/Reports/CATALOG_STATUS.md` (our production tracking instead of ShotGrid).

## TD-026 – Generated prop kit: shared CC0 material library, world-space texel density, lightmap UVs, label atlases (Claude Code, 2026-11-23, T-PROP-01)
**Status: PROPOSED.** Evidence: `Docs/Reports/BERICHT_T-PROP-01.md`.
- **Generator, not hand edits:** street furniture, items and armor come from `Tools/uwp build-props` (`Tools/underworld_pipeline/props/`: `kit.py` primitives + `recipes.py`, one function per asset, real-world sizes, front −Y per TD-004). A changed recipe re-builds the `.blend` source; `uwp export --profile gate` is mandatory.
- **One material library** (`kit.MATERIALS`): CC0 Poly Haven sets at 512 px with tint, metallic and roughness bias, plus flat "painted" variants that borrow a set's normal and roughness breakup. All props share it, so the street reads as one place. A missing texture set is a **build error**, never a silent grey material.
- **UV policy:** UV0 = world-space box projection (1 UV unit = the material's `tile_m`), so texel density is constant across assets (256–512 px/m, budget ≥ 128). UV0 tiles on purpose (`uw_allow_uv_overlap`). **UV1 = unique lightmap layout** (Godot UV2 for LightmapGI, TD-024).
- **Signage** (invented names only) is rasterised into **one label atlas per asset** (power-of-two, a single material), with text-correct orientation on every face.
- **Collision:** authored convex boxes (`UCX_*-convcolonly`) per asset; walkable tiles use one flat `-colonly` slab with its top at the asphalt height (B-PT-01 rule). LOD1/LOD2 come from the exporter.
- **Hero quality is not claimed:** this is a production-quality blockout+ kit (gate-clean, textured, lit). Hero props (sculpt/bake detail, decals, wear masks) follow TD-021.

## TD-027 – Building grammar for city blocks (Claude Code, 2026-11-23, T-BLDG-01)
**Status: PROPOSED.** Evidence: `Docs/Reports/BERICHT_T-BLDG-01.md`.
- **`Tools/uwp build-buildings`** (`props/buildings.py`) builds buildings from rules instead of hand-placed boxes:
  - footprint × floors × bays
  - walls with real openings and reveals, plus set-back glass, door and roll-up fills, sills and mullions
  - string courses and cornices
  - roofs: flat with parapet, hip with clay tiles, or barrel vault
  - extras: awnings, fire escapes, galleries, railings, signs from the label atlas, rooftop units
- Same material library and UV policy as TD-026.
- **≤ 8 materials per building:** the gate's `MATERIAL_COUNT` is an error in `--profile gate`, so draw calls are bounded.
- **Closed shells, no interiors:** glass is dark, and walls have no back faces, which roughly halves the triangles. Enterable interiors (garage, warehouse M01, safehouses) are separate interior kits with LightmapGI (TD-024).
- **Collision:** one convex box per volume, plus canopies, docks and posts.
- A new building type is a new rule set of ~30–60 lines, not a modelling session. Bespoke hero facades (landmarks) stay hand-authored (TD-021).

## TD-028 – Weapon grammar and gameplay-coupled weapon animation (Claude Code, 2026-11-23, T-WPN-01)
**Status: PROPOSED.** Evidence: `Docs/Reports/BERICHT_T-WPN-01.md`.
- **`Tools/uwp build-weapons`** (`props/weapons.py`) builds every `combat.json` weapon as a multi-part asset with the REQ-GP02 contract:
  - grip origin, barrel along +Z
  - parts Frame, Slide, Magazine, Barrel, Trigger, Hammer
  - SOCKET_Grip, SOCKET_Muzzle and SOCKET_Eject
  - a rigid rig with A_<id>_Fire, A_<id>_Reload and A_<id>_Empty
- **Coupling:** the generator reads the Reload clip length from `combat.json` `reload_time`. `test_combat_db.gd` fails if clip and data drift apart (tolerance 1 frame).
- **Linking:** `combat.json` `weapons.<id>.scene` points at the asset, and `CombatDB.weapon()` loads it.

## TD-029 – Vehicle body profiles on the sedan contract (Claude Code, 2026-11-24, T-VEH-01)
**Status: PROPOSED.** Evidence: `Docs/Reports/BERICHT_T-VEH-01.md`.
- **`Tools/uwp build-vehicles`** (`vehicles/profiles.py`): cars are profiles (dimensions, stations, greenhouse, doors, extras, livery) on the VH_Sedan_01 contract. A new car is a profile, not a modelling session.
- **Collision = hull only:** the source boxes are removed after `convex_hull`, so the release gate passes. VH_Sedan_01 keeps its old hull until it is re-gated together with its `test_vehicle.gd` calibration.
- **Rear doors are optional** in `vehicle.gd` (coupes).
- **Acceptance:** `test_vehicle_fleet.gd` assembles every profile car in the real Vehicle and checks parking and driving.

## TD-030 – Effects as generated particle scenes, spawned by gameplay (Claude Code, 2026-11-24, T-FX-01)
**Status: PROPOSED.** Evidence: `Docs/Reports/BERICHT_T-FX-01.md`.
- **`Tools/uwp build-fx`** (`Scripts/tools/build_fx.gd`, a data table) writes `Scenes/FX/FX_*.tscn`:
  - GPUParticles3D layers with procedural textures, so no LFS binaries.
  - An optional OmniLight flash.
  - Root `FXEffect`: one-shots free themselves after `lifetime`; loops stay.
- **Spawning:** gameplay spawns effects through `FXEffect.spawn(id, parent, xform)`. Impact choice: `FXEffect.impact_id_for(collider)` (Hitbox → blood, vehicles/`surface_metal` → metal, `surface_glass`, `surface_wood`, default concrete). Level geometry declares its surface by node group.
- **Capture:** effect shots run with `godot_phase8_capture.sh --fixed-fps 30`.

## TD-031 – Vehicle interiors are built against the sit contract (Claude Code, 2026-11-24, T-VEH-02)
- **Contract:** the seat sockets are the H-points of the shared sit clips (`animations.py` `SIT_*`: soles −0.22 m, wrists 0.36 m ahead / 0.34 m up, crown +0.83 m). `vehicles/interior.py` builds seats, dash, wheel, console and floor around those numbers.
- **Fit check:** `check_fit()` stops the build when a cabin cannot hold the pose (head through the roof, soles under the floor, wheel through the windscreen). The profile must change, not the character. Example: the muscle coupe got a roof +4 cm, sills −6 cm and the seat 6 cm back.
- **Body:** the loft no longer closes over the cabin (no lid at belt height). Paint is double-sided so the shell's inside reads as painted metal. Glass is alpha-blended (0.34), double-sided, with clear coat.
- **Budget:** `max_materials.Vehicles` goes from 12 to 14 for the one extra interior fabric material (police: 13).
- **Open:** door cards are still paint on the inside, the wheel does not turn with steering, there are no instruments or decals, and enter/exit are not door-aligned.

## TD-032 – AgX, chapter grades as generated LUTs, name-based material pass (Claude Code, 2026-11-24, T-LOOK-02)
- **Tonemapper:** AgX for every look preset. Exposure is recalibrated to the TD-024 card targets (`capture_lookdev.gd`, now measured with the grade on). SSIL is on next to SSAO. SDFGI stays off (TD-024).
- **Grades:** `Grading` builds a 17³ LUT per chapter in code: LA "golden", NY "steel" (saturated accents kept). It is applied at runtime (`SunPreset.graded_environment`, `GradedWorld`), so no LUT is ever saved into a `.tres` or `.tscn`. Level generators set `GradedWorld.suspended` while saving.
- **Material pass:** imported materials are upgraded by role suffix (TD-005 names) where glTF cannot carry the look:
  - paint → clear coat
  - skin → SSS skin mode + rim
  - eyes → clear coat
  - hair → anisotropy
  - cloth → sheen

  It is applied wherever a model is instanced (`Vehicle._assemble`, `CharacterVisual.set_model`). Weather goes through `set_wetness()`.
- **Why runtime and not the import script:** `uw_lod_post_import.gd` must stay byte-identical in two places and re-import is slow. The rules are tested in the gate (`test_look.gd`) with a sabotage switch.

## TD-033 – Generated decal layer + textured streets (Claude Code, 2026-11-24, T-DECAL-01)
- **Decals** are generated (`Tools/uwp build-decals`, numpy + Pillow, seeded per id). Each one gets a Godot `Decal` scene with shallow projection: ground 0.12 m, walls 0.3 m.
- **Placement** in levels is generated too (`build_decals_calloway.gd`, ray-based). It is saved as its own scene that the level instances, so regenerating the decals never touches the level file.
- **Streets** use the kit's PBR maps (asphalt 2.5× finer tiling) instead of flat override colours. Kit scans can be calibrated to a target mean (`_ph_mat(mean_srgb=...)`). `LevelAudit` compares effective albedo (colour × texture mean).
- **Golden hour** for M01: sun at 18°, ambient 3.2 (the 12° sun put the whole street canyon in deep shade). The TD-024 card targets still hold.
- **Addendum T-NY-01 (TD-027):** assets that reach below grade (stairwells) keep their origin at grade; the prop kit writes `uw_below_grade_m` and the validator accepts exactly that depth. Without it `ORIGIN_GROUND` stays an error.

## TD-034 – Procedural audio, data-driven AudioDirector, Ogg rendered not committed (Claude Code, 2026-11-26, T-AUD-01) – ACCEPTED with change (Ogg committed via LFS, see addendum)
- **Source:** every sound is synthesised by `Tools/underworld_pipeline/audio/` (seeded per event + variation, deterministic). No third-party samples, so nothing to license; recordings can replace single events later without code changes (same event id, same table).
- **Format:** Ogg Vorbis 48 kHz; mono for positional one-shots/loops, stereo for beds, music, UI and gunshot tails. Decoded peak <= -0.8 dBFS (verified after encoding).
- **Runtime:** `audio.json` = events (files, bus, loop, positional, volume, pitch jitter, unit size, max distance) + bindings (weapon id / FX scene / surface group / vehicle id / mission signal -> event). The `Audio` autoload (`AudioDirector`) connects to existing gameplay signals through `SceneTree.node_added`; gameplay scripts know nothing about audio.
- **Headless:** under `--headless` no AudioServer playback is started (`output = false`). A playback still queued at quit keeps its stream past `ResourceCache::clear`, which gave "resources still in use at exit" and red gameplay tests. Tests therefore verify resolution, loading, timing and voice allocation, not audible output.
- **Gunshots:** close layer (short) + separate tail event with a large unit size, so the far field is the reverb tail, not a quieter close shot.
- **Engines:** 3 loops per engine set rendered at fixed RPM; pitch = current RPM / layer RPM, gains crossfade, throttle adds load. `Vehicle.engine_pitch` stays the RPM source.
- **Git:** `*.ogg` is LFS-tracked; the authoring sandbox has no git-lfs, so `Assets/Audio/**/*.ogg` is ignored and CI renders the library before `run_all.sh` (`UW_AUDIO_REQUIRE_FILES=1`). An LFS-capable box can commit them (remove the 2 ignore lines; sha256 per file in the local manifest).
- **Addendum (Bot 1 review of #43, 2026-11-28) – ACCEPTED with change:** the 323 Ogg files + `Assets/Audio/audio.manifest.json` are **committed via Git LFS** (~10 MB) so every checkout and export has sound; the `.gitignore` lines are gone. CI still re-renders the library before the gate (harmless: the gate snapshots the tree after that step); switching that step to "render only missing files" needs a token with `workflow` scope (open follow-up, T-QA-01). Samples are deterministic, encoded bytes are **not** (Vorbis stream serial changes per encode), so "bit-reproducible" applies to the PCM, and a re-render should only be committed when sounds actually changed.

## TD-035 – Checkpoint saves: one JSON slot, checksummed, written by the mission (Bot 3, 2026-11-28, T-SAVE-01) – ACCEPTED (Bot 1, review of #44, 2026-11-28)
- **What is saved:** the checkpoint snapshot MissionManager already keeps for fail restarts (mission id, checkpoint index, player position, car transform + health, package state + position, paths of the gunmen dead at the checkpoint, elapsed time). No scene serialisation: the level is rebuilt from its .tscn and the snapshot is applied on top, through the same code path as a fail restart.
- **Where / when:** `user://saves/<slot>.json`; `GameBoot` uses slot `autosave`. Written at every checkpoint objective, deleted on MISSION PASSED. Tests load the level without a slot (memory only) or use `UW_SAVE_DIR` (debug builds only, TD-020).
- **Format:** `{"format":"UW_SAVE","version":1,"checksum":sha256(payload),"payload":"<json>"}`. The payload stays a string so the checksum covers exactly the written bytes. Wrong format/version, broken JSON or a checksum mismatch -> the save is ignored and M01 starts fresh (never a half-loaded state). `resume_from_save()` validates mission id, index (must be a checkpoint objective) and package state before touching the level.
- **Atomic:** write `<slot>.json.tmp`, then rename over the old file.
- **Later (M7):** slots + menu replace the single autosave; a version bump needs a migration step in `SaveGame.read()`.

## TD-036 – Weapon rig: optional `Barrel` bone; weapon textures exported at 1024² (Owner via Bot 1, 2026-11-28, T-ART-05) – ACCEPTED
- **Barrel bone (additive):** the weapon rig contract (TD-028 / `PIPELINE_WEAPONS.md`) gains an **optional** `Barrel` bone so a tilting-barrel pistol can drop/unlock while the slide is back (`A_WPN_*_Fire` / `_Empty`). Existing bones, sockets, node names (`Slide`, `Magazine`, `Trigger`, …) and clip names stay unchanged; weapons without a barrel bone remain valid. The validator may accept the bone but must not require it. `test_weapon.gd`, `test_combat_db.gd` and the uwp weapon tests must stay green with and without it.
- **Texture size:** weapons export their maps at **1024²** (REQ-GP02 default; `texture_size` in the spec). The 2048² bake/sources are kept inside the `.blend` for later hero/close-up use; the shipped glb uses the 1024² export (WPN_Pistol_01 v1 shipped 2048², 5.38 MB – to be re-exported in v2).
## TD-037 – Terrain tiles: generated heightfield, splat map, runtime heightfield collision (Claude Code, 2026-11-24, T-TERR-01)
- **Tiles:** terrain tiles are `TR_*` Environment assets built by `uwp build-terrain`.
- **Data next to the .glb:** a splat map and a 16-bit height map ship with each tile. Vertex colours are not used, because the glTF exporter writes a white COLOR_0 for colours no material uses.
- **Rendering:** `terrain_splat.gdshader`, applied by MaterialPass.
- **Collision:** a `HeightMapShape3D` built by `TerrainTile.setup()`, exact and cheap. The authored trimesh is only a coarse fallback inside the collision budget.
- **LOD distances:** an object may override them with `uw_lod_distances_m`; terrain is seen from kilometres away.

## TD-038 – Open world: generated street grid, 4 x 4 streamed cells, systems on the WorldRoot (Claude Code, 2026-11-30, T-OW-01) – PROPOSED
- **Layout:** `Scripts/world/world_layout.gd` is the single source of the district geometry.
  - 9 × 9 roads, 84 m pitch (LA kit: 14 m intersection + 5 × 14 m road pieces), 8 × 8 blocks.
  - Zones: Crestmont (north), East Hollow (centre), Downtown (east), Harbor (south).
  - Right-hand lanes at ±2.0 m, so kerb-side parking stays clear.
  - Four-way signal cycle: 11 s green + 2 s amber per axis.
  - The seeded builder `Scripts/tools/build_world_la.gd` writes three things:
    - 16 cell scenes `Scenes/World/LA/Cell_x_z.tscn`, each 168 m, with streets, buildings, props, parking spots, kerb/ground collision and a baked navmesh;
    - `Data/World/LA_EastHollow.json` (buildings, parking, anchors, side jobs) for runtime systems;
    - the root `Scenes/World/LA_World.tscn`.
- **Streets as data:** street pieces are MultiMeshes rebuilt at load from saved transforms (`street_batch.gd`). A headless build cannot author MultiMesh buffers: the saved instances came out empty and broke threaded loading.
- **Streaming:** `WorldStreamer` keeps the 3 × 3 cells around the player and loads new ones with `ResourceLoader.load_threaded_request`, instantiating at most one cell per frame. Cells beyond Chebyshev 2 are unloaded.
- **Parked cars:** spawned as real `Vehicle`s per cell, with the catalogue body and its wheel radius, as in the fleet test. They unload with the cell unless the player uses them.
- **Systems:** these are children of `WorldRoot` and reach each other through it:
  - `TrafficSystem` (real vehicle physics, lane follower, signals, forward ray fan);
  - `PedestrianSystem` (T-AI-02 civilian brain on the cell navmesh, sidewalk loops);
  - `WantedSystem` (0–5 stars; cruisers route over the grid; officers dismount);
  - `SideJobManager`, `BarkSystem`, `WorldHUD` (minimap, cash, stars) and `PauseMenu`.
  - Cash and side-job completion live in the save slot `world_la` (SaveGame, TD-035).
- **Main scene:** stays `Game_M01.tscn` (TD-020) until the owner / Bot 1 agree. The proposal is to make `Scenes/UI/MainMenu.tscn` the main scene (Story / Free Roam / Continue / Settings / Quit) and point the export boot test at the menu.
- **Limits, honestly:**
  - Kit buildings repeat; per-instance wall/accent tints only soften this.
  - No interiors, no LOD/HLOD beyond the asset LODs, no occlusion culling.
  - Traffic does not change lanes and does not react to sirens.
  - Police cannot shoot from cars.
- **Addendum 2026-11-30 (T-OW-03):**
  - **Mehrere Städte auf demselben Raster:** `WorldLayout.city` ("LA"/"NY") wählt Datenpfad, Zellordner und Zonen. `WorldRoot.city` setzt den Wert, bevor ein System liest. Der Builder baut die Stadt mit `UW_WORLD_CITY`.
  - **Streaming:** Kit-Szenen bleiben für die Lebensdauer der Welt im Cache, und es ist immer nur eine Zelle im Ladevorgang. Zwei parallele Thread-Ladevorgänge derselben `.glb` schlugen mit „Parse Error: Failed“ fehl.
  - **Kapitelwechsel:** Eine Story-Mission mit `next_scene` lädt nach dem Abschluss die nächste Welt (M05 → `NY_World.tscn`).

## TD-039 – Persist graphics quality across lighting changes (T-LOOK-05, 2026-12-15) – PROPOSED

Keep the existing three choices. Low disables MSAA, TAA and SSR. Medium uses 2× MSAA. High uses 4× MSAA, TAA and SSR. Gate TAA with High initially so Medium avoids temporal reconstruction and its possible motion artifacts. Apply viewport flags when settings change and restore environment flags when the clock replaces the active preset, including cached presets. Preserve the preset's own SDFGI choice. No GI, fog or AO intensity changes in this decision.

High is more expensive than the 2× project default. Before accepting it as a shipping default, compare motion and frame time on hardware. Owner GPU review deferred.

## TD-040 – Local evidence filtering for development (T-QA-06, 2026-12-16) – PROPOSED

Keep the original logs and exit codes. Use narrow searches, checkpointed tasks and independent reviews.
Optional tools live outside the game checkout. Use a disposable home and offline processes for local
log analysis. No global hooks, account access, remote inference, daemon or automatic retries of paid work.
Only raw test evidence counts toward release. Remove the isolated tools to revert.

Reviewed sources for this trial include HelloWorld668/codex-token-optimizer dd2129d, RTK v1.4.0,
Headroom AI 0.46.0, ooples/token-optimizer-mcp f69998d, hakiyaka/capsule 06fb5e3,
activeing123/mcptoon 1339bc0, saaranshM/unsnooze b7509bf (status only),
MattMagg/ralph-wiggum-codex 1c6b68d and Th0rgal/open-ralph-wiggum 2390779 (task protocol),
VoltAgent/awesome-codex-subagents 5594ced and affaan-m/everything-claude-code bf100d5.
Windows resume instructions ecc0ba2 do not apply on Linux. No third-party code or data ships with the game.

## TD-041 – Shared street and window materials in streamed cells (T-LOOK-06, 2026-12-18) – PROPOSED

Keep the imported street meshes and glass materials intact. The streamer caches a mesh copy for each painted road batch and overrides building glass by mesh and surface. The street shader samples in world space so rotated batches join. Window UVs in the kit often span a whole wall. A small vertex lookup stores each pane's normalized coordinates and dimensions. The window shader can then draw view-dependent recesses and switch emissive rooms on at dusk. There are no additional room meshes or lights. Low and Medium omit interior relief and fine street detail. Verify changes to imported glass topology in a Forward+ capture, especially at LOD transitions. The headless suite measures coverage and sharing only.

## TD-042 – Campaign profiles and the shipping entry (T-SAVE-03, 2026-12-18) – PROPOSED

Keep GameBoot as the entry. The owner decided at 23:05 MEZ that exploration, jobs and missions share a single campaign world. Each of three profiles carries all three activities. The standalone Dead Drop autosave stays isolated. The first profile retains the existing v1 filenames. Select New York from the Wings completion flag, including recovery if the game stopped before the first Brooklyn write. Opening the menu never writes a save. Occupied files with invalid contents stay protected. The input driver enters the single mission with real menu keystrokes. Direct campaign transitions skip the menu.

## TD-043 – Volatile RTX test host (T-BUILD-02, 2026-12-18) – PROPOSED

Use the owner-provisioned RTX 4090 within the existing time allocation. Transfer tracked game inputs and the pinned Godot and Blender binaries over SSH. Keep all development commits local and on the project branch. Copy results to ignored Builds/pod-results via rsync after runs. Use only verified distribution packages for missing system libraries, X server and local rsync. Extract to scratch without running package installation scripts. Keep the host driver, select the device explicitly, log the actual renderer, and separate simulation tests from rendered evidence. No credentials in game files or reports.

## TD-044 – Block-compressed textures, equal pictures once (T-PERF-08, 2026-12-23) – PROPOSED

The editor plugin `addons/uw_import` sets the import format of every picture under `Assets/` (BC7 colour, BC5 normals) and, before the first model import, writes pictures that several `.glb` files contain once to `Assets/Shared/` (generated, ignored by git). The models then point at the shared file. 1,157 → 745 pictures, about 2.3 GB uncompressed → 582 MiB. Sources in git stay unchanged. Removing the plugin restores the old import.

## TD-045 – Sky as a dome over calibrated environments (T-LOOK-10, 2026-12-23) – PROPOSED

Clouds and stars are an unshaded dome mesh instead of a new sky shader. Ambient light and reflections keep coming from the measured `ENV_*` resources, so exposure and haze tests stay valid. Cost: one full-screen pass with about ten texture reads, not measured on hardware yet.

## TD-046 – Runpod through the official plugin and its hosted MCP server (T-BUILD-07, 2026-12-24) – PROPOSED (ordered by the owner)

The owner asked on 2026-12-24 to set up Runpod along `https://agents.runpod.io/`, so that the game can be played and judged on a real GPU by the development session itself. Used: the official plugin `runpod/runpod-plugins-official` (Apache-2.0, read at `0758cda3`, release 2.6.1; listed in the Anthropic plugin directory as "Runpod") and the hosted server `https://mcp.runpod.io/` with the owner's own sign-in. Reviewed before use: 18 skills (markdown), two slash commands and one `.mcp.json` entry; no hooks, no agents, no settings; its helper scripts only run when somebody calls them. Not installed: `runpodctl`, the Flash SDK, `npx skills`, and the sign-in by e-mail (it would send the owner's address and can create an account). Rules: no key in the repository, in logs, reports or environment variables. Anything that costs money (pods, volumes, endpoints) only after the owner has seen the price and said yes. A pod is stopped and removed by the session that started it and is named in the journal. The plugin is not vendored into this repository. This is an exception to rule 6 of the skill `uw-external-skills` ("no accounts, no API keys"), by the owner's order and limited to Runpod. Extends TD-043.

## TD-047 – Marmor as an external modelling tool, built from pinned source (T-PIPE-08, 2026-12-24) – PROPOSED (ordered by the owner)

The owner ordered on 2026-12-24 to model weak cars, weapons and characters with Marmor (`https://github.com/AndreaDev3D/marmor`, version 0.6.0, read at `d79e7573758b69aa1186d905255d49cf9c21836b`). Marmor is a headless polyhedral modelling engine in Rust with a small pipe language, written for agents; it writes glTF. Licence: **GPL-3.0-or-later** (a modified version of Forma, with ports of Blender algorithms). Consequences: (1) the tool is never vendored, linked or shipped with the game; it is cloned and built **outside** this repository and called as a separate program, like Blender (also GPL); (2) the models it writes are our own work, because they come from our own scripts; the `.marmor` script lies beside the `.blend` as the mesh source; (3) no Marmor source text is copied into this repository. Reviewed before the build (read, not run): no `build.rs` in any workspace crate, no cargo config in the repository, all 16 third-party crates come from crates.io (`libm serde serde_json thiserror smallvec ttf-parser` and their helpers; their sources were not read), network code only in `marmor-server`, `unsafe` only in `marmor-wasm`, no telemetry found by pattern search. Built: only `marmor-cli` (`cargo build --release --locked -p marmor-cli`, target directory outside the repository). Never built or run: `marmor-server`, `marmor-mcp`, the npm package, the prebuilt wasm, any installer; the `.blend` export (it would start Blender from inside the tool) is not used. The session's automatic permission check refused the build twice; it was not worked around, the owner was asked with the exact command and said yes (19:28 MEZ). Pipeline: `UW_MARMOR=<binary> Tools/uwp build-marmor <script> --out <raw.glb>` refuses a missing tool, a binary inside the repository and any version other than 0.6.0, and runs scripts with `--no-fs`; a Blender step then regroups LODs and adds sockets, seats and `UCX_` colliders, after which `uwp validate` and `uwp export --profile gate` apply unchanged. Bodies of characters stay MakeHuman (TD-042); Marmor is for hard surfaces (cars, weapons, gear, props). Status of the trial and the verdict on quality: `Docs/Handoffs/claude-code/T-PIPE-08.md`. Extends TD-043.

## TD-048 – Spoken lines from a local speech model as a build tool (T-AUD-04, 2026-12-25) – PROPOSED (ordered by the owner, draft casting)

Spoken lines are made with a local speech model as a build tool. Tool: `Tools/voice/build_voices.py` with `voice_lines.py` (reads the lines from the same data as the game) and `casting.json` (who speaks, pronunciation). Model: **Kokoro-82M v1.0**, Hugging Face `hexgrad/Kokoro-82M` commit `f3ff3571791e39611d31c381e3a41a3af07b4987`, `kokoro-v1_0.pth` sha256 `496dba118d1a58f5f3db2efc88dbdc216e0483fc89fe6e47ee1f2c53f18ad1e4`, Apache-2.0 for weights and voice packs (read 2026-12-24); Python package kokoro 0.9.4. It runs offline on the CPU, costs nothing, stays outside the repository and is not shipped; only the generated audio (209 Ogg Vorbis files, 4.3 MB, LFS) and the manifest `GodotProject/Data/Content/voice.json` are. No cloned person: every voice is a mix of two of the model's packs, without the packs named after commercial presets. Regenerating: edit the text or `casting.json`, run `build_voices.py` (speaks only missing or stale lines, -19 LUFS, true peak at most -1 dBTP, measured on the encoded file), import, commit the ogg files and `voice.json`; `--check` needs no model. The game finds a clip by speaker and text, so a changed line is silent until it is spoken again; a line that only moves keeps its clip (re-mapped by text on 2026-12-25 for the greetings of T-OW-24). Considered: Piper (every voice has its own licence, e.g. `ryan` CC BY-NC-SA), Chatterbox (MIT, but distinct voices need reference recordings of people). Consequence: a draft track, measured and not heard; one emotional register, no shouting; a professional recording can replace any line file by file. Casting is the owner's decision (E-6): samples in `Docs/Handoffs/claude-code/voice_casting/`.

## TD-049 – Cars collide with the world and with cars only; damage comes from the closing speed (T-VEH-09, 2026-12-25) – PROPOSED

`Vehicle.BODY_MASK` is World | Vehicles. A kinematic person has infinite mass for the solver, and one pressed against a car threw 1.4 t across the street; people still collide with the car through their own mask, and `vehicle_people.gd` moves them aside. Damage (`vehicle_damage.gd`) comes from the closing speed of contacts: nothing below 25 km/h, at most 35 % of full health per crash, stages light smoke, dark smoke with a weak engine, engine fire, dead. No velocity clamp; a counter of raw jolts that the tests require to stay at 0. Whoever restores a car calls `Vehicle.repair(share)`, never `health = …` alone, or the stage stays. Only stage DEAD lights the fuse; a car broken by design (`wreck_health_fraction`) never burns from a scratch. Light street things (`LooseProps`: bins, newspaper boxes, chairs) stop people and bullets, give way to a car (at most 5 % speed, no health) and are never pushed through a wall; signs, meters and solid kit pieces hold. Each class has its check in `test_kit_colliders`.

## TD-050 – A car the player took is his: `driver_out` and `hold_still` (T-VEH-10, 2026-12-25) – PROPOSED

When the player enters a car somebody was driving, `Vehicle.driver_out` is set and `set_controls()` has no effect on that car from then on. A script that must hold a car uses `Vehicle.hold_still(true/false)`, which never turns into reverse; `set_controls(0, 1, 0)` reverses once the car stands. Hint, mission line and button ask one function, `CarTakeover.reach` through `Vehicle.get_enter_distance`: no door of a car faster than 2.0 m/s, of a dead car or of a car on its side is offered. Third rule (2026-12-25): while `InputGate` is shut for the player in this car (`Vehicle.taken_away()`: WASTED, BUSTED, MISSION FAILED) or a named holder holds it (`Vehicle.hold_for(who, on)`: a filmed talk), the car brakes, stays, keeps its doors shut and ignores the player and `set_controls()`; each holder releases only its own hold.

## TD-051 – Every gameplay camera places its lens through `LensGuard` (T-CAM-01, 2026-12-25) – PROPOSED

On foot, in cars (`ChaseRig`) and in the plane the lens is a 0.2 m ball tested against World and Vehicles; it comes in at once and eases back out. People never push the camera, they fade at the lens. Jason is whole in the picture or not in it at all, and his shadow stays.

## TD-052 – Ambient drivers follow a line and take crossings in turn (T-OW-23, 2026-12-25) – PROPOSED

`traffic_pilot.gd` drives each ambient car along its lane line and tests the outlines of the cars ahead; `TrafficSystem.may_enter` hands out a crossing only when the way through and a place behind it are free. Negative controls `UW_TRAFFIC_SABOTAGE` = tailgate | push | barge | box | kerb | jam. Story and job cars keep `road_driver.gd`.

## TD-053 – One checkpoint format for all open-world stations (T-MIS-10, 2026-12-25) – PROPOSED

All open-world stations run through `NYManager` with one checkpoint format; the world save carries `story_checkpoint` in both cities and `hour`. A step that cannot be a checkpoint carries `no_checkpoint` with the reason in the data (two steps of M05). A failure is a screen (`FailScreen`) with the reason and the choice to retry from the checkpoint or to quit; nothing restarts by itself.

## TD-054 – A side job never starts by itself and never blocks the story (T-MIS-11, 2026-12-25) – PROPOSED

A side job does not start because something else (a mission, another job, a cool-down) ended on its marker: the player presses interact there, or leaves the marker by 9 m and comes back. A running side job never hides or blocks the next story station: its sign stays on the street and the map, and an interact press on foot at the sign drops the job (no pay, 20 s before it is offered again) and starts the mission. Races need a car, so there he leaves and comes back. No job blocks the story by design today, so there is no data flag for it. Negative controls `UW_JOBS_SABOTAGE` = self_start | blocks_story.

## TD-055 – A rolled-over mission car ends the try (T-MIS-10, 2026-12-25) – PROPOSED

The limit for a rolled-over car is `CarTakeover.UPRIGHT` (up.y 0.5) everywhere: for entry and for mission failure. A mission car, or the car that holds the cargo, below that limit for `MissionManager.ROLLED_OVER` = 4 s while Jason is outside fails the try with its own reason; it does not count while he sits inside or during a step that runs by itself. Retry puts the car back on its wheels, repaired.

## TD-056 – A gunfight is readable and fair by rule (T-GP-06, 2026-12-25) – PROPOSED

Every hit on the player shows where it came from (a crescent at the picture edge on the shooter's side for 1.2 s, larger with the damage; shape and position, not colour alone), knocks the camera by at most 1.8 degrees (setting `hit_kick`), plays a hit sound and, below 30 % health, a dark border that pulses at 0.8 Hz. Nothing flashes and the middle of the picture stays clear. Fairness is a rule in `FairFire`, not one tuned number: a gunman's first burst goes past the player beyond 5 m (again after he lost him; a round meant to miss that still hits does 25 % damage); at most two men aim to hit at the same time; aim error grows by 0.8 degrees per 10 m beyond 12 m and stays worse against a moving target; from 8 m on one man takes at most 25 % of full health in one second and all together at most 40 % (explosions, fire and blades excluded; police rounds included). Bounds held by `test_gunfight` against the Dead Drop crew: standing in the open at least 5 s and always dead within 25 s; walking sideways at least 10 s and at least twice the standing median; no hit while down behind cover; five men at least 4.5 s. Weapon damage tables are unchanged. Police are exempt from the first three rules for now (`FairFire.POLICE`). Aim help exists for the gamepad only (stick exponent 1.7 while aiming, 0.45 of the turn rate on an armed target, one pull of 60 % within 5 degrees when the gun comes up, range 45 m; setting off / standard, default standard); the mouse is unchanged. Negative controls `UW_GUNFIGHT_SABOTAGE` = nowarn | nocap | nomove | crowd | nofeedback | noend | noassist | nocurve | hang.

## TD-057 – The police arrests before it shoots (T-OW-25, 2026-12-25) – PROPOSED

At one or two stars officers get out, order the player to stop and arrest him (BUSTED) when he stands still within 2.2 m for 1.6 s, on foot or at the door of his standing car. While he gets into a car the clock does not run (he has no pedals yet); it starts at the wheel. They fire only at a threat: for 5 s after he shot or hurt an officer, for 2 s after he aimed at one (within 40 m, about 23 degrees) or ran faster than 3 m/s with a drawn gun. From three stars on they fire at sight. Hurting an officer is at least two stars; driving away from officers who already got out (faster than 5 m/s for 1.5 s within 40 m) is the new crime `fled_by_car` with two stars. BUSTED during a story mission fails the mission with its own reason through the failure screen; Retry continues from the checkpoint without stars, police or bail; there is no arrest while a talk is filmed. Patrol cars stop 9.5 m from a standing car and 22 m from a man on foot and never push a standing car; `patrol_driver.gd` rounds corners, steers round obstacles and backs off a kerb or wall with a new route; without a chase a patrol car is handed to ordinary traffic (`TrafficSystem.adopt()`) and never stands inside a crossing. Negative controls `UW_WANTED_SABOTAGE` = shoot | passive | no_story | no_car | push | wedge | box | grab.

## TD-058 – A filmed talk has a stage (T-CINE-01, 2026-12-25) – PROPOSED

`TalkStage` keeps the place of every filmed talk and film moment free: 1.3 m round both heads and the camera places, 2 m behind each head; film moments cover the first 9 m in front of low lenses. Passers-by leave the mark (5 m ring) when Jason comes within 30 m; traffic waits outside; nothing spawns inside; barks are silent. A talk waits at most 4 s for people to leave and at most 6 s for the street to load; whoever is still there is moved beside the stage in the frame of the cut. A film moment does that at once, without waiting. Police and mission characters are exempt. A talk starts only when the black has lifted; speakers more than 4.5 m apart are brought together in the frame of the cut; the first line waits for its picture. The camera changes its place when a face is hidden for more than 0.1 s, at most once a second, always through LensGuard (TD-051), and never films the other person instead. Film moments hold his car (`Vehicle.hold_for`, TD-050) and give it back. The step "Arrival" counts only in Sam's car. Negative controls `UW_STAGE_SABOTAGE` = open | back | loose | curtain | mark | foot.
