# UNDERWORLD - Hand-IK for humanoids (T-ANIM-01 Teil 2).
#
# A SkeletonModifier3D that adjusts hand placement for:
#   - Support hand on pistol grip (wraps around primary hand)
#   - Both hands on steering wheel (9-and-3 position, follows wheel rotation)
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

## Current IK mode: "none", "pistol", "steering".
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
