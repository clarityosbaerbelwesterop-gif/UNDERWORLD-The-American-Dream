extends SceneTree
## T-MIS-10 - what the player sees: the failure screen (keyboard, English; gamepad, German), the step he goes on with,
## the slot line that names the mission, and the same step after Continue. UW_CAPTURE_DIR=... Look only.
var out := ""
var w: WorldRoot
var st: StoryMissions

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame

func until(f: Callable, n: int) -> void:
	for i in n:
		if f.call():
			return
		await frames(1)

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("[SHOT] ", name)

func _open() -> void:
	w = (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	root.add_child(w)
	current_scene = w
	st = w.get_node("Story")
	await until(func(): return st.marker != null or st.manager != null, 300)

func _run() -> void:
	await frames(2)
	out = OS.get_environment("UW_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	SaveGame.write("world_la", {"kind": "world_la", "cash": 1000, "story": [], "jobs": [], "hour": 17.5})
	await _open()
	var p := w.player
	p.global_position = st.marker.global_position + Vector3.UP * 0.2
	await until(func(): return st.manager != null and st.manager.state == MissionManager.State.RUNNING, 200)
	st.end_shots()
	p.global_position = (st.set_root.get_node("Area_Sam") as Node3D).global_position + Vector3(1.5, 0.2, 0)
	await until(func(): return st.manager.current_index == 1, 200)
	await frames(20)
	Input.action_press("interact")
	await until(func(): return st.manager.current_index == 2, 400)
	Input.action_release("interact")
	st.end_shots()
	var car := st.manager.mission_car
	p.global_position = car.get_socket(&"SOCKET_Exit_Left").global_position + Vector3.UP * 0.1
	await frames(5)
	p.try_enter_vehicle()
	await until(func(): return st.manager.current_index == 3, 300)
	await until(func(): return car.state == Vehicle.State.DRIVING, 200)
	await frames(40)
	await _shot("1_driving")
	car.health = 0.0
	await until(func(): return FailScreen.up() and FailScreen.current._box.modulate.a > 0.95, 200)
	await _shot("2_failed_slow")
	await until(func(): return FailScreen.current.armed, 400)
	await frames(2)
	await _shot("3_failed_choice_keys_en")
	UWSettings.values["language"] = "de"
	UWSettings.apply_locale(self)
	FailScreen.current._pad = true
	FailScreen.current._on_locale_changed()
	await frames(2)
	await _shot("4_failed_choice_pad_de")
	UWSettings.values["language"] = "en"
	UWSettings.apply_locale(self)
	FailScreen.current.answer(true)
	await until(func(): return not FailScreen.up(), 1200)
	await frames(40)
	await _shot("5_goes_on_at_the_step")
	w.save()
	w.queue_free()
	await frames(5)
	var title := (load("res://Scenes/Game_M01.tscn") as PackedScene).instantiate()
	root.add_child(title)
	await frames(30)
	var menu := title.get_node("MainMenu")
	menu.items_box.hide()
	menu.slots_box.show()
	await frames(20)
	await _shot("6_slot_names_the_mission")
	title.queue_free()
	await frames(5)
	await _open()
	await frames(150)
	await _shot("7_after_continue")
	quit(0)
