# UNDERWORLD - Foot-IK for humanoids (T-ANIM-01 Teil 2).
#
# A SkeletonModifier3D that adjusts foot placement on uneven terrain (stairs, slopes, curbs).
# It runs AFTER the AnimationTree has posed the skeleton. The modifier only moves the feet
# vertically (world Y, Godot is Y-up) to maintain ground contact while preserving the
# animated hip/knee motion.
#
# It has to be a child of the Skeleton3D it modifies - SkeletonModifier3D only accepts its parent.
# CharacterVisual creates it there.
#
# Gate requirement: foot sliding ≤ 1 cm (validated by test_foot_slip.gd).
# Sabotage (debug builds only, negative controls - the tests must FAIL with rc=1):
#   UW_FOOT_IK_SABOTAGE=1   disables the modifier (test_foot_ik.gd stairs/curb checks go red)
#   UW_FOOT_IK_SABOTAGE=seat keeps the road rays active in the car (test_sit_clips.gd)
#   UW_FOOT_SLIP_SABOTAGE=1 injects 2 cm artificial slip (test_foot_slip.gd goes red)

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

## Internal: current foot target heights (smoothed, world Y).
var _left_foot_target_y := 0.0
var _right_foot_target_y := 0.0
## Internal: last grounded foot positions for slip detection.
var _left_foot_last_pos := Vector3()
var _right_foot_last_pos := Vector3()
## Internal: accumulated slip distance this frame.
var _left_slip_accum := 0.0
var _right_slip_accum := 0.0
## Internal: foot bone indices.
var _left_foot_idx := -1
var _right_foot_idx := -1

## World-space foot positions actually applied by this modifier.
## Godot re-evaluates the animation tracks after SkeletonModifier3D runs, so the live
## bone pose is not a reliable measurement of the IK result. Tests validate the
## positions passed to set_bone_global_pose() instead.
var _applied_left_world_pos := Vector3.ZERO
var _applied_right_world_pos := Vector3.ZERO
var _applied_valid := false
var _seated := false

## In a car the seat clip owns both legs. Ground rays can hit the road through the floor.
## Discard the last street contact as well: the exit may be on a different kerb.
func set_seated(value: bool) -> void:
	_seated = value and not (OS.is_debug_build() and OS.get_environment("UW_FOOT_IK_SABOTAGE") == "seat")
	_applied_valid = false
	reset_slip()

## Sabotage flag cache.
static var _sabotage_foot_ik: int = -1

static func _is_sabotaged() -> bool:
	if _sabotage_foot_ik < 0:
		_sabotage_foot_ik = 1 if OS.is_debug_build() and OS.get_environment("UW_FOOT_IK_SABOTAGE").strip_edges() == "1" else 0
	return _sabotage_foot_ik == 1

## Negative control for the slip validator: UW_FOOT_SLIP_SABOTAGE=1 injects 2 cm of
## artificial slip so the ≤ 1 cm gate check must FAIL (test_foot_slip.gd, rc=1).
static var _sabotage_slip: int = -1

static func _is_slip_sabotaged() -> bool:
	if _sabotage_slip < 0:
		_sabotage_slip = 1 if OS.is_debug_build() and OS.get_environment("UW_FOOT_SLIP_SABOTAGE").strip_edges() == "1" else 0
	return _sabotage_slip == 1

func _process_modification_with_delta(delta: float) -> void:
	if _seated or _is_sabotaged():
		_applied_valid = false
		return

	var sk := get_skeleton()
	if sk == null:
		_applied_valid = false
		return

	# Cache bone indices on first run.
	if _left_foot_idx < 0:
		_left_foot_idx = sk.find_bone("LeftFoot")
		_right_foot_idx = sk.find_bone("RightFoot")
		if _left_foot_idx < 0 or _right_foot_idx < 0:
			_applied_valid = false
			return

	# Get animated foot positions in world space (Y-up).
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
	var left_target_y = left_foot_global.origin.y
	if hit:
		left_target_y = hit.position.y

	# Right foot
	query.from = right_foot_global.origin + Vector3.UP * 0.05
	query.to = query.from - Vector3.UP * ray_distance
	hit = space_state.intersect_ray(query)
	var right_target_y = right_foot_global.origin.y
	if hit:
		right_target_y = hit.position.y

	# Smooth the target heights.
	var weight := minf(smoothing_rate * delta, 1.0) if _applied_valid else 1.0
	_left_foot_target_y = lerpf(_left_foot_target_y, left_target_y, weight)
	_right_foot_target_y = lerpf(_right_foot_target_y, right_target_y, weight)

	# Clamp adjustment to max_adjustment.
	var left_animated_y = left_foot_global.origin.y
	var right_animated_y = right_foot_global.origin.y
	var left_adjust = clampf(_left_foot_target_y - left_animated_y, -max_adjustment, max_adjustment)
	var right_adjust = clampf(_right_foot_target_y - right_animated_y, -max_adjustment, max_adjustment)

	# Apply vertical offset to foot bones (world Y).
	var left_pose = sk.get_bone_global_pose(_left_foot_idx)
	var right_pose = sk.get_bone_global_pose(_right_foot_idx)
	left_pose.origin.y += left_adjust
	right_pose.origin.y += right_adjust

	sk.set_bone_global_pose(_left_foot_idx, left_pose)
	sk.set_bone_global_pose(_right_foot_idx, right_pose)
	_applied_left_world_pos = (sk.global_transform * left_pose).origin
	_applied_right_world_pos = (sk.global_transform * right_pose).origin
	_applied_valid = true

	# Slip detection: track horizontal (X/Z) foot movement while grounded.
	# A foot is "grounded" if its animated Y is close to the target Y.
	if absf(left_animated_y - _left_foot_target_y) < 0.02:
		if _left_foot_last_pos != Vector3():
			var slip = (left_foot_global.origin - _left_foot_last_pos).length()
			var dy = left_foot_global.origin.y - _left_foot_last_pos.y
			slip = sqrt(maxf(0.0, slip * slip - dy * dy))
			_left_slip_accum += slip
		_left_foot_last_pos = left_foot_global.origin
	else:
		_left_foot_last_pos = Vector3()
		_left_slip_accum = 0.0

	if absf(right_animated_y - _right_foot_target_y) < 0.02:
		if _right_foot_last_pos != Vector3():
			var slip = (right_foot_global.origin - _right_foot_last_pos).length()
			var dy = right_foot_global.origin.y - _right_foot_last_pos.y
			slip = sqrt(maxf(0.0, slip * slip - dy * dy))
			_right_slip_accum += slip
		_right_foot_last_pos = right_foot_global.origin
	else:
		_right_foot_last_pos = Vector3()
		_right_slip_accum = 0.0

	# Negative control (UW_FOOT_SLIP_SABOTAGE=1): inject 2 cm of artificial slip.
	if _is_slip_sabotaged():
		_left_slip_accum += 0.02
		_right_slip_accum += 0.02

## Returns the world-space foot positions actually applied by the modifier.
## The returned validity flag is false when the modifier is disabled (including
## UW_FOOT_IK_SABOTAGE=1), so validators can distinguish a stale/live animation
## pose from a real IK result.
func get_applied_foot_positions() -> Dictionary:
	return {
		"valid": _applied_valid,
		"left": _applied_left_world_pos,
		"right": _applied_right_world_pos,
	}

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
