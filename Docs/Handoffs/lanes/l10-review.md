# Lane L10 – Independent Review (Task 10)

- **Date:** 2026-12-05
- **Branch:** `agents/lane-10-vault-ragdoll`
- **Reviewed implementation commits:** `fc95c64`, `ad23809`, `bb9de6c`
- **Reviewed branch HEAD:** `bffb54b` (lane handoff only)
- **Review scope:** Vault-lite (`T-GP-01b`) and Ragdoll-lite (`T-GP-02b`)

## Overall verdict: **REWORK**

| Task | Verdict | Summary |
|---|---|---|
| `T-GP-01b` Vault-lite | **REWORK** | All supplied headless checks pass, but the scripted trajectory passes through the solid 1.0 m fence while the player's collision volume is still below its top. The existing test checks the final crossing, not collision clearance. |
| `T-GP-02b` Ragdoll-lite | **REWORK** | The supplied synthetic test passes, but the implementation has no persistent effect on the animated SK_Jason skeleton, penetrates the floor with its feet/toes, ignores the hit direction, does not identify the exact hit bone, and is not integrated into the player or NPC scenes. |

The requested headless invocations were rerun independently with an isolated `UW_SAVE_DIR` for every run.

## Test evidence

```bash
GODOT=/home/codespace/uwtools/bin/godot
UW_SAVE_DIR=$(mktemp -d)
"$GODOT" --headless --fixed-fps 60 --path GodotProject --script res://Tests/<test>.gd
```

| Invocation | Observed result | Exit code |
|---|---|---:|
| `test_vault.gd` | `[GPTEST] RESULT: PASS` (18 PASS, 0 FAIL) | 0 |
| `UW_VAULT_SABOTAGE=1 test_vault.gd` | `[GPTEST] RESULT: FAIL (4)` (14 PASS, 4 FAIL) | 1 |
| `test_ragdoll.gd` | `[GPTEST] RESULT: PASS` (24 PASS, 0 FAIL) | 0 |
| `UW_RAGDOLL_SABOTAGE=1 test_ragdoll.gd` | `[GPTEST] RESULT: FAIL (7)` (17 PASS, 7 FAIL) | 1 |
| `test_player_controller.gd` | `[GPTEST] RESULT: PASS` (174 PASS, 0 FAIL) | 0 |

Count note: the lane handoff claims 17 vault checks and 25 ragdoll checks; the independently captured output contains 18 and 24, respectively. This report uses the observed output counts.

No script errors occurred in these five runs. `Tests/run_all.sh` was intentionally **not** run because it was outside this review's permitted scope; the full gate is therefore unverified.

### Sabotage guards

Both negative controls are wired to the production paths and are guarded by `OS.is_debug_build()`:

- `PlayerController._sabotage_vault()`: `GodotProject/Scripts/player/player_controller.gd:357-360`
- `RagdollLite._sabotage()`: `GodotProject/Scripts/combat/ragdoll_lite.gd:303-305`

With the environment switches enabled in the debug binary, the normal acceptance checks turn red and the processes exit 1 as required. A release binary was not produced in this review, so the release behavior is verified by code inspection rather than by a release-mode run.

---

## `T-GP-01b` Vault-lite — **REWORK**

### Criteria that pass

- The configured range is `0.5–1.1 m` (`player_controller.gd:64-76`), and the measured ledge height is explicitly checked against both bounds (`player_controller.gd:393-395`).
- Jump input is context-sensitive: a detected ledge replaces the normal jump and emits `vaulted(height)` (`player_controller.gd:259-279`, `403-411`). Open-ground jump remains a normal jump in the test.
- The supplied test proves that a 1.0 m fence is crossed with jump input and that a 2.0 m wall is rejected (`GodotProject/Tests/test_vault.gd:126-189`).
- The controller exposes `CharacterVisual.VAULT_CLIP = "A_Jason_Vault"` (`character_visual.gd:43-46`), and the asset request was added to `Docs/Handoffs/REQ_SK_Jason_Controller.md:46`.
- The 0.5 m lower boundary is also exercised in `test_player_controller.gd:513-525`.

### Findings

#### [BLOCKER] The vault trajectory intersects the obstacle instead of clearing it

`PlayerController._update_vault()` uses:

```gdscript
var pos := _vault_from.lerp(_vault_to, t)
pos.y += vault_arc_height * 4.0 * t * (1.0 - t)
```

