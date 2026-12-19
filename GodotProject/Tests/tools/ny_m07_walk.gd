extends "res://Tests/tools/ny_m06_walk.gd"
## Manual follow-up in a fresh process with a private copy of both saves after M06.
## Only reuse the keyboard, stick and wait helpers. The inherited _walk logs [M06].
## Negative control: UW_STORY_SABOTAGE=1 prevents the ordinary marker from starting M07.
const AT_GARAGE := AFTER + ["M06_NewYork"]
const MEET := "Meet Dre on the Flatbush corner."
const STASH := "Hit the stash on Nostrand - take out the guards."
var hud: WorldHUD
var mm: MissionManager
var completed: Array[int] = []
var failures: Array[String] = []
var start_pos: Vector3

func _run() -> void:
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").strip_edges().is_empty() \
			or not OS.get_environment("UW_AI_DAMAGE_SCALE").is_empty():
		quit(2)
		return
	print("[M07] pid=", OS.get_process_id(), " damage=", Difficulty.ai_damage_scale())
	var ok := await _resume_garage() and await _meet_dre() and await _approach()
	if current_scene != null:
		current_scene.queue_free()
	for i in 5:
		await process_frame
	print("[GPTEST] RESULT: ", "PASS" if ok else "FAIL (1)")
	quit(0 if ok else 1)

func _resume_garage() -> bool:
	var la := SaveGame.read(LA)
	var ny := SaveGame.read(NY)
	var pos := SaveGame.vec3_from_json(ny.get("player"))
	if not _check(la.get("story") == AFTER and ny.get("story") == AT_GARAGE and ny.get("cash") == CASH
			and pos.distance_to(Vector3(76, 0.16, 188)) < 7 and Difficulty.ai_damage_scale() == 1.0,
			"profile 2 after M06, $4500 at garage %s and standard AI damage" % pos):
		return false
	if not _check(change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) == OK, "boot title"):
		return false
	await scene_changed
	world = await _continue_profile()
	if not _check(world != null and world.profile == 2 and world.city == "NY" and world.save_slot == NY
			and Array(world.story_done) == AT_GARAGE and world.cash == CASH, "keyboard Continue loads campaign2_world_ny"):
		return false
	story = world.get_node("Story") as StoryMissions
	hud = world.get_node("WorldHUD") as WorldHUD
	player = world.player
	var ready := await _wait(func(): return player.is_on_floor() and is_instance_valid(story.marker), 4)
	var marker := story.marker.global_position if ready else Vector3.INF
	return _check(ready and player.global_position.distance_to(pos) < 0.5 and _in_control()
			and not story.is_active() and story.next_mission().get("id") == "M07_Brooklyn"
			and story.marker.name == &"StoryMarker_M07_Brooklyn" and story.marker.is_visible_in_tree()
			and marker.is_equal_approx(Vector3(-79, 0.16, -70)),
			"on foot at %s, M07 marker at %s" % [player.global_position, marker])

func _in_control() -> bool:
	return current_scene == world and world.player == player and player.input_enabled and player.vehicle == null \
			and not player.is_dead() and not player.health.invulnerable and player.camera_rig.camera.current \
			and story.dialogue_cam == null and not hud.letterbox_on()

func _meet_dre() -> bool:
	for point in [Vector2(76, 168), Vector2(-84, 168), Vector2(-84, -70)]:
		if not _check(await _walk(point), "walk to %s" % point):
			return false
	var marker := story.marker.global_position
	if not _check(await _walk(Vector2(marker.x, marker.z), story.is_active), "enter M07 on foot"):
		return false
	var started := await _wait(func(): return story.manager != null and story.manager.state == MissionManager.State.RUNNING, 3)
	mm = story.manager
	start_pos = player.global_position
	if not _check(started and story.current.get("id") == "M07_Brooklyn" and mm.current_index == 0
			and _in_control() and hud.objective_label.text == MEET, "M07 at %s: %s" % [start_pos, hud.objective_label.text]):
		return false
	mm.objective_completed.connect(func(i: int, _obj: ObjectiveData): completed.append(i))
	mm.mission_failed.connect(func(reason: String):
		failures.append(reason)
		print("[M07] failure=", reason, " at=", player.global_position, " HP=", player.health.health, " checkpoint=", mm.checkpoint_index))
	var speakers: Array[String] = []
	mm.subtitle.connect(func(speaker: String, _line: String):
		if not speaker.is_empty(): speakers.append(speaker))
	var area := story.set_root.get_node("Area_Dre") as Area3D
	var dre := area.global_position
	if not _check(await _walk(Vector2(dre.x, dre.z), func(): return mm.current_index != 0), "reach Dre at %s" % dre):
		return false
	var cut := await _wait(func(): return is_instance_valid(story.dialogue_cam), 2)
	if not _check(cut and mm.current_index == 1 and completed == [0] and area.overlaps_body(player)
			and story.dialogue_cam.current and not player.camera_rig.camera.current and hud.letterbox_on()
			and not player.input_enabled and speakers == ["Dre"],
			"Dre dialogue, camera %s and input lock at %s" % [story.dialogue_cam.global_position if cut else Vector3.INF, player.global_position]):
		return false
	var back := await _wait(func(): return mm.current_index == 2 and story.dialogue_cam == null, 11)
	var guards := get_nodes_in_group(&"stash")
	for g in guards:
		print("[M07] ", g.name, " at=", g.global_position, " HP=", g.health.health)
	return _check(back and completed == [0, 1] and speakers == ["Dre", "Jason", "Dre"] and _in_control()
			and hud.objective_label.text == STASH and mm.checkpoint_index == -1 and guards.size() == 3
			and guards.all(func(g): return g is MissionEnemy and g.active and g.is_visible_in_tree() and not g.is_dead()),
			"three live guards, camera and controls returned: %s" % hud.objective_label.text)

func _approach() -> bool:
	# Do not return fire. Record actual damage from the mission's guards.
	var hits: Array[StringName] = []
	player.health.damaged.connect(func(info: DamageInfo):
		if info.source is MissionEnemy and info.source.is_in_group(&"stash") and info.amount > 0.0:
			hits.append(info.source.name))
	for point in [Vector2(-84, -72), Vector2(-84, 84), Vector2(-168, 84), Vector2(-168, 106), Vector2(-162, 106)]:
		if not failures.is_empty():
			break
		var reached := await _walk(point)
		if not reached and not player.is_dead():
			return _check(false, "approach stash via %s" % point)
	var failed := await _wait(func(): return mm.state == MissionManager.State.FAILED, 20)
	if not _check(failed and failures == ["Jason died"] and player.is_dead() and mm.current_index == 2
			and mm.checkpoint_index == -1 and not hits.is_empty(),
			"death before first checkpoint at %s, hits from %s" % [player.global_position, hits]):
		return false
	var retry := await _wait(func(): return mm.state == MissionManager.State.RUNNING and _in_control(), 6)
	return _check(retry and mm.current_index == 0 and hud.objective_label.text == MEET and mm.checkpoint_index == -1
			and completed == [0, 1] and story.manager == mm and story.current.get("id") == "M07_Brooklyn"
			and player.global_position.distance_to(start_pos) < 0.5 and player.health.health == player.health.max_health
			and world.cash == CASH and Array(world.story_done) == AT_GARAGE and SaveGame.read(NY).get("story") == AT_GARAGE,
			"automatic retry at %s HP=%s: %s" % [player.global_position, player.health.health, hud.objective_label.text])
