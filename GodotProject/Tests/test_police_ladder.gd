extends SceneTree
## T-OW-25 - the police orders and arrests before it shoots, and patrol cars drive like cars.
## (live test F-4-4: one star, he stood still and was shot dead in 1-2 s; F-1-18: a patrol car pushed his standing
## car and nobody got out; F-1-17: a patrol car stood across a crossing.)
## Negative controls (debug builds): UW_WANTED_SABOTAGE=
##   shoot    officers fire at one star whatever he does          no_story  no arrest while a story mission runs
##   passive  they never fire at one or two stars                 no_car    no arrest in a standing car
##   push     patrol cars drive on into a standing car            wedge     no way back from a wall
##   box      patrol cars stop where they are, crossing or not
##   grab     the arrest runs while he is still getting into a car
## UW_LADDER=foot,story,car,board,threat,wall,box,flee runs only those parts (development).
const HZ := 60.0
const ANSWER := preload("res://Tests/tools/fail_answer.gd")
# What the player is promised (seconds, metres).
const OUT_IN := 45.0          # from the crime to the first officer in the street
const ARREST_IN := 15.0       # from the first officer in the street to BUSTED
const STAND_OUT := 6.0        # from the patrol car near his standing car to an officer in the street
const SHOVE := 0.3            # m his standing car may move
const FREE_IN := 8.0          # s until a patrol car at a wall drives again
var failures: PackedStringArray = []
var w: WorldRoot
var wanted: WantedSystem
var rs: RespawnSystem
var hud: WorldHUD
var hp: DamageReceiver
var shots := 0
var first_shot := -1.0
var busted := 0
var _seen := {}

func check(cond: bool, msg: String) -> bool:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)
	return cond

func now() -> float:
	return Engine.get_physics_frames() / HZ

func seconds(s: float) -> void:
	for i in int(s * HZ):
		await step()

## One tick; every officer's shots are counted.
func step() -> void:
	await physics_frame
	if not is_instance_valid(wanted):
		return
	for c in wanted.cops:
		if is_instance_valid(c) and not _seen.has(c.get_instance_id()):
			_seen[c.get_instance_id()] = true
			(c as NPCController).shot_fired.connect(func(_s: Dictionary) -> void:
				shots += 1
				if first_shot < 0.0:
					first_shot = now())

func until(cond: Callable, max_s: float) -> bool:
	for i in int(max_s * HZ):
		if cond.call():
			return true
		await step()
	return cond.call()

func officers() -> Array:
	return wanted.cops.filter(func(c): return is_instance_valid(c) and not c.is_queued_for_deletion() and not (c as NPCController).is_dead())

func clean() -> void:
	wanted.set_level(0, "test")
	for d in wanted.cruisers:
		if is_instance_valid(d["car"]):
			(d["car"] as Node).queue_free()
	for c in wanted.cops:
		if is_instance_valid(c):
			(c as Node).queue_free()
	wanted.cruisers.clear()
	wanted.cops.clear()
	wanted._spawn_cool = 0.0
	hp.reset()
	shots = 0
	first_shot = -1.0
	await seconds(0.5)

func place(p: Vector3) -> void:
	w.player.global_position = p
	w.player.velocity = Vector3.ZERO
	var st := w.get_node("WorldStreamer") as WorldStreamer
	await seconds(0.5)
	await until(func(): return st.settled(), 30.0)
	w.player.global_position = p
	w.player.velocity = Vector3.ZERO
	await seconds(1.0)

## A patrol car the way the game makes one, at a chosen place. No further one comes.
func patrol(pos: Vector3, fwd: Vector3) -> Vehicle:
	wanted._spawn_cool = 9999.0
	var car := (w.get_node("WorldStreamer") as WorldStreamer).make_car("VH_Police_01", Transform3D(Basis.looking_at(-fwd, Vector3.UP), pos + Vector3(0, 0.25, 0)))
	car.add_to_group(&"police")
	car.add_to_group(&"police_cars")
	w.vehicles_root.add_child(car)
	for seat: StringName in CarCrew.SEATS:
		CarCrew.seat(car, {"body": CarCrew.COP, "tints": {}, "key": CarCrew.COP}, null, seat)
	wanted.cruisers.append({"car": car, "dismounted": false})
	return car

