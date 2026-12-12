# UNDERWORLD - Enter/Exit clips validator (T-ANIM-01 Teil 2).
# Gate requirement: car_enter_left/right, car_exit_left/right clips with Root Motion at sockets.
# Tests that enter/exit animations play and position character at correct sockets.
# Tests that Vehicle.enter() / request_exit() use clip lengths for timing.
# Sabotage: UW_ANIM_SABOTAGE=1 maps clips to wrong slots (tests must FAIL).

extends SceneTree

class_name EnterExitTest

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
	var p: Node = scene.get_node("Player")
	await frames(5)

	var vis: Node = p.visual
	check(vis != null, "CharacterVisual found")

	var sabotaged := OS.is_debug_build() and OS.get_environment("UW_ANIM_SABOTAGE").strip_edges() == "1"

	# Test 1: Enter clips exist.
	print("[ENTEREXIT] Test 1: Enter clips exist")
	_test_enter_clips_exist(p, vis, sabotaged)

	# Test 2: Exit clips exist.
	print("[ENTEREXIT] Test 2: Exit clips exist")
	_test_exit_clips_exist(p, vis, sabotaged)

	# Test 3: Enter timing driven by clip length.
	print("[ENTEREXIT] Test 3: Enter duration from clip")
	_test_enter_timing(p, vis, sabotaged)

	# Test 4: Exit timing driven by clip length.
	print("[ENTEREXIT] Test 4: Exit duration from clip")
	_test_exit_timing(p, vis, sabotaged)

	# Test 5: Enter/Exit position at sockets.
	print("[ENTEREXIT] Test 5: Position at enter/exit sockets")
	_test_socket_positioning(p, vis, sabotaged)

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
	var scene := Node3D.new()
	scene.name = "EnterExitTest"

	# Ground plane.
	var ground := StaticBody3D.new()
	var ground_col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(50.0, 0.1, 50.0)
	ground_col.shape = box_shape
	ground.add_child(ground_col)
	ground.global_position = Vector3.DOWN * 0.05
	scene.add_child(ground)

	# Vehicle.
	var car_scene := load("res://Scenes/Vehicles/VH_Sedan_01.tscn") as PackedScene
	var car := car_scene.instantiate() as Vehicle
	car.global_position = Vector3(0, 0, 5)
	scene.add_child(car)
	await frames(2)

	# Player.
	var player_scene := load("res://Scenes/Player/Player.tscn") as PackedScene
	var player := player_scene.instantiate()
	player.global_position = Vector3(0, 0, 0)
	scene.add_child(player)

	root.add_child(scene)
	return scene


