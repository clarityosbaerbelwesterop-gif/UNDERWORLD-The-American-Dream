extends SceneTree
## T-UI-06 - opening, living title picture and credits.
##   1. nothing of it slows a run without a window (menu is there at once)
##   2. the city behind the title: three cells, Jason, moving traffic; every shot sees its subject
##   3. the opening shows card and title, waits for the city, ends by itself, and one key skips it
##      without also pressing a menu button
##   4. everybody whose licence asks for it is named, with the licence; the engine's text is there
##   5. icon and boot picture exist
## Negative control: UW_TITLE_SABOTAGE=deaf (opening ignores keys) | nocredit | wall (a house in front of the camera)
const HZ := 60.0
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await _menu()
	await _intro()
	await _world()
	for path in ["application/config/icon", "application/config/windows_native_icon", "application/boot_splash/image"]:
		var file: String = ProjectSettings.get_setting(path, "")
		check(file != "" and FileAccess.file_exists(file), "%s: %s" % [path, file])
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)

func _menu() -> void:
	print("[GPTEST] == menu and credits")
	var menu := (load("res://Scenes/UI/MainMenu.tscn") as PackedScene).instantiate() as MainMenu
	root.add_child(menu)
	await process_frame
	check(menu.world == null and not menu.has_node("Intro"), "without a window the menu opens at once")
	menu.items_box.get_node("Credits").pressed.emit()
	check(menu.credits_box.visible and not menu.items_box.visible, "Credits opens its page")
	var text := (menu.credits_box.get_node("Scroll/Page") as RichTextLabel).get_parsed_text()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TitleCredits.SOURCE))
	var film := FileAccess.get_file_as_string("res://Data/Missions/CH2_Missions_M14_M16.json")
	check(text.contains(TitleIntro.STUDIO) and film.contains("[\"%s\"" % TitleIntro.STUDIO) and not (text + film).contains("ClarityCompassAI"),
		"the menu credits and the end credits carry the same studio name")
	var absent := PackedStringArray()
	for item: Dictionary in data.garments:
		if not text.contains(item.author) or not text.contains(item.licence) or not text.contains(String(item.title).replace("_", " ")):
			absent.append(item.title)
	check(data.garments.size() >= 30 and absent.is_empty(), "%d garments with author and licence, missing %s" % [data.garments.size(), str(absent.slice(0, 3))])
	check(text.contains("Godot Engine contributors") and text.contains("Permission is hereby granted"), "the engine's licence is shown")
	menu.back()
	check(menu.items_box.visible and root.gui_get_focus_owner() == menu.items_box.get_node("Credits"), "back returns to the Credits button")
	menu.queue_free()
	await process_frame

func _key(code: Key) -> void:
	preload("res://Tests/tools/title_input.gd").press(root, code)

func _intro() -> void:
	print("[GPTEST] == opening")
	var button := Button.new()
	root.add_child(button)
	button.grab_focus()
	var pressed := [0]
	button.pressed.connect(func(): pressed[0] += 1)
	var intro := TitleIntro.new()
	var hold := [true]
	intro.waiting = func() -> bool: return hold[0]
	root.add_child(intro)
	intro.set_process(false)
	for i in 20:
		intro._process(0.1)
	check(intro._card.modulate.a > 0.95 and intro._black.color.a == 1.0 and intro._title.modulate.a == 0.0, "the card stands on black")
	check(intro._card.text == "ClarityCompassStudio" and intro._card.get_child(0).text == UWSettings.text("intro_presents"),
		"it reads '%s %s', the name the owner decided" % [intro._card.text, intro._card.get_child(0).text])
	for i in 60:
		intro._process(0.1)
	check(intro._black.color.a == 1.0 and not intro.ended, "it waits on black while the city loads")
	hold[0] = false
	for i in 24:
		intro._process(0.1)
	check(intro._title.modulate.a > 0.95 and intro._black.color.a < 0.05, "the title stands over the city")
	for i in 40:
		intro._process(0.1)
	check(intro.ended, "it ends by itself")
	await create_timer(0.6).timeout
	check(not is_instance_valid(intro), "and leaves nothing behind")
	var second := TitleIntro.new()
	root.add_child(second)
	await process_frame
	_key(KEY_ENTER)
	check(second.ended and pressed[0] == 0, "one key skips it and presses nothing else")
	check(TitleIntro.seen and not TitleIntro.wanted(), "it plays once per start")
	second.finish()
	button.queue_free()
	await create_timer(0.6).timeout

func _world() -> void:
	print("[GPTEST] == city behind the title")
	var early := TitleWorld.new()
	root.add_child(early)
	await process_frame
	early.queue_free()                     # the player is faster than the disk
	await process_frame
	var w := TitleWorld.new()
	root.add_child(w)
	var limit := Time.get_ticks_msec() + 180000        # the disk runs on real time, --fixed-fps does not
	while not w.shown and Time.get_ticks_msec() < limit:
		await process_frame
	check(w.shown and w.find_children("Buildings", "", true, false).size() == TitleWorld.CELLS.size(), "the city stands")
	for i in 30:
		await physics_frame
	var jason := w.find_child("SK_Jason", true, false) as Node3D
	check(jason != null, "Jason is there")
	check(w._traffic.size() == 4, "%d cars are driving" % w._traffic.size())
	var before := w._traffic.map(func(d: RoadDriver): return d.car.global_position)
	for i in 120:
		await physics_frame
	var moved := 0
	for i in w._traffic.size():
		if w._traffic[i].car.global_position.distance_to(before[i]) > 8.0:
			moved += 1
	check(moved >= 3, "%d of 4 cars moved on" % moved)
	if OS.get_environment("UW_TITLE_SABOTAGE") == "wall":
		for s: Dictionary in TitleWorld.SHOTS:
			var wall := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			shape.shape = BoxShape3D.new()
			(shape.shape as BoxShape3D).size = Vector3(6, 6, 6)
			wall.add_child(shape)
			w.add_child(wall)
			wall.global_position = (s.to[0] as Vector3).move_toward(s.to[1], 5.0)
		await physics_frame
	var space := w.get_world_3d().direct_space_state
	for s: Dictionary in TitleWorld.SHOTS:
		var worst := INF
		for k in 11:
			w._frame(s, k / 10.0)
			var eye := w._cam.global_position
			var to := eye - w._cam.global_basis.z * 60.0
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, to))
			worst = minf(worst, 60.0 if hit.is_empty() else eye.distance_to(hit.position))
			var inside := PhysicsPointQueryParameters3D.new()
			inside.position = eye
			if not space.intersect_point(inside).is_empty():
				worst = 0.0
		check(worst > 5.0, "shot %s: %.0f m of free view" % [s.name, worst])
	w._frame(TitleWorld.SHOTS[1], 0.5)
	if jason != null:
		check(w._cam.is_position_in_frustum(jason.global_position + Vector3(0, 1.6, 0)), "Jason stands in his shot")
		var at := w._cam.unproject_position(jason.global_position + Vector3(0, 1.2, 0)).x / root.get_visible_rect().size.x
		check(at > 0.45, "beside the menu, not behind it (%.2f of the width)" % at)
	w.queue_free()
	await process_frame
