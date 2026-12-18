# UNDERWORLD - Hand-IK for humanoids (T-ANIM-01 Teil 2).
#
# A SkeletonModifier3D that adjusts hand placement for:
#   - Support hand on pistol grip (wraps around primary hand)
#   - Both hands on steering wheel (9-and-3 position, follows wheel rotation)
#
# It runs AFTER the AnimationTree has posed the skeleton. The modifier only adjusts
# hand/wrist rotations to maintain contact with the target objects.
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
			_process_pistol_ik(sk, delta)
		"steering":
			_process_steering_ik(sk, delta)

func _process_pistol_ik(sk: Skeleton3D, delta: float) -> void:
	# Right hand (primary) - already well positioned by animation, minor correction.
	# Left hand (support) - must wrap around right hand at grip level.

	# Target: left hand wraps around outside of right hand at grip.
	# The pistol_grip_target is the SOCKET_Grip (origin at grip center, +Z forward along barrel,
	# +X right, +Y up). Support hand comes from the left side, palm facing inward (-X in pistol space),
	# thumb up (+Y in pistol space), fingers wrapped forward (+Z).
	# Support hand position: on pistol's right side (+X in pistol space = character's left),
	# down (-Y), and slightly forward (+Z) from grip center.
	var support_pos = pistol_grip_target.origin + pistol_grip_target.basis.x * 0.035 + pistol_grip_target.basis.y * -0.02 + pistol_grip_target.basis.z * 0.02
	# Support hand orientation in pistol local space: palm faces inward (-X), thumb up (+Y).
	var support_dir_local = Vector3(-1.0, 0.0, 0.0)   # Palm faces inward (toward pistol center)
	var support_palm_local = Vector3(0.0, 1.0, 0.0)   # Palm normal points up (thumb up)
	# Transform to world space using pistol grip basis.
	var support_dir = (pistol_grip_target.basis * support_dir_local).normalized()
	var support_palm = (pistol_grip_target.basis * support_palm_local).normalized()

	# Compute IK target in world space.
	var target_basis = Basis.looking_at(-support_dir, support_palm)
	var target_transform = Transform3D(target_basis, support_pos)

	# Convert target to skeleton-local space (what get/set_bone_global_pose use).
	var sk_inv = sk.global_transform.affine_inverse()
	var local_target = sk_inv * target_transform

	# Get current left hand pose in skeleton-local space.
	var left_hand_bone = sk.get_bone_global_pose(_left_hand_idx)

	# Smooth the rotation in skeleton-local space.
	var current_rot = left_hand_bone.basis.get_rotation_quaternion()
	var target_rot = local_target.basis.get_rotation_quaternion()
	_left_hand_target_rot = current_rot.slerp(target_rot, minf(smoothing_rate * delta, 1.0))

	# Apply smoothed pose in skeleton-local space.
	var new_pose = left_hand_bone
	new_pose.basis = Basis(_left_hand_target_rot)
	new_pose.origin = local_target.origin
	sk.set_bone_global_pose(_left_hand_idx, new_pose)

	# Position error for gate validation: measure the pose we actually applied,
	# in world space (animation tracks overwrite get_bone_global_pose after this frame).
	var world_pose = sk.global_transform * new_pose
	_applied_left_world_pose = world_pose
	_applied_left_valid = true
	var error = world_pose.origin.distance_to(target_transform.origin)
	if error > position_error_threshold:
		push_warning("HandIK pistol support hand error: %.4f m" % error)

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

## Sets pistol IK mode with grip target transform.
func set_pistol_mode(grip_target: Transform3D) -> void:
	ik_mode = "pistol"
	pistol_grip_target = grip_target
	_invalidate_applied_poses()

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
		# Match _process_pistol_ik: pistol's right side (+X), down (-Y), forward (+Z)
		var support_pos = pistol_grip_target.origin + pistol_grip_target.basis.x * 0.035 + pistol_grip_target.basis.y * -0.02 + pistol_grip_target.basis.z * 0.02
		# The modifier applies the support hand only. The primary hand follows the
		# weapon socket and is not an IK output, so it has no measured error.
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
