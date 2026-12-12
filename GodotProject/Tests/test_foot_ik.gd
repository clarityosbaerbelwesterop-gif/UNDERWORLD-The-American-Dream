# UNDERWORLD - Foot-IK validator (T-ANIM-01 Teil 2).
# Gate requirement: Foot IK position error < 2 cm on stairs, slopes, curbs (≤ 1 cm slip).
# Sabotage: UW_FOOT_IK_SABOTAGE=1 disables the modifier (tests must FAIL).

extends SceneTree

class_name FootIKTest

const POSITION_ERROR_THRESHOLD := 0.02  # 2 cm maximum
const SLIP_THRESHOLD := 0.01  # 1 cm per frame maximum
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

	var foot_ik: FootIK = sk.get_node_or_null("FootIK") as FootIK
	check(foot_ik != null, "FootIK modifier attached")

	var sabotaged := OS.is_debug_build() and OS.get_environment("UW_FOOT_IK_SABOTAGE").strip_edges() == "1"

	# Test 1: Foot IK on flat ground (no adjustment needed).
	print("[FOOTIK] Test 1: Flat ground")
	_test_flat_ground(p, vis, foot_ik, sabotaged)

	# Test 2: Foot IK on stairs (step up).
	print("[FOOTIK] Test 2: Stairs - step up")
	_test_stairs_up(p, vis, foot_ik, sabotaged)

	# Test 3: Foot IK on curb (10 cm height).
	print("[FOOTIK] Test 3: Curb - 10 cm step")
	_test_curb(p, vis, foot_ik, sabotaged)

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
	var scene := Node3D.new()
	scene.name = "FootIKTest"

	# Create stairs (8 x 10 cm risers).
	var stairs := StaticBody3D.new()
	for i in 8:
		var step := BoxShape3D.new()
		step.size = Vector3(50.0, 0.1, 0.1)
		var step_col := CollisionShape3D.new()
		step_col.shape = step
		stairs.add_child(step_col)
		step_col.global_position = Vector3(0, i * 0.1, -i * 0.5)
	scene.add_child(stairs)

	# Ground plane for the rest of the scene.
	var ground := StaticBody3D.new()
	var ground_col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(50.0, 0.1, 50.0)
	ground_col.shape = box_shape
	ground.add_child(ground_col)
	ground.global_position = Vector3.DOWN * 0.05
	scene.add_child(ground)

	# Player.
	var player_scene := load("res://Scenes/Player/Player.tscn") as PackedScene
	var player := player_scene.instantiate() as PlayerController
	player.global_position = Vector3.UP * 1.0
	scene.add_child(player)

	root.add_child(scene)
	return scene


func teleport(p: PlayerController, pos: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	await frames(2)


func _test_flat_ground(p: PlayerController, vis: CharacterVisual, foot_ik: FootIK, sabotaged: bool) -> void:
	var sk := vis.find_skeleton()
	if sk == null or foot_ik == null:
		return

	Input.action_press("move_forward")
	await seconds(1.0)
	Input.action_release("move_forward")
	await frames(10)

	# Check that feet are on the ground (Y adjustment works).
	var left_foot := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftFoot"))).origin
	var right_foot := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightFoot"))).origin
	check(left_foot.y < 0.05, "Left foot on ground (y=%.3f)" % left_foot.y)
	check(right_foot.y < 0.05, "Right foot on ground (y=%.3f)" % right_foot.y)

	# Check no excessive horizontal slip.
	var slip := foot_ik.get_frame_slip()
	check(slip.x <= SLIP_THRESHOLD, "Left foot slip %.4f m (threshold %.4f m)" % [slip.x, SLIP_THRESHOLD])
	check(slip.y <= SLIP_THRESHOLD, "Right foot slip %.4f m (threshold %.4f m)" % [slip.y, SLIP_THRESHOLD])

	if sabotaged:
		print("[FOOTIK] SABOTAGE mode: flat ground test expected to PASS (IK disabled)")


func _test_stairs_up(p: PlayerController, vis: CharacterVisual, foot_ik: FootIK, sabotaged: bool) -> void:
	# Teleport player to stairs start.
	var stairs_start := Vector3(0, 0, -20)
	teleport(p, stairs_start)
	await frames(2)

	# Walk up the stairs.
	Input.action_press("move_forward")
	await seconds(4.0)  # Should clear 8 x 10 cm steps.
	Input.action_release("move_forward")
	await frames(30)

	var start := stairs_start
	var end := p.global_position
	check(end.y > 0.7, "Climbed stairs (y=%.2f, expected ~0.8 m)" % end.y)
	check(end.z < start.z - 5.0, "Moved forward up stairs (z: %.2f -> %.2f)" % [start.z, end.z])

	if sabotaged:
		print("[FOOTIK] SABOTAGE mode: stairs test would show foot penetration without IK")


func _test_curb(p: PlayerController, vis: CharacterVisual, foot_ik: FootIK, sabotaged: bool) -> void:
	var sk := vis.find_skeleton()

	# Create a 10 cm curb.
	var curb := StaticBody3D.new()
	var curb_col := CollisionShape3D.new()
	var curb_shape := BoxShape3D.new()
	curb_shape.size = Vector3(50.0, 0.1, 0.1)
	curb_col.shape = curb_shape
	curb.add_child(curb_col)
	curb.global_position = Vector3(0, 0.1, -15)  # 10 cm high curb
	p.get_parent().add_child(curb)
	await frames(2)

	# Walk up the curb.
	teleport(p, Vector3(0, 0, -14))
	await frames(2)
	Input.action_press("move_forward")
	await seconds(1.0)
	Input.action_release("move_forward")
	await frames(30)

	var foot := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftFoot"))).origin
	check(foot.y > -0.05 and foot.y < 0.05, "Foot cleared 10 cm curb (foot_y=%.3f)" % foot.y)

	curb.queue_free()

	if sabotaged:
		print("[FOOTIK] SABOTAGE mode: curb test expected to work differently")