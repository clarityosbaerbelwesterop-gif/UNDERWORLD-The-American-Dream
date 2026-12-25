extends SceneTree
## T-VEH-10 - the car stands still when the game takes the wheel from the player.
##   1. wasted:  shot at the wheel of a stolen car at speed, gas and steering held; the car brakes and stays
##   2. own:     mission failed in his own standing car: it must not back away; after "Retry" it is his again
##      failed:  the same in a stolen car at speed; nothing he still holds after "Retry" acts, then the car is his again
##   3. talk:    he drives up to the Contact of The Route at speed with the gas held; the car stops and stays, the skip
##               button (Y, also "get out") skips and does not throw him out, afterwards gas and door are his again
##   4. cut:     the mission fails in the middle of the talk; the car stays held by the failure, not by the talk
##   5. halfway: the talk begins while he is getting out; he stands there and waits, keys stay off until it is over
## Staged: where the car stands and how it gets a driver before him. Never staged: what trigger, stick and button do.
## Negative controls (debug builds only), UW_TAKEOVER_SABOTAGE=
##   dead_hands   the car asks nobody: gas on a stolen car, reverse gear on his own (as shipped)
##   talk_drives  a filmed talk does not take the car from him (as shipped)
##   thrown_out   the skip button opens the door (as shipped)
const PAD := preload("res://Tests/tools/demo_pad.gd")
const BRAKES := 5.0                      ## m/s2 every car manages at least; it must stand within v*v / (2 * BRAKES) + SLACK
const SLACK := 1.5                       ## m
var failures: PackedStringArray = []
var w: WorldRoot
var p: PlayerController
var st: StoryMissions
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

func gas(v: float) -> void:
	PAD.axis(JOY_AXIS_TRIGGER_RIGHT, v)

func steer(v: float) -> void:
	PAD.axis(JOY_AXIS_LEFT_X, -v)

func hands_off() -> void:
	gas(0.0)
	steer(0.0)
	PAD.button(JOY_BUTTON_Y, false)

func tap(b: JoyButton) -> void:
	PAD.button(b, true)
	await frames(3)
	PAD.button(b, false)
	await frames(3)

func planar(car: Vehicle) -> float:
	return car.linear_velocity.slide(Vector3.UP).length()

func allowed(v: float) -> float:
	return v * v / (2.0 * BRAKES) + SLACK

## The road round here is free, now and for the whole test. st.start() and Retry let the traffic drive again, so every place
## where a car is put down is cleared first: a car set down inside another one is thrown 8 m along the road.
func _road_free(at: Vector3, but: Vehicle = null) -> void:
	(w.get_node("Traffic") as TrafficSystem).suspended = true
	for v in get_nodes_in_group(&"vehicles"):
		if v is Vehicle and v != but and v.name != &"PlayerCar" and v.global_position.distance_to(at) < 250.0:      # nobody who drives on for the next 12 s gets here
			v.queue_free()
	for n in get_nodes_in_group(&"pedestrians"):
		if n is NPCController and n.global_position.distance_to(at) < 60.0 and not st.is_ancestor_of(n):
			n.queue_free()
	await frames(2)

## A car somebody was driving, at `at`, and Jason at its wheel.
func stolen(at: Transform3D) -> Vehicle:
	p.global_position = at.origin + Vector3(3, 0.2, 0)
	p.velocity = Vector3.ZERO
	await until(func(): return streamer.settled(), 20.0)
	await _road_free(at.origin)
	var car := streamer.make_car("VH_Sedan_01", at)
	w.vehicles_root.add_child(car)
	car.set_controls(0.0, 0.0, 0.0)
	await frames(30)
	await _sit(car)
	check(car.driver_out and p.vehicle == car and car.state == Vehicle.State.DRIVING, "he sits in a car taken from its driver")
	return car

func _sit(car: Vehicle) -> void:
	p.global_position = car.get_enter_pose(&"SOCKET_Exit_Left").origin + car.global_basis.x * 0.25 + Vector3(0, 0.1, 0)
	await frames(2)
	await tap(JOY_BUTTON_Y)
	await until(func(): return car.state == Vehicle.State.DRIVING, 5.0)
	await frames(20)

## From now on: how far the car still goes and whether it ever gets faster. Ends when `over` says so.
func roll_out(car: Vehicle, over: Callable, seconds: float) -> Dictionary:
	var r := {"way": 0.0, "faster": 0.0, "v0": planar(car), "back": 0.0, "end": INF, "ticks": 0}
	var last := car.global_position
	var least := planar(car)
	for i in int(seconds * 60.0):
		await physics_frame
		if not is_instance_valid(car) or over.call():
			break
		var step := (car.global_position - last).slide(Vector3.UP)
		last = car.global_position
		r.way += step.length()
		r.back += maxf(0.0, -step.dot(car.global_basis.z))
		r.end = planar(car)
		r.faster = maxf(r.faster, r.end - least)
		least = minf(least, r.end)
		r.ticks += 1
	return r

