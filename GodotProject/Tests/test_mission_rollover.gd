extends "res://Tests/test_mission_checkpoints.gd"
## T-MIS-10 - a mission car that ends on its roof or side. Nobody gets into it again (CarTakeover.UPRIGHT), so once Jason
## stands outside the try ends after a few seconds, says why, and Retry puts the car back on its wheels.
##   * at the wheel nothing is counted, he climbs out with the button first; a car that comes down on its wheels is no failure
##   * a checkpoint reached while the car lay there brings it back upright, not into the next failure
##   * the same for a car that carries the load and is not the mission's (The Route)
## Negative controls: UW_CHECKPOINT_SABOTAGE = lying (no failure, as shipped before) | lying_back (Retry brings it back as it lay)
const TapY := preload("res://Tests/tools/side_job_pad.gd")

func tip(car: Vehicle, angle: float) -> void:
	var yaw := car.global_basis.get_euler().y
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, angle), car.global_position + Vector3.UP * (1.6 if angle > 2.0 else 1.2))
	car.roll_on(Vector3.ZERO)
	car.angular_velocity = Vector3.ZERO

func up(car: Vehicle) -> float:
	return car.global_basis.y.y

## Seconds until the mission fails, -1 when it does not.
func fails_after(m: MissionManager, most: float) -> float:
	for i in int(most * PACE):
		if m.state == STATE.FAILED:
			return i / float(PACE)
		await physics_frame
	return -1.0

func climb_out(p: PlayerController) -> bool:
	await TapY.tap_y(self)
	return await until(func(): return p.vehicle == null, 6.0)

func _run() -> void:
	print("[GPTEST] == T-MIS-10 the mission car on its roof")
	await _dead_drop_roof()
	await _leave_level()
	await _route_roof()
	await close()
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)

func _dead_drop_roof() -> void:
	SaveGame.write("world_la", {"kind": "world_la", "cash": 700, "story": ["M00_Arrival", "M02_TheRoute"], "jobs": []})
	await _enter_level()
	if not check(mm != null and mm.state == STATE.RUNNING and await _dd_step(0) and await _dd_step(1), "Dead Drop: he drives the sedan"):
		return
	var p := mm.player as PlayerController
	var car := mm.mission_car
	tip(car, PI)
	await frames(60 * 6)
	check(up(car) < 0.5 and p.vehicle == car and mm.state == STATE.RUNNING, "it lies on its roof and he sits in it: nothing is over yet (up %.2f)" % up(car))
	check(await climb_out(p), "he climbs out with the button")
	check(car.get_enter_distance(p) == INF, "and cannot get in again")
	var s := await fails_after(mm, 12.0)
	check(s > 3.0 and s < 6.0 and FailScreen.up(), "the try ends about 4 s later (%.1f s)" % s)
	if s < 0.0:
		return
	check(mm.fail_reason == "Car rolled over" and FailScreen.current._reason_label.text == UWSettings.text("fail_car_rolled_over") and UWSettings.TEXT_DE.has("fail_car_rolled_over"),
		"the screen says why: '%s'" % FailScreen.current._reason_label.text)
	await answer()
	await frames(60)
	check(mm.state == STATE.RUNNING and mm.current_index == 2 and CheckpointWorld.whole(car), "Retry: same step, the car whole and on its wheels (step %d, up %.2f, %.0f)" % [mm.current_index, up(car), car.health])
	p.global_position = car.get_socket(&"SOCKET_Exit_Left").global_position
	await frames(5)
	await TapY.tap_y(self)
	check(await until(func(): return p.vehicle == car and car.state == Vehicle.State.DRIVING, 6.0), "he gets in")
	var from := car.global_position
	Input.action_press("vehicle_accelerate")
	await frames(120)
	Input.action_release("vehicle_accelerate")
	check(car.global_position.distance_to(from) > 4.0 and mm.state == STATE.RUNNING, "and it drives (%.1f m)" % car.global_position.distance_to(from))
	# out of it, on its side for two seconds, then back on its wheels: no failure
	car.roll_on(Vector3.ZERO)
	await frames(30)
	await climb_out(p)
	tip(car, PI / 2.0)
	await frames(120)
	car.global_transform = Transform3D(Basis(Vector3.UP, car.global_basis.get_euler().y), car.global_position + Vector3.UP * 0.5)
	car.roll_on(Vector3.ZERO)
	check(await fails_after(mm, 6.0) < 0.0 and up(car) > 0.8, "on its side for two seconds and back on its wheels: he plays on")
	# the checkpoint of the garage while the car lies there
	await _dd_step(1)
	p.global_position = car.get_socket(&"SOCKET_Exit_Left").global_position
	await frames(3)
	car.enter(p)
	await until(func(): return car.state == Vehicle.State.DRIVING, 6.0)
	tip(car, PI)
	car.global_position = (game.level.get_node(mm.current_objective().target_path) as Node3D).global_position + Vector3.UP * 1.6
	await until(func(): return mm.current_index == 3, 4.0)
	check(mm.current_index == 3 and up(car) < 0.5, "the car slides into the garage on its roof: the step counts (up %.2f)" % up(car))
	await frames(60)                               # it comes to rest
	check(await climb_out(p), "he climbs out there (%s, car state %d, at %s)" % [p.global_position, car.state, car.global_position])
	s = await fails_after(mm, 12.0)
	check(s > 3.0 and s < 6.0, "it ends there too (%.1f s, up %.2f)" % [s, up(car)])
	if s < 0.0:
		return
	await answer()
	s = await fails_after(mm, 8.0)
	check(s < 0.0 and mm.current_index == 3 and CheckpointWorld.whole(car), "Retry: the car stands on its wheels and nothing fails again (up %.2f, %.1f s)" % [up(car), s])

## The Route: the load rides in a car that does not belong to the mission.
func _route_roof() -> void:
	await begin("LA", ["M00_Arrival"])
	await to_marker()
	while st.manager != null and st.manager.state == STATE.RUNNING and not (is_instance_valid(st.manager.package) and st.manager.package.is_held()):
		if not await reach(st.manager.current_index):
			break
	var m := st.manager
	if not check(m != null and is_instance_valid(m.package) and m.package.is_held(), "The Route: he has the load"):
		return
	var car := w.get_node("PlayerCar") as Vehicle
	put_car(car, w.player.global_position + Vector3(4, 0, 0))
	await frames(30)
	await board(car)
	await frames(30)
	check(m.package.is_loaded() and m.package.vehicle == car and m.mission_car != car, "it rides in his own car")
	var step := m.current_index
	tip(car, PI)
	await frames(60)
	await climb_out(w.player)
	var s := await fails_after(m, 12.0)
	check(s > 3.0 and s < 6.0 and m.fail_reason == "Cargo car rolled over", "the car with the load on its roof ends the try (%.1f s, '%s')" % [s, FailScreen.plain(m.fail_reason)])
	if s < 0.0:
		return
	await answer()
	await frames(30)
	check(st.manager.state == STATE.RUNNING and st.manager.current_index == step and is_instance_valid(st.manager.package) and st.manager.package.is_held(),
		"Retry: he has the load (step %d of %d)" % [st.manager.current_index, step])
	check(CheckpointWorld.whole(car), "and his car stands on its wheels, whole (up %.2f, %.0f)" % [up(car), car.health])
	check(await fails_after(st.manager, 6.0) < 0.0, "and nothing fails again")
