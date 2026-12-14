# UNDERWORLD - Foot-IK validator (T-ANIM-01 Teil 2).
# Gate requirement: Foot IK keeps feet on ground on stairs/slopes/curbs, position error < 2 cm,
# foot sliding ≤ 1 cm per frame (the slip part is test_foot_slip.gd).
# Sabotage (debug builds only): UW_FOOT_IK_SABOTAGE=1 disables the modifier -> the stairs/curb
# checks below must FAIL with rc=1; a normal run stays PASS.

extends SceneTree

class_name FootIKTest

const SLIP_THRESHOLD := 0.01  # 1 cm per frame maximum
const ANKLE_HEIGHT := 0.095  # Modelled foot-bone origin above the sole/contact surface
const PLACEMENT_ERROR_THRESHOLD := 0.02  # 2 cm absolute placement error
const HZ := 60.0
const WATCHDOG_FRAMES := 60 * 120

var failures: Array[String] = []
var _frames := 0
var _done := false

func check(cond: bool, msg: String) -> void:
	if cond:
		print("[GPTEST][PASS] ", msg)
	else:
		print("[GPTEST][FAIL] ", msg)
		failures.append(msg)

func _initialize() -> void:
	_run_all()

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames > WATCHDOG_FRAMES and not _done:
		print("[GPTEST][FAIL] watchdog")
		quit(1)
	return false

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func seconds(s: float) -> void:
	await frames(int(round(s * HZ)))

func _run_all() -> void:
	var scene := _spawn_test_scene()
	var p: PlayerController = scene.get_node("Player") as PlayerController
	await frames(5)

	var vis: CharacterVisual = p.visual
	var sk: Skeleton3D = vis.find_skeleton()
	check(sk != null, "Skeleton3D found")

	var foot_ik: FootIK = sk.get_node_or_null("FootIK") as FootIK if sk != null else null
	check(foot_ik != null, "FootIK modifier attached")

	# Test 1: Foot IK on flat ground (no adjustment needed, no slip).
	print("[FOOTIK] Test 1: Flat ground")
	await _test_flat_ground(p, vis, foot_ik)

	# Test 2: Foot IK on stairs (step up).
	print("[FOOTIK] Test 2: Stairs - step up")
	await _test_stairs_up(p, vis, foot_ik)

	# Test 3: Foot IK on curb (10 cm height).
	print("[FOOTIK] Test 3: Curb - 10 cm step")
	await _test_curb(p, vis, foot_ik)

	scene.queue_free()
	await frames(2)

	_done = true
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[GPTEST]   - ", f)
		quit(1)


func _spawn_test_scene() -> Node3D:
	# The scene joins the tree FIRST - setting global_position on a node that is not
	# inside the tree logs engine errors, and the gate fails on any ERROR line.
	var scene := Node3D.new()
	scene.name = "FootIKTest"
	root.add_child(scene)

	# Ground plane near the player spawn and curb (Tests 1 & 3: flat ground only).
	# Covers z from -15 to 15. No overlap with the stairs (z <= -17).
	var ground := StaticBody3D.new()
	var ground_col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(50.0, 0.1, 30.0)
	ground_col.shape = box_shape
	ground.add_child(ground_col)
	scene.add_child(ground)
	ground.position = Vector3(0, -0.05, 0.0)  # covers z from -15 to 15

	# Player.
	var player_scene := load("res://Scenes/Player/Player.tscn") as PackedScene
	var player := player_scene.instantiate() as PlayerController
	scene.add_child(player)
	player.position = Vector3(0, 1.0, 5.0)

	return scene


