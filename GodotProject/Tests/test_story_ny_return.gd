extends "res://Tests/test_story_ny_checkpoint.gd"
## Profile 2 after M09, no mission skipping. Stage distances and combat hits;
## use world markers, actual tasks, gamepad, scripted transitions and disk loads.
## UW_CH2_SABOTAGE=credits|captors|commit|truce, UW_STORY_SABOTAGE=1.
var finished := 0
var passed_ids: Array = []

func _physics_process(_dt: float) -> bool:
	ticks += 1
	if ticks > 25000:
		check(false, "NY return watchdog")
		quit(1)
	return false

func station(id: String) -> bool:
	if not check(await wait_for(func(): return is_instance_valid(story.marker), 360) and story.next_mission().id == id, "next marker " + id):
		return false
	arrive(story.marker.global_position)
	if not check(await wait_for(func(): return at(0)) and story.current.id == id and story.marker == null, "enter " + id):
		return false
	var snap := SaveGame.read(SLOT)
	return check(VALIDATE.valid(snap.get("story_checkpoint"), story.current) and snap.story_checkpoint.checkpoint_index == -1, "valid mission-start save for " + id)

## `cap` ticks, or as long as the mission's own clock of a timed step says (T-AUD-04: it waits for its spoken lines).
func in_time(test: Callable, cap: int) -> bool:
	var end := ticks + cap
	var step := -2
	while ticks < end:
		if test.call():
			return true
		var m := story.manager
		if is_instance_valid(m) and m.state == STATE.RUNNING and m.current_index != step:
			step = m.current_index
			var clock := m._auto_left
			if ticks + int(clock * 60.0) + 30 > end:
				print("[NY] %s step %d: %.2f s by the data, %.2f s with its spoken lines" % [story.current.id, step, m.current_objective().auto_seconds, clock])
				end = ticks + int(clock * 60.0) + 30
		await physics_frame
	return test.call()

func goal(index: int, cap := 120) -> bool:
	if await in_time(func(): return at(index), cap):
		return true
	if story.manager != null:
		print("[NY] ", story.current.id, " ", story.manager.current_index, " ", story.manager.objective_text(), " ", w.player.global_position)
	return check(false, "advance to objective %d" % index)

func reach(name: String, next: int) -> bool:
	arrive(story.set_root.get_node(name).global_position)
	return await goal(next)

func dead_then_retry(index: int) -> bool:
	var m := story.manager
	var money := w.cash
	var before := SaveGame.read(SLOT)
	await wait_for(func(): return not w.player.health.invulnerable, 1200)      # nothing can hurt him during a film moment (T-MIS-08)
	hurt(w.player.health)
	if not check(m.state == STATE.FAILED and story.dialogue_cam == null and before == SaveGame.read(SLOT), "death leaves the last world snapshot intact"):
		return false
	await ANSWER.give(self)
	return check(await wait_for(func(): return at(index), 220) and w.cash == money and not w.player.is_dead() \
		and w.player.health.health == before.story_checkpoint.player.health, "%s retries at objective %d with checkpoint health" % [story.current.id, index])

func fight(group: String, expected: int, next: int) -> bool:
	var enemies := get_nodes_in_group(group)
	if not check(enemies.size() == expected and enemies.all(func(n): return n.active and not n.is_dead()), "%s: exactly %d live opponents" % [group, expected]):
		return false
	for n in enemies:
		hurt(n.health, 2000)
	return await goal(next)

func use(name: String, next: int) -> bool:
	var node := story.set_root.get_node(name) as Node3D
	arrive(node.global_position + Vector3.FORWARD)
	await frames(6)
	await pad_y()
	return check(await goal(next), "Y at " + name)

func delivered(car_name: String, area: String, index: int) -> bool:
	var m := story.manager
	var car := m.level.get_node(car_name) as Vehicle
	arrive(car.get_socket(&"SOCKET_Exit_Left").global_position)
	await frames(3)
	await pad_y()
	if not check(await wait_for(func(): return car.state == Vehicle.State.DRIVING and is_instance_valid(m.package) and m.package.vehicle == car, 200), "load " + car_name + " on pad Y"):
		return false
	car.global_position = m.level.get_node(area).global_position + Vector3.UP * 0.05
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	return check(await goal(index) and m.package == null, "cargo accepted only at " + area)

