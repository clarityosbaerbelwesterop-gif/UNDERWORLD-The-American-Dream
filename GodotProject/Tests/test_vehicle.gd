# UNDERWORLD - headless tests for vehicle physics + enter/exit on VH_Sedan_01 (T-GP-03).
# Run via Tests/run_gameplay_tests.sh (imports first), or directly:
#   godot --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_vehicle.gd
# Uses the real input map (vehicle_accelerate / vehicle_brake / move_left / enter_vehicle ...).
# Negative controls run in the suite (sabotaged copies must be detected); set
# UW_VEHICLE_SABOTAGE=1 (drive: engine x0.3, no steering, no brakes) or =2 (+ exit socket
# moved into the car) to sabotage the real car -> the suite must FAIL (exit 1).
# UW_PARK_SABOTAGE=wake keeps a sleeping car on the idle path after new input.
# UW_HAND_IK_SABOTAGE=cross swaps the two real steering grip targets.
# UW_DRIVER_SABOTAGE=drawn leaves the weapon visible while driving.
extends SceneTree

const RANGE := "res://Scenes/Test/PT_VehicleTestRange.tscn"
const SEDAN := "res://Scenes/Vehicles/VH_Sedan_01.tscn"
const MANIFEST := "res://Assets/Vehicles/VH_Sedan_01/VH_Sedan_01.manifest.json"
const HZ := 60.0
const ACTIONS := ["vehicle_accelerate", "vehicle_brake", "vehicle_handbrake", "move_left",
	"move_right", "move_forward", "move_back", "enter_vehicle", "interact"]
const WATCHDOG_FRAMES := 60 * 240

var failures: Array[String] = []
var _frames := 0
var _done := false
var range_scene: Node3D
var car: Vehicle
var player: PlayerController
var min_car_y := INF
var sabotage := OS.get_environment("UW_VEHICLE_SABOTAGE") != ""

func check(cond: bool, msg: String) -> void:
	if cond:
		print("[GPTEST][PASS] ", msg)
	else:
		print("[GPTEST][FAIL] ", msg)
		failures.append(msg)