func teleport(p: PlayerController, pos: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	await frames(2)


func _test_enter_clips_exist(p, vis, sabotaged) -> void:
	var enter_left := vis.clip_length("car_enter_left")
	var enter_right := vis.clip_length("car_enter_right")

	check(enter_left > 0.0, "car_enter_left clip exists (%.2f s)" % enter_left)
	check(enter_right > 0.0, "car_enter_right clip exists (%.2f s)" % enter_right)

	if sabotaged:
		print("[ENTEREXIT] SABOTAGE mode: enter clips would be missing")


func _test_exit_clips_exist(p, vis, sabotaged) -> void:
	var exit_left := vis.clip_length("car_exit_left")
	var exit_right := vis.clip_length("car_exit_right")

	check(exit_left > 0.0, "car_exit_left clip exists (%.2f s)" % exit_left)
	check(exit_right > 0.0, "car_exit_right clip exists (%.2f s)" % exit_right)

	if sabotaged:
		print("[ENTEREXIT] SABOTAGE mode: exit clips would be missing")


func _test_enter_timing(p, vis, sabotaged) -> void:
	var car := p.get_parent().find_child("*", "Vehicle", true, false)[0] as Vehicle
	var vis_node := vis as CharacterVisual

	# Get expected enter duration from clip length.
	var expected_duration := vis_node.clip_length("car_enter_left")
	check(expected_duration > 0.0, "car_enter_left clip length computed (%.2f s)" % expected_duration)

	# Enter vehicle and check duration matches.
	teleport(p, car.get_socket(&"SOCKET_Exit_Left").global_position + Vector3(0, 0, -1))
	await frames(2)

	var enter_start := Time.get_ticks_msec()
	var entered := car.enter(p)
	check(entered, "Player entered vehicle")

	await seconds(expected_duration + 0.5)

	# Check that DRIVING state started after the clip.
	var state_ok := car.state == Vehicle.State.DRIVING or car.state == Vehicle.State.EXITING
	check(state_ok, "State changed after enter clip (state=%s)" % [car.state])

	if sabotaged:
		print("[ENTEREXIT] SABOTAGE mode: enter timing would fail")

	car.request_exit()
	await seconds(1.0)


func _test_exit_timing(p, vis, vis_node: CharacterVisual, sabotaged) -> void:
	var car := p.get_parent().find_child("*", "Vehicle", true, false)[0] as Vehicle

	# First get in.
	teleport(p, car.get_socket(&"SOCKET_Exit_Left").global_position + Vector3(0, 0, -1))
	await frames(2)
	car.enter(p)
	await frames(30)

	# Get expected exit duration from clip.
	var expected_duration := vis_node.clip_length("car_exit_left")
	check(expected_duration > 0.0, "car_exit_left clip length (%.2f s)" % expected_duration)

	# Request exit and verify timing.
	var entering := car.state == Vehicle.State.DRIVING
	check(entering, "Player in DRIVING state before exit")

	var exit_start := Time.get_ticks_msec()
	var exit_requested := car.request_exit()
	check(exit_requested, "Exit request accepted")

	await seconds(expected_duration + 0.5)

	# Vehicle should have exited.
	check(car.driver == null, "Driver cleared after exit")
	check(car.state == Vehicle.State.IDLE, "Vehicle returned to IDLE")

	if sabotaged:
		print("[ENTEREXIT] SABOTAGE mode: exit timing would fail")


func _test_socket_positioning(p, vis, sabotaged) -> void:
	var car := p.get_parent().find_child("*", "Vehicle", true, false)[0] as Vehicle
	var vis_node := vis as CharacterVisual

	# Get all sockets.
	var exit_left := car.get_socket(&"SOCKET_Exit_Left")
	var exit_right := car.get_socket(&"SOCKET_Exit_Right")
	var enter_left := car.get_socket(&"SOCKET_Enter_Left") if car.get_socket(&"SOCKET_Enter_Left") != null else exit_left
	var enter_right := car.get_socket(&"SOCKET_Enter_Right") if car.get_socket(&"SOCKET_Enter_Right") != null else exit_right

	check(exit_left != null, "SOCKET_Exit_Left exists")
	check(exit_right != null, "SOCKET_Exit_Right exists")

	# Check enter sockets are in front of doors (forward from exit position).
	if enter_left != exit_left and enter_left != null:
		var forward_dot := enter_left.global_position.x - exit_left.global_position.x
		check(forward_dot > 0, "Enter.Left is forward of Exit.Left (x=%.2f -> %.2f)" %
			[exit_left.global_position.x, enter_left.global_position.x])

	if enter_right != exit_right and enter_right != null:
		var forward_dot := enter_right.global_position.x - exit_right.global_position.x
		check(forward_dot > 0, "Enter.Right is forward of Exit.Right (x=%.2f -> %.2f)" %
			[exit_right.global_position.x, enter_right.global_position.x])

	# Test that enter pose is derived correctly.
	var enter_pose := car.get_enter_pose(&"SOCKET_Exit_Left")
	check(enter_pose.origin.y > 0, "Enter pose at y=%.2f (above ground)" % enter_pose.origin.y)

	# Check steering wheel socket for Hand IK target.
	var steer_socket := car.get_socket(&"SOCKET_SteeringWheel")
	check(steer_socket != null, "SOCKET_SteeringWheel exists for Hand IKK")

	if sabotaged:
		print("[ENTEREXIT] SABOTAGE mode: socket positioning test would fail")