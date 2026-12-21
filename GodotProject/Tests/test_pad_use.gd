extends "res://Tests/test_story_ny_checkpoint.gd"
## One Brooklyn session. Stage travel and parking; use real device events at each door.
## UW_ACTIVITY_SABOTAGE=door lets the door steal a press. UW_CH2_SABOTAGE=reach
## allows a remote pickup. UW_PLAYTHROUGH_SABOTAGE=1 disables interaction.
const PAD := preload("res://Tests/tools/demo_pad.gd")

func _key(code: Key) -> void:
	await process_frame
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	await frames(2)

func _park(car: Vehicle, pos: Vector3) -> void:
	car.global_transform = Transform3D(Basis.IDENTITY, pos)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO

func _garage() -> void:
	var jobs := w.get_node("SideJobs") as SideJobManager
	var car := w.get_node("PlayerCar") as Vehicle
	var shop: Vector3 = jobs.markers.garage_01.global_position
	arrive(shop)
	_park(car, shop + Vector3.LEFT * 3.1)
	await frames(24)
	if not check(car.get_enter_distance(w.player) < INF and not jobs.is_active(), "workshop and car door both available"):
		return
	var use_key := InputEventKey.new()
	use_key.physical_keycode = KEY_K
	UWSettings.rebind("interact", use_key, self)
	check(UWSettings.current("enter_vehicle", false).c == KEY_F, "rebinding keyboard interaction preserves the separate F binding")
	use_key.physical_keycode = KEY_F
	UWSettings.rebind("interact", use_key, self)
	check(UWSettings.current("enter_vehicle", false).c == KEY_K, "choosing the other key swaps the bindings")
	UWSettings.reset_to_defaults(self)
	var registered := []
	jobs.job_started.connect(func(_job): registered.append(car in get_nodes_in_group(&"vehicles")), CONNECT_ONE_SHOT)
	await pad_y()
	check(jobs.active.get("id") == "garage_01" and w.player.vehicle == null, "Y accepts the nearby job on foot")
	check(registered == [true], "the car stays in vehicles during the job_started signal itself")
	if jobs.is_active():
		jobs.fail("End fixture before M08")
	if w.player.vehicle == car:
		car.eject_driver()
		await frames(4)

func _mission() -> void:
	arrive(story.marker.global_position)
	if not check(await wait_for(func(): return at(0)) and story.current.id == "M08_Production", "M08 starts in the same world"):
		return
	var crate := story.manager.package
	var van := story.set_root.get_node("Car_Supplies") as Vehicle
	var pos := crate.global_position + Vector3.FORWARD * 1.3
	_park(van, Vector3(-80.3, 0.15, pos.z))
	arrive(pos)
	await frames(20)
	if not check(van.get_enter_distance(w.player) < INF and crate.global_position.distance_to(w.player.global_position) < 2.5, "supplies and mission van door both in reach"):
		return
	await process_frame
	PAD.tap(JOY_BUTTON_START)
	await frames(2)
	check(paused, "pause beside the M08 pickup")
	await process_frame
	PAD.tap(JOY_BUTTON_Y)
	PAD.tap(JOY_BUTTON_B)
	await frames(3)
	if not check(not paused and at(0) and not crate.is_held() and w.player.vehicle == null and not w.player.is_crouching, "menu Y and back in one tick do not take supplies, enter or crouch"):
		return
	w.player.input_enabled = false
	await pad_y()
	check(at(0) and not crate.is_held() and w.player.vehicle == null, "locked input takes neither the crate nor the van")
	w.player.input_enabled = true
	await _key(KEY_F)
	if not check(w.player.vehicle == van and at(0) and not crate.is_held(), "F boards even beside usable supplies"):
		return
	if not check(await wait_for(func(): return van.state == Vehicle.State.DRIVING, 180), "mission door opens for the player"):
		return
	await frames(15)
	await pad_y()
	if not check(await wait_for(func(): return w.player.vehicle == null and w.player.input_enabled, 180), "Y exits the stopped van without picking up supplies"):
		return
	arrive(van.get_enter_pose(&"SOCKET_Exit_Right").origin)
	await frames(4)
	check(van.get_enter_distance(w.player) < INF and crate.global_position.distance_to(w.player.global_position) > 2.5, "far door is outside pickup range")
	await _key(KEY_E)
	if not check(at(0) and not crate.is_held() and w.player.vehicle == null, "E cannot collect at a distance or open the door"):
		return
	await pad_y()
	if not check(w.player.vehicle == van and at(0) and not crate.is_held(), "Y at the far door boards without taking supplies"):
		return
	van.eject_driver()
	await frames(4)
	arrive(pos)
	await frames(4)
	var uses := []
	w.player.interacted.connect(func(): uses.append(van in get_nodes_in_group(&"vehicles")))
	check(van.get_enter_distance(w.player) < INF, "door still reachable before taking the supplies")
	PAD.button(JOY_BUTTON_Y, true)
	await frames(6)
	PAD.button(JOY_BUTTON_Y, false)
	await frames(2)
	if not check(at(1) and crate.is_carried() and w.player.vehicle == null and uses == [true], "holding Y takes the supplies once, on foot, with the van still registered"):
		return
	await _key(KEY_E)
	check(w.player.vehicle == null and uses.size() == 1, "E alone never boards when nothing responds")
	w.player.input_enabled = false
	check(not w.player.try_interact() and not w.player.try_enter_vehicle(), "the public action probes respect the same input lock")
	w.player.input_enabled = true
	await pad_y()
	check(w.player.vehicle == van and crate.is_loaded() and crate.vehicle == van and uses.size() == 1, "next Y boards and loads the supplies")

func _run() -> void:
	if OS.get_environment("UW_SAVE_DIR").is_empty() or SaveGame.exists(SLOT):
		quit(2)
		return
	if check(SaveGame.write(SLOT, {"kind": "world_ny", "cash": 7500, "story": AFTER_SALE}) == OK, "post-sale Brooklyn profile") and await load_profile():
		await _garage()
		if w.player.vehicle == null:
			await _mission()
	if is_instance_valid(w):
		w.queue_free()
		await frames(5)
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	await AudioDirector.quit_game(self, 0 if failures == 0 else 1)
