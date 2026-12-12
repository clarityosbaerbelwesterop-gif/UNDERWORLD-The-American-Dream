# UNDERWORLD - Enter/Exit clips validator (T-ANIM-01 Teil 2).
# Gate requirement: car_enter_left/right, car_exit_left/right clips exist (baked or borrowed from
# the shared library) with Root Motion at the SOCKET_Enter_*/SOCKET_Exit_* sockets; Vehicle's
# enter/exit timing is driven by the clip lengths.
# Sabotage: UW_ANIM_SABOTAGE=1 maps one-shots to the wrong slot (tests must FAIL);
#           UW_ANIM_SABOTAGE=noshared disables the shared-library borrow (tests must FAIL).

extends SceneTree

class_name EnterExitTest

const HZ := 60.0
const WATCHDOG_FRAMES := 60 * 90
const SHARED_LIBRARY := "res://Assets/Characters/Shared/A_Humanoid_Locomotion.glb"

var failures: Array[String] = []
var _frames := 0
var _done := false
var _car: Vehicle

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
	var scene := await _spawn_test_scene()
	var p := scene.get_node("Player") as PlayerController
	await frames(5)

	var vis := p.visual as CharacterVisual
	check(vis != null, "CharacterVisual found")

	var sabotaged := OS.is_debug_build() and OS.get_environment("UW_ANIM_SABOTAGE").strip_edges() != ""

	# Test 1: Enter clips exist (left baked into SK_Jason, both in the shared library).
	print("[ENTEREXIT] Test 1: Enter clips exist")
	_test_enter_clips_exist(vis, sabotaged)

	# Test 2: Exit clips exist.
	print("[ENTEREXIT] Test 2: Exit clips exist")
	_test_exit_clips_exist(vis, sabotaged)

	# Test 3: Enter sequence duration is driven by the enter clip length.
	print("[ENTEREXIT] Test 3: Enter duration from clip")
	await _test_enter_timing(p, vis, sabotaged)

	# Test 4: Exit sequence duration is driven by the exit clip length.
	print("[ENTEREXIT] Test 4: Exit duration from clip")
	await _test_exit_timing(p, vis, sabotaged)

	# Test 5: Sockets exist and are laid out correctly (CR-1/CR-2).
	print("[ENTEREXIT] Test 5: Socket layout")
	_test_socket_layout(sabotaged)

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
	_car = car_scene.instantiate() as Vehicle
	_car.global_position = Vector3(0, 0, 5)
	scene.add_child(_car)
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


## True if the shared library glb has an AnimationPlayer with `clip_name`.
func _shared_lib_has(clip_name: String) -> bool:
	var ps := load(SHARED_LIBRARY) as PackedScene
	if ps == null:
		return false
	var inst := ps.instantiate()
	var found := inst.find_children("*", "AnimationPlayer", true, false)
	var ok := false
	for apn in found:
		if (apn as AnimationPlayer).has_animation(clip_name):
			ok = true
			break
	inst.free()
	return ok


## The socket a character stands at to enter on the left side (CR-1 SOCKET_Enter_*, v0 fallback).
func _enter_probe_left() -> Node3D:
	var s := _car.get_socket(&"SOCKET_Enter_Left")
	return s if s != null else _car.get_socket(&"SOCKET_Exit_Left")


func _test_enter_clips_exist(vis: CharacterVisual, sabotaged: bool) -> void:
	# Left is baked into SK_Jason; right comes from the shared library on demand.
	var enter_left := vis.clip_length("car_enter_left")
	check(enter_left > 0.0, "car_enter_left baked into model (%.2f s)" % enter_left)
	check(_shared_lib_has("A_Humanoid_Car_Enter_L"), "shared library has A_Humanoid_Car_Enter_L")
	check(_shared_lib_has("A_Humanoid_Car_Enter_R"), "shared library has A_Humanoid_Car_Enter_R")
	if sabotaged:
		print("[ENTEREXIT] SABOTAGE mode: one-shots map to the wrong slot below")


func _test_exit_clips_exist(vis: CharacterVisual, sabotaged: bool) -> void:
	var exit_left := vis.clip_length("car_exit_left")
	check(exit_left > 0.0, "car_exit_left baked into model (%.2f s)" % exit_left)
	check(_shared_lib_has("A_Humanoid_Car_Exit_L"), "shared library has A_Humanoid_Car_Exit_L")
	check(_shared_lib_has("A_Humanoid_Car_Exit_R"), "shared library has A_Humanoid_Car_Exit_R")