(`player_controller.gd:413-425`). For a 0 m start and a 1.0 m landing point, this produces only about `0.80 m` at the intended arc midpoint. Its actual maximum is about `1.008 m`, reached only near the end of the motion. This does not match the export comment that the arc peak is `vault_arc_height` above the higher of start and ledge. The body therefore enters the fence's horizontal footprint before its feet are above the 1.0 m top.

A read-only headless probe against the same 1.0 m fence measured:

- first player-center position inside the fence footprint (`z=-3.0`, depth `0.6 m`, near face `z=-2.70`): `z=-2.7055`, feet `y=0.7407`;
- 11 sampled frames with the player center inside the footprint and the feet still below the 1.0 m top;
- minimum feet height while inside the footprint: `0.7407 m`.

The player's 0.35 m collision radius makes the overlap larger. The scripted body is moved kinematically without `move_and_slide()`, so the overlap is not resolved by the physics engine. The production behavior is consequently “through the fence,” not “over the fence,” even though the final-position assertion passes.

**Required rework:**

1. Shape the motion so the collision volume clears the obstacle top before crossing its near edge (and choose a landing point that is valid for the obstacle depth).
2. Add a trajectory/collision assertion to `test_vault.gd`; checking only `max_y`, the far-side position, and the `vaulted` signal cannot detect this defect.
3. Re-run the normal and sabotage variants.

#### [LOW] The 1.1 m upper boundary has no direct test

The code permits 1.1 m and rejects 2.0 m, but the supplied tests cover 0.5 m and 1.0 m rather than the exact 1.1 m boundary. Add a boundary case while fixing the trajectory.

#### [NOTE] `A_Jason_Vault` is requested, not yet delivered

The requirement to record `A_Jason_Vault` in the Jason asset request is fulfilled. The current SK_Jason model does not contain that clip, so `play_one_shot()` currently no-ops for the production model. This remains the stated `T-ART-02` dependency and the task should remain `IN PROGRESS` until that dependency is closed; it is not the reason for this review's rework verdict.

### Verdict

**REWORK.** The headless acceptance behavior is present, but the central 1.0 m traversal currently penetrates the obstacle. Fix and regression-test the trajectory before merge.

---

## `T-GP-02b` Ragdoll-lite — **REWORK**

### Criteria that pass in the supplied fixture

- `RagdollLite` subscribes to `DamageReceiver.damaged` and `died` (`ragdoll_lite.gd:55-70, 73-103`).
- Head, body, and limb zone mappings exist, the affected bones are changed, and the synthetic fixture observes a blend back over time.
- The synthetic fixture observes the pelvis falling from 1.0 m to 0.15 m and the upper body rotating.
- The normal and sabotage test exit codes are correct.

These results are real for the supplied fixture, but the fixture is not the production target described by the board: it uses a programmatic, unanimated skeleton in REST mode and contains no floor.

### Findings

#### [BLOCKER] The procedural pose does not persist on the animated SK_Jason skeleton

`RagdollLite` writes bone poses with `Skeleton3D.set_bone_pose()` and tweens them directly. On the production SK_Jason character, however, the active `AnimationTree` supplies the animated bone poses and restores them on the following skeleton update. The same problem is already handled elsewhere in the project with a `SkeletonModifier3D` (`Scripts/animation/aim_spine_modifier.gd`).

A read-only probe using the real 53-bone SK_Jason skeleton and its active animation tree showed:

- the head pose changed synchronously when `DamageReceiver.damaged` fired;
- after one physics frame the head pose had already been restored to the animated pose;
- invoking the implementation's `_collapse()` routine and waiting 90 frames left the pelvis at approximately `1.000 m` instead of the intended `0.15 m`.

Thus neither the visible flinch nor the collapse persists in the actual animated character. `GodotProject/Tests/test_ragdoll.gd:60-175` creates a bare skeleton with no `AnimationPlayer`/`AnimationTree`, so it cannot expose this false green.

**Required rework:** implement the procedural pose in the correct post-animation path (for example, a dedicated `SkeletonModifier3D` or an AnimationTree-compatible state), and test against the real animated SK_Jason skeleton.

#### [BLOCKER] The collapse penetrates the floor

