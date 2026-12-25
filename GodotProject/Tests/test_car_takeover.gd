extends SceneTree
## T-VEH-10 - a car the player takes is his (live findings F-2-14, F-2-15, F-1-5).
##   1. a car that drives past cannot be entered; a car that stands beside him is taken, not the faster one
##   2. at the car of "Arrival" the hint "Get in" and the button agree at every spot round the car, both doors work
##   3. over 40 cars out of the running traffic of Los Angeles (every type, driving, turning, braking, waiting, in a
##      queue, cruisers): real pad and keyboard events; no driving on by itself, gas, steering, brake, getting out
##   4. cars that scripts drive (CarArrival, RoadDriver, a race start): the script lets go, for good
##   5. he gets out with the trigger held: the car stands, nobody takes it back; tipped over or wrecked he gets out too
##   6. the crate of The Route goes onto a car taken at the lights, and the buyer accepts it
## Staged: where Jason stands. Never staged: what the buttons do.
## Negative controls (debug builds only), UW_TAKEOVER_SABOTAGE=
##   ai_stays   the controls of the driver before survive the take-over (as shipped)
##   moving     a car driving past can be entered (as shipped)
##   far_car    the moving car farther away wins over the standing one beside him
##   deaf_door  the hint shows at the passenger door, the button does nothing
##   prisoner   nobody climbs out of a wreck between two walls or a car on its roof (as shipped)
## UW_TAKEOVER_ONLY=passing,arrival,sweep,scripts,out,route runs parts of it, UW_TAKEOVER_CARS=n makes the sweep shorter.
const PAD := preload("res://Tests/tools/demo_pad.gd")
const LEFT := &"SOCKET_Exit_Left"
const RIGHT := &"SOCKET_Exit_Right"
var failures: PackedStringArray = []
var SWEEP := 42 if OS.get_environment("UW_TAKEOVER_CARS").is_empty() else int(OS.get_environment("UW_TAKEOVER_CARS"))
var w: WorldRoot
var p: PlayerController
var traffic: TrafficSystem
var wanted: WantedSystem
var streamer: WorldStreamer

func check(ok: bool, msg: String) -> bool:
	print("[GPTEST][%s] %s" % ["PASS" if ok else "FAIL", msg])
	if not ok:
		failures.append(msg)
	return ok

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func until(test: Callable, seconds := 6.0) -> bool:
	for i in int(seconds * 60.0):
		if test.call():
			return true
		await physics_frame
	return test.call()

# --- the player's hands ---------------------------------------------------------------------------

func gas(v: float) -> void:
	PAD.axis(JOY_AXIS_TRIGGER_RIGHT, v)

func brake(v: float) -> void:
	PAD.axis(JOY_AXIS_TRIGGER_LEFT, v)

func steer(v: float) -> void:                  # + = left, like Vehicle.steer_input
	PAD.axis(JOY_AXIS_LEFT_X, -v)

func hands_off() -> void:
	gas(0.0)
	brake(0.0)
	steer(0.0)

func press_y(keyboard := false) -> void:
	await process_frame
	for down in [true, false]:
		if keyboard:
			var e := InputEventKey.new()
			e.keycode = KEY_F
			e.physical_keycode = KEY_F
			e.pressed = down
			Input.parse_input_event(e)
			Input.flush_buffered_events()
		else:
			PAD.button(JOY_BUTTON_Y, down)
		await frames(2)

# --- staging ----------------------------------------------------------------------------------------

func _run() -> void:
	var only := OS.get_environment("UW_TAKEOVER_ONLY").strip_edges().split(",", false)
	await _open([])
	for part: String in ["passing", "sweep", "scripts", "out"]:
		if only.is_empty() or part in only:
			print("[GPTEST] == ", part)
			await call("_" + part)
			hands_off()
			await _tidy()
	for part: String in ["arrival", "route"]:
		if only.is_empty() or part in only:
			w.queue_free()
			await frames(10)
			print("[GPTEST] == ", part)
			await _open([] if part == "arrival" else ["M00_Arrival"])
			await call("_" + part)
			hands_off()
	hands_off()
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	for f in failures:
		print("[GPTEST]   - ", f)
	quit(0 if failures.is_empty() else 1)

