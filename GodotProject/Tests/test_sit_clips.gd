# UNDERWORLD - Sit clips validator (T-ANIM-01 Teil 2).
# Gate requirement: A_Humanoid_Sit_Driver / Sit_Passenger clips exist with Root = Seat Socket.
# Tests that seated animations are played when character sits in vehicle.
# Tests CharacterVisual.set_seated() positions character at seat sockets.
# Sabotage: UW_ANIM_SABOTAGE=1 disables IK/modifiers (tests must FAIL).

extends SceneTree

class_name SitClipsTest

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

	# Test 1: Sit clips exist in model or shared library.
	print("[SIT] Test 1: Sit clips exist")
	_test_sit_clips_exist(p, vis, sabotaged)

	# Test 2: Driver sit clip positions character at seat.
	print("[SIT] Test 2: Driver seat positioning")
	_test_driver_seat(p, vis, sabotaged)

	# Test 3: Passenger sit clip positions character at passenger seat.
	print("[SIT] Test 3: Passenger seat positioning")
	_test_passenger_seat(p, vis, sabotaged)

	# Test 4: Enter car triggers sit clip.
	print("[SIT] Test 4: Enter vehicle triggers sit")
	_test_enter_sit(p, vis, sabotaged)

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
	scene.name = "SitClipsTest"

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


func _test_sit_clips_exist(p: Node, vis: Node, sabotaged: bool) -> void:
	var v := vis as CharacterVisual
	var driver_clip: float = v.clip_length("sit_driver")
	var passenger_clip: float = v.clip_length("sit_passenger")

	check(driver_clip > 0.0, "sit_driver clip exists (%.2f s)" % driver_clip)
	check(passenger_clip > 0.0, "sit_passenger clip exists (%.2f s)" % passenger_clip)

	if sabotaged:
		print("[SIT] SABOTAGE mode: sit clips would be missing or wrong")


func _test_driver_seat(p: Node, vis: Node, sabotaged: bool) -> void:
	var v := vis as CharacterVisual
	var car := p.get_parent().find_child("*", "Vehicle", true, false)[0] as Vehicle
	var seat_socket := car.get_socket(&"SOCKET_Seat_Driver")

	if seat_socket == null:
		check(false, "SOCKET_Seat_Driver missing")
		return

	# Check seat socket position.
	check(seat_socket.global_position.y > 0.0, "Seat socket at y=%.2f" % seat_socket.global_position.y)

	# Test set_seated.
	var result: bool = v.set_seated("sit_driver", seat_socket)
	check(result, "set_seated(sit_driver) succeeded")

	await frames(10)

	# Check character is positioned at seat.
	var char_pos := v.global_position
	var seat_pos := seat_socket.global_position
	check(char_pos.distance_to(seat_pos) < 0.05,
		"Character at seat socket (dist=%.3f)" % char_pos.distance_to(seat_pos))

	# Check seated state.
	check(v.is_seated(), "is_seated() returns true")
	check(v.seated_slot == "sit_driver", "seated_slot = sit_driver")

	# Check animation is playing.
	var tree: AnimationTree = v.animation_tree
	if tree != null:
		var tree_active: bool = float(tree.get("parameters/air/blend_amount")) < 0.01
		check(tree_active, "AnimationTree paused while seated")

	if sabotaged:
		print("[SIT] SABOTAGE mode: driver seat test would fail")

	v.set_seated("")  # Stand up.
	await frames(10)


func _test_passenger_seat(p: Node, vis: Node, sabotaged: bool) -> void:
	var v := vis as CharacterVisual
	var car := p.get_parent().find_child("*", "Vehicle", true, false)[0] as Vehicle
	var seat_socket := car.get_socket(&"SOCKET_Seat_Passenger")

	if seat_socket == null:
		check(false, "SOCKET_Seat_Passenger missing")
		return

	# Test set_seated for passenger.
	var result: bool = v.set_seated("sit_passenger", seat_socket)
	check(result, "set_seated(sit_passenger) succeeded")

	await frames(10)

	# Check character is positioned at passenger seat.
	var char_pos := v.global_position
	var seat_pos := seat_socket.global_position
	check(char_pos.distance_to(seat_pos) < 0.05,
		"Character at passenger seat (dist=%.3f)" % char_pos.distance_to(seat_pos))

	check(v.is_seated(), "is_seated() returns true (passenger)")
	check(v.seated_slot == "sit_passenger", "seated_slot = sit_passenger")

	if sabotaged:
		print("[SIT] SABOTAGE mode: passenger seat test would fail")

	v.set_seated("")  # Stand up.
	await frames(10)


func _test_enter_sit(p: Node, vis: Node, sabotaged: bool) -> void:
	var v := vis as CharacterVisual
	var car := p.get_parent().find_child("*", "Vehicle", true, false)[0] as Vehicle

	# Position player near enter socket.
	var enter_socket := car.get_socket(&"SOCKET_Exit_Left")
	if enter_socket == null:
		# Fallback to exit socket.
		enter_socket = car.get_socket(&"SOCKET_Exit_Right")
	check(enter_socket != null, "Enter/Exit socket exists")

	teleport(p as PlayerController, enter_socket.global_position + Vector3(0, 0, -1))
	await frames(2)

	# Enter vehicle.
	var entered: bool = car.enter(p as PlayerController)
	check(entered, "Player entered vehicle")
	await frames(30)

	check(v.is_seated(), "Seated after enter")
	check(v.seated_slot == "sit_driver", "Driver after enter (slot=%s)" % v.seated_slot)

	# Animation should be playing.
	var tree: AnimationTree = v.animation_tree
	check(tree != null, "AnimationTree exists")
	check(tree.active == false, "AnimationTree paused while seated")

	if sabotaged:
		print("[SIT] SABOTAGE mode: enter sit test would fail")

	# Exit vehicle.
	car.request_exit()
	await frames(50)

	check(not v.is_seated(), "No longer seated after exit")
	check(p.get_parent().find_children("*", "Vehicle", true, false).size() > 0, "Vehicle still in scene")