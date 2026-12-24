# UNDERWORLD - Hand-IK for humanoids (T-ANIM-01 Teil 2).
#
# A SkeletonModifier3D that adjusts hand placement for:
#   - Support hand on pistol grip (wraps around primary hand)
#   - Both hands on steering wheel (9-and-3 position, follows wheel rotation)
#   - Both hands on a rifle, shotgun or submachine gun (T-ANIM-03, poses in long_gun_hold.gd)
#   - Fingers closed around whatever the right hand carries
#
# It runs after the animated pose and the spine layer. Both modes solve the
# full arms so grip contact does not change the length of the forearms.
#
# It has to be a child of the Skeleton3D it modifies - SkeletonModifier3D only accepts its parent.
# CharacterVisual creates it there.
#
# Gate requirement: IK error < 2 cm (validated by test_hand_ik.gd).
# Sabotage: UW_HAND_IK_SABOTAGE=1 disables the modifier (tests must FAIL).

class_name HandIK
extends SkeletonModifier3D

## Current IK mode: "none", "pistol", "steering", "long", "carry" (only the fingers of the right hand), "crate" (both hands on a box).
var ik_mode := "none"
## Pistol grip target (global transform of WPN_Pistol_01 SOCKET_Grip).
var pistol_grip_target := Transform3D.IDENTITY
## Left wrist relative to the right wrist in the authored level aim pose,
## expressed along the pistol's axes. Both bone origins are at the wrist.
const SUPPORT_WRIST := Vector3(0.036, -0.018, 0.018)
## Raise the sight line from the clip's chest-height hold towards eye level.
const SIGHT_LIFT := 0.17
var _grip_in_hand := Transform3D.IDENTITY
var _aim_direction := Vector3.ZERO
var _aim_strength := 0.0
var _skip_arm := OS.is_debug_build() and OS.get_environment("UW_AIM_SABOTAGE") == "arm"
## Steering wheel target (global transform of vehicle SOCKET_SteeringWheel).
var steering_wheel_target := Transform3D.IDENTITY
## Wheel geometry in vehicles/interior.py. Bone origins are wrists; the grip
## centre is 8 cm along local hand +Y, just behind the knuckles.
const RIM_RADIUS := 0.19
const PALM := Vector3(0.0, 0.08, 0.0)
var _rim_axis := Vector3.FORWARD
var _cross_hands := OS.is_debug_build() and OS.get_environment("UW_HAND_IK_SABOTAGE") == "cross"
## Current steering angle (degrees).
var steer_angle_deg := 0.0

## Internal: bone indices.
var _left_hand_idx := -1
var _right_hand_idx := -1
var _left_lower_arm_idx := -1
var _right_lower_arm_idx := -1
var _left_upper_arm_idx := -1
var _right_upper_arm_idx := -1

var _spine_idx := -1

## Internal: world poses actually applied by this modifier.
## Godot 4.7 re-evaluates the animation tracks after SkeletonModifier3D runs, so
## get_bone_global_pose() returns the animated pose, not the IK-applied one. We
## therefore validate against the pose we actually set (sk.global_transform *
## set_bone_global_pose argument), measured in world space.
var _applied_left_world_pose := Transform3D.IDENTITY
var _applied_right_world_pose := Transform3D.IDENTITY
var _applied_left_valid := false
var _applied_right_valid := false

## Sabotage flag cache.
static var _sabotage_hand_ik: int = -1

static func _is_sabotaged() -> bool:
	if _sabotage_hand_ik < 0:
		_sabotage_hand_ik = 1 if OS.is_debug_build() and OS.get_environment("UW_HAND_IK_SABOTAGE").strip_edges() == "1" else 0
	return _sabotage_hand_ik == 1

func _process_modification_with_delta(_delta: float) -> void:
	if _is_sabotaged() or ik_mode == "none":
		_invalidate_applied_poses()
		return

	var sk := get_skeleton()
	if sk == null:
		_invalidate_applied_poses()
		return

	# Cache bone indices on first run.
	if not _ensure_bone_indices(sk):
		_invalidate_applied_poses()
		return

	match ik_mode:
		"long":
			_process_long_ik(sk, _delta)
		"carry":
			_close_fingers(sk, "Right", 1.0)
		"crate":
			_process_crate_ik(sk)
		"pistol":
			_process_pistol_ik(sk)
		"steering":
			_process_steering_ik(sk)

