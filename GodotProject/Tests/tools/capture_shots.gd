extends SceneTree
## T-MIS-08 - pictures of the story's film moments (StoryShots): first, middle and last frame of every shot.
## UW_CITY=LA|NY UW_MISSIONS="M04_TheRaid,M05_Wings" UW_CAPTURE_DIR=...; Forward Plus, not headless.

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	_run()

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	var ny := OS.get_environment("UW_CITY") == "NY"
	var w := (load("res://Scenes/World/%s_World.tscn" % ("NY" if ny else "LA")) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	RenderingServer.render_loop_enabled = false
	await frames(10)
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	tod.day_minutes = 1.0e6
	var st := w.get_node("Story") as StoryMissions
	st.auto_chapter_switch = false
	st.set_physics_process(false)                         # standing on the ring would start it by itself
	w.player.health.invulnerable = true
	for id in OS.get_environment("UW_MISSIONS").split(","):
		var m := {}
		for x: Dictionary in st.missions:
			if x.id == id:
				m = x
		if m.is_empty():
			print("[SHOTS] no mission ", id)
			continue
		w.player.global_position = WorldLayout.v3(m.start) + Vector3.UP * 0.2
		await frames(30)
		for x: Dictionary in st.missions:                 # Brooklyn only gives out the next one in line
			if x.id == id:
				break
			if not x.id in w.story_done:
				w.story_done.append(x.id)
		if not await st.start(m):
			print("[SHOTS] will not start: ", id)
			continue
		for i in 300:
			await physics_frame
			if st.manager != null and st.manager.state == MissionManager.State.RUNNING:
				break
		var beats: Dictionary = StoryMissions.film_beats().get(id, {})
		for key: String in beats:
			if not key.is_valid_int() or not beats[key].has("shots"):
				continue
			var n := int(key)
			for k in range(n, -1, -1):                    # where the player will stand by then
				if m.objectives[k].has("teleport"):
					w.player.global_position = WorldLayout.v3(m.objectives[k].teleport)
					break
				var target := String(m.objectives[k].get("target", "")).get_slice("/", 0)
				var spot := st.set_root.get_node_or_null(target) as Node3D if target != "" else null
				if spot != null and k < n:
					w.player.global_position = spot.global_position + Vector3.UP * 0.3
					break
			st.manager.set_physics_process(false)
			await frames(180)
			st.end_shots()
			st._filmed.clear()
			st.manager.debug_set_objective(n)
			if beats[key].has("near"):
				st._open_shots(st.manager.current_objective())
			for i in 40:
				await physics_frame
				if is_instance_valid(st.film):
					break
			if not is_instance_valid(st.film):
				print("[SHOTS] no film for ", id, " ", n)
				continue
			var film := st.film
			film.set_physics_process(false)
			for i in film.shots.size():
				if i > 0:
					film._next()
				for t: float in [0.0, 1.0]:
					film._at = t * float(film.shots[i].get("sec", 3.0))
					film._place()
					await frames(75 if t == 0.0 else 100)
					paused = true
					RenderingServer.render_loop_enabled = true
					for f in 6:
						await process_frame
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png("%s/%s_%d_%d_%s.png" % [out, id, n, i, "end" if t > 0.5 else "start"])
					RenderingServer.render_loop_enabled = false
					paused = false
					print("[SHOTS] ", id, " ", n, " ", i, " cam ", film.cam.global_position)
			st.end_shots()
		st.manager = null
		st.set_root.queue_free()
		st.set_root = null
		st.current = {}
		await frames(5)
	print("[SHOTS] done")
	quit()