func in_box(car: Vehicle) -> bool:
	for z in [2.4, 0.0, -2.4]:
		var p := car.global_transform * Vector3(0, 0, z)
		if absf(TrafficPilot._off(p.x)) < WorldLayout.ROAD_HALF and absf(TrafficPilot._off(p.z)) < WorldLayout.ROAD_HALF:
			return true
	return false

func take_car(pos: Vector3, fwd: Vector3) -> Vehicle:
	var car := w.get_node("PlayerCar") as Vehicle
	car.global_transform = Transform3D(Basis.looking_at(-fwd, Vector3.UP), pos + Vector3(0, 0.3, 0))
	car.roll_on(Vector3.ZERO)
	car.angular_velocity = Vector3.ZERO
	await seconds(1.0)
	w.player.global_position = car.get_socket(&"SOCKET_Exit_Left").global_position
	await seconds(0.4)
	car.enter(w.player)
	await until(func(): return w.player.vehicle == car and car.state == Vehicle.State.DRIVING, 6.0)
	return car

func leave_car() -> void:
	if w.player.vehicle != null:
		(w.player.vehicle as Vehicle).eject_driver()
	await seconds(0.5)

func _initialize() -> void:
	_run()

func _run() -> void:
	print("[GPTEST] == the police ladder (T-OW-25)")
	w = (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	w.get_node("Traffic").max_cars = 0
	w.get_node("Pedestrians").max_peds = 0
	root.add_child(w)
	await seconds(3.0)
	wanted = w.get_node("Wanted")
	rs = w.get_node("Respawn")
	hud = w.get_node("WorldHUD")
	hp = w.player.get_node("Health")
	rs.busted.connect(func(): busted += 1)
	w.cash = 1000
	var only := OS.get_environment("UW_LADDER")
	for part in ["foot", "threat", "car", "board", "wall", "box", "flee", "story"]:
		if only == "" or part in only.split(","):
			print("[LADDER] -- ", part)
			await clean()
			await call("_part_" + part)
			await leave_car()
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	w.queue_free()
	Engine.time_scale = 1.0
	for i in 20:
		await physics_frame
	quit(0 if failures.is_empty() else 1)

var home := WorldLayout.node_pos(5, 3) + Vector3(7.0, 0.2, 30.0)      # sidewalk, middle of a block

## Four shots into the ground, then he stands there and does nothing.
func _wait_for_them(what: String) -> Dictionary:
	var wc := w.player.get_node("WeaponController")
	for i in 4:
		wc.shot_fired.emit({})
	wanted.report("shots_fired")
	var t0 := now()
	busted = 0
	check(wanted.stars == 1, "%s: four shots into the ground are one star (%d)" % [what, wanted.stars])
	var out := await until(func(): return not officers().is_empty(), OUT_IN)
	var t_out := now()
	check(out, "%s: an officer is in the street %.1f s after the shots (at most %.0f)" % [what, t_out - t0, OUT_IN])
	var low := [hp.health]
	var end := func() -> bool:
		low[0] = minf(low[0], hp.health)
		return busted > 0 or w.player.is_dead() or FailScreen.up()
	await until(end, ARREST_IN)
	var t := now() - t_out
	print("[LADDER] %s: officer out after %.1f s, first shot %s, %d shots, lowest health %.0f, dead %s, end after %.1f s" % [what, t_out - t0,
		"never" if first_shot < 0.0 else "%.1f s later" % (first_shot - t_out), shots, low[0], w.player.is_dead(), t])
	check(shots == 0 and low[0] >= hp.max_health - 0.1 and not w.player.is_dead(), "%s: nobody shoots at a man who stands still (%d shots, lowest health %.0f)" % [what, shots, low[0]])
	return {"t": t}

func _part_foot() -> void:
	await place(home)
	var r := await _wait_for_them("on foot")
	check(busted == 1 and r.t <= ARREST_IN, "on foot: BUSTED %.1f s after the officer got out (at most %.0f)" % [r.t, ARREST_IN])
	await until(func(): return not rs.busy, 12.0)
	check(w.player.global_position.distance_to(RespawnSystem.police_pos()) < 3.0 and wanted.stars == 0 and w.cash == 750,
		"he leaves the police station, bail paid, no stars (cash %d)" % w.cash)

func _part_threat() -> void:
	await place(home)
	wanted._spawn_cool = 9999.0
	wanted.set_level(1, "test")
	hp.invulnerable = true
	wanted._spawn_cop(w.player.global_position + Vector3(0, 0.2, 14.0))
	var cop := wanted.cops.back() as NPCController
	await seconds(0.8)
	check(shots == 0, "one star, hands empty: the officer walks up and does not fire")
	var to := cop.global_position - w.player.global_position
	w.player.camera_rig.set_yaw(atan2(-to.x, -to.z))
	Input.action_press("aim")
	var fired := await until(func(): return shots > 0, 4.0)
	print("[LADDER] aiming %s, threat %.1f, officer %s arrest %s sees %s, %.1f m" % [w.player.is_aiming, rs.get("threat_left") if "threat_left" in rs else -1.0, cop.get_state(), cop.arrest_mode, cop.target_visible, cop.global_position.distance_to(w.player.global_position)])
	Input.action_release("aim")
	check(w.player.camera_rig != null and fired, "he aims at the officer: the officer fires")
	await clean()
	wanted._spawn_cool = 9999.0
	wanted.set_level(1, "test")
	wanted._spawn_cop(w.player.global_position + Vector3(0, 0.2, 25.0))
	cop = wanted.cops.back() as NPCController
	await seconds(0.5)
	w.player.get_node("WeaponController").shot_fired.emit({})
	check(await until(func(): return shots > 0, 5.0), "he shoots near an officer: the officer fires")
	var info := DamageInfo.new()
	info.amount = 5.0
	info.base_damage = 5.0
	info.source = w.player
	(cop.get_node("Health") as DamageReceiver).apply_damage(info)
	await seconds(0.2)
	check(wanted.stars == 2, "he hits an officer: two stars (%d)" % wanted.stars)
	await seconds(6.0)
	shots = 0
	await seconds(1.0)
	check(shots == 0, "he stopped and stands still: 6 s later nobody fires any more (%d shots)" % shots)
	await until(func(): return not rs.busy, 14.0)
	await clean()
	await place(home)
	wanted._spawn_cool = 9999.0
	wanted.set_level(3, "test")
	wanted._spawn_cop(w.player.global_position + Vector3(0, 0.2, 14.0))
	check(await until(func(): return shots > 0, 5.0), "three stars: they fire")
	await clean()
	hp.invulnerable = false

## Jason sits in a standing car in the lane, a patrol car comes up from behind.
func _part_car() -> void:
	await place(home)
	var a := WorldLayout.node_pos(5, 3)
	var fwd := Vector3(0, 0, -1)
	var car := await take_car(a + Vector3(2.0, 0.0, 34.0), fwd)
	check(w.player.vehicle == car, "Jason sits in a standing car in the lane")
	busted = 0
	wanted.set_level(1, "test")
	var pol := patrol(a + Vector3(2.0, 0.0, 72.0), fwd)
	await until(func(): return pol.global_position.distance_to(car.global_position) < 14.0, 15.0)
	var from := car.global_position
	var t := now()
	var out := await until(func(): return not officers().is_empty(), STAND_OUT)
	check(out, "an officer is out %.1f s after the patrol car reached him (at most %.0f)" % [now() - t, STAND_OUT])
	var far := [0.0]
	var end := func() -> bool:
		far[0] = maxf(far[0], car.global_position.distance_to(from))
		return busted > 0 or w.player.is_dead()
	await until(end, ARREST_IN)
	print("[LADDER] car: moved %.2f m, busted %d after %.1f s, %d shots, patrol car %.1f m away" % [far[0], busted, now() - t, shots, pol.global_position.distance_to(car.global_position)])
	check(far[0] <= SHOVE, "his standing car is not pushed (%.2f m, at most %.1f)" % [far[0], SHOVE])
	check(busted == 1 and shots == 0, "they arrest him in the car, without a shot (%d shots)" % shots)
	await until(func(): return not rs.busy, 12.0)
	check(w.player.vehicle == null and wanted.stars == 0, "and he leaves the police station on foot")

## An officer stands at the door while he gets in (also the way it is when he takes their own car). Until he has the
## pedals he can do nothing, so nothing may be decided: gas at once and he is away; if he stays, they have him.
func _part_board() -> void:
	await place(home)
	var a := WorldLayout.node_pos(5, 3)
	for flees: bool in [true, false]:
		var case := "gas at once" if flees else "he stays"
		var car := w.get_node("PlayerCar") as Vehicle
		car.repair(1.0)
		car.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0, 1), Vector3.UP), a + Vector3(2.0, 0.3, 60.0))
		car.roll_on(Vector3.ZERO)
		await seconds(1.0)
		wanted._spawn_cool = 9999.0
		w.player.global_position = car.get_socket(&"SOCKET_Exit_Left").global_position
		wanted.set_level(1, "test")
		var cop := wanted._spawn_cop(car.global_transform * Vector3(1.9, 0.3, 1.6))
		busted = 0
		car.enter(w.player)
		var beside := false
		while car.state == Vehicle.State.ENTERING:
			beside = beside or rs._in_reach(wanted)
			await step()
		check(beside and busted == 0 and w.player.vehicle == car and car.state == Vehicle.State.DRIVING,
			"%s: an officer at the door does not end it while he gets in (beside him %s, busted %d, %.2f s on the clock)" % [case, beside, busted, rs.arrest_time])
		var t := now()
		if flees:
			Input.action_press("vehicle_accelerate")
			await until(func(): return busted > 0 or car.forward_speed > 6.0, 5.0)
			Input.action_release("vehicle_accelerate")
			check(busted == 0 and car.forward_speed > 6.0, "%s: he drives off (%.1f m/s after %.1f s, busted %d)" % [case, car.forward_speed, now() - t, busted])
		else:
			await until(func(): return busted > 0, ARREST_IN)
			check(busted == 1 and now() - t >= RespawnSystem.ARREST_TIME - 0.1, "%s: they arrest him at the wheel (%.1f s after he had the pedals)" % [case, now() - t])
			await until(func(): return not rs.busy, 12.0)
		if is_instance_valid(cop):
			cop.queue_free()
		await leave_car()
		car.global_position = a + Vector3(2.0, 0.3, 34.0)       # where the part before left it, out of the next one's way
		car.roll_on(Vector3.ZERO)
		await clean()