func _open(done: PackedStringArray) -> void:
	w = (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	w.story_done = done
	root.add_child(w)
	current_scene = w
	p = w.player
	traffic = w.get_node("Traffic")
	wanted = w.get_node("Wanted")
	streamer = w.get_node("WorldStreamer")
	(p.get_node("Health") as DamageReceiver).invulnerable = true
	await until(func(): return traffic.active_cars().size() >= 8 and streamer.pending.is_empty(), 60.0)

## Out of any car, no stars, no officers, back on the pavement.
func _tidy() -> void:
	if p.vehicle is Vehicle:
		var car := p.vehicle as Vehicle
		car.eject_driver()
		car.queue_free()
	await until(func(): return p.vehicle == null and p.input_enabled, 2.0)
	wanted.clear()
	for c in wanted.cops:
		if is_instance_valid(c):
			c.queue_free()
	for d in wanted.cruisers:
		if is_instance_valid(d["car"]):
			d["car"].queue_free()
	await frames(4)

func put(at: Vector3) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO

## In front of the door on this side, `off` metres farther out.
func door(car: Vehicle, side: StringName, off := 0.25) -> Vector3:
	var out := car.global_basis.x * (1.0 if side == LEFT else -1.0)
	return car.get_enter_pose(side).origin + out * off + Vector3(0, 0.1, 0)

func kind_of(car: Vehicle) -> String:
	return String(car.data.model_scene.resource_path.get_file().get_basename())

func planar(car: Vehicle) -> float:
	return car.linear_velocity.slide(Vector3.UP).length()

## Everything else on wheels near the car goes: what is asked is whether the car obeys, not whether the road is free.
func _road_free(car: Vehicle) -> void:
	for v in get_nodes_in_group(&"vehicles"):
		if v is Vehicle and v != car and v.name != &"PlayerCar" and (v as Vehicle).global_position.distance_to(car.global_position) < 45.0:
			v.queue_free()
	for g in [&"pedestrians", &"police"]:
		for n in get_nodes_in_group(g):
			if n is NPCController and (n as Node3D).global_position.distance_to(car.global_position) < 30.0:
				n.queue_free()

## Room for the driving test: metres free of walls in front of the car.
func _way(car: Vehicle, dir: float) -> float:
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 0.9, 0.6)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform = Transform3D(car.global_basis.orthonormalized(), car.global_position + Vector3(0, 0.95, 0))
	q.motion = car.global_basis.z * dir * 24.0
	q.collision_mask = 1
	return car.get_world_3d().direct_space_state.cast_motion(q)[0] * 24.0

## What a failed driving test ran into.
func _where(car: Vehicle) -> String:
	var hit := PackedStringArray()
	for b in car.get_colliding_bodies():
		hit.append(String(b.name) + " of " + String(b.get_parent().name))
	return " [%.1f m/s at %s, nose %s, up %.2f, health %.0f, touches %s, %.0f m of way]" % [car.forward_speed, car.global_position.snapped(Vector3.ONE * 0.1), car.global_basis.z.snapped(Vector3.ONE * 0.01), car.global_basis.y.y, car.health, hit, _way(car, 1.0)]

## The whole promise for a car he has just taken. Returns what is wrong, empty = it is his.
## The traffic is running when he takes the car and until it has shown whether it stays put; then the road is cleared,
## because a car that turns into his way or a cruiser that rams him says nothing about pedals and wheel.
func _obeys(car: Vehicle, coast := false) -> PackedStringArray:
	var was := traffic.suspended
	var wrong := await _drive_test(car, coast)
	traffic.suspended = was
	return wrong

