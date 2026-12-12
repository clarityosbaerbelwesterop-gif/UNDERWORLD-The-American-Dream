# UNDERWORLD - Foot-IK for humanoids (T-ANIM-01 Teil 2).
#
# A SkeletonModifier3D that adjusts foot placement on uneven terrain (stairs, slopes, curbs).
# It runs AFTER the AnimationTree has posed the skeleton. The modifier only moves the feet
# vertically to maintain ground contact while preserving the animated hip/knee motion.
#
# It has to be a child of the Skeleton3D it modifies - SkeletonModifier3D only accepts its parent.
# CharacterVisual creates it there.
#
# Gate requirement: foot sliding ≤ 1 cm (validated by test_foot_slip.gd).
# Sabotage: UW_FOOT_IK_SABOTAGE=1 disables the modifier (tests must FAIL).

class_name FootIK
extends SkeletonModifier3D

## Maximum vertical adjustment per foot (metres). Prevents snapping through geometry.
@export var max_adjustment := 0.3
## Raycast distance downwards from the animated foot position to find ground.
@export var ray_distance := 0.5
## Collision mask for ground detection (World = 1, Characters = 4, Vehicles = 8).
@export var ground_mask := 1 | 4 | 8
## Smoothing factor for foot height adjustments (1/s).
@export var smoothing_rate := 15.0
## Foot sliding threshold for gate validation (metres). Gate requires ≤ 0.01.
@export var slip_threshold := 0.01

## Internal: current foot target heights (smoothed).
var _left_foot_target_z := 0.0
var _right_foot_target_z := 0.0
## Internal: last grounded foot positions for slip detection.
var _left_foot_last_pos := Vector3()
var _right_foot_last_pos := Vector3()
## Internal: accumulated slip distance this frame.
var _left_slip_accum := 0.0
var _right_slip_accum := 0.0
## Internal: foot bone indices.
var _left_foot_idx := -1
var _right_foot_idx := -1
var _left_lower_leg_idx := -1
var _right_lower_leg_idx := -1

## Sabotage flag cache.
static var _sabotage_foot_ik: int = -1

static func _is_sabotaged() -> bool:
	if _sabotage_foot_ik < 0:
		_sabotage_foot_ik = 1 if OS.is_debug_build() and OS.get_environment("UW_FOOT_IK_SABOTAGE").strip_edges() == "1" else 0
	return _sabotage_foot_ik == 1

func _process_modification_with_delta(delta: float) -> void:
	if _is_sabotaged():
		return

	var sk := get_skeleton()
	if sk == null:
		return

	# Cache bone indices on first run.
	if _left_foot_idx < 0:
		_left_foot_idx = sk.find_bone("LeftFoot")
		_right_foot_idx = sk.find_bone("RightFoot")
		_left_lower_leg_idx = sk.find_bone("LeftLowerLeg")
		_right_lower_leg_idx = sk.find_bone("RightLowerLeg")
		if _left_foot_idx < 0 or _right_foot_idx < 0:
			return

	# Get animated foot positions in world space.
	var left_foot_global = sk.global_transform * sk.get_bone_global_pose(_left_foot_idx)
	var right_foot_global = sk.global_transform * sk.get_bone_global_pose(_right_foot_idx)

	# Raycast down from each foot to find ground.
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.new()
	query.collision_mask = ground_mask
	# Skeleton3D doesn't have collision, but its owner might. Use owner if it's a CollisionObject3D.
	var owner := sk.get_parent()
	query.exclude = [owner.get_rid()] if owner is CollisionObject3D else []

	# Left foot
	query.from = left_foot_global.origin + Vector3.UP * 0.05
	query.to = query.from - Vector3.UP * ray_distance
	var hit = space_state.intersect_ray(query)
	var left_target_z = left_foot_global.origin.z
	if hit:
		left_target_z = hit.position.z

	# Right foot
	query.from = right_foot_global.origin + Vector3.UP * 0.05
	query.to = query.from - Vector3.UP * ray_distance
	hit = space_state.intersect_ray(query)
	var right_target_z = right_foot_global.origin.z
	if hit:
		right_target_z = hit.position.z

	# Smooth the target heights.
	_left_foot_target_z = lerpf(_left_foot_target_z, left_target_z, minf(smoothing_rate * delta, 1.0))
	_right_foot_target_z = lerpf(_right_foot_target_z, right_target_z, minf(smoothing_rate * delta, 1.0))

	# Clamp adjustment to max_adjustment.
	var left_animated_z = left_foot_global.origin.z
	var right_animated_z = right_foot_global.origin.z
	var left_adjust = clampf(_left_foot_target_z - left_animated_z, -max_adjustment, max_adjustment)
	var right_adjust = clampf(_right_foot_target_z - right_animated_z, -max_adjustment, max_adjustment)

	# Apply vertical offset to foot bones (in local space).
	# We modify the bone pose position, not rotation.
	var left_pose = sk.get_bone_global_pose(_left_foot_idx)
	var right_pose = sk.get_bone_global_pose(_right_foot_idx)

	# Offset in global space, then convert to local bone space.
	left_pose.origin.z += left_adjust
	right_pose.origin.z += right_adjust

	sk.set_bone_global_pose(_left_foot_idx, left_pose)
	sk.set_bone_global_pose(_right_foot_idx, right_pose)

	# Slip detection: track horizontal foot movement while grounded.
	# A foot is "grounded" if its animated Z is close to the target Z.
	if absf(left_animated_z - _left_foot_target_z) < 0.02:
		if _left_foot_last_pos != Vector3():
			var slip = (left_foot_global.origin - _left_foot_last_pos).length()
			slip = sqrt(maxf(0.0, slip * slip - (left_foot_global.origin.z - _left_foot_last_pos.z) * (left_foot_global.origin.z - _left_foot_last_pos.z)))
			_left_slip_accum += slip
		_left_foot_last_pos = left_foot_global.origin
	else:
		_left_foot_last_pos = Vector3()
		_left_slip_accum = 0.0

	if absf(right_animated_z - _right_foot_target_z) < 0.02:
		if _right_foot_last_pos != Vector3():
			var slip = (right_foot_global.origin - _right_foot_last_pos).length()
			slip = sqrt(maxf(0.0, slip * slip - (right_foot_global.origin.z - _right_foot_last_pos.z) * (right_foot_global.origin.z - _right_foot_last_pos.z)))
			_right_slip_accum += slip
		_right_foot_last_pos = right_foot_global.origin
	else:
		_right_foot_last_pos = Vector3()
		_right_slip_accum = 0.0

## Returns accumulated slip for this frame (metres). Used by test_foot_slip.gd.
func get_frame_slip() -> Vector2:
	return Vector2(_left_slip_accum, _right_slip_accum)

## Resets slip accumulators (called at clip boundaries).
func reset_slip() -> void:
	_left_slip_accum = 0.0
	_right_slip_accum = 0.0
	_left_foot_last_pos = Vector3()
	_right_foot_last_pos = Vector3()

## Returns true if foot sliding exceeds threshold (gate check).
func exceeds_slip_threshold() -> bool:
	return _left_slip_accum >= slip_threshold or _right_slip_accum >= slip_threshold