func _process_pistol_ik(sk: Skeleton3D) -> void:
	if _right_upper_arm_idx < 0 or _right_lower_arm_idx < 0 or _left_upper_arm_idx < 0 or _left_lower_arm_idx < 0:
		_invalidate_applied_poses()
		return
	var right := sk.get_bone_global_pose(_right_hand_idx)
	var axis := (right.basis * _grip_in_hand.basis.z).normalized()
	var desired := (sk.global_basis.inverse() * _aim_direction).normalized()
	var turn := Quaternion(axis, desired)
	# During a sudden about-face let the body catch up instead of folding the arm.
	var limit := minf(1.0, deg_to_rad(45.0) / maxf(turn.get_angle(), 0.001))
	var swing := Basis(Quaternion.IDENTITY.slerp(turn, limit * _aim_strength))
	if _skip_arm:
		swing = Basis.IDENTITY
	var shoulder := sk.get_bone_global_pose(_right_upper_arm_idx)
	shoulder.basis = swing * shoulder.basis
	sk.set_bone_global_pose(_right_upper_arm_idx, shoulder)
	right = sk.get_bone_global_pose(_right_hand_idx)
	var grip := right * _grip_in_hand
	# While strafing the shoulders can separate enough to put the grip beyond
	# the left arm's reach. Flex the right elbow instead of stretching a wrist.
	var left := sk.get_bone_global_pose(_left_hand_idx)
	var upper := sk.get_bone_global_pose(_left_upper_arm_idx).origin
	var elbow := sk.get_bone_global_pose(_left_lower_arm_idx).origin
	var reach := upper.distance_to(elbow) + elbow.distance_to(left.origin) - 0.005
	var wrist_target := right.origin + grip.basis.y * (SIGHT_LIFT * _aim_strength)
	var to_support := wrist_target + grip.basis * SUPPORT_WRIST - upper
	if to_support.length() > reach:
		wrist_target -= (to_support - to_support.limit_length(reach)) * _aim_strength
	_solve_arm(sk, _right_upper_arm_idx, _right_lower_arm_idx, _right_hand_idx, wrist_target, Basis.IDENTITY)
	right = sk.get_bone_global_pose(_right_hand_idx)
	grip = right * _grip_in_hand
	pistol_grip_target = sk.global_transform * grip
	var target := right.origin + grip.basis * SUPPORT_WRIST
	_solve_arm(sk, _left_upper_arm_idx, _left_lower_arm_idx, _left_hand_idx, left.origin.lerp(target, _aim_strength), swing)
	_applied_right_world_pose = sk.global_transform * right
	_applied_left_world_pose = sk.global_transform * sk.get_bone_global_pose(_left_hand_idx)
	_applied_left_valid = true
	_applied_right_valid = true

## Two-bone solve in skeleton space. Use the animated elbow as the bend
## direction and preserve the authored finger orientation relative to the gun.
func _solve_arm(sk: Skeleton3D, upper_id: int, lower_id: int, wrist_id: int, target: Vector3, swing: Basis) -> void:
	var upper := sk.get_bone_global_pose(upper_id)
	var lower := sk.get_bone_global_pose(lower_id)
	var wrist := sk.get_bone_global_pose(wrist_id)
	var arm := lower.origin - upper.origin
	var forearm := wrist.origin - lower.origin
	var a := arm.length()
	var b := forearm.length()
	var reach := target - upper.origin
	if minf(a, b) < 0.001 or reach.length_squared() < 0.000001:
		return
	var axis := reach.normalized()
	var d := clampf(reach.length(), absf(a - b) + 0.0001, a + b - 0.0001)
	var bend := (swing * arm).slide(axis)
	if bend.length_squared() < 0.000001:
		bend = Vector3.DOWN.slide(axis) if absf(axis.y) < 0.99 else Vector3.RIGHT.slide(axis)
	var x := (a * a - b * b + d * d) / (2.0 * d)
	var elbow := axis * x + bend.normalized() * sqrt(maxf(0.0, a * a - x * x))
	upper.basis = Basis(Quaternion(arm.normalized(), elbow.normalized())) * upper.basis
	sk.set_bone_global_pose(upper_id, upper)
	lower.origin = upper.origin + elbow
	lower.basis = Basis(Quaternion(forearm.normalized(), (axis * d - elbow).normalized())) * lower.basis
	sk.set_bone_global_pose(lower_id, lower)
	wrist.origin = upper.origin + axis * d
	wrist.basis = swing * wrist.basis
	sk.set_bone_global_pose(wrist_id, wrist)

