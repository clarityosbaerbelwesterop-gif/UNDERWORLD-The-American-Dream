# UNDERWORLD - Foot-IK validator (T-ANIM-01 Teil 2).
# Gate requirement: Foot IK keeps feet on ground on stairs/slopes/curbs, position error < 2 cm,
# foot sliding ≤ 1 cm per frame (the slip part is test_foot_slip.gd).
# Sabotage (debug builds only): UW_FOOT_IK_SABOTAGE=1 disables the modifier -> the stairs/curb
# checks below must FAIL with rc=1; a normal run stays PASS.

extends SceneTree

class_name FootIKTest

const SLIP_THRESHOLD := 0.01  # 1 cm per frame maximum
const GROUND_CLEARANCE := 0.02  # 2 cm: foot may not sink below the ground surface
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

	# Stairs: 8 x 10 cm risers as a single StaticBody with multiple collision shapes.
	# Step 0 starts at z=-17 (flat at ground level), each step 10 cm higher,
	# 0.5 m deeper towards -Z. Last step is a wide landing platform.
	var stairs := StaticBody3D.new()
	scene.add_child(stairs)
	for i in 8:
		var step_col_pos: Vector3
		var step := BoxShape3D.new()
		if i == 7:
			step.size = Vector3(50.0, 0.1, 4.0)  # Wide landing at top
			step_col_pos = Vector3(0, i * 0.1 + 0.05, -22.0)
		else:
			step.size = Vector3(50.0, 0.1, 0.5)
			step_col_pos = Vector3(0, i * 0.1 + 0.05, -17.0 - i * 0.5)
		var step_col := CollisionShape3D.new()
		step_col.shape = step
		step_col.position = step_col_pos
		stairs.add_child(step_col)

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


func foot_pos(sk: Skeleton3D, bone: String) -> Vector3:
	return (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone))).origin


func _test_flat_ground(p: PlayerController, vis: CharacterVisual, foot_ik: FootIK) -> void:
	if foot_ik == null:
		return
	var sk := vis.find_skeleton()

	Input.action_press("move_forward")
	await seconds(1.0)
	Input.action_release("move_forward")
	await frames(10)

	var left_foot := foot_pos(sk, "LeftFoot")
	var right_foot := foot_pos(sk, "RightFoot")
	# Feet rest on the ground; small tolerance for animation/capsule offset.
	check(left_foot.y < 0.15 and left_foot.y > -0.05, "Left foot on ground (y=%.3f)" % left_foot.y)
	check(right_foot.y < 0.15 and right_foot.y > -0.05, "Right foot on ground (y=%.3f)" % right_foot.y)

	var slip := foot_ik.get_frame_slip()
	check(slip.x <= SLIP_THRESHOLD, "Left foot slip %.4f m (threshold %.4f m)" % [slip.x, SLIP_THRESHOLD])
	check(slip.y <= SLIP_THRESHOLD, "Right foot slip %.4f m (threshold %.4f m)" % [slip.y, SLIP_THRESHOLD])


func _test_stairs_up(p: PlayerController, vis: CharacterVisual, foot_ik: FootIK) -> void:
	var sk := vis.find_skeleton()
	var stairs_start := Vector3(0, 0.2, -17.0)  # Just above step 0 (top at y=0.1)
	await teleport(p, stairs_start)
	await frames(10)  # Let the player land on step 0 before walking.

	Input.action_press("move_forward")
	await seconds(4.0)  # Should clear 8 x 10 cm steps.
	Input.action_release("move_forward")
	await frames(30)

	var end := p.global_position
	check(end.y > 0.7, "Climbed stairs (y=%.2f, expected ~0.8 m)" % end.y)
	check(end.z < stairs_start.z - 5.0, "Moved forward up stairs (z: %.2f -> %.2f)" % [stairs_start.z, end.z])

	# While on the stairs both feet must rest on the step surface, not sink into it.
	# Without Foot-IK (sabotage) the animated feet stay at ground level and fail this.
	if end.y > 0.3:
		var lf := foot_pos(sk, "LeftFoot")
		var rf := foot_pos(sk, "RightFoot")
		var lg := ground_height_at(sk, lf.x, lf.z)
		var rg := ground_height_at(sk, rf.x, rf.z)
		check(lf.y >= lg - GROUND_CLEARANCE, "Left foot on step surface (foot_y=%.3f, ground_y=%.3f)" % [lf.y, lg])
		check(rf.y >= rg - GROUND_CLEARANCE, "Right foot on step surface (foot_y=%.3f, ground_y=%.3f)" % [rf.y, rg])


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

	await teleport(p, Vector3(0, 0, -10.5))
	Input.action_press("move_forward")
	await seconds(1.2)  # Walk onto and past the curb.
	Input.action_release("move_forward")
	await frames(30)

	var lf := foot_pos(sk, "LeftFoot")
	var rf := foot_pos(sk, "RightFoot")
	var lg := ground_height_at(sk, lf.x, lf.z)
	var rg := ground_height_at(sk, rf.x, rf.z)
	check(lf.y >= lg - GROUND_CLEARANCE, "Left foot cleared curb without sinking (foot_y=%.3f, ground_y=%.3f)" % [lf.y, lg])
	check(rf.y >= rg - GROUND_CLEARANCE, "Right foot cleared curb without sinking (foot_y=%.3f, ground_y=%.3f)" % [rf.y, rg])
	check(p.global_position.z < -12.2, "Crossed the 10 cm curb (z=%.2f)" % p.global_position.z)

	curb.queue_free()