The collapse lowers only the pelvis to `settle_height`; it does not resolve the leg chain or other extremities against the floor (`ragdoll_lite.gd:199-281`). The synthetic test has no physical floor, so the implementation's fallback `floor_y = settle_height` is used and only the pelvis is checked (`test_ragdoll.gd:273-329`).

Using the real SK_Jason skeleton, a physical floor with its top at `y=0`, and the implementation's own collapse routine produced:

| Point | Before | After collapse |
|---|---:|---:|
| Hips | `1.0185 m` | `0.1500 m` |
| Left foot | `0.0982 m` | `-0.6435 m` |
| Left toes | `0.0325 m` | `-0.7296 m` |
| Right foot | `0.0982 m` | `-0.6435 m` |
| Right toes | `0.0325 m` | `-0.7296 m` |

The feet and toes are roughly 0.64–0.73 m below the floor. This directly fails “death collapses without falling through the floor.”

**Required rework:** settle the complete posed body against the floor (not just the pelvis), add a real floor to the test fixture, and assert the relevant lower extremities do not penetrate it.

#### [MAJOR] Hit direction is calculated but ignored

`_on_damaged()` computes `hit_dir` from `DamageInfo.direction` and passes it to `_apply_flinch()` (`ragdoll_lite.gd:82-88`), but `_apply_flinch()` never uses it. The rotation axis is always `Vector3.RIGHT` (`ragdoll_lite.gd:149-163`). A front hit, side hit, and rear hit therefore produce the same pitch direction.

The requirement explicitly calls for the zone **and direction** to drive the reaction. The current tests use three directions but only assert that a pose changed and later returned; they never compare directional outcomes.

**Required rework:** derive the reaction axis/sign from the hit direction and add a regression comparison between at least two opposite directions.

#### [MAJOR] The exact hit bone is not identified

The zone mapping is coarse (`ragdoll_lite.gd:106-119`):

- HEAD affects Head and Neck;
- BODY affects Chest, Spine, and Hips;
- LIMB affects all four upper-arm and upper-leg bones.

`DamageInfo` carries only `zone`, not the hitbox's bone identity, so a left-arm hit cannot be distinguished from a right-arm or leg hit. The limb test happens to inspect `LeftUpperArm`, but the implementation changes every limb bone, so it does not prove that the actually hit bone was selected. This does not meet the task's “hit bone” wording.

**Required rework:** propagate the hitbox bone (or an equivalent unambiguous hit target) through the damage event and apply the reaction to that bone/chain.

#### [MAJOR] The component is not integrated into the player or NPC scenes

A repository-wide search finds `RagdollLite` only in its script and test. No player/NPC scene instantiates it, while `Scenes/Player/Player.tscn` and the NPC scenes contain only `DamageReceiver` and `HumanoidHitboxes`. The old placeholder death tilt remains in `npc_controller.gd:417` and `target_dummy.gd:10-11`.

The board describes the feature for SK_Jason/NPC skeletons. As delivered, the class is not active in either gameplay path.

**Required rework:** wire the component into the intended player/NPC setup and add an integration test proving that a gameplay damage event produces the reaction.

#### [MEDIUM] The test fixture masks the production failures

`test_ragdoll.gd` uses a programmatic skeleton, REST-mode hitboxes, no animation tree, and no floor. It consequently proves only that direct writes to an unanimated skeleton work. It does not cover the animated target, exact hit bone, direction, floor penetration, scene integration, or reset/revive behavior.

A production-oriented fixture should use the real SK_Jason/NPC skeleton with its active animation, a real floor, and gameplay damage events.

### Verdict

**REWORK.** The green synthetic test does not validate the required production behavior. The feature is ineffective on the animated target and violates the no-floor-penetration criterion; direction, exact-bone selection, and gameplay integration also remain incomplete.

---

## Merge recommendation

**Do not merge Lane L10 as Task 10-complete yet.** Re-review after:

1. the vault trajectory clears the obstacle and has a clearance assertion;
2. the ragdoll effect persists on the real animated skeleton;
3. the complete death pose is settled without floor penetration;
4. hit direction and the exact hit bone affect the reaction;
5. the ragdoll component is active in the intended player/NPC scenes; and
6. the scoped normal/sabotage tests plus the requested player-controller regression pass again.

GPU/visual feel remains unverified in this CPU/headless review (`B-003`). The full quality gate remains unverified because `Tests/run_all.sh` was explicitly excluded from this review.
