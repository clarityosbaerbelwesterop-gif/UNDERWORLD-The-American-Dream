extends SceneTree
## T-QA-28 - nobody leaves the world. There is no water in either city: the harbour yards of Los Angeles and
## the Brooklyn waterfront end in open land, and that land ends 855 m further out. Jason walks and drives south
## out of both cities with the keys a player presses, then over the last edge.
##   * leaving the yards: solid ground, nothing happens to him
##   * over the edge: WASTED like any other death, back at the hospital; his own car stands at home again
##   * in a story mission: the mission fails, asks, and starts again from its checkpoint, on foot, in town
##   * at the hospital door the keys he still holds do nothing; let go and pressed again, he walks (T-MIS-10)
##   * the Dead Drop block: the ground is as large as the land one sees
## Negative control: UW_EDGE_SABOTAGE=fall (nobody catches him), car (his car stays lost),
## land (the old, smaller ground under Dead Drop), crash (a retry wrecks the car it puts back).
const HZ := 60
const EDGE_Z := 1200.0
const DEEP := -60.0
var failures: PackedStringArray = []
var w: WorldRoot
var lowest := 0.0

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func seconds(s: float) -> void:
	for i in int(s * HZ):
		await physics_frame

func until(cond: Callable, max_s: float) -> bool:
	for i in int(max_s * HZ):
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _initialize() -> void:
	_run.call_deferred()

func _keys(names: Array, on: bool) -> void:
	for n: StringName in names:
		if on:
			Input.action_press(n)
		else:
			Input.action_release(n)

## Hold the keys for `s` seconds, or until `done`, and write his height down once a second.
func _go(what: String, names: Array, s: float, done := Callable()) -> void:
	var p := w.player
	var from := p.global_position
	lowest = from.y
	var log_y := PackedStringArray()
	_keys(names, true)
	for i in int(s * HZ):
		await physics_frame
		lowest = minf(lowest, p.global_position.y)
		if i % HZ == 0:
			log_y.append("%.1f" % p.global_position.y)
			if done.is_valid() and done.call():
				break
	_keys(names, false)
	print("[EDGE] %s: from (%.0f, %.1f, %.0f) to (%.0f, %.1f, %.0f), dead %s, in a car %s, height per second: %s" % [what,
		from.x, from.y, from.z, p.global_position.x, p.global_position.y, p.global_position.z, p.is_dead(), p.vehicle != null, " ".join(log_y)])

func _stand(at: Vector3) -> void:
	w.player.global_position = at
	w.player.velocity = Vector3.ZERO
	w.player.facing_yaw = 0.0                     # +Z = south
	w.player.camera_rig.set_yaw(PI)
	await seconds(0.5)

func _seat(car: Vehicle, at: Vector3) -> bool:
	car.global_transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 0.6, 0))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	w.player.global_position = at + Vector3(2.0, 0.2, 0)
	await seconds(1.0)
	return car.enter(w.player) and await until(func(): return car.state == Vehicle.State.DRIVING, 6.0)

## T-MIS-10: behind the black nothing he still holds acts. He comes out at the hospital door with the keys down and
## stands there; hands off, pressed again, and he walks.
func _keys_work(names: Array) -> bool:
	var p := w.player
	var door := RespawnSystem.hospital_pos()
	_keys(names, true)                             # in the same frame _go let go of them: for the game they stay down
	await seconds(0.5)
	var held := Vector2(p.global_position.x - door.x, p.global_position.z - door.z).length()
	_keys(names, false)
	for i in 3:
		await physics_frame
	var free := p.input_enabled
	var from := p.global_position
	_keys([&"move_forward"], true)
	await seconds(1.0)
	_keys([&"move_forward"], false)
	var walked := p.global_position.distance_to(from)
	print("[EDGE] at the door with the keys held: %.2f m from it; let go: input %s, then he walks %.2f m" % [held, free, walked])
	return held < 0.6 and free and walked > 1.0

func _in_town(pos: Vector3) -> bool:
	return WorldLayout.in_district(pos) and pos.y > -0.5 and pos.y < 3.0

func _run() -> void:
	print("[GPTEST] == Nobody leaves the world (T-QA-28)")
	for c in ["LA", "NY"]:
		await _city(c)
	await _dead_drop()
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)

