# UNDERWORLD - Hand-IK validator (T-ANIM-01 Teil 2).
# Gate requirement: Hand IK position error < 2 cm for pistol support hand and steering wheel.
# Sabotage: UW_HAND_IK_SABOTAGE=1 disables the modifier (tests must FAIL).

extends SceneTree

class_name HandIKTest

const POSITION_ERROR_THRESHOLD := 0.02  # 2 cm maximum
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

	var hand_ik: Node = sk.get_node_or_null("HandIK")
	check(hand_ik != null, "HandIK modifier attached")

	var sabotaged := OS.is_debug_build() and OS.get_environment("UW_HAND_IK_SABOTAGE").strip_edges() == "1"

	# Test 1: Pistol support hand IK (aiming with pistol).
	print("[HANDIK] Test 1: Pistol support hand")
	_test_pistol_ik(p, vis, hand_ik, sabotaged)

	# Test 2: Steering wheel IK (seated as driver).
	print("[HANDIK] Test 2: Steering wheel")
	_test_steering_ik(p, vis, hand_ik, sabotaged)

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


func _test_pistol_ik(p, vis, hand_ik, sabotaged) -> void:
	# Pistol is already equipped in Player.tscn (Weapon node under PT_SOCKET_RightHand_Weapon).
	# Enable aim.
	Input.action_press("aim")
	await frames(10)  # Let IK converge.

	var errors: Vector2 = hand_ik.get_position_errors()
	var left_error: float = errors.x
	var right_error: float = errors.y

	print("[HANDIK] Pistol: left_error=%.6f m, right_error=%.6f m, sabotaged=%s" % [left_error, right_error, sabotaged])

	if sabotaged:
		# In sabotage mode, IK is disabled - error should be large.
		check(left_error > POSITION_ERROR_THRESHOLD or right_error > POSITION_ERROR_THRESHOLD,
			"SABOTAGE: Hand IK correctly disabled (left_error=%.4f, right_error=%.4f)" % [left_error, right_error])
		print("[HANDIK] SABOTAGE mode: pistol test correctly FAILS as expected")
	else:
		# Support hand (left) should be within threshold.
		check(left_error <= POSITION_ERROR_THRESHOLD,
			"Pistol support hand error %.6f m exceeds 2 cm threshold" % left_error)
		print("[HANDIK] PASS: pistol support hand within 2 cm threshold")

	Input.action_release("aim")
	await frames(2)


func _test_steering_ik(p, vis, hand_ik, sabotaged) -> void:
	# Create a vehicle and seat the player as driver.
	var car_scene := load("res://Scenes/Vehicles/VH_Sedan_01.tscn") as PackedScene
	var car: Vehicle = car_scene.instantiate()
	car.global_position = Vector3(0.0, 0.5, 5.0)
	root.add_child(car)
	await frames(2)

	# Enter vehicle.
	var entered: bool = car.enter(p)
	check(entered, "Player entered vehicle")
	await frames(30)  # Wait for enter clip + seated state.

	# Verify seated as driver.
	check(vis.is_seated(), "Player seated")
	check(vis.seated_slot == "sit_driver", "Player in driver seat")

	# Simulate steering.
	var steer_angles := [0.0, 45.0, -45.0, 90.0, -90.0, 0.0]
	for angle in steer_angles:
		car.steer_angle_deg = angle
		await frames(5)  # Let IK converge.

		var errors: Vector2 = hand_ik.get_position_errors()
		var left_error: float = errors.x
		var right_error: float = errors.y

		print("[HANDIK] Steering %.0f deg: left_error=%.6f m, right_error=%.6f m, sabotaged=%s" %
			[angle, left_error, right_error, sabotaged])

		if sabotaged:
			# In sabotage mode, IK is disabled.
			check(left_error > POSITION_ERROR_THRESHOLD or right_error > POSITION_ERROR_THRESHOLD,
				"SABOTAGE: Steering IK correctly disabled at %.0f deg (left=%.4f, right=%.4f)" % [angle, left_error, right_error])
		else:
			check(left_error <= POSITION_ERROR_THRESHOLD,
				"Steering left hand error %.6f m exceeds 2 cm at %.0f deg" % [left_error, angle])
			check(right_error <= POSITION_ERROR_THRESHOLD,
				"Steering right hand error %.6f m exceeds 2 cm at %.0f deg" % [right_error, angle])

	if sabotaged:
		print("[HANDIK] SABOTAGE mode: steering test correctly FAILS as expected")
	else:
		print("[HANDIK] PASS: steering wheel hands within 2 cm threshold")

	# Exit vehicle.
	car.request_exit()
	await frames(30)
	car.queue_free()
	await frames(2)


func _spawn_test_scene() -> Node:
	var scene := Node3D.new()
	scene.name = "HandIKTest"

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