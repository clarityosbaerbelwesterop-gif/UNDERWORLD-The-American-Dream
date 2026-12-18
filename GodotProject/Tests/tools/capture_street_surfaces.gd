extends SceneTree
## T-LOOK-06. Fixed LA cell, lighting and camera. UW_SURFACE_SABOTAGE=1 restores
## the source meshes for the matching reference. No traffic or random weather.
func _initialize() -> void:
	_run()

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out.is_empty() or DirAccess.make_dir_recursive_absolute(out) != OK:
		quit(1)
		return
	await process_frame
	var stage := Node3D.new()
	root.add_child(stage)
	var surfaces := preload("res://Scripts/game/street_surfaces.gd").new()
	var env := WorldEnvironment.new()
	env.environment = SunPreset.graded_environment("golden_hour")
	stage.add_child(env)
	stage.add_child(SunPreset.make_sun("golden_hour"))
	for coord in [Vector2i(1, 2), Vector2i(1, 1)]:
		var cell := (load(WorldLayout.cell_path(coord)) as PackedScene).instantiate() as Node3D
		surfaces.prepare(cell)
		stage.add_child(cell)
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.fov = 68.0
	cam.global_position = Vector3(-80.3, 1.24, 45.0)
	cam.look_at(Vector3(-82.0, 0.30, 36.0))
	cam.make_current()
	print("[SURFACE] ", RenderingServer.get_current_rendering_method(), " / ", RenderingServer.get_video_adapter_name())
	for name in ["dry", "wet"]:
		var rain := 1.0 if name == "wet" else 0.0
		surfaces.set_wetness(rain)
		for tile in ["Asphalt", "Concrete"]:
			MaterialPass.wet(load(WorldLayout.cell_dir() + "Shared/M_World_" + tile + ".tres"), rain)
		for frame in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		if shot == null or shot.save_png(out.path_join(name + ".png")) != OK:
			quit(1)
			return
		print("[SURFACE] saved ", name)
	quit(0)