func _drive_test(car: Vehicle, coast: bool) -> PackedStringArray:
	var wrong := PackedStringArray()
	hands_off()
	if not await until(func(): return car.state == Vehicle.State.DRIVING, 5.0):
		return PackedStringArray(["never at the wheel"])
	var from := car.global_position
	await frames(45)
	if planar(car) > 0.8 or car.throttle > 0.0 or car.brake_input > 0.0 or absf(car.steer_input) > 0.0:
		wrong.append("drives on by itself (%.1f m/s, %.1f m, gas %.2f brake %.2f steer %.2f)" % [planar(car), car.global_position.distance_to(from), car.throttle, car.brake_input, car.steer_input])
	traffic.suspended = true
	wanted.clear()
	_road_free(car)
	await frames(2)
	if _way(car, 1.0) < 16.0:                      # nose at a wall or a pole: back onto the road first
		var a := car.global_position
		var node := Vector2i(clampi(roundi((a.x - WorldLayout.ORIGIN) / WorldLayout.PITCH), 0, WorldLayout.ROADS - 1), clampi(roundi((a.z - WorldLayout.ORIGIN) / WorldLayout.PITCH), 0, WorldLayout.ROADS - 1))
		var to := node + (Vector2i(1, 0) if node.x < WorldLayout.ROADS - 1 else Vector2i(-1, 0))
		var fwd := (WorldLayout.node_pos(to.x, to.y) - WorldLayout.node_pos(node.x, node.y)).normalized()
		car.global_transform = Transform3D(Basis.looking_at(-fwd, Vector3.UP), WorldLayout.lane_point(node, to, 0.25) + Vector3(0, 0.3, 0))
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		await frames(20)
		_road_free(car)
	# gas
	gas(1.0)
	await frames(75)
	if car.forward_speed < 3.0:
		wrong.append("gas: %.1f m/s after 1.25 s" % car.forward_speed)
	if coast:                                      # hands off: it rolls out and stands
		hands_off()
		await frames(2)
		if car.throttle > 0.0:
			wrong.append("the gas stays down after letting go")
		if not await until(func(): return planar(car) < 0.4, 25.0):
			wrong.append("never rolls out (%.1f m/s)" % planar(car))
		gas(1.0)
		await frames(75)
	# steering
	var before := _where(car)
	var yaw := car.global_rotation.y
	steer(1.0)
	gas(0.5)
	await frames(45)
	var turned := rad_to_deg(wrapf(car.global_rotation.y - yaw, -PI, PI))
	if turned < 5.0:
		wrong.append("steering left: %.1f degrees" % turned + before + " ->" + _where(car))
	hands_off()
	# brake
	var fast := planar(car)
	brake(1.0)
	if not await until(func(): return car.forward_speed < 0.6, 4.0):
		wrong.append("brake: %.1f -> %.1f m/s" % [fast, planar(car)])
	hands_off()
	await until(func(): return planar(car) < 0.3, 4.0)
	# out
	await press_y()
	if not await until(func(): return p.vehicle == null and p.input_enabled, 5.0):
		wrong.append("getting out: nothing happens (%.1f m/s)" % planar(car) + _where(car))
		return wrong
	from = car.global_position
	await frames(60)
	if planar(car) > 0.3 or car.global_position.distance_to(from) > 0.4 or car.control_override or car.throttle > 0.0:
		wrong.append("after he got out the car goes off (%.1f m/s, %.1f m)" % [planar(car), car.global_position.distance_to(from)])
	return wrong

## A driver stops for a man in the road; then Jason goes to his door. True when the car lets itself be taken.
func _stop_it(car: Vehicle, side: StringName) -> bool:
	for attempt in 3:
		if planar(car) > 1.0:
			put(car.global_position + car.global_basis.z * clampf(planar(car) * 1.4 + 3.0, 8.0, 16.0) + Vector3(0, 0.2, 0))
			await until(func(): return not is_instance_valid(car) or planar(car) < 0.8, 5.0)
			if not is_instance_valid(car):
				return false
		put(door(car, side))
		await frames(1)
		if is_instance_valid(car) and car.is_wrecked():   # rammed while he waited for it: no engine left to obey him
			return false
		if is_instance_valid(car) and p.enterable_vehicle() == car and planar(car) < 2.0:
			return true
	return false

# --- 1. a car that drives past --------------------------------------------------------------------

