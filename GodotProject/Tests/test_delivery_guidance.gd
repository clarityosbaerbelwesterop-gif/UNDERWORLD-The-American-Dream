# UNDERWORLD - a mission says what to do next (T-MIS-09): crate -> vehicle -> buyer, and hints only for what works right now.
# The Route in Los Angeles and M07 in Brooklyn, with real input actions. Staged: the long ways between the places.
# Sabotage (debug builds only): UW_GUIDE_SABOTAGE=mute  the one old line and the old marker, whatever he does
#                               UW_HINT_SABOTAGE=always the hint "Get in" / "Interact" for the whole objective, as shipped
extends SceneTree

var failures: Array[String] = []
var w: WorldRoot
var st: StoryMissions
var hud: WorldHUD
var hints: Label
var p: PlayerController

func check(ok: bool, msg: String) -> bool:
	print("[GPTEST][%s] %s" % ["PASS" if ok else "FAIL", msg])
	if not ok:
		failures.append(msg)
	return ok

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame

func until(test: Callable, seconds := 6.0) -> bool:
	for i in int(seconds * 60.0):
		if test.call():
			return true
		await frames(1)
	return test.call()

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(1)

func _run() -> void:
	await frames(2)
	await _the_route()
	await _brooklyn()
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[GPTEST]   - ", f)
	quit(0 if failures.is_empty() else 1)