func _city(c: String) -> void:
	w = (load("res://Scenes/World/%s_World.tscn" % c) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await seconds(2.0)
	(w.get_node("Traffic") as TrafficSystem).suspended = true
	var p := w.player
	var rs := w.get_node("Respawn") as RespawnSystem
	var car := w.get_node("PlayerCar") as Vehicle
	w.cash = 1000
	var back := func() -> bool: return rs.last_kind == "wasted" and not rs.busy and not p.is_dead()
	# out of the southern yards: the road grid ends at z = 345
	var x := WorldLayout.road_coord(4)
	await _stand(Vector3(x, 0.2, 335.0))
	await _go(c + " walks out of the yards", [&"move_forward", &"sprint"], 8.0)
	check(lowest > -0.5 and not p.is_dead() and p.global_position.z > 360.0,
		"%s: on foot out of the yards, solid ground (lowest %.2f m)" % [c, lowest])
	var in_car := await _seat(car, Vector3(x, 0.0, 300.0))
	check(in_car, "%s: he sits in his car" % c)
	await _go(c + " drives out of the yards", [&"vehicle_accelerate"], 10.0)
	check(lowest > -0.5 and not p.is_dead() and p.global_position.z > 400.0 and p.vehicle == car,
		"%s: by car out of the yards, solid ground (lowest %.2f m, z %.0f)" % [c, lowest, p.global_position.z])
	car.eject_driver()
	await seconds(0.5)
	# over the edge, on foot
	await _stand(Vector3(x, 0.2, EDGE_Z - 6.0))
	await _go(c + " walks over the edge", [&"move_forward"], 20.0, back)
	check(lowest > DEEP, "%s: on foot over the edge, he is caught (lowest %.0f m)" % [c, lowest])
	check(await _keys_work([&"move_forward"]) and back.call() and _in_town(p.global_position) and p.input_enabled and w.cash == 900,
		"%s: WASTED, then the hospital (%.0f, %.1f, %.0f), cash %d" % [c, p.global_position.x, p.global_position.y, p.global_position.z, w.cash])
	# over the edge in his own car
	rs.last_kind = ""
	in_car = await _seat(car, Vector3(x, 0.0, EDGE_Z - 60.0))
	check(in_car, "%s: he sits in his car near the edge" % c)
	await _go(c + " drives over the edge", [&"vehicle_accelerate"], 20.0, back)
	check(lowest > DEEP, "%s: by car over the edge, he is caught (lowest %.0f m)" % [c, lowest])
	check(await _keys_work([&"vehicle_accelerate"]) and back.call() and p.vehicle == null and _in_town(p.global_position) and p.input_enabled,
		"%s: back at the hospital, on foot, keys work" % c)
	check(is_instance_valid(car) and _in_town(car.global_position) and car.global_basis.y.y > 0.95 and car.health > car.data.max_health * 0.95,
		"%s: his car stands in town again, whole (%.0f, %.1f, %.0f), health %.0f" % [c, car.global_position.x, car.global_position.y, car.global_position.z, car.health])
	in_car = car.enter(p) if p.global_position.distance_to(car.global_position) < 3.0 else await _seat(car, Vector3(x, 0.0, 300.0))
	check(in_car, "%s: and it can be driven" % c)
	if car.driver != null:
		car.eject_driver()
	await seconds(0.5)
	if c == "LA":
		await _mission(x)
	w.queue_free()
	await seconds(0.5)

## The Route, in a car that is not the mission's, over the edge.
func _mission(x: float) -> void:
	var p := w.player
	w.story_done = PackedStringArray(["M00_Arrival"])
	var st := w.get_node("Story") as StoryMissions
	var found: Dictionary = {}
	for m: Dictionary in st.missions:
		if m.id == "M02_TheRoute":
			found = m
	await _stand(WorldLayout.v3(found.start) + Vector3(0, 0.2, 0))
	st.start(found)
	await until(func(): return st.manager != null and st.manager.state == MissionManager.State.RUNNING, 5.0)
	await seconds(2.0)
	p.input_enabled = true
	var other := (w.get_node("WorldStreamer") as WorldStreamer).make_car("VH_Sedan_01", Transform3D(Basis.IDENTITY, Vector3(x, 0.6, EDGE_Z - 60.0)))
	w.vehicles_root.add_child(other)
	var in_car := await _seat(other, Vector3(x, 0.0, EDGE_Z - 60.0))
	check(in_car, "The Route: he sits in a car near the edge")
	var failed := [0]
	st.manager.mission_failed.connect(func(_r): failed[0] += 1)
	await _go("The Route, over the edge", [&"vehicle_accelerate"], 24.0)
	check(failed[0] == 1 and FailScreen.up() and st.manager.state == MissionManager.State.FAILED, "The Route fails once (%d) and asks him" % failed[0])
	# T-MIS-10: nothing starts again by itself, he answers "Retry" with the key a player presses
	await until(func(): return FailScreen.up() and FailScreen.current.armed, 8.0)
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_ENTER
		e.keycode = KEY_ENTER
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame
		await physics_frame
	await until(func(): return not FailScreen.up() and not InputGate.closed(), 25.0)
	check(st.manager != null and st.manager.state == MissionManager.State.RUNNING and failed[0] == 1 and not p.is_dead() and p.vehicle == null and _in_town(p.global_position),
		"The Route starts again from its checkpoint, on foot, in town (%.0f, %.1f, %.0f)" % [p.global_position.x, p.global_position.y, p.global_position.z])

func _dead_drop() -> void:
	var level := (load("res://Scenes/Levels/LA_CallowayAve.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(level)
	await seconds(0.5)
	OS.set_environment("UW_SURROUND_SABOTAGE", "empty")   # the land only, without the eight city pieces
	var s := LevelSurroundings.around(level)
	await seconds(0.5)
	var land := 0.0
	for m in s.find_children("*", "MeshInstance3D", false, false):
		if (m as MeshInstance3D).mesh is PlaneMesh:
			land = ((m as MeshInstance3D).mesh as PlaneMesh).size.x * 0.5
	var space := level.get_world_3d().direct_space_state
	var holes := 0
	for i in 40:
		var at := Vector3(0, 0, land * (i + 0.5) / 40.0)
		for turn in 4:
			var q := at.rotated(Vector3.UP, turn * PI / 2.0)
			holes += int(space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 120.0, q + Vector3.DOWN * 5.0, 1)).is_empty())
	check(land > 0.0 and holes == 0, "Dead Drop: ground under all the land one sees, %.0f m out (%d of 160 points are holes)" % [land, holes])
	var man := level.get_node("MissionManager") as MissionManager
	man.save_slot = ""
	man.start()
	await seconds(1.0)
	var p := man.player as PlayerController
	var failed := [0]
	man.mission_failed.connect(func(_r): failed[0] += 1)
	p.global_position = Vector3(0, 0.2, land + 5.0)
	lowest = 0.0
	for i in 12 * HZ:
		await physics_frame
		lowest = minf(lowest, p.global_position.y)
	print("[EDGE] Dead Drop, over the edge: ends at %s, lowest %.0f, failed %d" % [str(p.global_position), lowest, failed[0]])
	check(lowest > DEEP and failed[0] == 1 and not p.is_dead() and p.global_position.y > -0.5,
		"Dead Drop: over the edge the mission starts again from its checkpoint (lowest %.0f m)" % lowest)
	# and in the mission's own car, at speed
	failed[0] = 0
	var car := man.mission_car
	var before := car.health
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.6, land - 60.0))
	car.roll_on(Vector3.ZERO)
	p.global_position = Vector3(2.0, 0.2, land - 60.0)
	await seconds(1.0)
	var in_car: bool = car.enter(p) and await until(func(): return car.state == Vehicle.State.DRIVING, 6.0)
	check(in_car, "Dead Drop: he sits in the sedan near the edge")
	_keys([&"vehicle_accelerate"], true)
	await until(func(): return failed[0] > 0, 15.0)
	_keys([&"vehicle_accelerate"], false)
	await seconds(6.0)
	check(failed[0] == 1 and man.state == MissionManager.State.RUNNING and p.vehicle == null and not p.is_dead(),
		"Dead Drop: the sedan goes over the edge, one failure, one retry (%d, %s)" % [failed[0], man.fail_reason])
	check(car.global_position.y > -0.5 and car.health >= before * 0.95, "the sedan is back, whole (health %.0f of %.0f)" % [car.health, before])
	level.queue_free()
	await seconds(0.3)
