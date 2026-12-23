extends SceneTree
## T-OW-08 / T-MIS-07 - a story dialogue in engine: one picture per camera cut plus one of the mouth moving.
## UW_CITY=NY and UW_MISSION=<id> pick another mission; default is Sam at the hangar. UW_SCENE=1 films its
## second conversation, 2 the third. UW_HOUR sets the clock.
func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out == "":
		out = "/tmp/uw_dialogue"
	DirAccess.make_dir_recursive_absolute(out)
	var ny := OS.get_environment("UW_CITY") == "NY"
	var want := OS.get_environment("UW_MISSION")
	var w := (load("res://Scenes/World/%s_World.tscn" % ("NY" if ny else "LA")) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(5)
	var st := w.get_node("Story") as StoryMissions
	for m: Dictionary in st.missions:
		if want == "" or m.id == want:
			break
		w.story_done.append(m.id)
	st._refresh_marker()
	RenderingServer.render_loop_enabled = false          # nobody looks until the scene starts
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	tod.day_minutes = 1.0e6
	if OS.get_environment("UW_HOUR") != "":
		tod.hour = float(OS.get_environment("UW_HOUR"))
	w.player.global_position = st.marker.global_position + Vector3(0, 0.3, 0)
	for i in 400:
		await physics_frame
		if st.manager != null and st.manager.state == MissionManager.State.RUNNING:
			break
	print("[DIALOGUE_SHOT] ", st.current.get("id"), " obj ", st.manager.objective_text() if st.manager else "-")
	var objectives := st.manager.mission.objectives
	var scenes: Array[int] = []
	for i in objectives.size():
		if objectives[i].has_meta(&"uw_cam_on"):
			scenes.append(i)
	var scene := int(OS.get_environment("UW_SCENE"))
	if scene >= scenes.size():
		print("[DIALOGUE_SHOT] no such scene: ", want, " has ", scenes.size())
		quit(2)
		return
	var index := scenes[scene]
	var who := st.set_root.get_node(String(objectives[index].get_meta(&"uw_cam_on"))) as Node3D
	w.player.health.invulnerable = true
	w.player.global_position = who.global_position + who.global_basis.z * 2.0 + Vector3(0.3, 0.3, 0)
	st.manager.set_physics_process(false)           # the scene waits for the streets
	for i in 240:
		await physics_frame
	st.manager.set_physics_process(true)
	st.manager.debug_set_objective(index)
	for i in 900:
		await physics_frame
		if st.dialogue_cam != null:
			break
	var seen := -1
	var number := 0
	var most := int(OS.get_environment("UW_SHOTS")) if OS.get_environment("UW_SHOTS") != "" else 8
	while is_instance_valid(st.dialogue_cam) and number < most:
		await process_frame
		var d := st.director
		if not is_instance_valid(d) or st._dialogue_return != null or d.cuts == seen or d._since <= 0.55:
			continue
		seen = d.cuts
		var label: String = DialogueDirector.Shot.keys()[d.shot]
		for k in (2 if d.shot != DialogueDirector.Shot.BOTH else 1):
			# the picture only: the clock stands still while the renderer settles
			paused = true
			RenderingServer.render_loop_enabled = true
			for i in 7:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_viewport().get_texture().get_image().save_png(out.path_join("%s_s%d_%02d_%s_%d.png" % [st.current.get("id"), scene, number, label, k]))
			number += 1
			RenderingServer.render_loop_enabled = false
			paused = false
			for i in 12:
				await process_frame
	print("[DIALOGUE_SHOT] pictures ", number)
	quit(0)
