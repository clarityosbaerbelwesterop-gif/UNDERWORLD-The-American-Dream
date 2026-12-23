extends SceneTree
## T-MIS-08 - what a conversation looks like, and the street around it. Jason's gun is put away until the
## trigger, the sights or a reload need it, and in every scene; the rings of light that mark jobs and
## missions go out while a scene is filmed and their names are only readable from close by; the cinema bars
## close, the longest line of the story fits into the lower one in a single row; nobody is called "Crew_A".
## Negative control (manual): UW_HOLSTER_SABOTAGE=1 | UW_MARKER_SABOTAGE=1 -> FAIL.
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	_run()

func _lit() -> int:
	return get_nodes_in_group(&"world_markers").filter(func(m): return (m as WorldMarker).is_lit()).size()

func _run() -> void:
	print("[GPTEST] == Scenes: gun, markers, bars, names (T-MIS-08)")
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(60)
	(w.get_node("TimeOfDay") as TimeOfDay).day_minutes = 1.0e6
	(w.get_node("Pedestrians") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	var p := w.player
	var wc := p.get_node("WeaponController") as PlayerWeaponController
	var hud := w.get_node("WorldHUD") as WorldHUD
	var st := w.get_node("Story") as StoryMissions
	# --- the gun ---------------------------------------------------------------------------------
	check(not wc.is_drawn(), "the day starts with the gun put away")
	Input.action_press("aim")
	await frames(3)
	check(p.is_aiming and wc.is_drawn(), "aiming brings it out at once")
	Input.action_release("aim")
	await frames(120)
	check(wc.is_drawn(), "it stays in the hand for a while")
	await frames(int((PlayerWeaponController.REST_AFTER - 1.5) * 60.0))
	check(not wc.is_drawn(), "and is put away after %.0f quiet seconds" % PlayerWeaponController.REST_AFTER)
	var rounds := wc.weapon.ammo
	Input.action_press("fire")
	await frames(3)
	Input.action_release("fire")
	check(wc.is_drawn() and wc.weapon.ammo == rounds - 1, "the trigger draws and fires in the same moment (%d -> %d rounds)" % [rounds, wc.weapon.ammo])
	# --- markers ---------------------------------------------------------------------------------
	var before := _lit()
	check(before >= 5 and st.marker is WorldMarker, "%d rings of light in the city, the story's is one of them" % before)
	var near := st.marker as WorldMarker
	p.global_position = near.global_position + Vector3(4, 0.3, 0)
	st.set_physics_process(false)                    # do not start the mission yet
	await frames(30)
	var far_ink := 0
	for m: WorldMarker in get_nodes_in_group(&"world_markers"):
		if m.label != null and m.label.visible and m.global_position.distance_to(p.global_position) > 40.0:
			far_ink += 1
	check(near.label.visible and far_ink == 0, "its name can be read from close by, no name hangs over the city from afar (%d)" % far_ink)
	# --- a scene ---------------------------------------------------------------------------------
	st.set_physics_process(true)
	p.global_position = near.global_position + Vector3.UP * 0.3
	for i in 600:
		await physics_frame
		if st.manager != null and st.manager.state == MissionManager.State.RUNNING:
			break
	check(st.manager != null, "the ring starts the mission")
	if st.manager == null:
		_end()
		return
	wc.draw()
	p.global_position = (st.set_root.get_node("Sam") as Node3D).global_position + Vector3(1.5, 0.3, 0)
	for i in 600:
		await physics_frame
		if st.dialogue_cam != null:
			break
	await frames(3)
	check(st.dialogue_cam != null and not wc.is_drawn(), "in a conversation the gun is away, although it was in the hand a second ago")
	check(_lit() == 0, "no ring of light burns in the picture (%d)" % _lit())
	await create_timer(0.7).timeout
	var bars := hud._bars
	check(is_equal_approx((bars[0] as Control).size.y, WorldHUD.BAR) and is_equal_approx((bars[1] as Control).size.y, WorldHUD.BAR), "both bars have closed")
	hud.show_subtitle("Crew_A", "Van's out front.")
	check(hud.subtitle_label.text == "Crew: Van's out front.", "a name from the script never reaches the screen (%s)" % hud.subtitle_label.text)
	var longest := ""
	for file in ["CH1_World_LA", "CH2_World_NY", "CH2_Missions_M11_M13", "CH2_Missions_M14_M16"]:
		for m: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://Data/Missions/%s.json" % file)).missions:
			for o: Dictionary in m.get("objectives", []):
				for l: Array in o.get("subtitles", []):
					if o.has("cam_on") and ("%s: %s" % [l[1], l[2]]).length() > longest.length():
						longest = "%s: %s" % [l[1], l[2]]
	hud.show_subtitle("", longest)
	await frames(3)
	var line := hud.subtitle_label.get_global_rect()
	var bar := (bars[1] as Control).get_global_rect()
	check(hud.subtitle_label.get_line_count() <= 2 and line.position.y >= bar.position.y - 1.0, "the longest line (%d letters) stands inside the lower bar (%d rows)" % [longest.length(), hud.subtitle_label.get_line_count()])
	for i in 1500:
		await physics_frame
		if st.dialogue_cam == null:
			break
	await frames(3)
	check(st.dialogue_cam == null and _lit() > 0 and not WorldMarker.quiet, "after the scene the rings burn again (%d)" % _lit())
	check(is_equal_approx(HudLayout.sub_w, HudLayout.SUB_MAX_W), "and the subtitles have their usual width")
	w.queue_free()
	await frames(5)
	_end()

func _end() -> void:
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)