func _passing() -> void:
	var tried := 0
	var taken := PackedStringArray()
	var offered := 0
	for i in 40:
		if tried >= 5:
			break
		await frames(20)
		var fast := traffic.active_cars().filter(func(c: Vehicle) -> bool: return c.forward_speed > 5.0)
		if fast.is_empty():
			continue
		var car: Vehicle = fast[i % fast.size()]
		put(door(car, LEFT, 0.6) + car.linear_velocity * 0.05)
		await frames(1)
		if not is_instance_valid(car) or planar(car) < 4.0:
			continue
		tried += 1
		if p.enterable_vehicle() == car:
			offered += 1
		var v := planar(car)
		await press_y()
		if p.vehicle != null:
			taken.append("%s at %.1f m/s" % [kind_of(car), v])
			await _tidy()
	check(tried >= 5, "passing: five cars drove past his nose (%d)" % tried)
	check(offered == 0, "a car driving past is not offered to him (%d of %d)" % [offered, tried])
	check(taken.is_empty(), "Y beside a car driving past does nothing %s" % taken)
	# the parked one beside him against the one rolling by a hand nearer
	await _tidy()
	var at := WorldLayout.lane_point(Vector2i(3, 3), Vector2i(4, 3), 0.5)
	put(at + Vector3(0, 0.2, 0))
	await until(func(): return streamer.pending.is_empty(), 20.0)
	traffic.suspended = true
	await frames(10)
	for case: Array in [[1.0, 2.1, 4.0], [1.9, 1.0, 4.0], [1.0, 2.1, 0.9]]:
		var here := Transform3D(Basis(Vector3.UP, PI / 2.0), at + Vector3(0, 0.25, 0))
		put(at + Vector3(0, 0.2, 6.0))
		await frames(2)
		var parked := streamer.make_car("VH_Sedan_01", here)
		w.vehicles_root.add_child(parked)
		await frames(30)
		var spot := door(parked, LEFT, float(case[0]))
		put(spot)
		var other := streamer.make_car("VH_Muscle_01", here.translated(parked.global_basis.x * 9.0))
		w.vehicles_root.add_child(other)
		await frames(20)
		# its right door at the wanted distance from him, going by
		var gap := other.get_enter_pose(RIGHT).origin - other.global_position
		other.global_position = spot + parked.global_basis.x * float(case[1]) - gap - parked.global_basis.z * float(case[2]) / 30.0
		other.global_position.y = parked.global_position.y
		other.roll_on(other.global_basis.z * float(case[2]))
		await physics_frame
		other.roll_on(other.global_basis.z * float(case[2]))
		if p.enterable_vehicle() != parked:
			print("  would take: ", p.enterable_vehicle(), " on foot ", p.can_use_on_foot(), " doors ", parked.get_enter_distance(p), " / ", other.get_enter_distance(p))
		await press_y()
		check(p.vehicle == parked, "standing car %.1f m, other car %.1f m away at %.1f m/s: he gets into the standing one (%s)" % [case[0], case[1], case[2],
			"none" if p.vehicle == null else kind_of(p.vehicle)])
		await _tidy()
		for v: Variant in [parked, other]:
			if is_instance_valid(v):
				v.queue_free()
		await frames(4)
	traffic.suspended = false

# --- 2. both sides of a standing car ----------------------------------------------------------------

func _arrival() -> void:
	var st := w.get_node("Story") as StoryMissions
	var hints := (w.get_node("HUD") as HUD).control_hints as Label
	st.start(st.missions[0])
	await frames(30)
	st.manager.debug_set_objective(2)
	await until(func(): return streamer.pending.is_empty() and p.input_enabled, 20.0)
	var car := st.set_root.get_node("Car_Sam") as Vehicle
	print("  objective: ", st.manager.current_objective().text, " | car ", car.global_position, " nose ", car.global_basis.z)
	var wrong := PackedStringArray()
	var shown := 0
	var spots := 0
	var sides := {LEFT: 0, RIGHT: 0}
	var hold := car.global_transform
	for ring: float in [0.5, 1.3, 2.4]:
		for i in 12:
			var turn := TAU * i / 12.0
			var out := Vector3(sin(turn) * (1.0 + ring), 0.25, cos(turn) * (2.4 + ring))
			var at := car.global_transform * out
			if not _stands_free(at):
				continue
			put(at)
			await frames(8)
			spots += 1
			var hint := hints.visible and hints.text.contains("Get in")
			await press_y()
			var got := p.vehicle == car
			if hint:
				shown += 1
			if got:
				sides[car._exit_socket] = int(sides[car._exit_socket]) + 1
			if hint != got:
				wrong.append("(%.1f, %.1f): hint %s, he %s" % [out.x, out.z, hint, "gets in" if got else "stays out"])
			if p.vehicle != null:
				(p.vehicle as Vehicle).eject_driver()
				await until(func(): return p.input_enabled, 2.0)
			if st.manager.current_index != 2 or not st.is_active():
				st.manager.debug_set_objective(2)
			car.global_transform = hold
			car.linear_velocity = Vector3.ZERO
			await frames(4)
	check(spots >= 20, "Sam's car: tried from %d spots round it" % spots)
	check(wrong.is_empty(), "where the hint says 'Get in' the button does it, nowhere else %s" % wrong)
	check(shown >= 8 and shown < spots, "the hint is there near the doors only (%d of %d spots)" % [shown, spots])
	check(int(sides[LEFT]) >= 2 and int(sides[RIGHT]) >= 2, "through both doors (left %d, right %d)" % [sides[LEFT], sides[RIGHT]])
	# from the passenger's side all the way to the wheel, with a real drive
	st.manager.debug_set_objective(2)
	put(door(car, RIGHT))
	await frames(12)
	check(hints.visible and hints.text.contains("Get in"), "passenger door: the hint is on (%s)" % hints.text.replace("\n", " | "))
	await press_y()
	check(p.vehicle == car and await until(func(): return car.state == Vehicle.State.DRIVING, 5.0) \
		and p.global_position.distance_to(car.get_socket(Vehicle.SEAT_SOCKET).global_position) < 0.05, "passenger door: Y puts him behind the wheel")
	var says := await _obeys(car)
	check(says.is_empty(), "and the car obeys %s" % says)

