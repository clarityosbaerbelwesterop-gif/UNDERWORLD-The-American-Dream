extends SceneTree
## Run against an imported revision with --script /absolute/path/to/capture_quality.gd.
## UW_CAPTURE_DIR is required. Each comparison uses the same camera and clock.

var output := OS.get_environment("UW_CAPTURE_DIR")
var renderer := RenderingServer.get_current_rendering_method()
var driver := RenderingServer.get_current_rendering_driver_name()
var device := RenderingServer.get_video_adapter_name()
var failed := false
var caption := Label.new()

func _initialize() -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless" or device.is_empty():
		printerr("Set UW_CAPTURE_DIR and use a rendering display.")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(2)
		return
	_run()

func _run() -> void:
	await process_frame
	var overlay := CanvasLayer.new()
	overlay.layer = 100
	root.add_child(overlay)
	overlay.add_child(caption)
	caption.position = Vector2(8, 8)
	caption.add_theme_font_size_override("font_size", 15)
	caption.add_theme_constant_override("outline_size", 6)
	caption.add_theme_color_override("font_outline_color", Color.BLACK)
	await _city("LA")
	await _city("NY")
	quit(1 if failed else 0)

func _city(city: String) -> void:
	# A fixed cell isolates the lighting settings from streaming, AI and traffic.
	WorldLayout.set_city(city)
	var preset := "midday" if city == "LA" else "ny_overcast"
	var z := 70.0
	var cell := WorldLayout.cell_of(Vector3(-82, 0, z))
	var stage := (load(WorldLayout.cell_path(cell)) as PackedScene).instantiate() as Node3D
	root.add_child(stage)
	stage.add_child(SunPreset.make_sun(preset))
	var we := WorldEnvironment.new()
	we.environment = SunPreset.graded_environment(preset)
	stage.add_child(we)
	UWSettings.values["quality"] = 2
	UWSettings.apply(self)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.far = 1500
	camera.fov = 58
	camera.make_current()
	camera.global_position = Vector3(-82, 1.6, z)
	camera.look_at(Vector3(-84, 3.2, z - 120))
	await _shot(we.environment, city + "_" + preset)
	if city == "LA":
		var taxi := (load("res://Assets/Vehicles/VH_Taxi_NY_01/VH_Taxi_NY_01.glb") as PackedScene).instantiate() as Node3D
		stage.add_child(taxi)
		taxi.global_position = Vector3(-86, 0, z)
		camera.global_position = taxi.global_position + Vector3(4.2, 1.9, 4.6)
		camera.look_at(taxi.global_position + Vector3(0, 0.95, 0.2))
		await _shot(we.environment, "LA_taxi")
		var jason := (load("res://Assets/Characters/SK_Jason/SK_Jason.glb") as PackedScene).instantiate() as Node3D
		stage.add_child(jason)
		jason.global_position = Vector3(-83, 0, z)
		camera.global_position = jason.global_position + Vector3(0.7, 1.3, 2.2)
		camera.look_at(jason.global_position + Vector3.UP)
		await _shot(we.environment, "LA_Jason")
	stage.queue_free()
	await process_frame
	await process_frame

func _shot(env: Environment, subject: String) -> void:
	var details := "%s  /  %s  /  %s %s" % [renderer, device, driver, RenderingServer.get_video_adapter_api_version()]
	caption.text = "%s  |  MSAA %s  TAA %s  SSR %s\n%s" % [
		subject, ["off", "2x", "4x", "8x"][root.msaa_3d], root.use_taa, env.ssr_enabled, details]
	for i in 4:
		await RenderingServer.frame_post_draw
	var file := ("%s_%s_%s_%s.png" % [subject, renderer, device, driver]).validate_filename()
	var frame := root.get_texture().get_image()
	if frame == null or frame.save_png(output.path_join(file)) != OK:
		failed = true
		printerr("Capture failed for ", file)
	else:
		print("[CAPTURE] ", file, " ", caption.text)