# --- two-handed guns (T-ANIM-03) ----------------------------------------------------

## Finger pose around a grip, taken from the aim clip: bone index -> rotation. CharacterVisual fills it.
var grip_fingers := {}
var _gun_id := ""
var _aim_w := 0.0
var _run_w := 0.0
var _reload_p := -1.0
var _reload_w := 0.0
var _hold_w := 0.0
var _kick := 0.0
var _palm_axis := Vector3.ZERO
var _neck_idx := -1
var _hips_idx := -1
## What the last pass wanted and did (world): gun, point under the fore-end, palm of the left hand.
var gun_world := Transform3D.IDENTITY
var fore_world := Vector3.ZERO
var palm_world := Vector3.ZERO

## `reload` is the progress 0..1 of a magazine change, below 0 = none. `weight` 0 = the clip's own arms.
func set_long_mode(id: String, grip_in_hand: Transform3D, direction: Vector3, aim: float, run: float, reload: float, weight: float) -> void:
	if ik_mode != "long":
		_reload_w = 0.0
		_kick = 0.0
	ik_mode = "long"
	_gun_id = id
	_grip_in_hand = grip_in_hand
	_aim_direction = direction
	_aim_w = aim
	_run_w = run
	_reload_p = reload
	_hold_w = weight

func set_carry_mode() -> void:
	ik_mode = "carry"
	_invalidate_applied_poses()

## A shot was fired: the gun jumps back and up and settles again.
func kick() -> void:
	_kick = 1.0

func _close_fingers(sk: Skeleton3D, side: String, weight: float) -> void:
	for i: int in grip_fingers:
		if sk.get_bone_name(i).begins_with(side):
			sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(grip_fingers[i], weight))

