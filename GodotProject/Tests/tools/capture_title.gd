extends SceneTree
## T-SAVE-03. A title and slot selection from the actual entry scene.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out.is_empty() or OS.get_environment("UW_SAVE_DIR").is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var err := change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	if err != OK:
		quit(1)
		return
	await scene_changed
	var label := Label.new()
	var renderer := RenderingServer.get_current_rendering_method()
	var device := RenderingServer.get_video_adapter_name()
	var backend := RenderingServer.get_current_rendering_driver_name()
	if device.to_lower().contains("llvmpipe"):
		backend = "lavapipe (CPU)" if backend == "vulkan" else "llvmpipe (CPU)"
	label.text = "Godot %s   /   %s   /   %s   /   %s" % [Engine.get_version_info().string.get_slice("-", 0), renderer, backend, device]
	label.position = Vector2(18, 12)
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_constant_override("outline_size", 4)
	current_scene.add_child(label)
	for page in ["title", "profiles"]:
		for i in 5:
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var file := out.path_join("%s_%s_%s.png" % [page, renderer, device.validate_filename().replace(" ", "_")])
		if image.save_png(file) != OK:
			quit(1)
			return
		print("[TITLE] ", file, " ", image.get_size())
		if page == "title":
			preload("res://Tests/tools/title_input.gd").press(root, KEY_ENTER)
	await AudioDirector.quit_game(self)
