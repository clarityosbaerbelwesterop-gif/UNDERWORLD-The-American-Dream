extends SceneTree
## T-SAVE-03. A title and slot selection from the actual entry scene.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out.is_empty() or OS.get_environment("UW_SAVE_DIR").is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var full := OS.get_environment("UW_TITLE_FULL") == "1"      # T-UI-06: opening, city, credits
	TitleIntro.seen = not full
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
	var menu := current_scene.get_node("MainMenu") as MainMenu
	for page in (["card", "opening", "title", "jason", "street", "credits"] if full else ["title", "profiles"]):
		await _stage(page, menu)
		for i in 5:
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var file := out.path_join("%s_%s_%s.png" % [page, renderer, device.validate_filename().replace(" ", "_")])
		if image.save_png(file) != OK:
			quit(1)
			return
		print("[TITLE] ", file, " ", image.get_size())
		if page == "title" and not full:
			preload("res://Tests/tools/title_input.gd").press(root, KEY_ENTER)
	await AudioDirector.quit_game(self)


func _stage(page: String, menu: MainMenu) -> void:
	var intro := menu.get_node_or_null("Intro") as TitleIntro
	match page:
		"card":
			intro.clock = 1.8
		"opening":
			while menu.world != null and not menu.world.shown:
				await process_frame
			intro.clock = 6.4
		"title":
			if intro != null:
				intro.finish()
			while menu.world != null and not menu.world.shown:
				await process_frame
			await create_timer(3.0).timeout
		"jason", "street":
			menu.world.shot = 1 if page == "jason" else 2
			menu.world.clock = 4.0
			await create_timer(1.0).timeout
		"credits":
			menu.show_credits()
