extends SceneTree
## T-MIS-05: leave through Pause after the real M05 autosave, before the delayed NY load.
## Only fixture: profile 2 after The Raid, on the street south of the Wings marker.
## UW_AIR_SABOTAGE=1 disables pitch; UW_SLOTS_SABOTAGE=city sends Continue back to LA.
const KEYS := preload("res://Tests/tools/title_input.gd")
const LA := "campaign2_world_la"
const NY := "campaign2_world_ny"
const BEFORE := ["M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid"]
const AFTER := BEFORE + ["M05_Wings"]
const CASH := 4500

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, text: String) -> bool:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", text)
	return ok

func _wait(condition: Callable, seconds: int) -> bool:
	for i in seconds * 60:
		if condition.call():
			return true
		await physics_frame
	return condition.call()

func _run() -> void:
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").strip_edges().is_empty() \
			or SaveGame.exists(LA) or SaveGame.exists(NY) or SaveGame.exists("campaign2_campaign_m01"):
		push_error("Wings requires an isolated empty profile 2")
		quit(2)
		return
	var err := SaveGame.write(LA, {"kind": "world_la", "cash": CASH, "story": BEFORE, "player": [-300, 0.2, 334.5]})
	if err != OK or change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		push_error("Cannot prepare the Wings approach")
		quit(2)
		return
	await scene_changed
	var ok := await _play()
	if current_scene != null:
		current_scene.queue_free()
	for i in 5:
		await process_frame
	print("[GPTEST] RESULT: ", "PASS" if ok else "FAIL (1)")
	quit(0 if ok else 1)

func _continue_profile() -> WorldRoot:
	await process_frame
	KEYS.press(root, KEY_ENTER)
	await process_frame
	KEYS.press(root, KEY_DOWN)
	var focus := root.gui_get_focus_owner()
	if focus == null or focus.name != &"Slot2":
		return null
	KEYS.press(root, KEY_ENTER)
	if not await _wait(func(): return current_scene is WorldRoot, 3):
		return null
	return current_scene as WorldRoot

func _play() -> bool:
	var la := await _continue_profile()
	if not _check(la != null and la.save_slot == LA and la.cash == CASH and Array(la.story_done) == BEFORE,
			"Story opens profile 2 before Wings"):
		return false
	var story := la.get_node("Story") as StoryMissions
	var hp := la.player.get_node("Health") as DamageReceiver
	var ready := await _wait(func(): return la.player.is_on_floor() and is_instance_valid(story.marker), 4)
	if not _check(ready and not hp.invulnerable and not story.is_active(), "on foot outside the trigger with normal damage"):
		return false
	Input.action_press("move_forward")
	var started := await _wait(func(): return story.manager != null and story.manager.state == MissionManager.State.RUNNING, 3)
	Input.action_release("move_forward")
	if not _check(started and story.current.get("id") == "M05_Wings", "walked into Wings at %s" % la.player.global_position):
		return false
	var plane := story.set_root.get_node("Plane") as Aircraft
	var door := plane.get_socket(&"SOCKET_Exit_Left").global_position
	var stick := (door - la.player.global_position).slide(Vector3.UP).normalized()
	Input.action_press("move_left", -stick.x)
	Input.action_press("move_back", stick.z)
	var near := await _wait(func(): return story.manager.current_index == 1 and plane.get_enter_distance(la.player) < 2.0, 9)
	Input.action_release("move_left")
	Input.action_release("move_back")
	if not _check(near, "walked to the aircraft door at %s (player %s)" % [door, la.player.global_position]):
		return false
	Input.action_press("enter_vehicle")
	await physics_frame
	await physics_frame
	Input.action_release("enter_vehicle")
	var boarded := await _wait(func(): return la.player.vehicle == plane and story.manager.current_index == 2, 2)
	if not _check(boarded and not plane.control_override, "boarded with flight controls live"):
		return false
	Input.action_press("sprint")
	var rolling := await _wait(func(): return plane.speed > 31.0, 9)
	Input.action_press("move_back")
	var rotated := await _wait(func(): return plane.pitch > 0.23, 3)
	Input.action_release("move_back")
	Input.action_release("sprint") # Aircraft retains throttle until the pilot reduces it.
	if not _check(rolling and rotated, "pulled up after takeoff speed (pitch %.2f)" % plane.pitch):
		return false
	var east := await _wait(func(): return story.manager.current_index == 3, 12)
	if not _check(east and plane.altitude() > 40.0 and SaveGame.read(LA).get("story") == BEFORE and not SaveGame.exists(NY),
			"climb alone earns no Wings completion or Brooklyn save"):
		return false
	var crossed := await _wait(func(): return la.story_done.has("M05_Wings"), 40)
	var saved := SaveGame.read(LA)
	var pos := SaveGame.vec3_from_json(saved.get("player"))
	if not _check(crossed and not hp.invulnerable and not hp.is_dead and not plane.is_wrecked and plane.driver == la.player
			and pos.x > 700.0 and pos.y > 40.0 and pos.distance_to(plane.global_position) < 2.0
			and saved.get("story") == AFTER and saved.get("cash") == CASH and not SaveGame.exists(NY),
			"LA autosaved the live flight before Brooklyn existed (position %s)" % pos):
		return false
	# Interrupt the four-second chapter card through the normal menu, without touching its timer.
	KEYS.press(root, KEY_P)
	await process_frame
	if not _check(paused, "paused during the chapter card"):
		return false
	for i in 3:
		KEYS.press(root, KEY_DOWN)
	KEYS.press(root, KEY_ENTER)
	var title := await _wait(func(): return current_scene != null and current_scene.has_node("MainMenu"), 2)
	if not _check(title and not paused and not SaveGame.exists(NY) and SaveGame.read(LA).get("story") == AFTER,
			"returned to title with only the earned LA completion on disk"):
		return false
	var ny := await _continue_profile()
	if not _check(ny != null and ny.city == "NY" and ny.save_slot == NY, "Continue recovers the interrupted flight into Brooklyn on profile 2"):
		return false
	var arrival := SaveGame.read(NY)
	var next := ny.get_node("Story") as StoryMissions
	var playable := await _wait(func(): return ny.player.is_on_floor() and is_instance_valid(next.marker), 4)
	return _check(playable and ny.player.vehicle == null and ny.player.input_enabled and ny.player.camera_rig.camera.current
			and next.next_mission().get("id") == "M06_NewYork" and ny.cash == CASH and Array(ny.story_done) == AFTER
			and arrival.get("cash") == CASH and arrival.get("story") == AFTER and not arrival.has("player"),
			"Brooklyn starts on foot with M06, all five LA flags and $4500, without the plane coordinates")
