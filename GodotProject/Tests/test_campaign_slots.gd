extends SceneTree
## T-SAVE-03. Use genuine menu input and independent on-disk fixtures.
## Debug controls UW_SLOTS_SABOTAGE=alias (slot collision), city (wrong destination).

const KEYS := preload("res://Tests/tools/title_input.gd")
const LA_DONE := ["M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid", "M05_Wings"]
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, text: String) -> void:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", text)
	failures += 0 if ok else 1

func _frames(count: int) -> void:
	for i in count:
		await process_frame

func _tap(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = pressed
		root.push_input(e)

func _menu() -> MainMenu:
	var err := change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	if err != OK:
		return null
	await scene_changed
	await _frames(3)
	return current_scene.get_node_or_null("MainMenu") as MainMenu

func _hash(slot: String) -> String:
	return FileAccess.get_sha256(SaveGame.path(slot))

func _run() -> void:
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").strip_edges().is_empty():
		quit(2)
		return
	for profile in range(1, 4):
		if CampaignSlots.inspect(profile).state != "empty":
			push_error("Campaign test requires an empty scratch save directory")
			quit(2)
			return
	check(CampaignSlots.key(1, CampaignSlots.LA) == "world_la" and CampaignSlots.key(1, CampaignSlots.M01) == "campaign_m01", "original profile keeps its filenames")
	check(CampaignSlots.key(0, CampaignSlots.LA).is_empty() and CampaignSlots.key(4, CampaignSlots.NY).is_empty() and CampaignSlots.launch(self, 0) == ERR_FILE_CORRUPT, "no alternate world profile can be opened")
	check(SaveGame.write("world_la", {"kind": "world_la", "cash": 500, "story": ["M00_Arrival"]}) == OK, "legacy Los Angeles save")
	var original := _hash("world_la")
	check(SaveGame.write("campaign2_world_la", {"kind": "world_la", "cash": 4500, "story": LA_DONE, "player": [55, 66, 77]}) == OK, "second profile interrupted immediately after Wings")
	check(CampaignSlots.inspect(2).get("city") == "world_ny" and not SaveGame.exists("campaign2_world_ny"), "browsing sees New York without writing the missing file")
	check(CampaignSlots.inspect(3).state == "empty", "third profile remains empty")
	var menu := await _menu()
	check(menu != null, "shipping entry opens profile selection through Story")
	if menu == null:
		quit(1)
		return
	_tap(JOY_BUTTON_A)
	await _frames(3)
	check(menu.slots_box.visible and root.gui_get_focus_owner() == menu.slots_box.get_node("Slot1"), "gamepad A opens Story and focuses the first profile")
	check(menu.slots_box.get_node("Slot1").text.contains("Los Angeles") and menu.slots_box.get_node("Slot2").text.contains("New York") and menu.slots_box.get_node("Slot3").text.contains("New story"), "three independent status labels")
	_tap(JOY_BUTTON_B)
	await _frames(2)
	check(menu.items_box.visible and root.gui_get_focus_owner() == menu.items_box.get_node("Story"), "B restores Story focus without changing the game")
	_tap(JOY_BUTTON_A)
	await _frames(2)
	_tap(JOY_BUTTON_DPAD_DOWN)
	check(root.gui_get_focus_owner() == menu.slots_box.get_node("Slot2"), "D-pad selects profile two")
	_tap(JOY_BUTTON_A)
	await _frames(16)
	var ny := current_scene as WorldRoot
	check(ny != null and ny.city == "NY" and ny.save_slot == "campaign2_world_ny", "profile two resumes into Brooklyn")
	if ny != null:
		check(ny.cash == 4500 and Array(ny.story_done) == LA_DONE, "first Brooklyn load restores all LA flags and cash")
		check(ny.get_node("Story").next_mission().get("id") == "M06_NewYork", "Brooklyn starts with the landlord mission")
		check(not SaveGame.read("campaign2_world_ny").has("player"), "Brooklyn excludes the LA aircraft position")
		ny.add_cash(180, "fare")
		check(SaveGame.read("campaign2_world_ny").get("cash") == 4680, "world earnings go to the selected profile")
		var after_fare := _hash("campaign2_world_ny") if SaveGame.exists("campaign2_world_ny") else ""
		check(CampaignSlots.arrive_in_ny(2, 4500, LA_DONE) == OK and _hash("campaign2_world_ny") == after_fare, "replaying a handoff keeps existing progress byte for byte")
	check(_hash("world_la") == original and not SaveGame.exists("world_ny"), "first profile untouched by the second")
	menu = await _menu()
	KEYS.press(root, KEY_ENTER)
	await _frames(2)
	KEYS.press(root, KEY_ENTER)
	await _frames(16)
	var world := current_scene as WorldRoot
	check(world != null and world.save_slot == "world_la" and world.cash == 500, "Story reopens the original LA profile")
	if world != null:
		var story := world.get_node("Story") as StoryMissions
		var jobs := world.get_node("SideJobs") as SideJobManager
		check(story.marker != null and not jobs.markers.is_empty() and not story.is_active(), "mission and job markers coexist while exploring")
		var start := world.player.global_position
		Input.action_press("move_forward")
		await _frames(45)
		Input.action_release("move_forward")
		check(world.player.global_position.distance_to(start) > 1.0 and not story.is_active(), "move freely between story missions")
		world.add_cash(32, "job")
		var shared := SaveGame.read("world_la")
		check(shared.get("cash") == 532 and shared.get("story") == ["M00_Arrival"] and not SaveGame.exists("roam_world_la"), "earnings and story share the same world file")
		_tap(JOY_BUTTON_START)
		await _frames(2)
		check(paused, "world pause opens via controller")
		for i in 3:
			_tap(JOY_BUTTON_DPAD_DOWN)
		_tap(JOY_BUTTON_A)
		await _frames(6)
		check(not paused and current_scene != null and current_scene.has_node("MainMenu"), "pause returns to an active title screen")
		paused = false
		original = _hash("world_la")
		menu = await _menu()
		_tap(JOY_BUTTON_A)
		await _frames(2)
		_tap(JOY_BUTTON_A)
		await _frames(16)
		world = current_scene as WorldRoot
		check(world != null and world.cash == 532 and world.player.global_position.distance_to(SaveGame.vec3_from_json(shared.player)) < 1.0, "return to the street with earnings and position intact")
		if world != null:
			story = world.get_node("Story") as StoryMissions
			# Staged marker arrival, as in test_story_world. No mission callback or scene switch.
			if story.marker != null:
				world.player.global_position = story.marker.global_position + Vector3.UP * 0.2
			await _frames(6)
			check(current_scene == world and story.current.get("id") == "M02_TheRoute" and world.cash == 532, "enter The Route directly in the same world")
			original = _hash("world_la")                 # T-MIS-10: the running mission is saved in Los Angeles as well
	var broken := FileAccess.open(SaveGame.path("campaign3_world_ny"), FileAccess.WRITE)
	broken.store_string("{truncated")
	broken.close()
	var before := _hash("campaign3_world_ny")
	menu = await _menu()
	_tap(JOY_BUTTON_A)
	await _frames(2)
	check(menu.slots_box.get_node("Slot3").disabled and CampaignSlots.launch(self, 3) == ERR_FILE_CORRUPT, "unreadable slot is locked")
	check(CampaignSlots.arrive_in_ny(3, 4500, LA_DONE) == ERR_FILE_CORRUPT and _hash("campaign3_world_ny") == before, "damaged Brooklyn file is preserved")
	SaveGame.delete("campaign3_world_ny")
	check(SaveGame.write("campaign3_world_la", {"kind": "world_ny", "cash": 2}) == OK and CampaignSlots.inspect(3).state == "invalid", "wrong city with valid checksum rejected")
	check(SaveGame.write("campaign3_world_la", {"kind": "world_la", "story": "M05_Wings"}) == OK and CampaignSlots.inspect(3).state == "invalid", "malformed mission list rejected")
	SaveGame.delete("campaign3_world_la")
	menu = await _menu()
	_tap(JOY_BUTTON_A)
	await _frames(2)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	await _frames(16)
	var fresh := current_scene as WorldRoot
	check(fresh != null and fresh.save_slot == "campaign3_world_la" and fresh.get_node("Story").next_mission().get("id") == "M00_Arrival", "new story starts at Arrival in the third slot")
	if fresh != null:
		check(fresh.save() == OK and SaveGame.exists("campaign3_world_la") and _hash("world_la") == original, "first save in a new campaign preserves the old one")
	if current_scene != null:
		current_scene.queue_free()
	await _frames(5)
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