func _open(scene: String, done: PackedStringArray) -> void:
	w = (load(scene) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	w.story_done = done
	root.add_child(w)
	await frames(150)
	p = w.player
	p.health.invulnerable = true
	st = w.get_node("Story")
	hud = w.get_node("WorldHUD")
	hints = (w.get_node("HUD") as HUD).control_hints

func _close() -> void:
	w.queue_free()
	await frames(20)

func _stand(at: Vector3) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO

func line() -> String:
	return hud.objective_label.text

func _says(words: String) -> bool:
	return line().to_lower().contains(words)

func _hint(words: String) -> bool:
	return hints.visible and hints.text.contains(words)

func _row(action: String) -> String:
	return "[%s]" % hints.call("_key", action)

## The vehicle the marker leads to, or null when it leads somewhere else.
func _marked_car() -> Vehicle:
	var at = hud.objective_blip()
	if at == null:
		return null
	for v in get_nodes_in_group(&"vehicles"):
		if v is Vehicle and (v as Vehicle).global_position.distance_to(at) < 1.5:
			return v
	return null

func _ring_at(at: Vector3) -> bool:
	for m in get_nodes_in_group(&"world_markers"):
		if (m as WorldMarker).is_lit() and Vector2(m.global_position.x - at.x, m.global_position.z - at.z).length() < 1.6:
			return true
	return false

## He walks there himself, with the stick.
func walk(to: Vector3, near := 0.35, seconds := 25.0, stop := Callable()) -> bool:
	for i in int(seconds * 60.0):
		var d := (to - p.global_position).slide(Vector3.UP)
		if d.length() < near or (stop.is_valid() and stop.call()):
			break
		var stick := p.camera_rig.get_planar_basis().inverse() * d.normalized() * (1.0 if d.length() > 1.5 else 0.45)
		Input.action_press("move_right" if stick.x > 0.0 else "move_left", absf(stick.x))
		Input.action_press("move_back" if stick.z > 0.0 else "move_forward", absf(stick.z))
		await frames(1)
		for a in ["move_left", "move_right", "move_forward", "move_back"]:
			Input.action_release(a)
	return (to - p.global_position).slide(Vector3.UP).length() < near + 0.3 or (stop.is_valid() and stop.call())

func _near_side(car: Vehicle) -> Vector3:
	var a := car.get_enter_pose(&"SOCKET_Exit_Left").origin
	var b := car.get_enter_pose(&"SOCKET_Exit_Right").origin
	return a if a.distance_to(p.global_position) < b.distance_to(p.global_position) else b

## From the pickup to the wheel. Returns the vehicle or null.
func _crate_to_car(pickup: String, goal: String, drive_line: String, reach: float) -> Vehicle:
	var crate := st.set_root.get_node(pickup) as CarriedItem
	var spot := crate.global_position
	# --- a hint is a promise: nothing to use here, no hint
	check(not _hint("Interact") and not _hint("Get in"), "far from everything: no 'Interact' and no 'Get in' (%s)" % hints.text.replace("\n", " | "))
	_stand(spot + Vector3(0.3, 0.2, -1.3))
	check(await until(func(): return _hint(_row("interact") + "  Interact"), 3.0), "at the crate the hint for picking up is there (%s)" % hints.text)
	await tap("interact")
	if not check(await until(func(): return crate.is_carried() and st.manager.current_objective().kind == ObjectiveData.Kind.DELIVER, 3.0), "%s picked up by input" % pickup):
		return null
	await frames(20)
	# --- carrying, no car within reach
	var car := _marked_car()
	check(p.enterable_vehicle() == null if p.has_method("enterable_vehicle") else true, "no door within reach yet")
	check(line() != drive_line and _says("vehicle"), "carrying: the line says he needs a vehicle: '%s'" % line())
	check(car != null and car.driver == null and not car.is_wrecked(), "carrying: the marker leads to a usable vehicle")
	check(not _hint("Get in"), "carrying, no vehicle in reach: no 'Get in' (%s)" % hints.text)
	if car == null:
		return null
	var way := car.global_position.distance_to(spot)
	check(way < reach, "it stands %.0f m from the pickup, not a search" % way)
	check(_ring_at(car.global_position), "and there is a ring of light around it")
	# --- the shortcut that does not work says so: on foot at the goal
	var here := p.global_position
	var there := (st.set_root.get_node(goal) as Node3D).global_position
	_stand(there + Vector3(0, 0.3, 0))
	await frames(90)
	check(st.manager.current_objective().kind == ObjectiveData.Kind.DELIVER and crate.is_carried(), "on foot at the goal nothing is delivered")
	check(line() != drive_line and _says("has to arrive in a vehicle"), "on foot at the goal: '%s'" % line())
	var other = hud.objective_blip()
	check(other != null and (other as Vector3).distance_to(there) > 3.0 and _marked_car() != null, "on foot at the goal the marker shows a vehicle, not the goal he stands on")
	check(not _hint("Get in"), "on foot at the goal: no 'Get in'")
	_stand(here + Vector3(0, 0.1, 0))
	await frames(60)
	# --- he walks over with it
	car = _marked_car()
	if not check(car != null, "back at the pickup the vehicle there is marked again"):
		return null
	check(await walk(_near_side(car), 0.5, 25.0, func(): return car.get_enter_distance(p) < 1.0), "he carries it to the door on foot (%.1f m left)" % p.global_position.distance_to(_near_side(car)))
	await frames(15)
	check(_says("load") and line().contains(StoryMissions._control_hint("enter_vehicle")), "at the vehicle: '%s'" % line())
	check(_hint(_row("enter_vehicle") + "  Get in"), "and now 'Get in' is there (%s)" % hints.text)
	check(_marked_car() == car, "the marker stays on this vehicle")
	await tap("enter_vehicle")
	if not check(p.vehicle == car and crate.is_loaded() and crate.vehicle == car, "one press: crate loaded, he gets in"):
		return null
	await until(func(): return car.state == Vehicle.State.DRIVING, 5.0)
	await frames(20)
	check(line() == drive_line, "loaded and at the wheel: '%s'" % line())
	check((hud.objective_blip() as Vector3).distance_to(there) < 1.0, "the marker leads to the goal")
	check(_hint("Get out") and _hint("Accelerate"), "standing still he can get out: %s" % hints.text.replace("\n", " | "))
	# --- out again, the crate stays in the car
	await tap("enter_vehicle")
	check(await until(func(): return p.vehicle == null and p.input_enabled, 6.0), "he gets out by input")
	await frames(20)
	check(_says("loaded") and _marked_car() == car, "loaded but outside: '%s', marker on the vehicle" % line())
	check(_hint("Get in"), "door in reach: 'Get in'")
	var away := p.global_position + (p.global_position - car.global_position).slide(Vector3.UP).normalized() * 4.0
	await walk(away, 0.4, 4.0, func(): return car.get_enter_distance(p) == INF and p.global_position.distance_to(car.global_position) > 4.0)
	await frames(15)
	check(p.global_position.distance_to(car.global_position) > 3.4 and not _hint("Get in") and _says("loaded"), "a few steps away the hint is gone, the line is not (%s)" % hints.text)
	await walk(_near_side(car), 0.5, 10.0, func(): return car.get_enter_distance(p) < 1.0)
	await tap("enter_vehicle")
	await until(func(): return car.state == Vehicle.State.DRIVING, 5.0)
	check(p.vehicle == car and line() == drive_line, "back in: '%s'" % line())
	return car

## The last stretch by accelerator and steering; the car was put on the road before it.
func _last_stretch(car: Vehicle, from: Vector3, yaw: float) -> bool:
	(w.get_node("Traffic") as TrafficSystem).suspended = true
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw), from)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	await frames(40)
	var index := st.manager.current_index
	Input.action_press("vehicle_accelerate")
	var moving := await until(func(): return car.forward_speed > 4.0 and not _hint("Get out"), 5.0)
	check(moving, "driving: no 'Get out' in a moving car (%.1f m/s, %s)" % [car.forward_speed, hints.text.replace("\n", " | ")])
	var done := await until(func(): return st.manager == null or st.manager.current_index != index, 12.0)
	Input.action_release("vehicle_accelerate")
	return done

