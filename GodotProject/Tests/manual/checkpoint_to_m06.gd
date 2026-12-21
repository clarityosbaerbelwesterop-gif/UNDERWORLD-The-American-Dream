extends SceneTree
## Manual integration probe: stage the three-star getaway checkpoint, then use
## mapped inputs only through the first active Brooklyn objective. Run with the
## isolated synthetic save described in Docs/Reports/BrooklynCheckpointReview.md.
const HZ := 60.0
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func seconds(s: float) -> void:
	for i in int(s * HZ):
		await physics_frame

func _wait_until(cond: Callable, max_s: float) -> bool:
	for i in int(max_s * HZ):
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _initialize() -> void:
	_run()

func _put(w: WorldRoot, p: Vector3) -> void:
	if w.player.vehicle != null:
		var car := w.player.vehicle as Vehicle
		car.global_transform = Transform3D(car.global_basis, p + Vector3(0, 0.6, 0))
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
	else:
		w.player.global_position = p + Vector3(0, 0.3, 0)
		w.player.velocity = Vector3.ZERO

func _objective(st: StoryMissions) -> String:
	return st.manager.objective_text() if st.manager != null else ""

func _run() -> void:
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	root.add_child(w)
	current_scene = w
	await seconds(3.0)
	var st := w.get_node("Story") as StoryMissions
	if st.marker == null or String(st.next_mission().get("id", "")) != "M04_TheRaid":
		print("ESCAPE_SETUP_FAIL ", st.next_mission().get("id", ""), " cash=", w.cash)
		quit(2)
		return
	print("ESCAPE_FIXTURE_LA cash=", w.cash, " story=", w.story_done)
	_put(w, st.marker.global_position)
	await _wait_until(func(): return st.is_active() and st.manager != null and st.manager.state == MissionManager.State.RUNNING, 4.0)
	var hp := w.player.get_node("Health") as DamageReceiver
	check(hp.health < hp.max_health * 0.7, "Jason starts the raid wounded (%.0f / %.0f)" % [hp.health, hp.max_health])
	var feds := get_nodes_in_group(&"raid")
	check(feds.size() == 5, "five FBI agents storm the yard")
	var live := feds.filter(func(f): return (f as Node3D).visible and (not (f is MissionEnemy) or (f as MissionEnemy).active))
	check(live.size() == 5, "the agents are awake and visible, not dormant ambush waves (%d/5)" % live.size())
	await seconds(1.0)
	for f in feds:
		var info := DamageInfo.new()
		info.amount = 999.0
		info.base_damage = 999.0
		info.source = w.player
		(f.get_node("Health") as DamageReceiver).apply_damage(info)
	await _wait_until(func(): return _objective(st) == "Get to the car.", 6.0)
	check(_objective(st) == "Get to the car.", "raid survived: '%s'" % _objective(st))
	var esc := st.set_root.get_node("Car_Escape") as Vehicle
	_put(w, esc.global_position + Vector3(0, 0, 2.6))
	await seconds(0.5)
	esc.enter(w.player)
	var wanted := w.get_node("Wanted") as WantedSystem
	await _wait_until(func(): return wanted.stars >= 3, 6.0)
	check(wanted.stars == 3 and _objective(st) == "Lose the feds.", "escape: %d stars, '%s'" % [wanted.stars, _objective(st)])
	# Before this boundary the test sets up the checkpoint. After it, only Input changes.
	var origin := esc.global_position
	var max_m := 0.0
	print("ESCAPE_INPUT_START pos=", origin, " facing=", esc.global_basis.z)
	Input.action_press("vehicle_accelerate", 0.8)
	for i in range(60 * 45):
		await physics_frame
		if not is_instance_valid(esc):
			break
		max_m = maxf(max_m, origin.distance_to(esc.global_position))
		if i % 300 == 0:
			print("ESCAPE_SAMPLE frame=", i, " pos=", esc.global_position, " speed=", esc.forward_speed, " stars=", wanted.stars, " time_unseen=", wanted.unseen_time)
		if w.story_done.has("M04_TheRaid") or w.player.vehicle != esc:
			break
	Input.action_release("vehicle_accelerate")
	var passed := w.story_done.has("M04_TheRaid")
	print("ESCAPE_RESULT passed=", passed, " max_m=", max_m, " stars=", wanted.stars)
	if not passed or not failures.is_empty():
		quit(1)
		return
	await seconds(4.0)
	if w.player.vehicle != null:
		Input.action_press("enter_vehicle")
		await seconds(0.1)
		Input.action_release("enter_vehicle")
	await seconds(2.0)
	if not is_instance_valid(st.marker) or w.player.vehicle != null:
		print("WINGS_APPROACH_FAILED marker=", st.marker, " vehicle=", w.player.vehicle)
		quit(1)
		return
	print("WINGS_APPROACH_START ", w.player.global_position, " to ", st.marker.global_position)
	var initial_cash := w.cash
	await _walk(w, st.marker.global_position, 1.2, 100.0)
	var started := await _wait_until(func(): return st.is_active() and st.manager != null and st.manager.state == MissionManager.State.RUNNING, 5.0)
	if not started:
		print("WINGS_APPROACH_FAILED position=", w.player.global_position)
		quit(1)
		return
	var plane := st.set_root.get_node("Plane") as Aircraft
	await _walk(w, plane.get_socket(&"SOCKET_Exit_Left").global_position, 1.3, 25.0)
	await _wait_until(func(): return st.manager.current_index == 1, 4.0)
	Input.action_press("enter_vehicle")
	await physics_frame
	await physics_frame
	Input.action_release("enter_vehicle")
	var boarded := await _wait_until(func(): return w.player.vehicle == plane, 3.0)
	print("WINGS_BOARDED ", boarded)
	if not boarded:
		quit(1)
		return
	Input.action_press("sprint")
	await _wait_until(func(): return plane.speed > 31.0, 9.0)
	Input.action_press("move_back")
	await _wait_until(func(): return plane.pitch > 0.23, 3.0)
	Input.action_release("move_back")
	var climbing := await _wait_until(func(): return st.manager.current_index == 3, 12.0)
	print("WINGS_AIRBORNE ", climbing, " altitude=", plane.altitude())
	var next := false
	for i in range(60 * 65):
		await physics_frame
		var loaded := current_scene as WorldRoot
		if loaded != null and loaded.save_slot == "world_ny":
			next = true
			break
		if i % 600 == 0 and is_instance_valid(plane):
			print("WINGS_SAMPLE flight_frame=", i, " pos=", plane.global_position, " pitch=", plane.pitch)
	Input.action_release("sprint")
	var ny := current_scene as WorldRoot
	var saved := SaveGame.read("world_ny")
	passed = next and ny != null and ny.cash >= initial_cash and ny.story_done.has("M05_Wings") and int(saved.get("cash", -1)) == ny.cash
	if passed:
		await seconds(2.0)
		var ny_story := ny.get_node("Story") as StoryMissions
		var m06 := String(ny_story.next_mission().get("id", "")) == "M06_NewYork" and is_instance_valid(ny_story.marker)
		var ready := ny.player != null and ny.player.vehicle == null and ny.player.is_physics_processing() and ny.player.camera_rig.camera.current
		passed = m06 and ready
		if passed:
			var start := ny.player.global_position
			print("M06_APPROACH ", start, " to ", ny_story.marker.global_position)
			await _walk(ny, ny_story.marker.global_position, 1.2, 18.0, ny_story.is_active)
			check(ny.player.global_position.distance_to(start) > 0.5, "Brooklyn movement inputs change the player position")
			check(await _wait_until(func(): return ny_story.is_active() and ny_story.manager != null and ny_story.manager.state == MissionManager.State.RUNNING, 4.0), "M06 starts using movement inputs")
			check(_objective(ny_story) == "Pay the landlord for the room.", "M06 first objective is active")
			passed = failures.is_empty()
	print("WINGS_RESULT passed=", passed, " brooklyn=", next, " saved_cash=", saved.get("cash", -1), " story=", saved.get("story", []))
	quit(0 if passed else 1)