func _stands_free(at: Vector3) -> bool:
	var body := CylinderShape3D.new()
	body.radius = 0.4
	body.height = 1.4
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 1.0, 0))
	q.collision_mask = 1 | 4 | 8
	return p.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

# --- 3. the sweep -------------------------------------------------------------------------------------

func _moment(car: Vehicle) -> String:
	var queue := traffic.active_cars().any(func(o: Vehicle) -> bool: return o != car and o.global_position.distance_to(car.global_position) < 9.0 and planar(o) < 1.0)
	if car.forward_speed < 1.0:
		return "queue" if queue else "waiting"
	if absf(car.steer_angle_deg) > 9.0:
		return "turning"
	return "braking" if car.brake_input > 0.05 else "driving"

func _sweep() -> void:
	var types := {}
	var moments := {}
	var bad: Array[String] = []
	var refused := PackedStringArray()
	var done := 0
	var starred := 0
	var first := {}
	for go in SWEEP * 3:
		if done >= SWEEP:
			break
		await until(func(): return traffic.active_cars().size() >= 5, 15.0)
		var cars: Array = traffic.active_cars().filter(func(c: Vehicle) -> bool: return not c.is_wrecked() and c.global_basis.y.y > 0.9)
		if cars.is_empty():
			continue
		# the type and the moment seen least so far
		cars.sort_custom(func(a: Vehicle, b: Vehicle) -> bool:
			return int(types.get(kind_of(a), 0)) * 3 + int(moments.get(_moment(a), 0)) < int(types.get(kind_of(b), 0)) * 3 + int(moments.get(_moment(b), 0)))
		var car: Vehicle = cars[0]
		var what := _moment(car)
		var kind := kind_of(car)
		var side := LEFT if done % 3 != 2 else RIGHT
		if not await _stop_it(car, side):
			refused.append("%s %s" % [kind, what])
			continue
		wanted.clear()
		await press_y(done % 2 == 1)
		done += 1
		print("  %d: %s, %s, %s door" % [done, kind, what, "driver's" if side == LEFT else "passenger's"])
		types[kind] = int(types.get(kind, 0)) + 1
		moments[what] = int(moments.get(what, 0)) + 1
		if p.vehicle != car:
			bad.append("%s %s: Y at the door does nothing" % [kind, what])
			await _tidy()
			continue
		if wanted.stars >= 1 and CarCrew.of(car) == null:
			starred += 1
		var wrong := await _obeys(car, done % 7 == 0)
		if not wrong.is_empty():
			bad.append("%s %s: %s" % [kind, what, ", ".join(wrong)])
			if not first.has(kind):
				first[kind] = true
				print("  RED %s %s: %s" % [kind, what, ", ".join(wrong)])
		await _tidy()
		if is_instance_valid(car):
			car.queue_free()
	print("  types ", types, "\n  moments ", moments, "\n  not stopped ", refused)
	check(done >= mini(SWEEP, 40), "%d cars taken out of the running traffic" % done)
	check(types.size() >= 5, "of every type that is on the road (%s)" % types)
	check(moments.size() >= 4, "at different moments (%s)" % moments)
	check(refused.size() <= done / 3, "a driver who has Jason in front of him stops and can be put out (%d got away)" % refused.size())
	check(bad.is_empty(), "every one of them obeys him: gas, steering, brake, getting out (%d of %d do not) %s" % [bad.size(), done, "" if bad.is_empty() else "\n    " + "\n    ".join(bad)])
	check(starred == done - bad.filter(func(b: String) -> bool: return b.contains("Y at the door")).size(), "taking an occupied car is seen every time: one star, the driver is out (%d of %d)" % [starred, done])
	# cruisers: on the way to him, and standing with the officers out
	for case: String in ["chasing", "standing"]:
		put(WorldLayout.lane_point(Vector2i(3, 3), Vector2i(4, 3), 0.5) + Vector3(0, 0.2, 0))
		await until(func(): return streamer.pending.is_empty(), 20.0)
		wanted.set_level(1, "test")
		await until(func(): return not wanted.cruisers.is_empty(), 12.0)
		if not check(not wanted.cruisers.is_empty(), "a cruiser comes (%s)" % case):
			continue
		var d: Dictionary = wanted.cruisers[0]
		var cruiser: Vehicle = d["car"]
		if case == "chasing":
			await until(func(): return cruiser.forward_speed > 5.0, 10.0)
		else:
			await until(func(): return d["dismounted"], 40.0)
			await frames(90)
			print("  cruiser with its officers out: %.2f m/s, controls %s" % [cruiser.forward_speed, cruiser._ext])
		print("  cruiser %s: %.1f m/s" % [case, cruiser.forward_speed])
		var ready := await _stop_it(cruiser, LEFT)
		await press_y()
		if check(ready and p.vehicle == cruiser, "cruiser, %s: he gets in" % case):
			var wrong := await _obeys(cruiser)
			check(wrong.is_empty(), "cruiser, %s: it obeys him %s" % [case, wrong])
		await _tidy()