func _process_long_ik(sk: Skeleton3D, delta: float) -> void:
	if _right_upper_arm_idx < 0 or _right_lower_arm_idx < 0 or _left_upper_arm_idx < 0 or _left_lower_arm_idx < 0 or _hold_w <= 0.001:
		_invalidate_applied_poses()
		return
	if _neck_idx < 0:
		_neck_idx = sk.find_bone("Neck")
		_hips_idx = sk.find_bone("Hips")
		_palm_axis = (sk.get_bone_global_rest(_left_hand_idx).basis.inverse() * Vector3.DOWN).normalized()
	_kick = _kick * exp(-15.0 * delta)
	_reload_w = move_toward(_reload_w, 1.0 if _reload_p >= 0.0 else 0.0, delta * 5.0)
	var w := _hold_w
	var dir := (sk.global_basis.inverse() * _aim_direction).normalized()
	var aim := _aim_w * (1.0 - _reload_w)
	# Left side to the front, cheek on the stock.
	if _spine_idx >= 0 and aim > 0.01:
		var blade := Basis(Vector3.UP, float(LongGunHold.GUNS[_gun_id].get("blade", LongGunHold.BLADE)) * aim * w)
		var spine := sk.get_bone_global_pose(_spine_idx)
		spine.basis = blade * spine.basis
		sk.set_bone_global_pose(_spine_idx, spine)
		if _neck_idx >= 0:
			var neck := sk.get_bone_global_pose(_neck_idx)
			neck.basis = Basis(Vector3.BACK, 0.16 * aim * w) * Basis(Vector3.RIGHT, 0.12 * aim * w) * blade.inverse() * neck.basis
			sk.set_bone_global_pose(_neck_idx, neck)
	var shoulder := sk.get_bone_global_pose(_right_upper_arm_idx).origin
	var gun := LongGunHold.gun(_gun_id, shoulder, dir, aim, _run_w * (1.0 - _aim_w), _reload_w, _kick)
	# Right hand: the grip lies in it the way the socket says.
	var right := sk.get_bone_global_pose(_right_hand_idx)
	var right_goal := right.interpolate_with(gun * _grip_in_hand.affine_inverse(), w)
	_reach(sk, _right_upper_arm_idx, _right_lower_arm_idx, _right_hand_idx, right_goal, Vector3(-0.55, -0.85, -0.15))
	right = sk.get_bone_global_pose(_right_hand_idx)
	gun = right * _grip_in_hand
	# Left hand: as far out under the fore-end as his arm is long.
	var g: Dictionary = LongGunHold.GUNS[_gun_id]
	var left := sk.get_bone_global_pose(_left_hand_idx)
	var upper := sk.get_bone_global_pose(_left_upper_arm_idx).origin
	var elbow := sk.get_bone_global_pose(_left_lower_arm_idx).origin
	var arm := (upper.distance_to(elbow) + elbow.distance_to(left.origin)) * 0.97
	var palm_dir := (gun.basis.y * 0.80 - gun.basis.x * 0.60).normalized()
	var hand := _hand_basis((gun.basis.z * 0.80 - gun.basis.x * 0.50).slide(palm_dir), palm_dir)
	var fore: Vector3 = g.fore
	var wrist := Vector3.ZERO
	for i in 6:
		wrist = gun * fore - hand * LongGunHold.PALM - palm_dir * LongGunHold.PALM_DEPTH
		var over := upper.distance_to(wrist) - arm
		if over <= 0.0 or fore.z <= float(g.near):
			break
		fore.z = maxf(fore.z - maxf(over, 0.01) * 1.2, float(g.near))
	var goal := Transform3D(hand, wrist)
	if _reload_w > 0.001:
		var way := LongGunHold.reload_hand(maxf(_reload_p, 0.0))
		var at_mag := Transform3D(hand, gun * (g.mag as Vector3) - hand * LongGunHold.PALM)
		var hip := sk.get_bone_global_pose(_hips_idx).origin if _hips_idx >= 0 else upper + Vector3.DOWN * 0.5
		var at_belt := Transform3D(_hand_basis(Vector3(-0.35, -0.9, 0.2), Vector3(-0.9, 0.3, 0.0)), hip + Vector3(0.20, 0.10, 0.06))
		goal = goal.interpolate_with(at_mag, way.x * _reload_w).interpolate_with(at_belt, way.y * _reload_w)
	_reach(sk, _left_upper_arm_idx, _left_lower_arm_idx, _left_hand_idx, left.interpolate_with(goal, w), Vector3(0.40, -0.92, 0.0))
	_close_fingers(sk, "Right", w)
	_close_fingers(sk, "Left", w * 0.75)
	left = sk.get_bone_global_pose(_left_hand_idx)
	gun_world = sk.global_transform * gun
	fore_world = sk.global_transform * (gun * fore)
	palm_world = sk.global_transform * (left * (LongGunHold.PALM + _palm_axis * LongGunHold.PALM_DEPTH))
	_applied_right_world_pose = sk.global_transform * right
	_applied_left_world_pose = sk.global_transform * left
	_applied_left_valid = true
	_applied_right_valid = true

# --- both hands on a crate (T-MIS-09) ------------------------------------------------

const CRATE_DROP := 0.05              ## its middle under the chest bone
const CRATE_ROOM := 0.22              ## free space between the chest bone and its near side
var _crate: CarriedItem
var _right_palm_axis := Vector3.ZERO
var _chest_idx := -1

func set_crate_mode(item: CarriedItem) -> void:
	ik_mode = "crate"
	_crate = item

