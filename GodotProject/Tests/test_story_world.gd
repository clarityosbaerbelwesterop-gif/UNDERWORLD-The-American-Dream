extends SceneTree
## T-OW-02 - chapter-1 story missions in the open world: Arrival -> The Route -> (Dead Drop level)
## -> The Raid, played through the real MissionManager with the player, cars and the stash crate.
## Negative control (manual): UW_STORY_SABOTAGE=1 -> story missions never start -> FAIL.
## UW_PLAYTHROUGH_SABOTAGE=1 disables pickup; UW_PAD_SABOTAGE=range allows a remote pickup.
const ANSWER := preload("res://Tests/tools/fail_answer.gd")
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

func _abort(w: WorldRoot) -> void:
	print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
	w.queue_free()
	await seconds(0.3)
	quit(1)

func _tap(action: StringName) -> void:
	Input.action_press(action)
	await physics_frame
	await physics_frame
	Input.action_release(action)

# Walk from the street, including after the chase camera hands back to Jason.
# The marker is freed when crossed; keep only its position across physics frames.
func _walk_to_route(w: WorldRoot, st: StoryMissions) -> bool:
	if not is_instance_valid(st.marker) or st.is_active() or w.player.vehicle != null:
		return false
	var target := st.marker.global_position
	var origin := w.player.global_position
	var explored := false
	for i in int(6.0 * HZ):
		if st.is_active():
			break
		if (origin - w.player.global_position).slide(Vector3.UP).length() > 1.0:
			explored = true
		var offset := target - w.player.global_position
		offset.y = 0.0
		var stick := w.player.camera_rig.get_planar_basis().inverse() * offset.normalized()
		Input.action_press("move_right" if stick.x > 0.0 else "move_left", absf(stick.x))
		Input.action_press("move_back" if stick.z > 0.0 else "move_forward", absf(stick.z))
		await physics_frame
		for action in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
			Input.action_release(action)
	check(explored, "free movement before The Route (from %s to %s)" % [origin, w.player.global_position])
	return await _wait_until(func(): return (st.current.get("id") == "M02_TheRoute" and st.manager != null
		and st.manager.state == MissionManager.State.RUNNING and st.manager.current_index == 0), 4.0)