## A patrol car hangs with its nose on a house wall after a turn; the chase goes on somewhere else.
func _part_wall() -> void:
	await place(WorldLayout.node_pos(5, 5) + Vector3(7.0, 0.2, 30.0))
	hp.invulnerable = true
	for k in 3:
		await clean()
		wanted.set_level(3, "test")
		var n := WorldLayout.node_pos(5, 3)
		# nose on the building line beside a crossing / on a sidewalk along the wall / square to the kerb
		var spot: Vector3 = [n + Vector3(9.0, 0.0, 12.0), n + Vector3(-7.2, 0.0, 26.0), n + Vector3(16.0, 0.0, -7.4)][k]
		var fwd: Vector3 = [Vector3(1, 0, 0.3), Vector3(-1, 0, -0.2), Vector3(0.2, 0, -1)][k]
		var pol := patrol(spot, fwd.normalized())
		await seconds(1.0)
		var at := pol.global_position
		var t := now()
		var free := await until(func(): return is_instance_valid(pol) and pol.global_position.distance_to(at) > 12.0 and pol.forward_speed > 3.0, FREE_IN + 6.0)
		var took := now() - t
		check(free and took <= FREE_IN, "patrol car with its nose at wall %d drives on after %.1f s (at most %.0f; %.1f m away)" % [k + 1, took, FREE_IN, pol.global_position.distance_to(at)])
	await clean()
	hp.invulnerable = false

