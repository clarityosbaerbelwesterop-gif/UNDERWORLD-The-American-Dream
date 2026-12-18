extends SceneTree
## Fixed exposure presets and street cameras, no traffic. For an A/B comparison
## set UW_WINDOWS_SABOTAGE=1 to keep the original kit glass.
func _initialize() -> void:
	_run()

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out.is_empty() or DirAccess.make_dir_recursive_absolute(out) != OK:
		quit(1)
		return
	await process_frame
	print("[GLASS] ", RenderingServer.get_current_rendering_method(), " / ", RenderingServer.get_video_adapter_name())
	for city in ["NY", "LA"]:
		WorldLayout.set_city(city)
		var stage := Node3D.new()
		root.add_child(stage)
		var surfaces := preload("res://Scripts/game/street_surfaces.gd").new()
		var windows := preload("res://Scripts/game/city_windows.gd").new()
		var at := Vector3(-82.0, 1.65, -105.0 if city == "NY" else 45.0)
		var c := WorldLayout.cell_of(at)
		for coord in [c, c + Vector2i.UP]:
			var cell := (load(WorldLayout.cell_path(coord)) as PackedScene).instantiate() as Node3D
			surfaces.prepare(cell)
			windows.prepare(cell)
			stage.add_child(cell)
		var cam := Camera3D.new()
		stage.add_child(cam)
		cam.fov = 62.0
		cam.global_position = at
		cam.look_at(at + Vector3(5.5, 2.4, -15.0))
		cam.make_current()
		var env := WorldEnvironment.new()
		stage.add_child(env)
		for preset in (["ny_overcast", "ny_night"] if city == "NY" else ["golden_hour", "night"]):
			env.environment = SunPreset.graded_environment(preset)
			var sun := SunPreset.make_sun(preset)
			stage.add_child(sun)
			windows.set_night(1.0 if preset.ends_with("night") else 0.0)
			for frame in 5:
				await process_frame
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			if shot == null or shot.save_png(out.path_join(preset + ".png")) != OK:
				quit(1)
				return
			print("[GLASS] ", preset)
			sun.free()
		stage.free()
		await process_frame
	quit(0)