func _run() -> void:
	print("[GPTEST] == story missions in the open world (T-OW-02)")
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await seconds(3.0)
	(w.player.get_node("Health") as DamageReceiver).invulnerable = true
	var st := w.get_node("Story") as StoryMissions
	check(st.missions.size() >= 4 and String(st.next_mission().get("id", "")) == "M00_Arrival", "chapter 1 data loaded, first mission is Arrival")
	check(st.marker != null, "a story marker stands at the hangar")
	# --- M00 Arrival ------------------------------------------------------------------------
	_put(w, st.marker.global_position)
	await _wait_until(func(): return st.is_active() and st.manager != null and st.manager.state == MissionManager.State.RUNNING, 4.0)
	check(st.is_active() and _objective(st) == "Meet Sam at the hangar.", "Arrival starts: '%s'" % _objective(st))
	if not st.is_active():
		await _abort(w)
		return
	var sam := st.set_root.get_node_or_null("Sam") as Node3D
	check(sam != null, "Sam stands at the hangar")
	_put(w, sam.global_position + Vector3(1.5, 0, 0))
	await _wait_until(func(): return st.dialogue_cam != null, 4.0)
	var hud := w.get_node("WorldHUD") as WorldHUD
	check(st.dialogue_cam != null and w.get_viewport().get_camera_3d() == st.dialogue_cam and hud.letterbox_on() and not w.player.input_enabled,
		"Sam's welcome plays as a two-shot with cinema bars, input paused")
	# T-AUD-04: with voices the welcome takes 15.6 s (the three clips and their pads), 13 s in the data
	await _wait_until(func(): return _objective(st) == "Take the car Sam left for you.", 20.0)
	await seconds(0.3)
	check(st.dialogue_cam == null and not hud.letterbox_on() and w.player.input_enabled and w.get_viewport().get_camera_3d() != null
		and String(w.get_viewport().get_camera_3d().name) != "DialogueCam", "after the dialogue the game camera and input are back")
	check(_objective(st) == "Take the car Sam left for you.", "after Sam's welcome: '%s'" % _objective(st))
	var car := st.set_root.get_node("Car_Sam") as Vehicle
	_put(w, car.global_position + Vector3(0, 0, 2.6))
	await seconds(0.5)
	check(car.enter(w.player), "Jason gets into Sam's car")
	await _wait_until(func(): return _objective(st).begins_with("Drive to your new place"), 6.0)
	# Stage the M00 arrival clear of PlayerCar, parked at (-80, 24) in LA_World.
	# The centre of Area_Safehouse overlaps its bonnet when Sam's sedan faces east.
	_put(w, Vector3(-84.0, 0.0, 22.0))
	var ok := await _wait_until(func(): return w.story_done.has("M00_Arrival"), 8.0)
	check(ok and w.cash == 500, "Arrival passed at the safehouse (cash %d)" % w.cash)
	await seconds(5.0)
	check(is_instance_valid(car) and w.player.vehicle == car, "the car Jason sits in survives the mission clean-up")
	# --- M02 The Route ------------------------------------------------------------------------
	check(String(st.next_mission().get("id", "")) == "M02_TheRoute" and st.marker != null, "The Route is next")
	await _tap(&"enter_vehicle")
	var on_foot := await _wait_until(func(): return (w.player.vehicle == null and w.player.input_enabled
		and w.player.is_physics_processing() and w.player.camera_rig.camera.current), 6.0)
	check(on_foot and not st.is_active(), "exit Sam's car by input and regain control between missions (car %s, speed %.1f, state %s)"
		% [car.global_position, car.forward_speed, Vehicle.State.keys()[car.state]])
	var started := await _walk_to_route(w, st)
	check(started and _objective(st).begins_with("Pick up the stash"), "The Route starts on foot: '%s'" % _objective(st))
	check(w.story_done == PackedStringArray(["M00_Arrival"]) and w.cash == 500, "walking into The Route preserves Arrival and its reward")
	if not started:
		await _abort(w)
		return
	var crate := st.set_root.get_node("Pickup_Stash") as CarriedItem
	await _tap(&"interact")
	check(st.manager.current_index == 0 and not crate.is_held(), "The Route: no pickup from the distant mission marker")
	# The distant harbor approach is still staged. Pickup must use the mapped action.
	_put(w, crate.global_position + Vector3(0, 0, -1.0))
	await seconds(0.8)
	await _tap(&"interact")
	var delivery := await _wait_until(func(): return _objective(st).begins_with("Drive the stash"), 3.0)
	check(crate.is_carried() and delivery, "interact picks up the stash and starts the delivery")
	if not delivery:
		await _abort(w)
		return
	var car2 := car
	car2.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), w.player.global_position + Vector3(0, 0.6, -3.5))
	car2.linear_velocity = Vector3.ZERO
	await seconds(1.0)
	car2.enter(w.player)
	await _wait_until(func(): return crate.is_loaded(), 6.0)
	check(crate.is_loaded(), "the crate is loaded into the car")
	_put(w, Vector3(245.0, 0.0, -64.0))
	await _wait_until(func(): return _objective(st).begins_with("Meet Sam's contact"), 14.0)
	check(_objective(st).begins_with("Meet Sam's contact"), "delivered Downtown, the buyer paid: '%s'" % _objective(st))
	_put(w, Vector3(-175.0, 0.0, -222.0))
	await _wait_until(func(): return _objective(st) == "Head home.", 12.0)
	_put(w, Vector3(-80.0, 0.0, 22.0))
	ok = await _wait_until(func(): return w.story_done.has("M02_TheRoute"), 8.0)
	check(ok and w.cash == 2000, "The Route passed (cash %d)" % w.cash)
	# --- Dead Drop hand-over (level mission): simulate the return from Game_M01 -------------------
	await seconds(5.0)
	check(String(st.next_mission().get("id", "")) == "M01_DeadDrop" and String(st.next_mission().get("type", "")) == "level",
		"Dead Drop is next and runs as its own level")
	w.story_done.append("M01_DeadDrop")
	st._refresh_marker()
	# --- M04 The Raid ------------------------------------------------------------------------------
	check(String(st.next_mission().get("id", "")) == "M04_TheRaid" and st.marker != null, "The Raid is next")
	car.request_exit()
	await _wait_until(func(): return w.player.vehicle == null, 6.0)
	await seconds(0.6)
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
	_put(w, WorldLayout.node_pos(8, 0) + Vector3(-12, 0, 12))
	ok = await _wait_until(func(): return w.story_done.has("M04_TheRaid"), wanted.evade_time() + 40.0)
	check(ok, "losing the feds ends The Raid (stars %d)" % wanted.stars)
	# --- M05 Wings ------------------------------------------------------------------------------------
	await seconds(5.0)
	check(String(st.next_mission().get("id", "")) == "M05_Wings" and st.marker != null, "Wings is next (harbor strip)")
	esc.linear_velocity = Vector3.ZERO
	await seconds(1.0)
	esc.request_exit()
	var out := await _wait_until(func(): return w.player.vehicle == null, 8.0)
	check(out, "Jason leaves the escape car (speed %.1f, wrecked %s)" % [esc.forward_speed, str(esc.is_wrecked())])
	await seconds(0.6)
	_put(w, st.marker.global_position)
	await _wait_until(func(): return st.is_active() and st.manager != null and st.manager.state == MissionManager.State.RUNNING, 4.0)
	var tr := w.get_node("Traffic") as TrafficSystem
	check(tr.suspended and tr.drivers.is_empty(), "the strip is cleared of traffic")
	var plane := st.set_root.get_node("Plane") as Aircraft
	_put(w, plane.get_socket(&"SOCKET_Exit_Left").global_position)
	await _wait_until(func(): return _objective(st).begins_with("Steal the plane"), 4.0)
	await seconds(0.3)
	check(plane.enter(w.player), "Jason boards the plane")

	await _wait_until(func(): return _objective(st).begins_with("Take off"), 3.0)
	plane.set_controls(1.0, 0.0, 0.0)
	await seconds(6.0)
	plane.set_controls(1.0, 0.7, 0.0)
	await _wait_until(func(): return _objective(st).begins_with("Fly east"), 15.0)
	check(_objective(st).begins_with("Fly east"), "airborne over the harbor (%.0f m)" % plane.altitude())
	plane.set_controls(1.0, 0.05, 0.0)
	ok = await _wait_until(func(): return w.story_done.has("M05_Wings"), 45.0)
	check(ok and not plane.is_wrecked, "chapter 1 ends in the air, eastbound (x %.0f)" % plane.global_position.x)
	check(st.next_mission().is_empty(), "no chapter-1 mission left")
	w.queue_free()
	await seconds(0.5)
	await _test_retry_before_pickup()
	await _test_wings_retry()
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)