## The chase ends while patrol cars are in a crossing; and he stands at a crossing while they come.
func _part_box() -> void:
	var n := WorldLayout.node_pos(5, 3)
	await place(n + Vector3(8.0, 0.2, 40.0))
	wanted.set_level(1, "test")
	var one := patrol(n + Vector3(1.0, 0, 2.0), Vector3(1, 0, 0))
	var two := patrol(n + Vector3(0.0, 0, 60.0) + Vector3(2, 0, 24.0), Vector3(0.6, 0, -1).normalized())
	await seconds(0.2)
	wanted.set_level(0, "test")
	await seconds(10.0)
	for pol in [one, two]:
		check(is_instance_valid(pol) and not (in_box(pol) and absf(pol.forward_speed) < 1.0), "no chase any more: 10 s later the patrol car does not stand in a crossing (%s, %.1f m/s)" % [str(pol.global_position) if is_instance_valid(pol) else "gone", pol.forward_speed if is_instance_valid(pol) else 0.0])
	var from := one.global_position if is_instance_valid(one) else Vector3.ZERO
	var stood := 0.0
	for i in int(8.0 * HZ):
		await step()
		if [one, two].any(func(c): return is_instance_valid(c) and in_box(c) and absf(c.forward_speed) < 1.0):
			stood += 1.0 / HZ
	check(stood < 1.0, "nor in the 8 s after that (%.1f s)" % stood)
	var one_ref: WeakRef = weakref(one) if is_instance_valid(one) else null
	var on := one_ref == null or await until(func(): return one_ref.get_ref() == null or one_ref.get_ref().global_position.distance_to(from) > 5.0, 16.0)      # a red light is no fault
	check(on, "it patrols on, it does not stand there for ever")
	await clean()
	await place(n + Vector3(8.0, 0.2, 8.0))
	wanted.set_level(1, "test")
	hp.invulnerable = true
	var pol := patrol(n + Vector3(2.0, 0, 62.0), Vector3(0, 0, -1))
	await until(func(): return not officers().is_empty(), 20.0)
	check(not officers().is_empty() and not in_box(pol), "he stands at the crossing: the patrol car stops in front of it, not in it (%.1f, %.1f from its middle)" % [pol.global_position.x - n.x, pol.global_position.z - n.z])
	await until(func(): return busted > 0 and not rs.busy, 25.0)
	hp.invulnerable = false