func _the_route() -> void:
	print("[GPTEST] == The Route, Los Angeles")
	await _open("res://Scenes/World/LA_World.tscn", ["M00_Arrival"])
	check(not hints.visible and p.vehicle == null, "between missions no hint is up")
	_stand(st.marker.global_position + Vector3(0, 0.3, 0))
	if not check(await until(func(): return st.manager != null and st.manager.state == MissionManager.State.RUNNING, 5.0) and st.current.id == "M02_TheRoute", "The Route starts at its marker"):
		await _close()
		return
	# The world around the harbor has to be there before he is.
	var hold := p.global_position
	_stand((st.set_root.get_node("Pickup_Stash") as Node3D).global_position + Vector3(0, 0.3, -12.0))
	await until(func(): return (w.get_node("WorldStreamer") as WorldStreamer).settled(), 10.0)
	await frames(60)
	print("[GUIDE] staged from ", hold.snapped(Vector3.ONE), " to the harbor")
	var car := await _crate_to_car("Pickup_Stash", "Area_Downtown", "Drive the stash to the buyer Downtown.", 15.0)
	if car != null:
		check(await _last_stretch(car, Vector3(251.0, 0.4, -24.0), PI), "drives into the buyer's spot: delivered (%s)" % line())
		check(st.manager != null and st.manager.current_index == 2, "the buyer talks")
		check(not _says("vehicle") and not _says("crate"), "and the line about the crate is gone: '%s'" % line())
	# --- a lost car is a clear failure, not a dead end
	await _close()
	await _open("res://Scenes/World/LA_World.tscn", ["M00_Arrival"])
	_stand(st.marker.global_position + Vector3(0, 0.3, 0))
	await until(func(): return st.manager != null and st.manager.state == MissionManager.State.RUNNING, 5.0)
	var crate := st.set_root.get_node("Pickup_Stash") as CarriedItem
	_stand(crate.global_position + Vector3(0.3, 0.2, -1.3))
	await frames(30)
	await tap("interact")
	await frames(10)
	var mine := w.get_node("PlayerCar") as Vehicle
	var other: Vehicle = null
	for v in get_nodes_in_group(&"vehicles"):
		if v is Vehicle and v != mine and v != st.manager.mission_car and v.driver == null and v.global_position.distance_to(p.global_position) < 60.0:
			other = v
	if check(crate.is_carried() and other != null, "a second car for the wreck"):
		crate.load_into(other)
		await frames(5)
		other.health = 0.0
		await frames(5)
		check(st.manager.state == MissionManager.State.FAILED, "the car with the crate is a wreck: the mission ends and asks what now (%s)" % MissionManager.State.keys()[st.manager.state])
	await _close()

func _brooklyn() -> void:
	print("[GPTEST] == M07, Brooklyn")
	await _open("res://Scenes/World/NY_World.tscn", ["M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid", "M05_Wings", "M06_NewYork"])
	_stand(st.marker.global_position + Vector3(0, 0.3, 0))
	if not check(await until(func(): return st.manager != null and st.manager.state == MissionManager.State.RUNNING, 5.0) and st.current.id == "M07_Brooklyn", "Brooklyn starts at its marker"):
		await _close()
		return
	_stand((st.set_root.get_node("Pickup_Brick") as Node3D).global_position + Vector3(-2.0, 0.3, 14.0))
	await until(func(): return (w.get_node("WorldStreamer") as WorldStreamer).settled(), 10.0)
	st.manager.debug_set_objective(3)        # Dre and the three guards are other suites' business
	for n in st.set_root.get_children():
		if n is MissionEnemy:
			n.queue_free()
	st._cut("")
	await frames(60)
	p.input_enabled = true
	var car := await _crate_to_car("Pickup_Brick", "Area_Buyer", "Sell it to the buyer in Downtown Brooklyn.", 15.0)
	if car != null:
		check(await _last_stretch(car, Vector3(251.0, 0.4, 60.0), PI), "drives to the buyer: sold (%s)" % line())
	await _close()