# Use a fresh world so traffic and the previous mission car cannot mask a retry failure.
func _test_retry_before_pickup() -> void:
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	w.story_done.append("M00_Arrival")
	root.add_child(w)
	await seconds(3.0)
	var st := w.get_node("Story") as StoryMissions
	var started := await _walk_to_route(w, st)
	check(started, "The Route starts by walking from the post-Arrival fixture")
	if not started:
		w.queue_free()
		await w.tree_exited
		return
	var crate := st.set_root.get_node("Pickup_Stash") as CarriedItem
	_put(w, crate.global_position + Vector3(0, 0, -1.0))
	await seconds(0.8)
	w.player.try_interact()
	await _wait_until(func(): return _objective(st).begins_with("Drive the stash"), 3.0)
	check(crate.is_carried(), "Jason carries the stash crate")
	# T-MIS-10: the pickup is a checkpoint. He goes on with the crate in his hands, not at the marker hundreds of
	# metres away; and wherever he ran with it, the new attempt must not fail for leaving it behind.
	_put(w, w.player.global_position + Vector3(0, 0, -30.0))
	await seconds(0.1)
	st.manager.fail("retry before delivery")
	await ANSWER.give(self)
	await _wait_until(func(): return st.manager.state == MissionManager.State.RUNNING, 6.0)
	await seconds(0.25)
	check(st.manager.state == MissionManager.State.RUNNING and crate.is_carried()
		and _objective(st).begins_with("Drive the stash"), "retry goes on after the pickup, the crate in his hands")
	if st.manager.state != MissionManager.State.RUNNING:
		w.queue_free()
		await w.tree_exited
		return
	w.queue_free()
	await seconds(0.5)