func complete(id: String, cash: int, cap := 600) -> bool:
	if not check(await in_time(func(): return not story.is_active(), cap), id + " completed"):
		print("[NY] ", w.focus_position(), " chase: ", w.get_node("Wanted").stars, " ", w.get_node("Wanted").unseen_time, " state: ", story.manager.state, " ", story.manager.fail_reason, " ", story.manager.current_index)
		return false
	var d := SaveGame.read(SLOT)
	passed_ids.append(id)
	return check(w.cash == cash and d.cash == cash and d.story.count(id) == 1 and d.story.back() == id \
		and not d.has("story_checkpoint") and story.checkpoint_for_save().is_empty(), id + " saved exactly once, checkpoint cleared")

func farm() -> bool:
	if not await station("M10_TheFarm") or not await reach("Area_Farm", 1) or not await reach("Area_Hideout", 2) or not await goal(3, 500):
		return false
	if not await dead_then_retry(3):
		return false
	check(story.set_root.find_children("StoryFX_*", "", false, false).size() == 3, "farm fire and smoke occur once after retry")
	if not await fight("cuervos_farm", 4, 4) or not await load_profile(4):
		return false
	check(story.set_root.has_node("StoryFX_3_0") and get_nodes_in_group("cuervos_farm").all(func(n): return n.is_dead()), "burned farm and cleared attack survive Continue")
	arrive(story.set_root.get_node("Area_Return").global_position)
	return await complete("M10_TheFarm", 34500)

func revenge() -> bool:
	if not await station("M11_Revenge") or not await reach("Area_Waterfront", 1) or not await fight("rival", 3, 2):
		return false
	if not await use("Supplies", 3):
		return false
	check(not story.manager.package.is_held(), "searching the rival stash leaves the shipment untouched")
	if not await fight("lab", 4, 4) or not await use("Pickup_Shipment", 5) or not await dead_then_retry(5):
		return false
	if not await delivered("Car_Shipment", "Area_Kings", 6) or not await load_profile(6):
		return false
	check(story.manager.package == null and w.player.vehicle == null, "shipment stays delivered after reload")
	return await complete("M11_Revenge", 42500)

func taken() -> bool:
	if not await station("M12_Taken") or not await reach("Area_Room", 1) or not await goal(2, 220):
		return false
	await frames(4)
	check(story.dialogue_cam != null and not w.player.input_enabled and w.player.global_position.x > 270 and get_nodes_in_group("captors").is_empty(), "abduction precedes the offer and the guard fight")
	if not await goal(3, 720) or not await load_profile(3):
		return false
	check(w.player.health.health == w.player.health.max_health * 0.5 and story.dialogue_cam == null, "refusal checkpoint restores half health and controls")
	if not await dead_then_retry(3) or not await fight("captors", 3, 4):
		return false
	arrive(story.set_root.get_node("Area_Exit").global_position)
	return await complete("M12_Taken", 42500)

func gold() -> bool:
	if not await station("M13_GoldDepot") or not await reach("Area_Lookout", 1):
		return false
	if not await use("Phone", 2) or not await goal(4, 520):
		return false
	check(story.set_root.has_node("Hermandad_1") and story.set_root.has_node("Cuervos_1"), "both cartels respond to the call")
	check(get_nodes_in_group("depot").all(func(guard): return guard.target is MissionEnemy and guard.target.is_in_group(guard.rival_group)),
		"both crews target their rivals at the depot")
	if not await fight("depot", 4, 5) or not await use("Pickup_Gold", 6) or not await delivered("Car_Gold", "Area_Stash", 7):
		return false
	if not await goal(8, 230) or not await dead_then_retry(8):
		return false
	if not check(await wait_for(func(): return w.player.collision_layer != 0 and w.player.is_physics_processing()), "safe vehicle exit complete before Continue") or not await load_profile(8):
		return false
	var wanted := w.get_node("Wanted") as WantedSystem
	check(wanted.stars == 3 and story.manager.package == null and w.cash == 42500, "gold stays delivered, unpaid and wanted on retry and Continue")
	story.manager.mission_car.health = 0
	await frames(15)
	check(at(8) and not w.player.is_dead(), "wrecking the empty van does not fail the escape after handoff")
	arrive(Vector3(-600, 0.3, -200))
	return await complete("M13_GoldDepot", 102500, 2400)

