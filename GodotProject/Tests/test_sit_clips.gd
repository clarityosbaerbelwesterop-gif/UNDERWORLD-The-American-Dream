# UNDERWORLD - Sit clips validator (T-ANIM-01 Teil 2).
# Gate requirement: A_Humanoid_Sit_Driver / Sit_Passenger clips exist (shared library, borrowed
# on demand) with Root = Seat Socket; CharacterVisual.set_seated() pins the character to the
# SOCKET_Seat_* and Vehicle drives the sit clip on enter/exit.
# Sabotage: UW_ANIM_SABOTAGE=noshared disables the shared-library borrow (tests must FAIL).
# UW_FOOT_IK_SABOTAGE=seat pulls the boots to the street and stretches the lower legs.

extends SceneTree

class_name SitClipsTest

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

	var sabotaged := OS.is_debug_build() and OS.get_environment("UW_ANIM_SABOTAGE").strip_edges() == "noshared"

	# Test 1: Sit clips exist in the shared humanoid library.
	print("[SIT] Test 1: Sit clips exist in shared library")
	await _test_sit_clips_exist(vis, sabotaged)

	# Test 2: Driver seat positioning via set_seated().
	print("[SIT] Test 2: Driver seat positioning")
	await _test_driver_seat(vis, sabotaged)

	# Test 3: Passenger seat positioning via set_seated().
	print("[SIT] Test 3: Passenger seat positioning")
	await _test_passenger_seat(vis, sabotaged)

	# Test 4: Vehicle enter seats the driver, exit stands him up.
	print("[SIT] Test 4: Enter/exit drives sit state")
	await _test_enter_exit_sit(p, vis, sabotaged)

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
	scene.name = "SitClipsTest"

	# Ground plane.
	var ground := StaticBody3D.new()
	var ground_col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(50.0, 0.1, 50.0)
	ground_col.shape = box_shape
	ground.add_child(ground_col)
	ground.position = Vector3.DOWN * 0.05
	scene.add_child(ground)

	# Vehicle.
	var car_scene := load("res://Scenes/Vehicles/VH_Sedan_01.tscn") as PackedScene
	_car = car_scene.instantiate() as Vehicle
	_car.position = Vector3(0, 0, 5)
	scene.add_child(_car)
	await frames(2)

	# Player.
	var player_scene := load("res://Scenes/Player/Player.tscn") as PackedScene
	var player := player_scene.instantiate()
	player.position = Vector3(0, 0, 0)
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


func _test_sit_clips_exist(vis: CharacterVisual, sabotaged: bool) -> void:
	check(_shared_lib_has("A_Humanoid_Sit_Driver"), "shared library has A_Humanoid_Sit_Driver")
	check(_shared_lib_has("A_Humanoid_Sit_Passenger"), "shared library has A_Humanoid_Sit_Passenger")
	if sabotaged:
		print("[SIT] SABOTAGE noshared: borrow disabled, set_seated must fail below")


## Read the final pose on the skeleton signal. After the modifiers return, Godot restores
## the unmodified clip, hiding the extra 30 cm of travel in the old foot placement.
func _check_seated_legs(vis: CharacterVisual, label: String) -> void:
	var sk := vis.find_skeleton()
	var errors: Array[float] = []
	var measure := func():
		for side in ["Left", "Right"]:
			var foot := sk.find_bone(side + "Foot")
			var length := sk.get_bone_pose_position(foot).length()
			errors.append(absf(length - sk.get_bone_rest(foot).origin.length()))
	sk.skeleton_updated.connect(measure)
	await frames(12)
	sk.skeleton_updated.disconnect(measure)
	var worst := float(errors.max()) if not errors.is_empty() else INF
	check(worst < 0.001 and errors.size() >= 2, "%s: both lower legs retain their length (max error %.6f m)" % [label, worst])
	check(not vis.foot_ik.get_applied_foot_positions().valid, "%s: feet ignore the road while seated" % label)


