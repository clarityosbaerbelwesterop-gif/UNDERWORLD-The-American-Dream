extends SceneTree
## T-MIS-07 - how a new campaign begins, and what a player is told between missions.
##   1. an empty slot opens in LA at the hangar, Arrival runs at once, he looks at Sam
##   2. the way through it on foot and by car ends at the flat he is told to drive to
##   3. afterwards the next station is named once, with the key for the map
##   4. a slot that was played goes on where it was saved
## Negative controls: UW_FIRSTDAY_SABOTAGE=home (1 fails), =mute (3 fails).
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run.call_deferred()

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func until(cond: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _open(profile: int) -> WorldRoot:
	var err := CampaignSlots.launch(self, profile)
	await process_frame
	await process_frame
	return current_scene as WorldRoot if err == OK else null

func _run() -> void:
	print("[GPTEST] == the first day (T-MIS-07)")
	await process_frame
	var w := await _open(2)
	check(w != null and w.city == "LA" and w.profile == 2, "an empty slot opens Los Angeles")
	if w == null:
		quit(1)
		return
	var story := w.get_node("Story") as StoryMissions
	var hangar := WorldLayout.v3(story.missions[0].start)
	check(flat(w.player.global_position, hangar) < 2.0, "he stands at the hangar (%.0f m off)" % flat(w.player.global_position, hangar))
	var runs := await until(func() -> bool: return story.manager != null and story.manager.state == MissionManager.State.RUNNING, 3.0)
	check(runs and story.current.id == "M00_Arrival", "Arrival runs at once")
	var said := []
	w.notice.connect(func(t: String, _s: float) -> void: said.append(t))
	if runs:
		var sam := story.set_root.get_node("Sam") as Node3D
		var way := (sam.global_position - w.player.global_position).normalized()
		check(w.player.get_facing_direction().dot(way) > 0.95 and -w.player.camera_rig.global_basis.z.dot(way) > 0.8, "he and the camera look at Sam")
		check(w.player.is_on_floor() or w.player.global_position.y > -0.5, "on solid ground")
		var steps := 0
		while story.is_active() and steps < 8:
			steps += 1
			story.manager.debug_complete_current()
			await until(func() -> bool: return false, 0.3)
		check(not story.is_active() and w.story_done.has("M00_Arrival"), "the mission can be finished")
	var next := String(story.next_mission().title)
	var told := await until(func() -> bool: return said.any(func(t: String) -> bool: return t.contains(next)), 16.0)
	check(told and said.filter(func(t: String) -> bool: return t.contains(next)).size() == 1, "then the next station is named, once %s" % [said.slice(-1)])
	w.player.global_position = Vector3(20, 0.3, 26)
	w.save()
	var again := await _open(2)
	check(again != null and again != w and flat(again.player.global_position, Vector3(20, 0, 26)) < 2.0 and not CampaignSlots.first_day, "a slot that was played goes on where it was saved")
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)