# --- 4. cars that scripts drive --------------------------------------------------------------------------

func _lane_car(type: String, at := 0.35) -> Vehicle:
	var a := Vector2i(3, 3)
	var b := Vector2i(4, 3)
	var fwd := (WorldLayout.node_pos(b.x, b.y) - WorldLayout.node_pos(a.x, a.y)).normalized()
	return streamer.make_car(type, Transform3D(Basis.looking_at(-fwd, Vector3.UP), WorldLayout.lane_point(a, b, at) + Vector3(0, 0.25, 0)))

func _scripts() -> void:
	traffic.suspended = true
	put(WorldLayout.lane_point(Vector2i(3, 3), Vector2i(4, 3), 0.5) + Vector3(0, 0.2, 6))
	await until(func(): return streamer.pending.is_empty(), 20.0)
	# a) the mission car after its arrival, and one he takes before the script starts it
	for waits: float in [0.0, 60.0]:
		var car := _lane_car("VH_Muscle_01")
		CarArrival.drive(car, [20.0, 10.0, waits])
		w.vehicles_root.add_child(car)
		if waits == 0.0:
			await until(func(): return car.get_node_or_null("Arrival") == null, 12.0)
		await frames(30)
		put(door(car, LEFT))
		await frames(2)
		await press_y()
		var what := "arrived" if waits == 0.0 else "waiting for its cue"
		if check(p.vehicle == car, "scripted car, %s: he gets in" % what):
			var wrong := await _obeys(car)
			check(wrong.is_empty(), "scripted car, %s: it obeys him %s" % [what, wrong])
		await _tidy()
		if is_instance_valid(car):
			car.queue_free()
	# b) a job's van on its route: the job goes on ticking its driver after Jason has the van
	var van := _lane_car("VH_Van_01", 0.2)
	w.vehicles_root.add_child(van)
	var route := RoadDriver.new()
	route.setup(van, streamer, [[3, 3], [4, 3], [5, 3]], 2.0)
	route.travelled = 15.0
	route.stop_at = 26.0
	var ticking := [true]
	var tick := func() -> void:
		if ticking[0]:
			route.tick(1.0 / 60.0)
	physics_frame.connect(tick)
	await until(func(): return route.finished() and planar(van) < 0.3, 15.0)
	route.stop_at = INF                       # and now it would like to go on
	put(door(van, RIGHT))
	await press_y()
	if check(p.vehicle == van, "van of a job: he gets in (%.1f m/s)" % planar(van)):
		var wrong := await _obeys(van)
		check(wrong.is_empty(), "van of a job: its driver does not take it back %s" % wrong)
	ticking[0] = false
	physics_frame.disconnect(tick)
	await _tidy()
	if is_instance_valid(van):
		van.queue_free()
	# c) the start of a street race holds his car - also one he took from the traffic - and gives it back
	traffic.suspended = false
	await until(func(): return traffic.active_cars().size() >= 4, 20.0)
	var mine: Vehicle = traffic.active_cars()[0]
	var got := await _stop_it(mine, LEFT)
	await press_y()
	if check(got and p.vehicle == mine, "a traffic car for the race"):
		await until(func(): return mine.state == Vehicle.State.DRIVING, 5.0)
		var jobs := w.get_node("SideJobs") as SideJobManager
		var offer := {}
		for j: Dictionary in jobs.jobs:
			if j.get("id", "") == "race_01":
				offer = j
		var line := RoadDriver.new()
		var grid: Array = RACE.nodes_of(offer)
		line.setup(null, null, grid, 0.0)
		mine.global_transform = line.transform_at(24.0, 3.0)
		mine.linear_velocity = Vector3.ZERO
		wanted.clear()
		w.story_done = ["M00_Arrival"]       # the race is offered after the first mission
		jobs._refresh_offers()
		await until(func(): return streamer.pending.is_empty() and streamer.loaded.has(WorldLayout.cell_of(mine.global_position)), 20.0)
		if not jobs.is_active():
			jobs.start(offer)
		await until(func(): return jobs.stage == "count", 12.0)
		gas(1.0)
		await frames(60)
		check(jobs.stage == "count" and planar(mine) < 0.5, "race: his car is held on the grid (%s, %.1f m/s)" % [jobs.stage, planar(mine)])
		await until(func(): return jobs.stage == "race", 8.0)
		await frames(60)
		check(planar(mine) > 3.0, "race: GO, and the car is his (%.1f m/s)" % planar(mine))
		hands_off()
		if jobs.is_active():
			jobs.fail("End of the fixture")
		await frames(10)
		brake(1.0)                          # he comes off the race at full speed
		await until(func(): return mine.forward_speed < 0.6, 6.0)
		var wrong := await _obeys(mine)
		check(wrong.is_empty(), "after the race it still obeys him %s" % wrong)