## The crate hangs on his chest, not on the ground: it moves with his step. The item itself says where it is while it
## comes up from the floor or goes into a car, and how firmly the hands are on it. It is put in place here, after the
## animation, so hands and wood are never a frame apart.
func _process_crate_ik(sk: Skeleton3D) -> void:
	if not is_instance_valid(_crate) or _left_upper_arm_idx < 0 or _right_upper_arm_idx < 0 or _left_lower_arm_idx < 0 or _right_lower_arm_idx < 0:
		_invalidate_applied_poses()
		return
	if _chest_idx < 0:
		_chest_idx = maxi(sk.find_bone("Chest"), 0)
	if _palm_axis == Vector3.ZERO:
		_palm_axis = (sk.get_bone_global_rest(_left_hand_idx).basis.inverse() * Vector3.DOWN).normalized()
	_right_palm_axis = (sk.get_bone_global_rest(_right_hand_idx).basis.inverse() * Vector3.DOWN).normalized()
	var chest := sk.get_bone_global_pose(_chest_idx).origin
	var box := _crate.box()
	var half := box.size * 0.5
	var middle := Vector3(chest.x * 0.5, chest.y - CRATE_DROP, chest.z + maxf(CRATE_ROOM + half.z, 0.34))
	var held := sk.global_transform * Transform3D(Basis.IDENTITY, middle)
	held = Transform3D(held.basis.orthonormalized(), held.origin)
	held.origin -= held.basis * box.get_center()
	var at := _crate.pose_for(held)
	_crate.global_transform = at
	var w := _crate.grip_weight()
	var local := sk.global_transform.affine_inverse() * at
	local.basis = local.basis.orthonormalized()
	for left: bool in [true, false]:
		var side := 1.0 if left else -1.0
		var palm := local.basis * Vector3(-side, 0.10, 0.0)
		var fingers := local.basis * Vector3(0.0, -0.42, 1.0)
		var hand := _hand_basis(fingers, palm, _palm_axis if left else _right_palm_axis)
		var on := local * (box.get_center() + Vector3(side * half.x, -half.y * 0.25, -minf(half.z * 0.15, 0.03)))
		var goal := Transform3D(hand, on - hand * LongGunHold.PALM - palm.normalized() * LongGunHold.PALM_DEPTH)
		var upper := _left_upper_arm_idx if left else _right_upper_arm_idx
		var lower := _left_lower_arm_idx if left else _right_lower_arm_idx
		var wrist := _left_hand_idx if left else _right_hand_idx
		var now := sk.get_bone_global_pose(wrist)
		now.basis = now.basis.orthonormalized()
		_reach(sk, upper, lower, wrist, now.interpolate_with(goal, w), Vector3(side * 0.45, -0.85, -0.30))
	_applied_left_world_pose = sk.global_transform * sk.get_bone_global_pose(_left_hand_idx)
	_applied_right_world_pose = sk.global_transform * sk.get_bone_global_pose(_right_hand_idx)
	_applied_left_valid = true
	_applied_right_valid = true

## A hand whose fingers point along `fingers` and whose palm looks along `palm` (the left one, unless `axis` is the other palm's).
func _hand_basis(fingers: Vector3, palm: Vector3, axis := _palm_axis) -> Basis:
	palm = palm.normalized()
	fingers = fingers.slide(palm).normalized()
	var have := Basis(Vector3.UP.cross(axis).normalized(), Vector3.UP, axis.slide(Vector3.UP).normalized())
	have.x = have.y.cross(have.z)
	var want := Basis(fingers.cross(palm), fingers, palm)
	return want * have.inverse()

