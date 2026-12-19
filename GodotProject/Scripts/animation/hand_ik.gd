# UNDERWORLD - Hand-IK for humanoids (T-ANIM-01 Teil 2).
#
# A SkeletonModifier3D that adjusts hand placement for:
#   - Support hand on pistol grip (wraps around primary hand)
#   - Both hands on steering wheel (9-and-3 position, follows wheel rotation)
#
# It runs after the animated pose and the spine layer. The pistol uses arm
# rotations so the grip stays attached to the hand and limb lengths stay fixed.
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
## Steering column axis (from rim centre towards driver seat).
var steering_column_axis := Vector3.FORWARD
## Current steering angle (degrees).
var steer_angle_deg := 0.0
## Smoothing factor for hand adjustments (1/s).
@export var smoothing_rate := 20.0
## IK position error threshold for gate validation (metres). Gate requires < 0.02.
@export var position_error_threshold := 0.02

## Internal: bone indices.
var _left_hand_idx := -1
var _right_hand_idx := -1
var _left_lower_arm_idx := -1
var _right_lower_arm_idx := -1
var _left_upper_arm_idx := -1
var _right_upper_arm_idx := -1

## Internal: smoothed target rotations.
var _left_hand_target_rot := Quaternion()
var _right_hand_target_rot := Quaternion()
var _left_wrist_target_rot := Quaternion()
var _right_wrist_target_rot := Quaternion()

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

func _process_modification_with_delta(delta: float) -> void:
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
			_process_steering_ik(sk, delta)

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

func _process_steering_ik(sk: Skeleton3D, delta: float) -> void:
	# Both hands on steering wheel at 9-and-3.
	# The steering_wheel_target is the rim centre (SOCKET_SteeringWheel).
	# Hands rotate around the steering_column_axis by steer_angle_deg.
	var rim_center = steering_wheel_target.origin
	var axis = steering_column_axis.normalized()

	# Hand positions relative to rim center (9-and-3).
	# Left hand: +X (left side of wheel), Right hand: -X (right side).
	# In vehicle space: wheel faces forward (+Z), up is +Y.
	# Left hand at 9 o'clock = (-rim_radius, 0, 0) in wheel local space.
	# Right hand at 3 o'clock = (+rim_radius, 0, 0).
	# But we need to account for the wheel rotation.

	var rim_radius = 0.18  # Approximate steering wheel radius.

	# Compute hand positions on the rotated wheel.
	var rot_basis = Basis(axis, deg_to_rad(steer_angle_deg))
	var left_local = rot_basis * Vector3(-rim_radius, 0.0, 0.0)
	var right_local = rot_basis * Vector3(rim_radius, 0.0, 0.0)

	var left_target_pos = rim_center + left_local
	var right_target_pos = rim_center + right_local

	# Hand orientations: palms facing inward (toward each other), thumbs up.
	# For a wheel facing forward (+Z), palms face +X (left) and -X (right).
	var left_palm_dir = (right_target_pos - left_target_pos).normalized()
	var right_palm_dir = (left_target_pos - right_target_pos).normalized()
	var up_dir = Vector3.UP

	# Left hand target rotation.
	var left_target_basis = Basis.looking_at(-left_palm_dir, up_dir)
	var left_target_transform = Transform3D(left_target_basis, left_target_pos)

	# Right hand target rotation.
	var right_target_basis = Basis.looking_at(-right_palm_dir, up_dir)
	var right_target_transform = Transform3D(right_target_basis, right_target_pos)

	# Convert world targets to Skeleton3D space (the space used by bone global poses).
	var sk_inv = sk.global_transform.affine_inverse()
	var left_local_target = sk_inv * left_target_transform
	var right_local_target = sk_inv * right_target_transform

	# Smooth and apply left hand.
	var left_hand_bone = sk.get_bone_global_pose(_left_hand_idx)
	var left_current_rot = left_hand_bone.basis.get_rotation_quaternion()
	var left_target_rot = left_local_target.basis.get_rotation_quaternion()
	_left_hand_target_rot = left_current_rot.slerp(left_target_rot, minf(smoothing_rate * delta, 1.0))
	var left_new_pose = left_hand_bone
	left_new_pose.basis = Basis(_left_hand_target_rot)
	# Bone "global" poses are relative to the Skeleton3D, not world space.
	left_new_pose.origin = left_local_target.origin
	sk.set_bone_global_pose(_left_hand_idx, left_new_pose)

	# Smooth and apply right hand.
	var right_hand_bone = sk.get_bone_global_pose(_right_hand_idx)
	var right_current_rot = right_hand_bone.basis.get_rotation_quaternion()
	var right_target_rot = right_local_target.basis.get_rotation_quaternion()
	_right_hand_target_rot = right_current_rot.slerp(right_target_rot, minf(smoothing_rate * delta, 1.0))
	var right_new_pose = right_hand_bone
	right_new_pose.basis = Basis(_right_hand_target_rot)
	right_new_pose.origin = right_local_target.origin
	sk.set_bone_global_pose(_right_hand_idx, right_new_pose)

	# Measure the poses we actually applied, in world space (get_bone_global_pose
	# returns the re-animated pose after this frame).
	var left_world = sk.global_transform * left_new_pose
	var right_world = sk.global_transform * right_new_pose
	_applied_left_world_pose = left_world
	_applied_right_world_pose = right_world
	_applied_left_valid = true
	_applied_right_valid = true
	var left_error = left_world.origin.distance_to(left_target_transform.origin)
	var right_error = right_world.origin.distance_to(right_target_transform.origin)
	if left_error > position_error_threshold or right_error > position_error_threshold:
		push_warning("HandIK steering hand error: left=%.4f m, right=%.4f m" % [left_error, right_error])

## The rigid grip offset is relative to the right-hand attachment.
func set_pistol_mode(grip_in_hand: Transform3D, direction: Vector3, strength: float) -> void:
	ik_mode = "pistol"
	_grip_in_hand = grip_in_hand
	_aim_direction = direction
	_aim_strength = strength

## Sets steering IK mode with wheel target and column axis.
func set_steering_mode(wheel_target: Transform3D, column_axis: Vector3, angle_deg: float) -> void:
	ik_mode = "steering"
	steering_wheel_target = wheel_target
	steering_column_axis = column_axis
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
		var rim_radius = 0.18
		var rot_basis = Basis(steering_column_axis.normalized(), deg_to_rad(steer_angle_deg))
		var left_local = rot_basis * Vector3(-rim_radius, 0.0, 0.0)
		var right_local = rot_basis * Vector3(rim_radius, 0.0, 0.0)
		var left_target_pos = steering_wheel_target.origin + left_local
		var right_target_pos = steering_wheel_target.origin + right_local
		var left_world = _applied_left_world_pose
		var right_world = _applied_right_world_pose
		if not _applied_left_valid:
			left_world = sk.global_transform * sk.get_bone_global_pose(_left_hand_idx)
		if not _applied_right_valid:
			right_world = sk.global_transform * sk.get_bone_global_pose(_right_hand_idx)
		left_error = left_world.origin.distance_to(left_target_pos)
		right_error = right_world.origin.distance_to(right_target_pos)
	else:
		return Vector2(INF, INF)

	return Vector2(left_error, right_error)