const RACE := preload("res://Scripts/world/race_job.gd")

# --- 5. out -------------------------------------------------------------------------------------------------

func _out() -> void:
	await until(func(): return traffic.active_cars().size() >= 4, 20.0)
	var car: Vehicle = null
	for i in 6:
		await until(func(): return not traffic.active_cars().is_empty(), 20.0)
		var pick: Vehicle = traffic.active_cars()[i % traffic.active_cars().size()]
		if await _stop_it(pick, LEFT):
			await press_y()
			if p.vehicle == pick:
				car = pick
				break
	if not check(car != null, "a traffic car for getting out"):
		return
	await until(func(): return car.state == Vehicle.State.DRIVING, 5.0)
	_road_free(car)
	await frames(20)
	await press_y()
	gas(1.0)                                    # the finger goes down while he is already getting out
	steer(1.0)
	await until(func(): return p.vehicle == null and p.input_enabled, 5.0)
	steer(0.0)
	check(p.vehicle == null, "he gets out with the trigger down (car %s, %.1f m/s)" % [Vehicle.State.keys()[car.state], car.forward_speed])
	put(door(car, LEFT, 0.8))
	var from := car.global_position
	var moved := 0.0
	for i in 600:                               # ten seconds beside it, traffic running
		await physics_frame
		moved = maxf(moved, car.global_position.distance_to(from))
		if p.global_position.distance_to(car.global_position) > 6.0:
			put(door(car, LEFT, 0.8))
	check(moved < 0.5 and not car.control_override and car.throttle == 0.0, "ten seconds later it still stands there, nobody took it back (%.2f m)" % moved)
	check(not traffic.active_cars().has(car), "the traffic system does not count it any more")
	gas(0.0)
	await press_y()
	check(p.vehicle == car, "and he can get back in")
	await until(func(): return car.state == Vehicle.State.DRIVING, 5.0)
	# never a prisoner: on its side, on its roof, wrecked between two walls
	for case: String in ["on its roof", "on its side", "sound, both doors blocked", "wrecked, both doors blocked"]:
		_road_free(car)
		var lane := WorldLayout.lane_point(Vector2i(3, 3), Vector2i(4, 3), 0.5)
		var walls: Array[Node] = []
		if case.ends_with("blocked"):
			car.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), lane + Vector3(0, 0.3, 0))
			if case.begins_with("wrecked"):
				car.health = 0.0
			for s: StringName in [LEFT, RIGHT]:
				var wall := StaticBody3D.new()
				var shape := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(0.6, 2.5, 7.0)
				shape.shape = box
				wall.add_child(shape)
				w.add_child(wall)
				var out := car.global_basis.x * (1.45 if s == LEFT else -1.45)
				wall.global_transform = Transform3D(car.global_basis, car.global_position + out + Vector3(0, 1.0, 0))
				walls.append(wall)
		else:
			car.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0) * Basis(Vector3.BACK, PI if case.ends_with("roof") else PI / 2.0), lane + Vector3(0, 1.6 if case.ends_with("roof") else 1.2, 0))
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		car.freeze = case == "on its side"          # leaning on something: alone it falls back onto its wheels
		await until(func(): return streamer.pending.is_empty(), 20.0)
		await frames(120)
		await press_y()
		if case.begins_with("sound"):
			await frames(60)
			check(p.vehicle == car, "%s: the first press tells him the doors are blocked" % case)
			await press_y()
		var free := await until(func(): return p.vehicle == null and p.input_enabled, 5.0)
		check(free, "%s (up %.1f): he gets out" % [case, car.global_basis.y.y])
		if free:
			await frames(30)
			check(_stands_free(p.global_position) and p.global_position.y > -0.3 and p.global_position.y < 2.5, "%s: and stands in the open (%s)" % [case, p.global_position])
		else:
			car.eject_driver()
			await until(func(): return p.input_enabled, 2.0)
		car.freeze = false
		await frames(2)
		for wall in walls:
			wall.queue_free()
		if case.begins_with("wrecked"):
			break
		car.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), lane + Vector3(0, 0.3, 0))
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		await frames(40)
		put(door(car, LEFT))
		await frames(2)
		await press_y()
		check(await until(func(): return car.state == Vehicle.State.DRIVING, 5.0), "%s: back on its wheels he gets in again" % case)