## Two bones to a wrist that is given with its turn; the elbow points to `pole`, the forearm takes half of the wrist's roll.
func _reach(sk: Skeleton3D, upper_id: int, lower_id: int, wrist_id: int, goal: Transform3D, pole: Vector3) -> void:
	var upper := sk.get_bone_global_pose(upper_id)
	var lower := sk.get_bone_global_pose(lower_id)
	var wrist := sk.get_bone_global_pose(wrist_id)
	var a := upper.origin.distance_to(lower.origin)
	var b := lower.origin.distance_to(wrist.origin)
	var reach := goal.origin - upper.origin
	if minf(a, b) < 0.001 or reach.length_squared() < 0.000001:
		return
	var axis := reach.normalized()
	var d := clampf(reach.length(), absf(a - b) + 0.001, a + b - 0.001)
	var bend := pole.slide(axis)
	if bend.length_squared() < 0.000001:
		bend = Vector3.DOWN.slide(axis)
	var x := (a * a - b * b + d * d) / (2.0 * d)
	var elbow := upper.origin + axis * x + bend.normalized() * sqrt(maxf(0.0, a * a - x * x))
	upper.basis = Basis(Quaternion((lower.origin - upper.origin).normalized(), (elbow - upper.origin).normalized())) * upper.basis
	sk.set_bone_global_pose(upper_id, upper)
	lower = sk.get_bone_global_pose(lower_id)
	wrist = sk.get_bone_global_pose(wrist_id)
	var end := upper.origin + axis * d
	var along := (end - elbow).normalized()
	lower.origin = elbow
	lower.basis = Basis(Quaternion((wrist.origin - lower.origin).normalized(), along)) * lower.basis
	# Roll of the hand against a straight wrist, seen along the forearm.
	var straight := lower.basis * (sk.get_bone_global_rest(lower_id).basis.inverse() * sk.get_bone_global_rest(wrist_id).basis)
	var turn := Quaternion((goal.basis.orthonormalized() * straight.orthonormalized().inverse()).orthonormalized())
	if turn.w < 0.0:
		turn = -turn
	var roll := 2.0 * atan2(Vector3(turn.x, turn.y, turn.z).dot(along), turn.w)
	lower.basis = Basis(along, wrapf(roll, -PI, PI) * 0.5) * lower.basis
	sk.set_bone_global_pose(lower_id, lower)
	sk.set_bone_global_pose(wrist_id, Transform3D(goal.basis.orthonormalized(), end))

func _rim_offset() -> Vector3:
	# Forward is vehicle +Z, so 9 o'clock is vehicle +X, even on a slope.
	return Basis(_rim_axis, deg_to_rad(steer_angle_deg)) * steering_wheel_target.basis.x.normalized() * RIM_RADIUS

func _process_steering_ik(sk: Skeleton3D) -> void:
	if _spine_idx < 0 or _left_upper_arm_idx < 0 or _right_upper_arm_idx < 0 or _left_lower_arm_idx < 0 or _right_lower_arm_idx < 0:
		_invalidate_applied_poses()
		return
	var inv := sk.global_transform.affine_inverse()
	var angle := deg_to_rad(steer_angle_deg)
	var roll := Basis((inv.basis * _rim_axis).normalized(), angle)
	# Follow the far side of the tilted wheel with the torso. At the sedan's
	# normal 35 degree lock this is a 6 degree lean. Keep elbows pointing down.
	var lean := Basis((inv.basis * steering_wheel_target.basis.x).normalized(), 0.32 * sin(angle) * sin(angle))
	var spine := sk.get_bone_global_pose(_spine_idx)
	spine.basis = lean * spine.basis
	sk.set_bone_global_pose(_spine_idx, spine)
	var wrist_turn := roll * lean.transposed()
	var centre := inv * steering_wheel_target.origin
	var offset := inv.basis * _rim_offset()
	if _cross_hands:
		offset = -offset
	_steer_arm(sk, _left_upper_arm_idx, _left_lower_arm_idx, _left_hand_idx, centre + offset, wrist_turn)
	_steer_arm(sk, _right_upper_arm_idx, _right_lower_arm_idx, _right_hand_idx, centre - offset, wrist_turn)
	_applied_left_world_pose = sk.global_transform * sk.get_bone_global_pose(_left_hand_idx)
	_applied_right_world_pose = sk.global_transform * sk.get_bone_global_pose(_right_hand_idx)
	_applied_left_valid = true
	_applied_right_valid = true

func _steer_arm(sk: Skeleton3D, upper: int, lower: int, hand: int, grip: Vector3, turn: Basis) -> void:
	var wrist := sk.get_bone_global_pose(hand)
	wrist.basis = turn * wrist.basis
	sk.set_bone_global_pose(hand, wrist)
	_solve_arm(sk, upper, lower, hand, grip - wrist.basis * PALM, Basis.IDENTITY)