func _test_driver_seat(vis: CharacterVisual, sabotaged: bool) -> void:
	var seat := _car.get_socket(&"SOCKET_Seat_Driver")
	check(seat != null, "SOCKET_Seat_Driver exists")
	if seat == null:
		return
	check(seat.global_position.y > 0.3, "Seat socket above ground (y=%.2f)" % seat.global_position.y)

	var result: bool = vis.set_seated("sit_driver", seat)
	check(result, "set_seated(sit_driver) succeeded")
	await frames(10)

	var dist := vis.global_position.distance_to(seat.global_position)
	check(dist < 0.05, "Character pinned at seat socket (dist=%.3f m)" % dist)
	check(vis.is_seated(), "is_seated() true")
	check(vis.seated_slot == "sit_driver", "seated_slot = sit_driver")
	check(vis.animation_tree != null and not vis.animation_tree.active, "AnimationTree paused while seated")
	check(vis.clip_length("sit_driver") > 0.0, "sit_driver clip borrowed into model (len=%.2f s)" % vis.clip_length("sit_driver"))
	await _check_seated_legs(vis, "driver")

	vis.set_seated("")
	await frames(5)
	check(not vis.is_seated(), "set_seated(\"\") stands up")
	check(vis.animation_tree != null and vis.animation_tree.active, "AnimationTree active again on foot")
	check(vis.foot_ik.get_applied_foot_positions().valid, "ground contact returns after standing up")


func _test_passenger_seat(vis: CharacterVisual, sabotaged: bool) -> void:
	var seat := _car.get_socket(&"SOCKET_Seat_Passenger")
	check(seat != null, "SOCKET_Seat_Passenger exists")
	if seat == null:
		return

	var result: bool = vis.set_seated("sit_passenger", seat)
	check(result, "set_seated(sit_passenger) succeeded")
	await frames(10)

	var dist := vis.global_position.distance_to(seat.global_position)
	check(dist < 0.05, "Character pinned at passenger seat (dist=%.3f m)" % dist)
	check(vis.is_seated() and vis.seated_slot == "sit_passenger", "seated_slot = sit_passenger")
	await _check_seated_legs(vis, "passenger")

	vis.set_seated("")
	await frames(5)
	check(not vis.is_seated(), "set_seated(\"\") stands up (passenger)")
	check(vis.foot_ik.get_applied_foot_positions().valid, "passenger regains ground contact")


func _test_enter_exit_sit(p: PlayerController, vis: CharacterVisual, sabotaged: bool) -> void:
	# Stand at the left enter probe (SOCKET_Enter_Left, falls back to the exit socket).
	var probe := _car.get_socket(&"SOCKET_Enter_Left")
	if probe == null:
		probe = _car.get_socket(&"SOCKET_Exit_Left")
	check(probe != null, "Enter probe socket exists")
	if probe == null:
		return
	await teleport(p, probe.global_position + Vector3(0.3, 0, 0))

	var entered := _car.enter(p)
	check(entered, "Player entered vehicle")
	check(_car.state == Vehicle.State.ENTERING, "State ENTERING after enter (state=%d)" % _car.state)
	check(vis.one_shot_name.contains("Car_Enter"), "Enter one-shot clip playing (%s)" % vis.one_shot_name)

	await seconds(_car.enter_duration() + 0.5)
	check(_car.state == Vehicle.State.DRIVING, "State DRIVING after enter clip (state=%d)" % _car.state)
	check(vis.is_seated(), "Seated after enter")
	check(vis.seated_slot == "sit_driver", "Driver slot after enter (slot=%s)" % vis.seated_slot)
	check(vis.visible, "Driver visible in seat (sit clip served)")
	await _check_seated_legs(vis, "driving")

	var exit_requested := _car.request_exit()
	check(exit_requested, "Exit request accepted")
	await seconds(_car.exit_duration() + 0.5)
	check(_car.driver == null, "Driver cleared after exit")
	check(_car.state == Vehicle.State.IDLE, "State IDLE after exit (state=%d)" % _car.state)
	check(not vis.is_seated(), "No longer seated after exit")
	check(vis.foot_ik.get_applied_foot_positions().valid, "ground contact returns on vehicle exit")