func reveal() -> bool:
	if not await station("M14_Revelation") or not await reach("Area_Whitlock", 1) or not await goal(2, 490):
		return false
	if not await use("Evidence", 3) or not await goal(4, 640) or not await dead_then_retry(4):
		return false
	arrive(story.set_root.get_node("Area_Waterfront").global_position)
	return await complete("M14_Revelation", 102500)

func finale() -> bool:
	if not await station("M15_Finale"):
		return false
	for who in ["Jefe", "Patron2"]:
		var boss := story.set_root.get_node(who) as MissionEnemy
		check(boss.health.max_health == CombatDB.archetype("boss").max_health and boss.health.armor_points() > 0, who + " uses the boss profile")
	if not await fight("finale", 6, 1) or not await load_profile(1) or not await reach("Area_Sam", 2):
		return false
	if not await goal(3, 690) or not await dead_then_retry(3):         # T-MIS-10: at the step he had reached, not at the one before the talk
		return false
	return await complete("M15_Finale", 102500, 1050)

func epilogue() -> bool:
	if not await station("M16_Epilogue") or not await goal(1, 320) or not await load_profile(1):
		return false
	story.game_finished.connect(func(): finished += 1)
	if not check(await walk(-175, -239, 370, func(): return at(2)) and await goal(2), "walk home from the saved time jump"):
		return false
	if not await goal(3, 850):
		return false
	if not check(story.credits != null and story.credits.heading.text == "UNDERWORLD" and finished == 0 and not w.player.input_enabled, "credits begin before completion"):
		return false
	if not await dead_then_retry(3):
		return false
	check(story.credits != null and story.credits.heading.text == "UNDERWORLD" and finished == 0, "interrupted credits begin again and do not end twice")
	await frames(270)
	check(story.credits.heading.text == "ClarityCompassAI", "second credit card advances in game time")
	await pad_y()
	if not await complete("M16_Epilogue", 102500):
		return false
	await frames(270)
	check(finished == 1 and story.credits == null and story.dialogue_cam == null and story.marker == null and w.player.input_enabled \
		and not w.get_node("Traffic").suspended and not w.get_node("WorldHUD").letterbox_on(), "one game_finished; gameplay, HUD and traffic resume in Brooklyn")
	if not check(await walk(-175, -234), "world accepts movement after credits"):
		return false
	check(w.save() == OK and CampaignSlots.inspect(2).story.slice(-7) == passed_ids, "all seven results are in one profile")
	if not check(CampaignSlots.launch(self, 2) == OK, "reopen finished profile"):
		return false
	await scene_changed
	w = current_scene
	story = w.get_node("Story")
	await frames(24)
	return check(w.city == "NY" and w.cash == 102500 and story.next_mission().is_empty() and not story.is_active() \
		and story.marker == null and story.credits == null and w.player.input_enabled, "Continue returns to open NY without replay or duplicate rewards")

func _run() -> void:
	if OS.get_environment("UW_SAVE_DIR").is_empty() or SaveGame.exists(SLOT):
		check(false, "isolated UW_SAVE_DIR required")
	else:
		var flags := AFTER_SALE + ["M08_Production", "M09_BankJob"]
		check(SaveGame.write(SLOT, {"kind": "world_ny", "cash": 34500, "story": flags}) == OK, "fixture at the M09 getaway")
		if await load_profile():
			for play in [farm, revenge, taken, gold, reveal, finale, epilogue]:
				if not await play.call():
					break
	check(passed_ids.size() == 7, "M10 through M16 in sequence")
	if is_instance_valid(w):
		w.queue_free()
		await frames(5)
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