# M05 regression. Only the initial story and approach positions are fixtures.
# Pilot input, wall impact, mission retry, boarding and the second flight are real.
func _test_wings_retry() -> void:
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	w.story_done = PackedStringArray(["M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid"])
	root.add_child(w)
	var st := w.get_node("Story") as StoryMissions
	st.auto_chapter_switch = false
	await seconds(2.0)
	_put(w, st.marker.global_position)
	var started := await _wait_until(func(): return st.manager != null and st.manager.state == MissionManager.State.RUNNING, 4.0)
	check(started, "Wings starts from the post-Raid save state")
	if not started:
		w.queue_free()
		return
	var plane := st.set_root.get_node("Plane") as Aircraft
	var origin := plane.global_transform
	# A wall across this test runway creates a real, reproducible takeoff crash.
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 8, 24)
	shape.shape = box
	wall.add_child(shape)
	w.add_child(wall)
	wall.global_position = origin.origin + Vector3(50, 3, 0)
	await _board_plane(w, st, plane)
	check(w.player.vehicle == plane, "vehicle action boards the plane on the first attempt")
	check(_objective(st).contains(StoryMissions._control_hint("sprint")) and _objective(st).contains(
		StoryMissions._control_hint("move_back")), "takeoff hint shows throttle and pitch inputs")
	Input.action_press("sprint")
	var crashed := await _wait_until(func(): return plane.is_wrecked, 8.0)
	Input.action_release("sprint")
	check(crashed, "runway impact wrecks the plane")
	wall.queue_free()
	var failed := await _wait_until(func(): return st.manager.state == MissionManager.State.FAILED, 1.0)
	check(failed, "the crash fails the mission")
	await ANSWER.give(self)
	var retried := await _wait_until(func(): return st.manager.state == MissionManager.State.RUNNING, 5.0)
	await seconds(0.25)
	# T-MIS-10: he had reached the plane; the flight itself cannot be a checkpoint, so he boards it again
	check(retried and st.manager.current_index == 1 and not w.story_done.has("M05_Wings"),
		"retry starts before boarding without awarding Wings")
	var released := plane.driver == null and w.player.vehicle == null and w.player.input_enabled \
		and w.player.is_physics_processing() and w.player.camera_rig.camera.current
	check(released, "Jason is back on foot with camera and input restored")
	var ready := not plane.is_wrecked and plane.global_position.distance_to(origin.origin) < 0.3 \
		and plane.global_basis.z.dot(origin.basis.z) > 0.99 and plane.speed < 0.1 and plane.throttle == 0.0
	check(ready, "plane back on the runway, intact and stationary")
	if ready and released:
		await _board_plane(w, st, plane)
		check(w.player.vehicle == plane, "Jason can board again after crashing")
		Input.action_press("sprint")
		await _wait_until(func(): return plane.speed > 31.0, 9.0)
		Input.action_press("move_back")
		await _wait_until(func(): return plane.pitch > 0.23, 3.0)
		Input.action_release("move_back")
		var climbing := await _wait_until(func(): return st.manager.current_index == 3, 12.0)
		Input.action_release("sprint")
		check(climbing and plane.altitude() > 40.0, "second takeoff reaches the eastbound objective")
	w.queue_free()
	await seconds(0.5)

func _board_plane(w: WorldRoot, st: StoryMissions, plane: Aircraft) -> void:
	_put(w, plane.get_socket(&"SOCKET_Exit_Left").global_position)
	await _wait_until(func(): return st.manager.current_index == 1, 3.0)
	await seconds(0.25)
	var binding := UWSettings.label_of(UWSettings.current("enter_vehicle", false))
	var pad := UWSettings.label_of(UWSettings.current("enter_vehicle", true))
	check(_objective(st).contains("(%s / %s " % [binding, pad]), "boarding hint shows %s and %s" % [binding, pad])
	Input.action_press("enter_vehicle")
	await physics_frame
	await physics_frame
	Input.action_release("enter_vehicle")
	await _wait_until(func(): return st.manager.current_index == 2, 1.0)