func approx(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol

func _initialize() -> void:
	_run_all()

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames > WATCHDOG_FRAMES and not _done:
		print("[GPTEST][FAIL] watchdog: tests did not finish in %d frames" % WATCHDOG_FRAMES)
		quit(1)
	return false

func frames(n: int) -> void:
	for i in n:
		await physics_frame
		if car != null and is_instance_valid(car):
			min_car_y = minf(min_car_y, car.global_position.y)

func seconds(s: float) -> void:
	await frames(int(round(s * HZ)))

func release_all() -> void:
	for a in ACTIONS:
		Input.action_release(a)

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(1)
	Input.action_release(action)
	await frames(1)

## Press until cond() or timeout; returns seconds waited (or -1 on timeout).
func hold_until(action: String, cond: Callable, timeout_s: float) -> float:
	Input.action_press(action)
	var n := 0
	while not cond.call() and n < int(timeout_s * HZ):
		await frames(1)
		n += 1
	Input.action_release(action)
	return n / HZ if cond.call() else -1.0

func _run_all() -> void:
	await frames(1)
	range_scene = (load(RANGE) as PackedScene).instantiate()
	if sabotage:
		print("[GPTEST] SABOTAGE MODE %s: engine x0.3, steering off, brakes off%s" % [OS.get_environment("UW_VEHICLE_SABOTAGE"),
			", exit socket moved into the car" if OS.get_environment("UW_VEHICLE_SABOTAGE") == "2" else ""])
	root.add_child(range_scene)
	car = range_scene.get_node("VH_Sedan_01") as Vehicle
	player = range_scene.get_node("Player") as PlayerController
	if sabotage:
		_sabotage(car)
	await frames(2)
	await test_asset_contract()
	await test_cr1_cr2_sockets()
	await test_parked_on_floor()
	await test_parked_wake()
	await test_door_hinges()
	await test_enter_too_far()
	await test_enter()
	await test_accelerate()
	await test_brake()
	await test_steer()
	await test_exit_too_fast_and_exit()
	await test_exit_blocked_sides()
	await test_car_clip_sides()
	await test_crash_damage()
	test_steering_math()
	check(min_car_y > -0.05, "car never fell through the floor (min body y %.3f m)" % min_car_y)
	await test_negative_controls()
	await test_low_exit_sockets()
	_done = true
	release_all()
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[GPTEST]   - ", f)
		quit(1)

func _sabotage(v: Vehicle) -> void:
	v.data = v.data.duplicate()
	v.data.engine_force *= 0.3
	v.data.steer_max_deg = 0.0
	v.data.steer_min_deg = 0.0
	v.data.brake_force = 0.0
	v.data.idle_brake = 0.0
	if OS.get_environment("UW_VEHICLE_SABOTAGE") == "2":
		(v.get_socket(&"SOCKET_Exit_Left") as Node3D).position.x = 0.5

# --- 1. asset contract (verified on the imported scene, not the docs) --------

func test_asset_contract() -> void:
	check(car.assembly_errors.is_empty(), "VH_Sedan_01 assembles without errors %s" % car.assembly_errors)
	check(car.wheels.size() == 4, "4 wheel nodes found (Wheel_FL/FR/RL/RR) -> 4 VehicleWheel3D")
	var m = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	check(m is Dictionary and m.get("collision", {}).get("existing", []).size() == 1, "manifest declares the authored UCX hull")
	check(approx(car.asset_wheel_radius, 0.34, 0.005), "asset wheel radius (glTF extras) = %.3f m (0.34)" % car.asset_wheel_radius)
	for wn in car.wheel_meshes:
		var mi := car.wheel_meshes[wn] as MeshInstance3D
		var r := mi.get_aabb().size.y * 0.5
		check(approx(r, 0.34, 0.005) and approx(mi.get_aabb().size.z * 0.5, 0.34, 0.005), "%s mesh radius %.3f m matches 0.34" % [wn, r])
		check(approx((car.wheels[wn] as VehicleWheel3D).wheel_radius, car.asset_wheel_radius, 0.005), "%s physics radius = asset radius" % wn)
	var p: Dictionary = car.wheel_design_pos
	if p.size() == 4:
		var wb: float = (p[&"Wheel_FL"] as Vector3).z - (p[&"Wheel_RL"] as Vector3).z
		var tw: float = (p[&"Wheel_FL"] as Vector3).x - (p[&"Wheel_FR"] as Vector3).x
		check(approx(wb, 2.86, 0.01), "wheelbase from asset nodes %.3f m (2.86)" % wb)
		check(approx(tw, 1.58, 0.01), "track from asset nodes %.3f m (1.58)" % tw)
		check(approx((p[&"Wheel_RR"] as Vector3).z, (p[&"Wheel_RL"] as Vector3).z, 0.001) and (p[&"Wheel_FL"] as Vector3).z > 0.0,
			"front axle at +Z (car faces +Z), axles square")
		check(approx((p[&"Wheel_FL"] as Vector3).y, 0.34, 0.005), "wheel centres at radius height (tyres on y = 0)")
	var front_steer := (car.wheels[&"Wheel_FL"] as VehicleWheel3D).use_as_steering and (car.wheels[&"Wheel_FR"] as VehicleWheel3D).use_as_steering
	var rwd := (car.wheels[&"Wheel_RL"] as VehicleWheel3D).use_as_traction and not (car.wheels[&"Wheel_FL"] as VehicleWheel3D).use_as_traction
	check(front_steer and rwd, "front wheels steer, rear wheels driven (RWD)")
	# Collision: authored convex hull moved onto the VehicleBody3D, StaticBody removed.
	check(car.collision_shape != null and car.collision_shape.shape is ConvexPolygonShape3D, "UCX convex hull is the car's CollisionShape3D")
	var statics: Array[Node] = car.model.find_children("*", "StaticBody3D", true, false)
	check(statics.is_empty(), "imported UCX StaticBody3D removed from the model")
	if car.collision_shape != null:
		var lo := INF
		var hx := 0.0
		for pt in (car.collision_shape.shape as ConvexPolygonShape3D).points:
			lo = minf(lo, pt.y)
			hx = maxf(hx, absf(pt.x))
		check(lo >= 0.30, "hull underside %.2f m clears the wheel rays (>= 0.30)" % lo)
		for sn in [&"SOCKET_Exit_Left", &"SOCKET_Exit_Right"]:
			var s := car.get_socket(sn)
			check(s != null and absf(s.position.x) - car.data.exit_check_radius > hx, "%s outside the hull + player radius" % sn)
	check(car.doors.size() == 4, "4 doors with hinge pivots found")
	for sn in [&"SOCKET_Seat_Driver", &"SOCKET_Seat_Passenger", &"SOCKET_Exit_Left", &"SOCKET_Exit_Right",
			&"SOCKET_Headlight_L", &"SOCKET_Headlight_R", &"SOCKET_Taillight_L", &"SOCKET_Taillight_R"]:
		check(car.get_socket(sn) != null, "socket %s present" % sn)
	var seat := car.get_socket(&"SOCKET_Seat_Driver")
	check(seat != null and seat.position.x > 0.0, "driver seat on the left (+X) = LHD, same side as SOCKET_Exit_Left")
	await frames(1)

# --- 1b. CR-1/CR-2 sockets (T-ART-04 v1: SOCKET_Enter_*, SOCKET_SteeringWheel) ------

func test_cr1_cr2_sockets() -> void:
	var hx := 0.0
	if car.collision_shape != null:
		for pt in (car.collision_shape.shape as ConvexPolygonShape3D).points:
			hx = maxf(hx, absf(pt.x))
	for exit_sn in [&"SOCKET_Exit_Left", &"SOCKET_Exit_Right"]:
		var enter_sn: StringName = Vehicle.ENTER_SOCKETS[exit_sn]
		var s := car.get_socket(enter_sn)
		check(s != null, "CR-1: socket %s present" % enter_sn)
		if s == null:
			continue
		check(absf(s.global_position.y) < 0.05, "CR-1: %s on the ground (y %.3f m)" % [enter_sn, s.global_position.y])
		check(absf(s.global_position.x) - car.data.exit_check_radius > hx, "CR-1: %s outside the hull + player radius" % enter_sn)
		var door := car.doors[Vehicle.EXIT_DOORS[exit_sn]] as Node3D
		var to_door := door.global_position - s.global_position
		to_door.y = 0.0
		to_door = to_door.normalized()
		check(s.global_position.distance_to(door.global_position) < 1.2, "CR-1: %s in front of the door (%.2f m from the hinge)" % [enter_sn, s.global_position.distance_to(door.global_position)])
		var pose := car.get_enter_pose(exit_sn)
		check(pose.origin.distance_to(s.global_position) < 0.001, "CR-1: get_enter_pose(%s) starts at the socket" % exit_sn)
		var facing := pose.basis.z
		check(absf(facing.y) < 0.05 and facing.normalized().dot(to_door) > 0.7, "CR-1: get_enter_pose(%s) +Z horizontal, facing the door (%s)" % [exit_sn, facing])
		check(approx(pose.basis.y.y, 1.0, 0.05), "CR-1: get_enter_pose(%s) Y up" % exit_sn)
	var sw := car.get_socket(&"SOCKET_SteeringWheel")
	check(sw != null, "CR-2: SOCKET_SteeringWheel present")
	var axis := car.get_steering_column_axis()
	if sw != null:
		var seat := car.get_socket(&"SOCKET_Seat_Driver")
		check(sw.global_position.distance_to(seat.global_position) < 0.8, "CR-2: rim centre at the driver seat (%.2f m)" % sw.global_position.distance_to(seat.global_position))
		check(sw.global_position.y > seat.global_position.y, "CR-2: rim above the seat (%.2f > %.2f m)" % [sw.global_position.y, seat.global_position.y])
		check(car.get_steering_wheel_pose().origin.distance_to(sw.global_position) < 0.001, "CR-2: get_steering_wheel_pose() returns the socket pose")
		check(axis.dot((seat.global_position - sw.global_position).normalized()) > 0.99, "CR-2: column axis points from the rim to the driver seat (%s)" % axis)
	# CR-2 mechanics: a SteeringWheel node turns with steer_angle_deg around the column
	# axis, pivoting on the rim centre.
	var dummy := Node3D.new()
	dummy.name = "SteeringWheel"
	car.model.add_child(dummy)
	dummy.global_transform = car.get_steering_wheel_pose()
	car._steer_wheel = dummy
	car._steer_wheel_base = dummy.global_transform
	car.steer_angle_deg = 30.0
	car._update_steering_wheel()
	var p: Vector3 = sw.global_position if sw != null else car.global_position
	var expected := Transform3D(Basis.IDENTITY, p) * Transform3D(Basis(axis, deg_to_rad(30.0)), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -p) * car._steer_wheel_base
	check(dummy.global_transform.basis.x.distance_to(expected.basis.x) < 0.001 and dummy.global_transform.origin.distance_to(expected.origin) < 0.001,
		"CR-2: SteeringWheel node = base pose rotated by steer_angle_deg=30 around the column axis through the rim")
	check(dummy.global_position.distance_to(car._steer_wheel_base.origin) < 0.001, "CR-2: wheel pivots on the rim centre (position fixed)")
	car._steer_wheel = null
	dummy.queue_free()
	car.steer_angle_deg = 0.0

# --- 2. parked -------------------------------------------------------------------

func test_parked_on_floor() -> void:
	await seconds(2.0)
	check(approx(car.global_position.y, 0.0, 0.01), "parked body origin on the floor (y %.4f m, calibrates STATIC_SAG_K)" % car.global_position.y)
	var all_contact := true
	var worst := 0.0
	for wn in car.wheels:
		all_contact = all_contact and (car.wheels[wn] as VehicleWheel3D).is_in_contact()
		var design: Vector3 = car.global_transform * (car.wheel_design_pos[wn] as Vector3)
		worst = maxf(worst, car.get_wheel_visual_centre(wn).distance_to(design))
	check(all_contact, "all 4 wheels touch the ground")
	check(worst < 0.01, "drawn wheels sit at the asset wheel positions when parked (worst %.4f m)" % worst)
	check(car.linear_velocity.length() < 0.05, "parked car does not creep (%.3f m/s)" % car.linear_velocity.length())

func test_parked_wake() -> void:
	var parked := (load(SEDAN) as PackedScene).instantiate() as Vehicle
	parked.position = car.position + Vector3.RIGHT * 5.0
	range_scene.add_child(parked)
	for i in 240:
		await physics_frame
		if parked._parked_idle:
			break
	check(parked._parked_idle and parked.sleeping and not parked.freeze, "settled sedan idles with a live physics body")
	parked.open_door(&"Door_FL")
	await seconds(parked.data.door_swing_time + 0.1)
	check(parked.get_door_open(&"Door_FL") == 1.0, "opening a parked door finishes while idle")
	parked.close_door(&"Door_FL")
	await seconds(parked.data.door_swing_time + 0.1)
	check(parked.get_door_open(&"Door_FL") == 0.0 and not parked._doors_moving, "parked door closes and stops updating")
	parked.set_controls(1.0, 0.0, 0.25)
	await frames(3)
	check(not parked._parked_idle and parked.throttle == 1.0 and parked.steer_angle_deg > 0.0,
		"external control resumes drive and steering immediately after sleep")
	# A body at rest in the physics server gets no wheel forces: full gas and not a centimetre (seen like that in live finding
	# F-2-1, cause not proven there). Put to rest by hand here: in play the springs nearly always wake it first.
	parked.set_controls(0.0, 0.0, 0.0, 1.0)
	for i in 600:
		await physics_frame
		if parked.sleeping:
			break
	PhysicsServer3D.body_set_state(parked.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING, true)
	await frames(5)
	var at_rest: bool = PhysicsServer3D.body_get_state(parked.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING)
	parked.set_controls(1.0, 0.0, 0.0)
	await seconds(1.5)
	check(at_rest, "the physics server has put the car to rest")
	check(parked.forward_speed > 3.0, "a car at rest drives off when gas is pressed (%.2f m/s after 1.5 s)" % parked.forward_speed)
	parked.queue_free()
	await frames(2)

# --- 3. doors --------------------------------------------------------------------

func _door_rear_edge(dn: StringName) -> Vector3:
	return (car.doors[dn] as Node3D).global_transform * Vector3(0, 0, -0.85)

func test_door_hinges() -> void:
	var closed := {}
	var hinge := {}
	for dn in car.doors:
		closed[dn] = _door_rear_edge(dn)
		hinge[dn] = (car.doors[dn] as Node3D).global_position
		car.open_door(dn)
	await seconds(car.data.door_swing_time + 0.1)
	for dn in car.doors:
		var now := _door_rear_edge(dn)
		var left := String(dn).ends_with("L")
		var out: float = (now.x - closed[dn].x) * (1.0 if left else -1.0)
		check(out > 0.5 and approx(car.get_door_open(dn), 1.0, 0.001), "%s swings outward around its hinge (rear edge +%.2f m out)" % [dn, out])
		check((car.doors[dn] as Node3D).global_position.distance_to(hinge[dn]) < 0.001, "%s hinge point stays fixed" % dn)
		car.close_door(dn)
	await seconds(car.data.door_swing_time + 0.1)
	var shut := true
	for dn in car.doors:
		shut = shut and _door_rear_edge(dn).distance_to(closed[dn]) < 0.001
	check(shut, "doors close back to the asset pose")

# --- 4. enter --------------------------------------------------------------------

func test_enter_too_far() -> void:
	var start := player.global_position
	player.global_position = car.global_position + Vector3(6.0, 0.0, 0.0)
	await frames(2)
	await tap("enter_vehicle")
	check(player.vehicle == null and car.driver == null, "enter_vehicle 6 m away does nothing")
	player.global_position = start
	await frames(2)

func test_enter() -> void:
	var joints := _attach_arm_probes(player.visual.find_skeleton())
	(player.get_node("WeaponController") as PlayerWeaponController).draw()     # T-MIS-08: it is put away until needed
	var held := (player.get_node("WeaponController") as PlayerWeaponController).weapon
	check(held.model.is_visible_in_tree(), "drawn weapon visible before entry")
	var rounds := held.ammo
	var opened := []
	car.door_changed.connect(func(d, o): opened.append([d, o]))
	var d := car.get_socket(&"SOCKET_Exit_Left").global_position.distance_to(player.global_position)
	await tap("enter_vehicle")
	check(player.vehicle == car and car.driver == player, "F/Y near the driver door (%.2f m) enters the car" % d)
	check(not player.input_enabled and not player.visual.visible and not player.is_physics_processing(), "player hidden, input + movement off while in the car")
	await frames(1)
	check(player.collision_layer == 0 and player.collision_mask == 0, "player collision off while in the car")
	check(car.chase_camera.current, "chase camera active")
	check(opened.size() >= 1 and opened[0] == [&"Door_FL", true], "driver door Door_FL opens on enter")
	await seconds(car.enter_duration() + 0.05)
	check(car.state == Vehicle.State.DRIVING, "enter sequence done -> DRIVING")
	check(opened.size() >= 2 and opened[1] == [&"Door_FL", false], "driver door closes after getting in")
	var seat := car.get_socket(&"SOCKET_Seat_Driver")
	check(player.global_position.distance_to(seat.global_position) < 0.05, "player attached to SOCKET_Seat_Driver")
	# B-011: drawn in the seat with the driver sit clip - pelvis on the seat, head under the roof.
	await frames(3)
	var v := player.visual
	check(v.visible and v.is_seated() and v.seated_slot == "sit_driver", "driver drawn seated (sit_driver) while DRIVING")
	check(not held.model.is_visible_in_tree() and held.ammo == rounds, "weapon stowed while driver visible, rounds preserved")
	var hips := v.bone_global_position("Hips")
	var head := v.bone_global_position("Head")
	var roof := -INF
	for c in car.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh != null and mi.is_visible_in_tree():
			roof = maxf(roof, (mi.global_transform * mi.get_aabb()).end.y)
	check(hips.distance_to(seat.global_position) < 0.15, "driver pelvis on the seat (%.2f m off)" % hips.distance_to(seat.global_position))
	check(head.y + 0.22 < roof, "driver head top under the roof (%.2f + 0.22 < %.2f)" % [head.y, roof])
	# The hand origin is the wrist. The generated wheel meets the palm 8 cm
	# along hand +Y, at radius 19 cm (vehicles/interior.py). Inspect the skin
	# attachments: Godot restores the original clip after the modifiers run.
	var lh: Vector3 = joints.LeftHand.global_transform * Vector3(0, 0.08, 0)
	var rh: Vector3 = joints.RightHand.global_transform * Vector3(0, 0.08, 0)
	var wheel := car.get_socket(&"SOCKET_SteeringWheel").global_position
	var left_target := wheel + car.global_basis.x * 0.19
	var right_target := wheel - car.global_basis.x * 0.19
	check(lh.distance_to(left_target) < 0.02 and rh.distance_to(right_target) < 0.02, "both hands on the wheel rim (L %.5f m, R %.5f m off target)" % [lh.distance_to(left_target), rh.distance_to(right_target)])
	check((lh - rh).dot(car.global_basis.x) > 0.35, "driver's left palm is on the left (+X)")
	check(minf((lh - seat.global_position).dot(car.global_basis.z), (rh - seat.global_position).dot(car.global_basis.z)) > 0.2, "both palms forward of the seat")
	# capture of the first sit clip: the left elbow stuck out through the driver door
	var side := absf((joints.LeftLowerArm.global_position - seat.global_position).dot(car.global_basis.x))
	check(side < 0.30, "left elbow inside the door card (%.2f m from the seat centre, < 0.30)" % side)
	for joint in joints.values():
		joint.queue_free()

func _attach_arm_probes(sk: Skeleton3D) -> Dictionary:
	var joints := {}
	for side in ["Left", "Right"]:
		for part in ["UpperArm", "LowerArm", "Hand"]:
			var probe := BoneAttachment3D.new()
			sk.add_child(probe)
			probe.bone_name = side + part
			joints[probe.bone_name] = probe
	return joints

# --- 5. drive --------------------------------------------------------------------

func test_accelerate() -> void:
	var z0 := car.global_position.z
	var spin0 := (car.wheel_meshes[&"Wheel_RL"] as Node3D).global_basis
	Input.action_press("vehicle_accelerate")
	await seconds(1.0)
	var spin1 := (car.wheel_meshes[&"Wheel_RL"] as Node3D).global_basis
	await seconds(2.0)
	var v := car.forward_speed
	check(v > 8.0, "[ACCEPTANCE] throttle 3 s -> %.1f m/s (> 8)" % v)
	check(car.global_position.z - z0 > 10.0, "car moved forward along +Z (%.1f m)" % (car.global_position.z - z0))
	check(absf(car.global_position.x) < 0.3, "straight line holds (x drift %.2f m)" % car.global_position.x)
	var rpm := (car.wheels[&"Wheel_RL"] as VehicleWheel3D).get_rpm()
	check(rpm > 100.0 and not spin0.is_equal_approx(spin1), "asset wheel meshes spin (rear rpm %.0f)" % rpm)
	# UW_CAPTURE_SABOTAGE=stationary stops the review camera following the car.
	var review := Camera3D.new()
	root.add_child(review)
	var velocity_before := car.linear_velocity
	var tracked := preload("res://Tests/tools/capture_gpu_acceptance.gd").track_car(review, car)
	var target := car.global_position + Vector3.UP * 0.7
	check(tracked and review.global_position.distance_to(target) < 6.0 and -review.global_basis.z.dot((target - review.global_position).normalized()) > 0.999,
		"traffic capture follows the moving car and centres its cabin")
	check(not car.freeze and car.linear_velocity == velocity_before, "traffic capture leaves wheel physics and velocity untouched")
	review.free()
	var behind := (car.global_position - car.chase_camera.global_position).dot(car.global_basis.z)
	check(behind > 3.0 and car.chase_camera.global_position.y > car.global_position.y + 1.0, "chase camera follows behind and above (%.1f m behind)" % behind)
	check(car.engine_pitch > car.data.pitch_idle, "engine pitch rises with speed (%.2f)" % car.engine_pitch)
	# Driver stays on the seat while moving.
	# Attached in the car's _physics_process, i.e. before this frame's physics step -> lags one step.
	var lag := player.global_position.distance_to(car.get_socket(&"SOCKET_Seat_Driver").global_position)
	check(lag < car.linear_velocity.length() / HZ + 0.05, "driver follows the seat socket (%.3f m, <= one physics step)" % lag)
	Input.action_release("vehicle_accelerate")

func test_brake() -> void:
	var v0 := car.forward_speed
	var z0 := car.global_position.z
	var t := await hold_until("vehicle_brake", func(): return car.forward_speed < 0.5, 5.0)
	check(t > 0.0, "[ACCEPTANCE] brake from %.1f m/s to < 0.5 m/s in %.2f s (%.1f m)" % [v0, t, car.global_position.z - z0])
	await seconds(0.5)
	check(absf(car.forward_speed) < 0.5, "car stays stopped with no input (%.2f m/s)" % car.forward_speed)

## T-VEH-08: the usable lock now shrinks with speed for the player, so both turns are driven at walking
## to town pace, where the wheel really goes round (gas key on and off, never above 6 m/s).
func steer_at_town_pace(s: float) -> void:
	for i in int(round(s * HZ)):
		if car.forward_speed < 5.0:
			Input.action_press("vehicle_accelerate")
		elif car.forward_speed > 6.0:
			Input.action_release("vehicle_accelerate")
		await frames(1)

## Steering angle of a drawn wheel from its axle, whatever the wheel's spin is at that moment.
func _axle_yaw(mesh: Node3D) -> float:
	var axle := (car.global_basis.inverse() * mesh.global_basis).x
	return atan2(-axle.z, axle.x)

func test_steer() -> void:
	# Sample AFTER the modifier and before the next physics tick, so the
	# moving wheel and both arms belong to the same rendered frame.
	var sk := player.visual.find_skeleton()
	var joints := _attach_arm_probes(sk)
	var stats := {"count": 0, "left": 0, "right": 0, "gap": 0.0, "stretch": 0.0}
	var sample := _sample_driver.bind(sk, joints, stats)
	sk.skeleton_updated.connect(sample)
	var yaw0 := car.global_rotation.y
	Input.action_press("move_left")
	await steer_at_town_pace(0.5)
	var fl := (car.wheel_meshes[&"Wheel_FL"] as Node3D)
	var steer_local := _axle_yaw(fl)
	var rl := _axle_yaw(car.wheel_meshes[&"Wheel_RL"] as Node3D)
	check(steer_local > deg_to_rad(10.0) and absf(rl) < 0.001, "front wheel meshes steer left (%.1f deg), rear stay straight" % rad_to_deg(steer_local))
	await steer_at_town_pace(1.5)
	var dyaw := rad_to_deg(wrapf(car.global_rotation.y - yaw0, -PI, PI))
	check(dyaw > 20.0, "steer left -> yaw +%.1f deg in 2 s" % dyaw)
	Input.action_release("move_left")
	Input.action_press("move_right")
	var yaw1 := car.global_rotation.y
	await steer_at_town_pace(2.0)
	var dyaw2 := rad_to_deg(wrapf(car.global_rotation.y - yaw1, -PI, PI))
	check(dyaw2 < -20.0, "steer right -> yaw %.1f deg in 2 s" % dyaw2)
	sk.skeleton_updated.disconnect(sample)
	check(stats.count >= 220 and stats.left > 60 and stats.right > 60, "live steering sampled through both turns (%d poses)" % stats.count)
	check(stats.gap < 0.02, "both palms follow the tilted rim in motion (max %.6f m)" % stats.gap)
	check(stats.stretch < 0.001, "upper and lower arm lengths preserved while steering (max %.6f m)" % stats.stretch)
	for joint in joints.values():
		joint.queue_free()
	Input.action_release("move_right")
	Input.action_release("vehicle_accelerate")
	var t := await hold_until("vehicle_brake", func(): return car.forward_speed < 0.3, 6.0)
	check(t > 0.0, "stopped again after the steering run")
	await seconds(0.3)

func _sample_driver(sk: Skeleton3D, joints: Dictionary, stats: Dictionary) -> void:
	stats.count += 1
	if car.steer_angle_deg > 20.0:
		stats.left += 1
	elif car.steer_angle_deg < -20.0:
		stats.right += 1
	# Independent of HandIK's targets: project onto the two axes of the
	# torus built by vehicles/interior.py, in the car's own frame.
	var a := deg_to_rad(car.steer_angle_deg)
	var up := Vector3(0.0, 0.83, 0.55).normalized()
	var radius := (Vector3.RIGHT * cos(a) - up * sin(a)) * 0.19
	var centre := car.get_socket(&"SOCKET_SteeringWheel").global_position
	for side in ["Left", "Right"]:
		var wrist: Transform3D = joints[side + "Hand"].global_transform
		var grip := wrist * Vector3(0, 0.08, 0)
		var target := centre + car.global_basis * (radius if side == "Left" else -radius)
		stats.gap = maxf(stats.gap, grip.distance_to(target))
		var previous: Vector3 = joints[side + "UpperArm"].global_position
		for part in ["LowerArm", "Hand"]:
			var current: Vector3 = joints[side + part].global_position
			var length := sk.get_bone_rest(sk.find_bone(side + part)).origin.length()
			stats.stretch = maxf(stats.stretch, absf(previous.distance_to(current) - length))
			previous = current

# --- 6. exit ---------------------------------------------------------------------

func test_exit_too_fast_and_exit() -> void:
	Input.action_press("vehicle_accelerate")
	await seconds(1.5)
	Input.action_release("vehicle_accelerate")
	check(not car.request_exit(), "no exit above exit_max_speed (%.1f m/s)" % car.forward_speed)
	await hold_until("vehicle_brake", func(): return car.forward_speed < 0.3, 6.0)
	await seconds(0.5)
	var exited := []
	car.exited.connect(func(p): exited.append(p), CONNECT_ONE_SHOT)
	await tap("enter_vehicle")
	check(car.state == Vehicle.State.EXITING and car.get_door_open(&"Door_FL") > 0.0, "F/Y while stopped starts the exit, driver door opens")
	await seconds(car.exit_duration() + 0.05)
	var sock := car.get_socket(&"SOCKET_Exit_Left").global_position
	check(exited.size() == 1 and player.vehicle == null and car.driver == null, "exit finished, car empty")
	check(player.global_position.distance_to(sock) < 0.05, "[ACCEPTANCE] player placed at SOCKET_Exit_Left (%.3f m off)" % player.global_position.distance_to(sock))
	await frames(3)
	check(player.input_enabled and player.visual.visible and player.collision_layer == 2 and player.collision_mask == 13 and player.is_physics_processing(), "player visible, collision + input back on")
	check(not player.visual.is_seated() and not player.visual.top_level, "player stands again (sit clip released, visual back under the body)")
	var held := (player.get_node("WeaponController") as PlayerWeaponController).weapon
	check(held.model.is_visible_in_tree(), "drawn weapon visible again after exit")
	check(player.camera_rig.camera.current and not car.chase_camera.current, "player camera active again")
	var face := player.get_facing_direction().dot(car.global_basis.z)
	check(face > 0.95, "player faces the car's heading after exit")
	# On-foot control works again: walk away from the car.
	var p0 := player.global_position
	Input.action_press("move_forward")
	await seconds(0.6)
	Input.action_release("move_forward")
	await seconds(0.3)
	check(player.global_position.distance_to(p0) > 0.8 and player.is_on_floor(), "player walks on after exit (%.2f m)" % player.global_position.distance_to(p0))
	check(car.handbrake_input == 1.0, "empty car has the parking brake on")

func _block(pos: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.6, 2.0, 1.2)
	cs.shape = box
	b.add_child(cs)
	range_scene.add_child(b)
	# Aligned with the car so the block covers the exit but never touches the body.
	b.global_transform = Transform3D(Basis(Vector3.UP, car.global_rotation.y), pos + Vector3.UP)
	return b

func test_exit_blocked_sides() -> void:
	# Re-enter (player is next to the left door), block the left exit -> leave on the right.
	var held := (player.get_node("WeaponController") as PlayerWeaponController).weapon
	var wc := player.get_node("WeaponController") as PlayerWeaponController
	wc.stow(true)
	wc.stow(false)
	check(not held.visible, "put away before entry")
	player.global_position = car.get_socket(&"SOCKET_Exit_Left").global_position + car.global_basis.x * 0.6
	await frames(2)
	await tap("enter_vehicle")
	await seconds(car.enter_duration() + 0.3)
	check(car.state == Vehicle.State.DRIVING, "re-enter works")
	var wall_l := _block(car.get_socket(&"SOCKET_Exit_Left").global_position)
	await frames(2)
	check(not car.is_exit_free(&"SOCKET_Exit_Left") and car.is_exit_free(&"SOCKET_Exit_Right"), "free-space check sees the blocked left exit")
	await tap("enter_vehicle")
	await seconds(car.exit_duration() + 0.1)
	var r := car.get_socket(&"SOCKET_Exit_Right").global_position
	check(player.vehicle == null and player.global_position.distance_to(r) < 0.05, "left blocked -> player exits at SOCKET_Exit_Right")
	check(not held.visible, "a weapon already hidden before entry stays hidden on exit")
	wc.draw()
	# Both blocked -> stays in.
	await frames(3)
	player.global_position = r + (-car.global_basis.x) * 0.6
	await frames(2)
	await tap("enter_vehicle")
	await seconds(car.enter_duration() + 0.3)
	check(car.state == Vehicle.State.DRIVING, "re-enter from the right side works")
	var wall_r := _block(r)
	var blocked := [false]
	car.exit_blocked.connect(func(): blocked[0] = true, CONNECT_ONE_SHOT)
	await frames(2)
	await tap("enter_vehicle")
	await seconds(car.exit_duration() + 0.1)
	check(blocked[0] and player.vehicle == car and car.state == Vehicle.State.DRIVING, "both exits blocked -> exit_blocked, player stays in")
	wall_l.queue_free()
	wall_r.queue_free()
	await frames(2)

# --- 6b. side-aware car enter/exit clips (T-ART-01b, L13) --------------------------
# Vehicle passes right_side to the visual; the visual picks the _R clip only when the
# model ships it (L12 export), otherwise it falls back to the base (_L) slot so the
# model contract (CLIP_NAMES) is never broken by a missing clip.

func test_car_clip_sides() -> void:
	# Player is DRIVING, entered from the right -> _exit_socket == SOCKET_Exit_Right.
	var v := player.visual
	var played := []
	v.one_shot_played.connect(func(c: String): played.append(c))
	var has_r := v.animation_player.has_animation(&"A_Jason_Car_Enter_R")
	# Force a right-side exit: request_exit() otherwise picks the first free side (left).
	var wall_l := _block(car.get_socket(&"SOCKET_Exit_Left").global_position)
	await frames(2)
	await tap("enter_vehicle")
	await seconds(car.exit_duration() + 0.1)
	check(player.vehicle == null, "right-side exit finished, car empty")
	var exit_r := car.get_socket(&"SOCKET_Exit_Right").global_position
	check(player.global_position.distance_to(exit_r) < 0.05, "right-side exit places player at SOCKET_Exit_Right")
	var exp_exit := "A_Jason_Car_Exit_R" if v.animation_player.has_animation(&"A_Jason_Car_Exit_R") else "A_Jason_Car_Exit_L"
	check(played.size() >= 1 and played.back() == exp_exit, "right-side exit plays %s (got %s)" % [exp_exit, played.back() if played.size() else "<none>"])
	wall_l.queue_free()
	await frames(2)
	# Re-enter from the right side.
	player.global_position = car.get_socket(&"SOCKET_Exit_Right").global_position + car.global_basis.x * 0.6
	await frames(2)
	await tap("enter_vehicle")
	var exp_enter := "A_Jason_Car_Enter_R" if has_r else "A_Jason_Car_Enter_L"
	check(played.size() >= 2 and played.back() == exp_enter, "right-side enter plays %s (got %s)" % [exp_enter, played.back() if played.size() else "<none>"])
	await seconds(car.enter_duration() + 0.3)
	check(car.state == Vehicle.State.DRIVING and car.driver == player, "re-entered from the right -> DRIVING")
	# Unit level on a synthetic visual (the shared glb library is never mutated here):
	var cv := CharacterVisual.new()
	root.add_child(cv)
	var ap := AnimationPlayer.new()
	cv.add_child(ap)
	var lib := AnimationLibrary.new()
	var a := Animation.new()
	a.length = 1.5
	lib.add_animation(&"A_Jason_Car_Enter_L", a)
	lib.add_animation(&"A_Jason_Car_Exit_L", a)
	ap.add_animation_library(&"", lib)
	cv.animation_player = ap
	check(cv.car_clip_name("car_enter", true) == "car_enter", "no _R clip in model -> right side falls back to base slot")
	check(cv.car_clip_name("car_exit", true) == "car_exit", "no _R clip in model -> exit falls back to base slot")
	check(cv.car_clip_name("car_enter", false) == "car_enter" and cv.car_clip_name("car_exit", false) == "car_exit", "left side always uses the base slot")
	lib.add_animation(&"A_Jason_Car_Enter_R", a)
	lib.add_animation(&"A_Jason_Car_Exit_R", a)
	check(cv.car_clip_name("car_enter", true) == "A_Jason_Car_Enter_R", "_R clip shipped -> right-side enter picks A_Jason_Car_Enter_R")
	check(cv.car_clip_name("car_exit", true) == "A_Jason_Car_Exit_R", "_R clip shipped -> right-side exit picks A_Jason_Car_Exit_R")
	check(cv.car_clip_name("car_enter", false) == "car_enter", "left side unaffected by the _R clip")
	cv.queue_free()
	await frames(2)

# --- 7. crash --------------------------------------------------------------------

func test_crash_damage() -> void:
	# Driver still in. Put the car 25 m in front of the crash wall and floor it.
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(-40.0, 0.02, 35.0))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	await frames(10)
	var hits := []
	car.crashed.connect(func(dv, dmg): hits.append([dv, dmg]))
	var h0 := car.health
	Input.action_press("vehicle_accelerate")
	var n := 0
	while hits.is_empty() and n < int(8 * HZ):
		await frames(1)
		n += 1
	Input.action_release("vehicle_accelerate")
	check(not hits.is_empty() and car.health < h0, "wall impact -> crashed (dv %.1f m/s), health %.0f -> %.0f" % [hits[0][0] if hits.size() else 0.0, h0, car.health])
	await seconds(1.0)
	check(car.global_position.z < 60.0, "car did not pass through the wall")