func teleport(p: PlayerController, pos: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	await frames(2)


## Raycasts the ground height straight below `x`/`z` (metres, y of the highest hit top).
func ground_height_at(sk: Skeleton3D, x: float, z: float) -> float:
	var space_state := sk.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = 1  # World
	query.from = Vector3(x, 5.0, z)
	query.to = Vector3(x, -5.0, z)
	var hit := space_state.intersect_ray(query)
	return hit.position.y if hit else -5.0


## Absolute error between the applied ankle origin and the contacted surface.
## The surface itself is not the expected ankle height: the rig's ankle origin
## is ANKLE_HEIGHT above the sole/contact point.
func placement_error(foot_y: float, surface_y: float) -> float:
	return absf((foot_y - surface_y) - ANKLE_HEIGHT)


## Foot positions actually written by FootIK. Godot re-evaluates the animation
## tracks after SkeletonModifier3D, so get_bone_global_pose() alone cannot prove
## that the IK correction was applied.
func applied_foot_positions(foot_ik: FootIK) -> Dictionary:
	return foot_ik.get_applied_foot_positions()


func _test_flat_ground(p: PlayerController, vis: CharacterVisual, foot_ik: FootIK) -> void:
	if foot_ik == null:
		return
	var sk := vis.find_skeleton()

	Input.action_press("move_forward")
	await seconds(1.0)
	Input.action_release("move_forward")
	await frames(10)

	var applied := applied_foot_positions(foot_ik)
	var left_foot: Vector3 = applied.get("left", Vector3.ZERO)
	var right_foot: Vector3 = applied.get("right", Vector3.ZERO)
	var left_surface := ground_height_at(sk, left_foot.x, left_foot.z)
	var right_surface := ground_height_at(sk, right_foot.x, right_foot.z)
	var left_error := placement_error(left_foot.y, left_surface)
	var right_error := placement_error(right_foot.y, right_surface)
	check(bool(applied.get("valid", false)), "FootIK applied a measured pose")
	check(left_error <= PLACEMENT_ERROR_THRESHOLD,
		"Left foot placement error %.4f m (foot_y=%.3f, surface_y=%.3f)" % [left_error, left_foot.y, left_surface])
	check(right_error <= PLACEMENT_ERROR_THRESHOLD,
		"Right foot placement error %.4f m (foot_y=%.3f, surface_y=%.3f)" % [right_error, right_foot.y, right_surface])

	var slip := foot_ik.get_frame_slip()
	check(slip.x <= SLIP_THRESHOLD, "Left foot slip %.4f m (threshold %.4f m)" % [slip.x, SLIP_THRESHOLD])
	check(slip.y <= SLIP_THRESHOLD, "Right foot slip %.4f m (threshold %.4f m)" % [slip.y, SLIP_THRESHOLD])


func _test_stairs_up(p: PlayerController, vis: CharacterVisual, foot_ik: FootIK) -> void:
	var sk := vis.find_skeleton()
	# Stairs surrogate: elevated platform at y ≈ 0.8 (top of an 8×10 cm stair flight).
	# Tests that Foot-IK keeps feet on the step surface at height (no sinking).
	# Player is teleported onto the platform (player-controller step-up is T-GP-01c,
	# not part of the Foot-IK gate); the IK must then hold feet on the surface.
	var platform := StaticBody3D.new()
	var platform_col := CollisionShape3D.new()
	var platform_shape := BoxShape3D.new()
	platform_shape.size = Vector3(100.0, 0.1, 100.0)  # large enough to never walk off
	platform_col.shape = platform_shape
	platform.add_child(platform_col)
	p.get_parent().add_child(platform)
	platform.position = Vector3(0, 0.85, 0.0)  # top at y=0.9
	await frames(2)

	# Teleport player onto the platform.
	await teleport(p, Vector3(0, 1.0, -17.0))
	await frames(10)  # Let player settle onto the platform surface.

	var py := p.global_position.y
	check(py > 0.7 and py < 1.0, "Player on step surface (y=%.2f)" % py)

	# Walk on the platform; Foot-IK must keep feet on the step surface.
	Input.action_press("move_forward")
	await seconds(4.0)
	Input.action_release("move_forward")
	await frames(30)

	# While on the steps both applied ankles must be exactly one rig ankle-height
	# above the contacted step surface. A lower-bound-only check would accept an
	# ankle incorrectly placed directly on the surface; without Foot-IK no valid
	# applied pose exists and this fails.
	var applied := applied_foot_positions(foot_ik)
	var lf: Vector3 = applied.get("left", Vector3.ZERO)
	var rf: Vector3 = applied.get("right", Vector3.ZERO)
	var lg := ground_height_at(sk, lf.x, lf.z)
	var rg := ground_height_at(sk, rf.x, rf.z)
	var left_error := placement_error(lf.y, lg)
	var right_error := placement_error(rf.y, rg)
	check(bool(applied.get("valid", false)), "FootIK applied a pose on the step")
	check(left_error <= PLACEMENT_ERROR_THRESHOLD,
		"Left foot step placement error %.4f m (foot_y=%.3f, surface_y=%.3f)" % [left_error, lf.y, lg])
	check(right_error <= PLACEMENT_ERROR_THRESHOLD,
		"Right foot step placement error %.4f m (foot_y=%.3f, surface_y=%.3f)" % [right_error, rf.y, rg])

	platform.queue_free()
	await frames(2)


func _test_curb(p: PlayerController, vis: CharacterVisual, foot_ik: FootIK) -> void:
	var sk := vis.find_skeleton()

	# 10 cm curb across the walking path.
	var curb := StaticBody3D.new()
	var curb_col := CollisionShape3D.new()
	var curb_shape := BoxShape3D.new()
	curb_shape.size = Vector3(50.0, 0.1, 0.2)
	curb_col.shape = curb_shape
	curb.add_child(curb_col)
	p.get_parent().add_child(curb)
	curb.position = Vector3(0, 0.05, -12.0)  # top at y = 0.10
	await frames(2)

	# Stand with both feet over the 20 cm curb strip. Sampling after the player
	# crossed it would only measure the lower ground and would miss the contact
	# placement this test is meant to validate.
	await teleport(p, Vector3(0, 0, -12.0))
	await frames(90)  # Let Foot-IK converge on the raised surface.

	var applied := applied_foot_positions(foot_ik)
	var lf: Vector3 = applied.get("left", Vector3.ZERO)
	var rf: Vector3 = applied.get("right", Vector3.ZERO)
	var lg := ground_height_at(sk, lf.x, lf.z)
	var rg := ground_height_at(sk, rf.x, rf.z)
	var left_error := placement_error(lf.y, lg)
	var right_error := placement_error(rf.y, rg)
	check(bool(applied.get("valid", false)), "FootIK applied a pose at the curb")
	check(absf(lg - 0.10) <= 0.001 and absf(rg - 0.10) <= 0.001,
		"Both feet contact the 10 cm curb (left_surface_y=%.3f, right_surface_y=%.3f)" % [lg, rg])
	check(left_error <= PLACEMENT_ERROR_THRESHOLD,
		"Left foot curb placement error %.4f m (foot_y=%.3f, surface_y=%.3f)" % [left_error, lf.y, lg])
	check(right_error <= PLACEMENT_ERROR_THRESHOLD,
		"Right foot curb placement error %.4f m (foot_y=%.3f, surface_y=%.3f)" % [right_error, rf.y, rg])

	curb.queue_free()
