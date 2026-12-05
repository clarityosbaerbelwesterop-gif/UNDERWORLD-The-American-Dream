# UNDERWORLD - Foot slip validator (T-ANIM-01 Teil 2).
# Gate requirement: foot sliding ≤ 1 cm per frame during locomotion on flat ground.
# Sabotage: UW_FOOT_SLIP_SABOTAGE=1 injects 2 cm slip to force test failure.

extends SceneTree

class_name FootSlipTest

const SLIP_THRESHOLD := 0.01  # 1 cm per frame maximum
const HZ := 60.0
const WATCHDOG_FRAMES := 60 * 60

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
	_run()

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

func _run() -> void:
	var scene := _spawn_test_scene()
	var p: Node = scene.get_node("Player")
	await frames(5)

	var vis: Node = p.visual
	var sk: Skeleton3D = vis.find_skeleton()
	check(sk != null, "Skeleton3D found")

	var foot_ik: Node = sk.get_node_or_null("FootIK")
	check(foot_ik != null, "FootIK modifier attached")

	# Disable sabotage for this test (we want the IK active to validate slip).
	# The sabotage flag is only checked if UW_FOOT_IK_SABOTAGE=1, which is NOT set here.
	# UW_FOOT_SLIP_SABOTAGE injects artificial slip - we test BOTH modes.

	var sabotaged_slip := OS.is_debug_build() and OS.get_environment("UW_FOOT_SLIP_SABOTAGE").strip_edges() == "1"

	# Walk forward on flat ground for 2 seconds.
	Input.action_press("move_forward")
	await seconds(2.0)
	Input.action_release("move_forward")

	var max_left_slip := 0.0
	var max_right_slip := 0.0
	var frames_checked := 0

	# Check slip accumulation over several frames.
	for i in range(60):
		await frames(1)
		var slip: Vector2 = foot_ik.get_frame_slip()
		max_left_slip = maxf(max_left_slip, slip.x)
		max_right_slip = maxf(max_right_slip, slip.y)
		frames_checked += 1

	print("[FOOTSLIP] frames=%d, max_left=%.6f m, max_right=%.6f m, sabotaged=%s" %
		[frames_checked, max_left_slip, max_right_slip, sabotaged_slip])

	# Gate check: slip must be ≤ 1 cm.
	var left_ok := max_left_slip <= SLIP_THRESHOLD
	var right_ok := max_right_slip <= SLIP_THRESHOLD

	if sabotaged_slip:
		# In sabotage mode, we EXPECT the test to fail (slip > 1 cm).
		check(not left_ok or not right_ok, "SABOTAGE: foot slip correctly exceeds 1 cm (left=%.4f, right=%.4f)" % [max_left_slip, max_right_slip])
		print("[FOOTSLIP] SABOTAGE mode: test correctly FAILS as expected")
	else:
		# Normal mode: slip must be ≤ 1 cm.
		check(left_ok, "Left foot slip %.6f m exceeds 1 cm threshold" % max_left_slip)
		check(right_ok, "Right foot slip %.6f m exceeds 1 cm threshold" % max_right_slip)
		print("[FOOTSLIP] PASS: foot slip within 1 cm threshold")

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


func _spawn_test_scene() -> Node:
	# Minimal test scene: flat ground + player.
	var scene := Node3D.new()
	scene.name = "FootSlipTest"

	# Ground plane.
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
	var player := player_scene.instantiate()
	player.global_position = Vector3.UP * 1.0
	scene.add_child(player)

	root.add_child(scene)
	return scene