func test_steering_math() -> void:
	var d := car.data
	check(approx(d.get_max_steer_deg(0.0), d.steer_max_deg, 0.001) and approx(d.get_max_steer_deg(40.0), d.steer_min_deg, 0.001),
		"speed-dependent steering %.0f deg -> %.0f deg" % [d.get_max_steer_deg(0.0), d.get_max_steer_deg(40.0)])
	check(d.power_factor(0.0) == 1.0 and d.power_factor(d.top_speed) == 0.0, "drive force fades to 0 at top speed")

# --- 8. negative controls: sabotaged copies MUST be detected -------------------------

func test_negative_controls() -> void:
	# a) wrong wheel radius in the data -> assembly error.
	var bad_data := (load("res://Data/Vehicles/VH_Sedan_01.tres") as VehicleData).duplicate()
	bad_data.wheel_radius = 0.30
	var bad := (load(SEDAN) as PackedScene).instantiate() as Vehicle
	bad.data = bad_data
	range_scene.add_child(bad)
	bad.global_position = Vector3(30, 0.05, 0)
	await frames(2)
	var caught := false
	for e in bad.assembly_errors:
		caught = caught or e.contains("wheel_radius")
	check(caught, "NEGATIVE: wheel_radius 0.30 vs asset 0.34 is reported %s" % bad.assembly_errors)
	bad.queue_free()
	# b) engine force cut to 15 % -> the 3 s acceptance criterion must fail.
	var weak_data := (load("res://Data/Vehicles/VH_Sedan_01.tres") as VehicleData).duplicate()
	weak_data.engine_force *= 0.15
	var weak := (load(SEDAN) as PackedScene).instantiate() as Vehicle
	weak.data = weak_data
	range_scene.add_child(weak)
	weak.global_position = Vector3(-60, 0.05, -100)
	await seconds(1.0)
	weak.set_controls(1.0, 0.0, 0.0)
	await seconds(3.0)
	check(weak.forward_speed < 8.0, "NEGATIVE: 15 %% engine fails the 3 s > 8 m/s criterion (%.1f m/s)" % weak.forward_speed)
	weak.queue_free()
	await frames(2)