func said(r: Dictionary) -> String:
	return "%.1f m/s, %.2f m in %d ticks (allowed %.1f), last %.2f m/s, gained %.2f" % [r.v0, r.way, r.ticks, allowed(r.v0), r.end, r.faster]

func _run() -> void:
	w = (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	w.story_done = ["M00_Arrival"]
	root.add_child(w)
	current_scene = w
	p = w.player
	st = w.get_node("Story")
	streamer = w.get_node("WorldStreamer")
	await until(func(): return streamer.settled(), 60.0)
	(w.get_node("Traffic") as TrafficSystem).suspended = true
	for part: String in ["wasted", "own", "failed", "talk", "halfway"]:
		print("[GPTEST] == ", part)
		await call("_" + part)
		hands_off()
		if p.vehicle is Vehicle:
			(p.vehicle as Vehicle).eject_driver()
		await frames(10)
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	for f in failures:
		print("[GPTEST]   - ", f)
	quit(0 if failures.is_empty() else 1)

func lane() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(-170.0, 0.4, -276.0))

func _wasted() -> void:
	var car := await stolen(lane())
	gas(1.0)
	await until(func(): return planar(car) > 6.0, 6.0)
	steer(0.4)
	var respawn := w.get_node("Respawn") as RespawnSystem
	_kill()
	await until(func(): return respawn.busy, 2.0)
	var r := await roll_out(car, func(): return p.vehicle == null, 12.0)
	check(r.v0 > 5.0 and r.faster < 0.3 and r.way < allowed(r.v0) and r.end < 0.2, "wasted at the wheel with the gas held, the stolen car stops: " + said(r))
	hands_off()
	check(await until(func(): return not respawn.busy and p.input_enabled, 12.0), "he is up again")
	car.queue_free()

func _kill() -> void:
	var hp := p.get_node("Health") as DamageReceiver
	hp.invulnerable = false
	var i := DamageInfo.new()
	i.amount = 9999.0
	i.base_damage = 9999.0
	hp.apply_damage(i)

func _own() -> void:
	st.start(st.missions.filter(func(m: Dictionary) -> bool: return m.id == "M02_TheRoute")[0])
	await until(func(): return p.input_enabled, 20.0)
	var own := w.vehicles_root.get_node_or_null("PlayerCar") as Vehicle
	if own == null:
		own = streamer.make_car("VH_Sedan_01", lane())
		w.vehicles_root.add_child(own)
	own.global_transform = lane()
	own.linear_velocity = Vector3.ZERO
	p.global_position = lane().origin + Vector3(3, 0.2, 0)
	await until(func(): return streamer.settled(), 20.0)
	await frames(60)
	await _sit(own)
	check(p.vehicle == own and not own.driver_out, "he sits in his own car")
	st.manager.fail("Jason died")
	var r := await roll_out(own, func(): return paused, 8.0)
	check(p.vehicle == own and r.ticks > 30 and r.back < 0.1 and r.way < 0.2, "mission failed in his own standing car: it does not back away (%.2f m back): %s" % [r.back, said(r)])
	await _retry()
	hands_off()
	await until(func(): return not InputGate.closed(), 2.0)
	if p.vehicle != own:
		await _back_in(own)
	await _drives(own, "after Retry his own car is his again")
	own.eject_driver()
	await frames(10)
	own.global_transform = Transform3D(Basis.IDENTITY, Vector3(-86.0, 0.4, -276.0))      # off this street, the next parts start here

func _failed() -> void:
	var car := await stolen(lane())
	gas(1.0)
	steer(0.1)
	await until(func(): return planar(car) > 9.0, 6.0)
	st.manager.fail("Jason died")
	var r := await roll_out(car, func(): return paused, 8.0)
	check(r.v0 > 8.0 and r.faster < 0.3 and r.way < allowed(r.v0), "mission failed with the gas held, the stolen car brakes: " + said(r))
	await _retry()
	check(InputGate.closed(), "gas still held after Retry: the gate is still shut")
	if p.vehicle != car:                             # the retry put him somewhere else: a stolen car again, same finger
		await _back_in(car)
	r = await roll_out(car, func(): return false, 1.5)
	check(p.vehicle == car and r.way < 0.3, "the finger still on the gas does not drive off: " + said(r))
	hands_off()
	await until(func(): return not InputGate.closed(), 2.0)
	await _drives(car, "after Retry the stolen car is his again")
	car.eject_driver()
	car.queue_free()
	await frames(10)

func _back_in(car: Vehicle) -> void:
	if p.vehicle is Vehicle:
		(p.vehicle as Vehicle).eject_driver()
		await frames(5)
	await _road_free(lane().origin, car)
	car.global_transform = lane()
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	p.global_position = lane().origin + Vector3(2, 0.2, 0)
	await until(func(): return streamer.settled(), 20.0)
	p.global_position = car.get_enter_pose(&"SOCKET_Exit_Left").origin + car.global_basis.x * 0.25 + Vector3(0, 0.1, 0)
	await frames(2)
	car.enter(p)
	await until(func(): return car.state == Vehicle.State.DRIVING, 5.0)

