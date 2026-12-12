extends SceneTree
## T-UI-02 - options in engine (lavapipe): the settings panel in the main menu, subtitles Large with a
## background, the same street with "No HUD", and the pause menu with a rebind waiting for a key.
func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(out: String, name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name))
	print("[SETTINGS_SHOT] ", name)

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out == "":
		out = "/tmp/uw_settings"
	DirAccess.make_dir_recursive_absolute(out)
	var mm := (load("res://Scenes/UI/MainMenu.tscn") as PackedScene).instantiate() as MainMenu
	root.add_child(mm)
	await frames(4)
	mm.show_settings()
	await frames(4)
	_shot(out, "settings_main_menu.png")
	mm.queue_free()
	await frames(2)
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(5)
	(w.get_node("TimeOfDay") as TimeOfDay).day_minutes = 1.0e6
	await frames(60)
	var hud := w.get_node("WorldHUD") as WorldHUD
	UWSettings.values["subtitle_size"] = 2
	UWSettings.values["subtitle_bg"] = 70.0
	UWSettings.apply(self)
	hud.show_subtitle("Sam", "You hear me? The package is in the garage on Calloway. Don't be late.")
	hud._sub_t = 999.0
	await frames(3)
	_shot(out, "subtitles_large.png")
	UWSettings.values["hud"] = false
	UWSettings.apply(self)
	await frames(3)
	_shot(out, "no_hud.png")
	UWSettings.values["hud"] = true
	UWSettings.values["subtitle_size"] = 1
	UWSettings.apply(self)
	var menu := w.get_node("PauseMenu") as PauseMenu
	menu.toggle()
	menu.show_settings()
	var row := menu.settings_box.get_node("Scroll/List/Bind_jump/Pad") as Button
	row.grab_focus()
	row.pressed.emit()
	await frames(2)
	(menu.settings_box.get_node("Scroll") as ScrollContainer).ensure_control_visible(row)
	await frames(4)
	_shot(out, "pause_rebind.png")
	quit(0)
