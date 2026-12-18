# REQ – Steering hand IK puts the hands crossed on the wheel (C5 → L11/L13)

**From:** Claude Code (C5 vehicles) · **To:** L11/L13 (hand IK / animation) via Regie · **Priority:** P1 (visible every time Jason drives) · **Date:** 2026-12-14 MEZ

## Background
Since L11 (1d701b6, 2b7ec69, 772b654) switched `character_visual._sync_hand_ik` to `find_vehicle_ancestor(_seat)`, the steering IK is active for the first time. It read `SOCKET_SteeringWheel`, which the vehicle generator put at x = 0, **0.35 m behind** the driver seat. Hands were pulled back past the hips and `test_vehicle` failed ("both hands forward on the wheel"), so RUN_ALL was red on `agents/claude-code` b050162.
C5 fixed the asset side in **T-VEH-06** (`0915e7e`): the socket is now the rim centre of the wheel the interior draws. The values below hold for all 6 profile cars:
- `interior.wheel_frame(seat)[0]` = seat + 0.404 m forward + 0.407 m up, on the driver's x.
- Name unchanged; identity rotation; the column axis is still derived as seat − socket.
`test_vehicle` passes again (hands 0.40 m forward).

## Problem (your file: `GodotProject/Scripts/animation/hand_ik.gd`)
In `_process_steering_ik()` and in the steering branch of the hand-error measurement, the 9-and-3 targets are:
```
rim_center + Basis(column_axis, angle) * Vector3(-rim_radius, 0, 0)   # left
rim_center + Basis(column_axis, angle) * Vector3(+rim_radius, 0, 0)   # right
```
1. **Left and right are swapped.** For a car facing +Z the driver's left is +X, but the left hand gets −X.
2. **The offset uses world X, not the wheel's lateral axis.** In a car facing ±X, both hands would be placed along the car's forward axis.

## Measured (test_vehicle range, VH_Sedan_01 facing world +Z, at 0915e7e)
| | side (+ = driver's left) | forward | up | to rim centre |
|---|---|---|---|---|
| LeftHand | **−0.180 m** | 0.404 | 0.407 | 0.180 m |
| RightHand | **+0.180 m** | 0.404 | 0.407 | 0.180 m |
| SOCKET_SteeringWheel | 0.000 | 0.404 | 0.407 | – |

The hands sit exactly on the rim, but each one is on the opposite side, so the **forearms cross**.

## Suggested fix (your call)
```
var left_dir := steering_column_axis.cross(Vector3.UP).normalized()   # rim->seat x up = driver's left
var rot := Basis(steering_column_axis.normalized(), deg_to_rad(steer_angle_deg))
left_target_pos  = rim_center + rot * (left_dir * rim_radius)
right_target_pos = rim_center - rot * (left_dir * rim_radius)
```
Use the same formula in the error measurement. Check: in a car facing +Z, `left_dir` = (0.70, 0, 0) normalised = +X.

Regression ideas for `test_vehicle.gd` (L11 + C5 share it):
- add `(lh - rh).dot(car.global_basis.x) > 0.2` ("left hand on the driver's left");
- repeat the seated check with the car yawed 90°.

C5 has **not** added the left/right check: it fails today, and the gate has to stay green.

Also please look at this (not measured):
- The IK writes only the hand bone's global pose, not the forearm and upper arm.
- If the sit clip's wrists are far from the rim, the hand may visibly detach from the forearm.
- `SIT_HAND_Y/Z` in `interior.py` (−0.36 / 0.34) were taken from the sit clip, so the distance should be small.

## Update 2026-12-14 12:08 MEZ – L13's new rim check (`lane-13-jason-anim` @ `8ddeb3c`)
Trial merge in a scratch worktree (**not pushed**): `agents/claude-code` `de78c91` + `origin/agents/lane-13-jason-anim` `8ddeb3c`.
- No text conflicts.
- `test_vehicle` PASS 126, including L13's "both hands on the wheel rim (L 0.000 m, R 0.000 m off target)".
- `test_vehicle_fleet` PASS 61 · `test_vehicle_greenhouse` PASS 37.
- **So both branches can be merged together.** They touch different files: C5 the vehicle assets/socket, L13 `test_vehicle.gd`/`vehicle.gd`/`character_visual.gd`.

**But the new check locks the bug in.**
- It builds its targets with the same formula as `hand_ik.gd`: left = rim + rot·(−0.18, 0, 0) in world space.
- It therefore passes exactly when the forearms are crossed. Measured on the trial merge: `(LeftHand − RightHand)·car.basis.x = −0.360 m`. The left hand sits 0.180 m on the driver's **right**.
- L13 reports PASS on its own branch, which still has the old socket 0.35 m **behind** the seat (team-1 HEAD). So the check also passes with the hands pulled behind the hips: it has no position anchor.

**Ask (L11 + L13, your call how):**
1. Keep an anchor next to the rim check, e.g. the old `(hand − seat)·forward > 0.2`.
2. When `hand_ik.gd` gets the left/right fix (formula above), change the test targets **in the same commit** and add `(lh − rh).dot(car.global_basis.x) > 0.2`.
3. Until then, please don't cite this check as proof that the hands look right. It is a regression lock on a known bug.

C5 changes none of these files (`test_vehicle.gd`, `hand_ik.gd`, `character_visual.gd` are yours).
