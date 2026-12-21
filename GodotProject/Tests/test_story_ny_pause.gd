extends "res://Tests/test_story_ny_checkpoint.gd"
## Integration contract with WorldRoot._world_data(): save the last checkpoint
## even when pause, rather than a completed objective, initiates a world write.
## UW_ACTIVITY_SABOTAGE=checkpoint omits it; regular Continue checks must fail.

func _exercise_pause() -> bool:
	if not await load_profile():
		return false
	arrive(story.marker.global_position)
	if not await wait_for(func(): return at(0)):
		return check(false, "start Production")
	arrive(story.manager.package.global_position + Vector3.FORWARD)
	await frames(4)
	hurt(w.player.health, 21)
	await pad_y()
	if not check(at(1) and story.manager.package.is_carried(), "pad pickup before opening Pause"):
		return false
	var before := SaveGame.read(SLOT)
	var cp: Dictionary = before.get("story_checkpoint", {})
	if not check(VALIDATE.valid(cp, story.current), "normal objective autosave contains the checkpoint"):
		return false
	var original := SaveGame.vec3_from_json(cp.player.pos)
	arrive(Vector3(-76, 0.2, 39))
	hurt(w.player.health, 13)
	await frames(5)
	var menu := w.get_node("PauseMenu") as PauseMenu
	menu.toggle()
	await process_frame
	check(paused and menu.open, "real pause panel suspends the world")
	(menu.main_box.get_node("Save") as Button).pressed.emit()
	await process_frame
	var manual := SaveGame.read(SLOT)
	check(menu._save_result.visible and menu._save_result.get_meta("uw_save_ok", false), "pause Save reports successful write")
	check(SaveGame.vec3_from_json(manual.player).distance_to(original) > 15, "new world position proves the manual save replaced the file")
	check(manual.get("story_checkpoint") == cp and manual.story == AFTER_SALE and manual.cash == 7500, "manual save keeps earlier checkpoint, cargo, health and pay state")
	(menu.main_box.get_node("MainMenu") as Button).pressed.emit()
	await scene_changed
	check(not paused and SaveGame.read(SLOT).get("story_checkpoint") == cp, "return to menu saves the same checkpoint again")
	if not await load_profile(1):
		return false
	return check(w.player.global_position.distance_to(original) < 1 and w.player.health.health == cp.player.health \
		and story.manager.package.is_carried() and w.cash == 7500 and not SaveGame.exists("world_ny"), "Continue uses the earlier checkpoint and correct profile")

func _run() -> void:
	if OS.get_environment("UW_SAVE_DIR").is_empty() or SaveGame.exists(SLOT):
		check(false, "isolated UW_SAVE_DIR required")
	elif check(SaveGame.write(SLOT, {"kind": "world_ny", "cash": 7500, "story": AFTER_SALE}) == OK, "prepare the M07 sale"):
		await _exercise_pause()
	paused = false
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		await frames(5)
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