## The rigid grip offset is relative to the right-hand attachment.
func set_pistol_mode(grip_in_hand: Transform3D, direction: Vector3, strength: float) -> void:
	ik_mode = "pistol"
	_grip_in_hand = grip_in_hand
	_aim_direction = direction
	_aim_strength = strength

## Sets steering IK mode with the wheel centre and the normal of the drawn rim.
func set_steering_mode(wheel_target: Transform3D, rim_axis: Vector3, angle_deg: float) -> void:
	ik_mode = "steering"
	steering_wheel_target = wheel_target
	_rim_axis = rim_axis.normalized()
	steer_angle_deg = angle_deg
	_invalidate_applied_poses()

## Clears IK mode (returns to pure animation).
func clear_ik() -> void:
	ik_mode = "none"
	_invalidate_applied_poses()

## Marks the cached IK outputs as unavailable until the next successful modifier run.
func _invalidate_applied_poses() -> void:
	_applied_left_valid = false
	_applied_right_valid = false

## Resolves and caches the hand bone indices. This is also used by validators
## when the modifier is disabled, so a sabotage yields a finite measured error
## against the animated hand pose instead of an INF sentinel.
func _ensure_bone_indices(sk: Skeleton3D) -> bool:
	if _left_hand_idx < 0:
		_spine_idx = sk.find_bone("Spine")
		_left_hand_idx = sk.find_bone("LeftHand")
		_right_hand_idx = sk.find_bone("RightHand")
		_left_lower_arm_idx = sk.find_bone("LeftLowerArm")
		_right_lower_arm_idx = sk.find_bone("RightLowerArm")
		_left_upper_arm_idx = sk.find_bone("LeftUpperArm")
		_right_upper_arm_idx = sk.find_bone("RightUpperArm")
	return _left_hand_idx >= 0 and _right_hand_idx >= 0

## Returns the world-space hand poses actually applied by the modifier and their
## validity flags. A disabled modifier has no valid applied pose, so validators
## can distinguish a real IK result from the live animation pose.
func get_applied_hand_poses() -> Dictionary:
	return {
		"left_valid": _applied_left_valid,
		"right_valid": _applied_right_valid,
		"left": _applied_left_world_pose,
		"right": _applied_right_world_pose,
	}

## Returns current position errors for validation (left, right).
## If the modifier has no valid applied pose (for example under sabotage), this
## measures the live animated hand bones against the same targets. The result is
## therefore a finite position error that proves the hands missed the wheel.
func get_position_errors() -> Vector2:
	var sk := get_skeleton()
	if sk == null or not _ensure_bone_indices(sk):
		return Vector2(INF, INF)

	var left_error = 0.0
	var right_error = 0.0

	if ik_mode == "pistol":
		var right_world := _applied_right_world_pose if _applied_right_valid else sk.global_transform * sk.get_bone_global_pose(_right_hand_idx)
		var support_pos := right_world.origin + (right_world.basis * _grip_in_hand.basis) * SUPPORT_WRIST
		right_error = (right_world * _grip_in_hand).origin.distance_to(pistol_grip_target.origin)
		var left_world = _applied_left_world_pose
		if not _applied_left_valid:
			left_world = sk.global_transform * sk.get_bone_global_pose(_left_hand_idx)
		left_error = left_world.origin.distance_to(support_pos)
	elif ik_mode == "long":
		if not _applied_left_valid:
			return Vector2(INF, INF)
		left_error = palm_world.distance_to(fore_world)
		right_error = (_applied_right_world_pose * _grip_in_hand).origin.distance_to(gun_world.origin)
	elif ik_mode == "steering":
		var offset := _rim_offset()
		var left_world = _applied_left_world_pose
		var right_world = _applied_right_world_pose
		if not _applied_left_valid:
			left_world = sk.global_transform * sk.get_bone_global_pose(_left_hand_idx)
		if not _applied_right_valid:
			right_world = sk.global_transform * sk.get_bone_global_pose(_right_hand_idx)
		left_error = (left_world * PALM).distance_to(steering_wheel_target.origin + offset)
		right_error = (right_world * PALM).distance_to(steering_wheel_target.origin - offset)
	else:
		return Vector2(INF, INF)

	return Vector2(left_error, right_error)
