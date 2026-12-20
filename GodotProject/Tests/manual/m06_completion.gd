extends SceneTree
## Opt-in Brooklyn M06 probe. Only the arrival save is staged; all movement uses actions.
const HZ := 60.0
const PRIOR := ["M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid", "M05_Wings"]
const LINE := "A mattress and a window on the elevated line. Welcome to New York."
const ACTIONS := ["move_left", "move_right", "move_forward", "move_back", "sprint"]
var failed := 0
var subtitles: Array[String] = []

func _initialize() -> void:
	_run()

func check(ok: bool, label: String) -> bool:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", label)
	if not ok:
		failed += 1
	return ok

func wait_for(probe: Callable, frames: int) -> bool:
	for i in frames:
		if probe.call():
			return true
		await physics_frame
	return probe.call()

func release_controls() -> void:
	for a in ACTIONS:
		Input.action_release(a)

func walk_to(w: WorldRoot, point: Vector3, stop: Callable, frames: int) -> bool:
	for i in frames:
		if stop.call():
			break
		var d := point - w.player.global_position
		d.y = 0.0
		var move := w.player.camera_rig.get_planar_basis().inverse() * d.normalized()
		release_controls()
		if absf(move.x) > 0.02:
			Input.action_press("move_right" if move.x > 0 else "move_left", absf(move.x))
		if absf(move.z) > 0.02:
			Input.action_press("move_back" if move.z > 0 else "move_forward", absf(move.z))
		if d.length() > 5.0:
			Input.action_press("sprint")
		if i % 600 == 0:
			print("M06_WALK ", w.player.global_position, " => ", point, " input=", w.player.input_enabled, " stick=", Input.get_vector("move_left", "move_right", "move_forward", "move_back"))
		await physics_frame
	release_controls()
	return stop.call()

func finish() -> void:
	print("[GPTEST] RESULT: PASS" if failed == 0 else "[GPTEST] RESULT: FAIL")
	quit(0 if failed == 0 else 1)

func _run() -> void:
	var dir := OS.get_environment("UW_SAVE_DIR")
	if not check(OS.is_debug_build() and dir.is_absolute_path() and DirAccess.dir_exists_absolute(dir)
			and DirAccess.get_files_at(dir).is_empty() and not OS.get_cmdline_user_args().has("--new-game"),
			"existing empty isolated save directory"):
		finish()
		return
	if not check(SaveGame.write("world_ny", {"kind": "world_ny", "cash": 4500, "story": PRIOR}) == OK,
			"stage the Brooklyn arrival save"):
		finish()
		return
	var w := (load("res://Scenes/World/NY_World.tscn") as PackedScene).instantiate() as WorldRoot
	root.add_child(w)
	current_scene = w
	await wait_for(func(): return false, 120)
	var st := w.get_node("Story") as StoryMissions
	if not check(await wait_for(func(): return is_instance_valid(st.marker), 120)
			and String(st.next_mission().get("id", "")) == "M06_NewYork", "M06 marker is live"):
		finish()
		return
	await _walk(w, st.marker.global_position, 1.2, 18.0, st.is_active)
	if not check(await wait_for(func(): return st.manager != null, 60),
			"walking into the live marker starts M06"):
		finish()
		return
	st.manager.subtitle.connect(func(speaker: String, line: String):
		subtitles.append(speaker + ": " + line))
	if not check(await wait_for(func(): return st.manager.current_index == 0 and st.manager.state == MissionManager.State.RUNNING, 60),
			"landlord objective is active"):
		finish()
		return
	var room := st.set_root.get_node("Area_Room") as Node3D
	if not check(await walk_to(w, room.global_position, func(): return is_instance_valid(st.dialogue_cam), 600),
			"walking to the room opens the landlord camera"):
		finish()
		return
	check(st.dialogue_cam.current and not w.player.input_enabled, "landlord camera owns the shot and input is paused")
	check(await wait_for(func(): return subtitles.has("Jason: " + LINE), 580), "currency-neutral Jason subtitle is emitted")
	check(await wait_for(func(): return st.manager.current_index == 2, 450), "garage objective advances after the timed dialogue")
	check(not is_instance_valid(st.dialogue_cam) and w.player.camera_rig.camera.current and w.player.input_enabled,
			"gameplay camera and input return")
	# Follow the street grid rather than steering through building lots.
	var corners: Array[Vector3] = [Vector3(-84, 0, 15), Vector3(-84, 0, 168),
		Vector3(84, 0, 168), Vector3(84, 0, 188)]
	for point in corners:
		if not check(await walk_to(w, point, func():
			var d := point - w.player.global_position
			return Vector2(d.x, d.z).length() < 1.6, 60 * 32), "public street waypoint %s" % point):
			finish()
			return
	var garage := st.set_root.get_node("Area_Garage") as Node3D
	check(await walk_to(w, garage.global_position, func(): return w.story_done.has("M06_NewYork"), 60 * 75),
			"walking to the cab garage completes M06")
	var data := SaveGame.read("world_ny")
	check(data.get("story", []).has("M06_NewYork") and int(data.get("cash", -1)) == 4500,
			"M06 persists and the existing cash mechanics remain unchanged")
	var next_marker := func() -> bool:
		return is_instance_valid(st.marker) and String(st.next_mission().get("id", "")) == "M07_Brooklyn"
	check(await wait_for(next_marker, 360),
		"next Brooklyn mission has a live marker")
	finish()

func _clear_look() -> void:
	for a in ["look_left", "look_right", "look_up", "look_down"]:
		Input.action_release(a)

func _look(w: WorldRoot, point: Vector3) -> void:
	var rig := w.player.camera_rig
	var rel := point - rig.camera.global_position
	var desired_yaw := atan2(-rel.x, -rel.z)
	var desired_pitch := atan2(rel.y, Vector2(rel.x, rel.z).length())
	var dy := wrapf(desired_yaw - rig.yaw - rig.recoil_offset.x, -PI, PI)
	var dp := desired_pitch - rig.get_effective_pitch()
	_clear_look()
	if absf(dy) > 0.004:
		Input.action_press("look_left" if dy > 0 else "look_right", clampf(absf(dy) * 25.0, 0.23, 1.0))
	if absf(dp) > 0.004:
		Input.action_press("look_up" if dp > 0 else "look_down", clampf(absf(dp) * 25.0, 0.23, 1.0))

func _walk(w: WorldRoot, point: Vector3, radius: float, limit: float, stop := Callable()) -> void:
	for i in int(limit * HZ):
		if stop.is_valid() and stop.call():
			break
		var pos := w.player.global_position
		var delta := Vector2(point.x - pos.x, point.z - pos.z)
		if delta.length() < radius:
			break
		_look(w, Vector3(point.x, w.player.camera_rig.camera.global_position.y, point.z))
		var desired := atan2(-delta.x, -delta.y)
		if absf(wrapf(desired - w.player.camera_rig.yaw, -PI, PI)) < 0.35:
			Input.action_press("move_forward")
			Input.action_press("sprint")
		else:
			Input.action_release("move_forward")
			Input.action_release("sprint")
		await physics_frame
	Input.action_release("move_forward")
	Input.action_release("sprint")
	_clear_look()