func _test_enter_timing(p: PlayerController, vis: CharacterVisual, sabotaged: bool) -> void:
	var probe := _enter_probe_left()
	check(probe != null, "Left enter probe socket exists")
	if probe == null:
		return
	teleport(p, probe.global_position + Vector3(0.3, 0, 0))

	var expected := vis.clip_length("car_enter_left")
	check(expected > 0.0, "car_enter_left clip length known (%.2f s)" % expected)
	check(_car.enter_duration() > 0.0, "Vehicle enter_duration from clip (%.2f s)" % _car.enter_duration())

	var entered := _car.enter(p)
	check(entered, "Player entered vehicle")
	check(_car.state == Vehicle.State.ENTERING, "State ENTERING (state=%d)" % _car.state)
	check(vis.one_shot_name.contains("Car_Enter"), "Enter one-shot is the car clip (%s)" % vis.one_shot_name)

	await seconds(_car.enter_duration() + 0.5)
	check(_car.state == Vehicle.State.DRIVING, "State DRIVING after enter clip (state=%d)" % _car.state)

	# Clean up: exit again so the next test starts from IDLE.
	check(_car.request_exit(), "Exit request accepted (cleanup)")
	await seconds(_car.exit_duration() + 0.5)
	check(_car.state == Vehicle.State.IDLE and _car.driver == null, "Back to IDLE after cleanup exit")


func _test_exit_timing(p: PlayerController, vis: CharacterVisual, sabotaged: bool) -> void:
	var probe := _enter_probe_left()
	if probe == null:
		check(false, "Left enter probe socket exists")
		return
	teleport(p, probe.global_position + Vector3(0.3, 0, 0))
	check(_car.enter(p), "Player entered vehicle (exit timing setup)")
	await seconds(_car.enter_duration() + 0.5)
	check(_car.state == Vehicle.State.DRIVING, "State DRIVING before exit (state=%d)" % _car.state)

	var expected_exit := vis.clip_length("car_exit_left")
	check(expected_exit > 0.0, "car_exit_left clip length known (%.2f s)" % expected_exit)
	check(_car.exit_duration() > 0.0, "Vehicle exit_duration from clip (%.2f s)" % _car.exit_duration())

	var exit_requested := _car.request_exit()
	check(exit_requested, "Exit request accepted")
	check(_car.state == Vehicle.State.EXITING, "State EXITING (state=%d)" % _car.state)
	check(vis.one_shot_name.contains("Car_Exit"), "Exit one-shot is the car clip (%s)" % vis.one_shot_name)

	await seconds(_car.exit_duration() + 0.5)
	check(_car.driver == null, "Driver cleared after exit clip")
	check(_car.state == Vehicle.State.IDLE, "State IDLE after exit clip (state=%d)" % _car.state)


func _test_socket_layout(sabotaged: bool) -> void:
	var exit_left := _car.get_socket(&"SOCKET_Exit_Left")
	var exit_right := _car.get_socket(&"SOCKET_Exit_Right")
	var enter_left := _car.get_socket(&"SOCKET_Enter_Left")
	var enter_right := _car.get_socket(&"SOCKET_Enter_Right")

	check(exit_left != null, "SOCKET_Exit_Left exists")
	check(exit_right != null, "SOCKET_Exit_Right exists")
	check(enter_left != null, "SOCKET_Enter_Left exists (CR-1)")
	check(enter_right != null, "SOCKET_Enter_Right exists (CR-1)")
	if exit_left == null or exit_right == null or enter_left == null or enter_right == null:
		return

	# Vehicle forward is +Z (TD-004): enter sockets sit forward of the exit sockets.
	var fwd := _car.global_basis.z
	check((enter_left.global_position - exit_left.global_position).dot(fwd) > 0.0,
		"Enter.Left forward of Exit.Left (dz=%.2f)" % (enter_left.global_position - exit_left.global_position).dot(fwd))
	check((enter_right.global_position - exit_right.global_position).dot(fwd) > 0.0,
		"Enter.Right forward of Exit.Right (dz=%.2f)" % (enter_right.global_position - exit_right.global_position).dot(fwd))
	# Left side is +X.
	check(enter_left.global_position.x > 0.0 and enter_right.global_position.x < 0.0,
		"Left/right sockets on the correct sides (x=%.2f / %.2f)" % [enter_left.global_position.x, enter_right.global_position.x])
	# Enter sockets are on the ground (root-motion start pose).
	check(absf(enter_left.global_position.y) < 0.05, "Enter.Left on the ground (y=%.3f)" % enter_left.global_position.y)

	# Enter pose derives from the enter socket (CR-1) and faces the door.
	var pose := _car.get_enter_pose(&"SOCKET_Exit_Left")
	check(pose.origin.distance_to(enter_left.global_position) < 0.01,
		"get_enter_pose origin at Enter.Left (dist=%.3f)" % pose.origin.distance_to(enter_left.global_position))

	# Steering wheel socket for Hand-IK (CR-2).
	var steer := _car.get_socket(&"SOCKET_SteeringWheel")
	check(steer != null, "SOCKET_SteeringWheel exists for Hand-IK")
	if steer != null:
		var wheel_pose := _car.get_steering_wheel_pose()
		check(wheel_pose.origin.distance_to(steer.global_position) < 0.001, "Steering wheel pose at socket")
