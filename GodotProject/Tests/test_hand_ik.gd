# UNDERWORLD - Hand-IK validator (T-ANIM-01 Teil 2).
# Gate requirement: Hand IK position error < 2 cm for the pistol support hand and for both
# hands on the steering wheel (which follows steer_angle_deg).
# Sabotage (debug builds only): UW_HAND_IK_SABOTAGE=1 disables the modifier -> the steering
# checks at non-zero angles must FAIL with rc=1; a normal run stays PASS.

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
	var scene := await _spawn_test_scene()
	var p: Node = scene.get_node("Player")

	var vis: Node = p.visual
	var sk: Skeleton3D = vis.find_skeleton()
	check(sk != null, "Skeleton3D found")

	var hand_ik: Node = sk.get_node_or_null("HandIK") if sk != null else null
	check(hand_ik != null, "HandIK modifier attached")

	# Test 1: Pistol support hand IK (aiming with pistol).
	print("[HANDIK] Test 1: Pistol support hand")
	await _test_pistol_ik(p, vis, hand_ik)

	# Test 2: Steering wheel IK (seated as driver).
	print("[HANDIK] Test 2: Steering wheel")
	await _test_steering_ik(p, vis, hand_ik)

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


func _test_pistol_ik(p: Node, vis: Node, hand_ik: Node) -> void:
	# Pistol is already equipped in Player.tscn (Weapon node under PT_SOCKET_RightHand_Weapon).
	# Enable aim.
	Input.action_press("aim")
	await frames(60)  # Let player land + IK converge to the grip target (< 2 cm).

	var errors: Vector2 = hand_ik.get_position_errors()
	var applied: Dictionary = hand_ik.get_applied_hand_poses()
	print("[HANDIK] Pistol: left_error=%.6f m, right_error=%.6f m" % [errors.x, errors.y])

	# The support hand must have a real modifier output. Without this validity
	# contract an animated pose that happens to line up could hide a disabled IK.
	check(bool(applied.get("left_valid", false)),
		"Pistol support hand has an applied IK pose")
	# Support hand (left) must sit on the grip within the threshold. A disabled
	# modifier has no applied pose and must expose that as an IK error.
	check(errors.x <= POSITION_ERROR_THRESHOLD,
		"Pistol support hand error %.6f m exceeds 2 cm threshold" % errors.x)
	check(errors.y <= POSITION_ERROR_THRESHOLD,
		"Pistol primary hand error %.6f m exceeds 2 cm threshold" % errors.y)

	Input.action_release("aim")
	await frames(2)


func _test_steering_ik(p: Node, vis: Node, hand_ik: Node) -> void:
	# Create a vehicle and seat the player as driver.
	var car_scene := load("res://Scenes/Vehicles/VH_Sedan_01.tscn") as PackedScene
	var car: Vehicle = car_scene.instantiate()
	root.add_child(car)
	car.position = Vector3(0.0, 0.5, 2.0)
	await frames(2)

	# VH_Sedan_01 has no SOCKET_* nodes in its scene, so enter() cannot find an
	# enter/exit socket and returns false. Add them here (CR-1 / T-ART-04 v1).
	var exit_l := Marker3D.new()
	exit_l.name = "SOCKET_Exit_Left"
	exit_l.position = Vector3(-1.2, 0.0, 0.0)
	var exit_r := Marker3D.new()
	exit_r.name = "SOCKET_Exit_Right"
	exit_r.position = Vector3(1.2, 0.0, 0.0)
	var enter_l := Marker3D.new()
	enter_l.name = "SOCKET_Enter_Left"
	enter_l.position = Vector3(-1.2, 0.0, 1.0)
	var enter_r := Marker3D.new()
	enter_r.name = "SOCKET_Enter_Right"
	enter_r.position = Vector3(1.2, 0.0, 1.0)
	var seat := Marker3D.new()
	seat.name = "SOCKET_Seat_Driver"
	seat.position = Vector3(0.0, 0.0, -0.5)
	var model: Node3D = car.model
	model.add_child(exit_l)
	model.add_child(exit_r)
	model.add_child(enter_l)
	model.add_child(enter_r)
	model.add_child(seat)
	car.sockets["SOCKET_Exit_Left"] = exit_l
	car.sockets["SOCKET_Exit_Right"] = exit_r
	car.sockets["SOCKET_Enter_Left"] = enter_l
	car.sockets["SOCKET_Enter_Right"] = enter_r
	car.sockets["SOCKET_Seat_Driver"] = seat
	check(seat.get_parent() == car.model,
		"Driver seat socket is parented under the vehicle model")
	check(CharacterVisual.find_vehicle_ancestor(seat) == car,
		"Vehicle resolved through the seat socket ancestor chain")
	await frames(2)

	# Move the player to the enter socket so get_enter_distance() is within range.
	p.global_position = enter_l.global_position
	p.velocity = Vector3.ZERO
	await frames(2)

	# Enter vehicle.
	var entered: bool = car.enter(p)
	check(entered, "Player entered vehicle")

	# Wait for enter sequence: ENTERING -> DRIVING -> set_seated (called on state change).
	var wait := 0
	while not vis.is_seated() and wait < 180:
		await frames(1)
		wait += 1
	check(vis.is_seated(), "Player seated")
	check(vis.seated_slot == "sit_driver", "Player in driver seat")
	await frames(2)
	check(hand_ik.ik_mode == "steering", "Hand-IK steering mode engaged")

	# Simulate steering: the wheel (and with it the IK hand targets) rotates.
	var steer_angles := [0.0, 45.0, -45.0, 90.0, -90.0, 0.0]
	for angle in steer_angles:
		car.steer_angle_deg = angle
		await frames(5)  # Let IK converge.

		var errors: Vector2 = hand_ik.get_position_errors()
		var applied: Dictionary = hand_ik.get_applied_hand_poses()
		print("[HANDIK] Steering %.0f deg: left_error=%.6f m, right_error=%.6f m" %
			[angle, errors.x, errors.y])

		check(is_finite(errors.x) and is_finite(errors.y),
			"Steering position errors are finite at %.0f deg" % angle)
		check(bool(applied.get("left_valid", false)),
			"Steering left hand has an applied IK pose at %.0f deg" % angle)
		check(bool(applied.get("right_valid", false)),
			"Steering right hand has an applied IK pose at %.0f deg" % angle)
		check(errors.x <= POSITION_ERROR_THRESHOLD,
			"Steering left hand error %.6f m exceeds 2 cm at %.0f deg" % [errors.x, angle])
		check(errors.y <= POSITION_ERROR_THRESHOLD,
			"Steering right hand error %.6f m exceeds 2 cm at %.0f deg" % [errors.y, angle])

	# Exit vehicle.
	car.request_exit()
	await frames(30)
	car.queue_free()
	await frames(2)


func _spawn_test_scene() -> Node:
	# The scene joins the tree FIRST - setting global_position on a node that is not
	# inside the tree logs engine errors, and the gate fails on any ERROR line.
	var scene := Node3D.new()
	scene.name = "HandIKTest"
	root.add_child(scene)

	# Ground plane.
	var ground := StaticBody3D.new()
	var ground_col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(50.0, 0.1, 50.0)
	ground_col.shape = box_shape
	ground.add_child(ground_col)
	scene.add_child(ground)
	ground.position = Vector3.DOWN * 0.05

	# Player.
	var player_scene := load("res://Scenes/Player/Player.tscn") as PackedScene
	var player := player_scene.instantiate()
	scene.add_child(player)
	player.position = Vector3.UP * 1.0
	await frames(5)  # Let player settle onto the ground before IK checks.

	return scene