# Model suspension compression on level terrain with one side blocked.
func test_low_exit_sockets() -> void:
	range_scene.queue_free()
	await frames(1)
	range_scene = (load(RANGE) as PackedScene).instantiate()
	root.add_child(range_scene)
	car = range_scene.get_node("VH_Sedan_01") as Vehicle
	player = range_scene.get_node("Player") as PlayerController
	await frames(4)
	player.global_position = car.get_socket(&"SOCKET_Exit_Left").global_position + car.global_basis.x * 0.6
	await frames(3)
	check(car.enter(player), "start driving")
	await frames(ceili(car.enter_duration() * HZ) + 2)
	car.freeze = true
	await frames(2)
	for sn in [&"SOCKET_Exit_Left", &"SOCKET_Exit_Right"]:
		car.get_socket(sn).global_position.y = -0.40
	check(not car.request_exit(), "40 cm above the socket exceeds step height")
	for sn in [&"SOCKET_Exit_Left", &"SOCKET_Exit_Right"]:
		car.get_socket(sn).global_position.y = -0.33
	var wall := _block(car.get_socket(&"SOCKET_Exit_Left").global_position)
	await frames(2)
	check(not car.is_exit_free(&"SOCKET_Exit_Left"), "left exit wall still blocks the driver")
	check(car.is_exit_free(&"SOCKET_Exit_Right"), "right exit free on 33 cm step")
	var expected := car.get_socket(&"SOCKET_Exit_Right").global_position
	expected.y = 0.0
	check(car.request_exit(), "can leave car")
	await frames(ceili(car.exit_duration() * HZ) + 1)
	check(player.vehicle == null and player.global_position.distance_to(expected) < 0.05, "driver standing on right at ground level, got %s" % player.global_position)
	wall.queue_free()
	range_scene.queue_free()
	await frames(2)