func _retry() -> void:
	await until(func(): return FailScreen.up() and FailScreen.current.armed, 10.0)
	await tap(JOY_BUTTON_A)
	check(await until(func(): return not FailScreen.up(), 25.0), "Retry is answered")

func _drives(car: Vehicle, what: String) -> void:
	await frames(5)
	gas(1.0)
	await frames(90)
	check(p.vehicle == car and car.forward_speed > 3.0, "%s (%.1f m/s after 1.5 s of gas)" % [what, car.forward_speed])
	gas(0.0)

func _talk() -> void:
	for cut in [false, true]:
		var mgr := st.manager
		mgr.debug_set_objective(3)
		await frames(5)
		var car := await stolen(lane())
		gas(1.0)
		if not check(await until(func(): return is_instance_valid(st.dialogue_cam), 12.0), "he drives up to the Contact, the talk begins (%.1f m/s)" % planar(car)):
			return
		steer(0.3)
		var talk := mgr.current_index
		if cut:
			await frames(20)
			mgr.fail("Jason died")
			var c := await roll_out(car, func(): return paused, 8.0)
			check(c.faster < 0.3 and c.way < allowed(c.v0), "failed in the middle of the talk, the car keeps braking: " + said(c))
			check(not is_instance_valid(st.dialogue_cam), "the talk is over")
			hands_off()
			await _retry()
			await until(func(): return not InputGate.closed(), 2.0)
			if is_instance_valid(car):
				await until(func(): return is_instance_valid(st.dialogue_cam) or not mgr.waiting, 6.0)      # it waits for the picture (T-CINE-01)
				if is_instance_valid(st.dialogue_cam):      # the checkpoint begins the talk again: he leaves it
					mgr.skip_lines(true)
					await frames(3)
				if p.vehicle != car:
					await _back_in(car)
				await _drives(car, "the talk that was cut does not keep the car")
			return
		var r := await roll_out(car, func(): return not is_instance_valid(st.dialogue_cam) or planar(car) < 0.05, 6.0)
		var s := await roll_out(car, func(): return not is_instance_valid(st.dialogue_cam), 1.0)
		check(r.v0 > 8.0 and r.faster < 0.3 and r.way < allowed(r.v0) and s.ticks == 60 and s.way < 0.1,
			"talk reached at speed, gas held: the car stops and stays: %s, then %.2f m in %d ticks" % [said(r), s.way, s.ticks])
		hands_off()
		await frames(5)
		var skip := st.dialogue_cam.get_node("Skip") as DialogueSkip if is_instance_valid(st.dialogue_cam) else null
		var before := skip.skipped if skip != null else 0
		await tap(JOY_BUTTON_Y)
		await frames(100)
		check(skip != null and is_instance_valid(skip) and skip.skipped == before + 1 and mgr.current_index == talk, "Y goes on to the next line")
		check(p.vehicle == car and car.state == Vehicle.State.DRIVING, "Y does not make him get out")
		check(is_instance_valid(st.dialogue_cam) and st.dialogue_cam.current and not p.input_enabled, "the picture stays with the talk")
		PAD.button(JOY_BUTTON_Y, true)
		check(await until(func(): return not is_instance_valid(st.dialogue_cam), 6.0), "Y held leaves the talk")
		await frames(60)
		check(p.vehicle == car and car.state == Vehicle.State.DRIVING and car.chase_camera.current, "the key held at the end does not throw him out, the picture is behind the car")
		PAD.button(JOY_BUTTON_Y, false)
		await _drives(car, "after the talk the gas is his again")
		await until(func(): return planar(car) < 1.0, 10.0)
		await tap(JOY_BUTTON_Y)
		check(await until(func(): return p.vehicle == null, 5.0), "and Y is the door again")
		car.queue_free()
		await frames(10)

func _halfway() -> void:
	st.manager.debug_set_objective(5)
	await frames(5)
	var car := await stolen(Transform3D(Basis.IDENTITY, Vector3(-170.0, 0.4, -226.0)))
	st.start_dialogue_cam("Contact")
	await frames(60)
	st.end_dialogue_cam()
	await frames(4)
	await tap(JOY_BUTTON_Y)
	check(p.vehicle == car and car.state == Vehicle.State.DRIVING, "a press 4 ticks after the talk was still meant for the talk: he stays in")
	await frames(30)
	await tap(JOY_BUTTON_Y)
	check(car.state == Vehicle.State.EXITING, "he is getting out")
	st.start_dialogue_cam("Contact")
	await frames(120)
	check(p.vehicle == null and st.dialogue_cam.current and not p.input_enabled, "the talk begins half out of the door: he stands there, the picture and the keys stay with the talk")
	st.end_dialogue_cam()
	await frames(5)
	check(p.input_enabled and p.camera_rig.camera.current, "after it he walks on")
	car.queue_free()
