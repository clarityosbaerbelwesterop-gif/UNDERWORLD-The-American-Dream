extends "res://Tests/test_la_wings_resume.gd"
## Reuse the profile-2 keyboard driver, never the save setup. UW_SLOTS_SABOTAGE=city
## on this second process sends Continue back to LA instead of loading Brooklyn.

func _run() -> void:
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").strip_edges().is_empty():
		quit(2)
		return
	print("[GPTEST] M06 process ", OS.get_process_id())
	var ok := await _continue_m06()
	if current_scene != null:
		current_scene.queue_free()
	for i in 5:
		await process_frame
	print("[GPTEST] RESULT: ", "PASS" if ok else "FAIL (1)")
	quit(0 if ok else 1)

func _continue_m06() -> bool:
	var flight := SaveGame.read(LA)
	var arrival := SaveGame.read(NY)
	var plane_pos := SaveGame.vec3_from_json(flight.get("player"))
	if not _check(plane_pos.x > 700.0 and plane_pos.y > 40.0 and flight.get("story") == AFTER and flight.get("cash") == CASH
			and arrival.get("story") == AFTER and arrival.get("cash") == CASH and not arrival.has("player"),
			"both profile-2 saves survived Wings; only LA has the flight position %s" % plane_pos):
		return false
	if not _check(change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) == OK, "boot title after restart"):
		return false
	await scene_changed
	var ny := await _continue_profile()
	if not _check(ny != null and ny.profile == 2 and ny.save_slot == NY and ny.city == "NY" and ny.cash == CASH and Array(ny.story_done) == AFTER,
			"keyboard Continue loads Brooklyn, $4500 and the five LA missions"):
		return false
	var story := ny.get_node("Story") as StoryMissions
	var p := ny.player
	var hp := p.get_node("Health") as DamageReceiver
	var ready := await _wait(func(): return p.is_on_floor() and is_instance_valid(story.marker), 4)
	return _check(ready and not story.is_active() and story.next_mission().get("id") == "M06_NewYork"
			and story.marker.name == &"StoryMarker_M06_NewYork" and story.marker.is_visible_in_tree()
			and p.vehicle == null and p.input_enabled and p.camera_rig.camera.current and not hp.invulnerable and not hp.is_dead,
			"Brooklyn on foot with normal damage and M06 marker at %s" % (story.marker.global_position if ready else Vector3.INF))