## He drives off in front of them: two stars, and the officers go back to their car and follow.
func _part_flee() -> void:
	await place(home)
	hp.invulnerable = true
	var a := WorldLayout.node_pos(5, 3)
	var fwd := Vector3(0, 0, 1)
	var car := await take_car(a + Vector3(-2.0, 0.0, 34.0), fwd)
	wanted.set_level(1, "test")
	var pol := patrol(a + Vector3(-2.0, 0.0, 14.0), fwd)
	check(await until(func(): return not officers().is_empty(), 15.0), "the officers get out behind him")
	Input.action_press("vehicle_accelerate")
	await seconds(4.0)
	Input.action_release("vehicle_accelerate")
	print("[LADDER] he drives %.1f m/s, officers %s m, patrol car %.1f m, health %.0f" % [car.forward_speed, str(officers().map(func(c): return snappedf(c.global_position.distance_to(car.global_position), 0.1))), pol.global_position.distance_to(car.global_position), car.health])
	check(wanted.stars == 2, "he drives off in front of an officer: two stars (%d)" % wanted.stars)
	var at := pol.global_position
	var ref: WeakRef = weakref(pol)
	var crew := await until(func(): return ref.get_ref() != null and CarCrew.of(ref.get_ref()) != null and ref.get_ref().global_position.distance_to(at) > 10.0, 20.0)
	check(crew, "the officers get back in and drive after him; the car does not drive itself (%.1f m)" % (pol.global_position.distance_to(at) if is_instance_valid(pol) else -1.0))
	Input.action_press("vehicle_handbrake")
	await seconds(2.0)
	Input.action_release("vehicle_handbrake")
	hp.invulnerable = false
	car.roll_on(Vector3.ZERO)

func _part_story() -> void:
	var st := w.get_node("Story") as StoryMissions
	w.player.global_position = st.marker.global_position + Vector3(0, 0.3, 0)
	await until(func(): return st.is_active() and st.manager != null and st.manager.state == MissionManager.State.RUNNING, 10.0)
	check(st.is_active(), "a story mission runs")
	await until(func(): return not FailScreen.up() and w.player.input_enabled, 20.0)
	var cash := w.cash
	var r := await _wait_for_them("in a story mission")
	await until(func(): return FailScreen.up(), 1.0)
	check(FailScreen.up() and FailScreen.current.reason == "Busted" and FailScreen.plain("Busted") != "Busted" and r.t <= ARREST_IN,
		"in a story mission: arrested, MISSION FAILED with its own reason (\"%s\")" % (FailScreen.plain(FailScreen.current.reason) if FailScreen.up() else "no screen"))
	await ANSWER.give(self)
	await until(func(): return st.manager != null and st.manager.state == MissionManager.State.RUNNING and not FailScreen.up(), 12.0)
	await seconds(1.0)
	check(st.manager != null and st.manager.state == MissionManager.State.RUNNING and wanted.stars == 0 and officers().is_empty() and w.cash == cash and w.player.input_enabled and not w.player.is_dead(),
		"Retry: the mission runs from its checkpoint, no stars, no officer beside him, no bail (stars %d, officers %d)" % [wanted.stars, officers().size()])