# --- 6. the crate -----------------------------------------------------------------------------------------

func _route() -> void:
	var st := w.get_node("Story") as StoryMissions
	st.start(st.missions.filter(func(m: Dictionary) -> bool: return m.id == "M02_TheRoute")[0])
	await frames(60)
	var crate := st.set_root.get_node("Pickup_Stash") as CarriedItem
	put(crate.global_position + Vector3(0, 0.3, -12.0))
	await until(func(): return streamer.settled(), 20.0)
	put(crate.global_position + Vector3(0.3, 0.2, -1.3))
	await until(func(): return p.input_enabled, 20.0)
	await frames(30)
	await press_y()
	if not check(await until(func(): return crate.is_carried(), 3.0), "he picks the crate up"):
		return
	var car: Vehicle = null
	for i in 8:
		await until(func(): return traffic.active_cars().size() >= 3, 20.0)
		var waiting := traffic.active_cars()
		waiting.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return planar(a) < planar(b))
		if await _stop_it(waiting[0], LEFT):
			car = waiting[0]
			break
	if not check(car != null, "a traffic car he can stop"):
		return
	var hints := (w.get_node("HUD") as HUD).control_hints as Label
	await press_y()
	check(p.vehicle == car and crate.is_loaded() and crate.vehicle == car, "crate loaded onto the car he took, he is in (%s, %.1f m/s)" % [kind_of(car), planar(car)])
	if p.vehicle != car:
		return
	await until(func(): return car.state == Vehicle.State.DRIVING, 5.0)
	await frames(40)
	check(not hints.text.contains("Get in"), "no 'Get in' any more")
	var index := st.manager.current_index
	traffic.suspended = true
	# the last stretch by the accelerator, as in test_delivery_guidance
	car.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(251.0, 0.4, -24.0))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	await until(func(): return streamer.pending.is_empty(), 20.0)
	await frames(40)
	gas(1.0)
	var arrived := await until(func(): return st.manager == null or st.manager.current_index > index, 14.0)
	hands_off()
	check(arrived, "the buyer accepts the crate from the taken car")