func _clear_look() -> void:
	for a in ["look_left", "look_right", "look_up", "look_down"]:
		Input.action_release(a)

func _look(w: WorldRoot, point: Vector3) -> void:
	var rig := w.player.camera_rig
	var rel := point - rig.camera.global_position
	var desired_yaw := atan2(-rel.x, -rel.z)
	var desired_pitch := atan2(rel.y, Vector2(rel.x, rel.z).length())
	var dy := wrapf(desired_yaw - rig.yaw - rig.recoil_offset.x, -PI, PI)
	var dp := desired_pitch - rig.get_effective_pitch()
	_clear_look()
	if absf(dy) > 0.004:
		Input.action_press("look_left" if dy > 0 else "look_right", clampf(absf(dy) * 25.0, 0.23, 1.0))
	if absf(dp) > 0.004:
		Input.action_press("look_up" if dp > 0 else "look_down", clampf(absf(dp) * 25.0, 0.23, 1.0))

func _walk(w: WorldRoot, point: Vector3, radius: float, limit: float, stop := Callable()) -> void:
	for i in int(limit * HZ):
		if stop.is_valid() and stop.call():
			break
		var pos := w.player.global_position
		var delta := Vector2(point.x - pos.x, point.z - pos.z)
		if delta.length() < radius:
			break
		_look(w, Vector3(point.x, w.player.camera_rig.camera.global_position.y, point.z))
		var desired := atan2(-delta.x, -delta.y)
		if absf(wrapf(desired - w.player.camera_rig.yaw, -PI, PI)) < 0.35:
			Input.action_press("move_forward")
			Input.action_press("sprint")
		else:
			Input.action_release("move_forward")
			Input.action_release("sprint")
		await physics_frame
	Input.action_release("move_forward")
	Input.action_release("sprint")
	_clear_look()
