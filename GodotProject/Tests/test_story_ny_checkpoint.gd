extends SceneTree
## Active profile 2. Staged starting coordinates, driving distances and damage;
## real movement, bank steps, pickups, death, retry, writes and Continue.
## UW_CH2_SABOTAGE=reach|share|lobby|resume|crew|replay (debug builds).
const AFTER_SALE := ["M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid", "M05_Wings", "M06_NewYork", "M07_Brooklyn"]
const SLOT := "campaign2_world_ny"
const ANSWER := preload("res://Tests/tools/fail_answer.gd")
const STATE := MissionManager.State
const VALIDATE := preload("res://Scripts/mission/ny_story_checkpoint.gd")
var w: WorldRoot
var story: StoryMissions
var failures := 0
var ticks := 0

func _initialize() -> void:
	_run.call_deferred()

func _physics_process(_dt: float) -> bool:
	ticks += 1
	if ticks == 12500:
		check(false, "checkpoint watchdog")
		quit(1)
	return false

func check(ok: bool, message: String) -> bool:
	print("[GPTEST]", "[PASS] " if ok else "[FAIL] ", message)
	failures += 0 if ok else 1
	return ok

func wait_for(test: Callable, cap := 120) -> bool:
	for i in cap:
		if test.call():
			return true
		await physics_frame
	return test.call()

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func tap(action: StringName) -> void:
	Input.action_press(action)
	await physics_frame
	Input.action_release(action)
	await physics_frame

func pad_y() -> void:
	for pressed in [true, false]:
		await process_frame
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = JOY_BUTTON_Y
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await physics_frame
		if pressed:
			print("[NY] Y: interact=", Input.is_action_just_pressed("interact"), " enter=", Input.is_action_just_pressed("enter_vehicle"), " pos=", w.player.global_position)
	await physics_frame

func arrive(pos: Vector3) -> void:
	w.player.global_position = pos + Vector3.UP * 0.12
	w.player.velocity = Vector3.ZERO

func walk(x: float, z: float, limit := 330, stop := Callable()) -> bool:
	var p := w.player
	for i in limit:
		var d := Vector3(x - p.global_position.x, 0, z - p.global_position.z)
		if d.length() < 0.25 or (stop.is_valid() and stop.call()):
			return true
		var move := p.camera_rig.get_planar_basis().inverse() * d.normalized()
		var ax := "move_right" if move.x > 0 else "move_left"
		var az := "move_back" if move.z > 0 else "move_forward"
		Input.action_press(ax, absf(move.x))
		Input.action_press(az, absf(move.z))
		await physics_frame
		Input.action_release(ax)
		Input.action_release(az)
	print("[NY] Blocked at ", p.global_position, " en route to ", Vector2(x, z))
	return false

func at(index: int) -> bool:
	return story.manager != null and story.manager.state == STATE.RUNNING and story.manager.current_index == index

func load_profile(index := -1) -> bool:
	if not check(CampaignSlots.launch(self, 2) == OK, "Continue launches the active NY profile"):
		return false
	if not await wait_for(func(): return current_scene is WorldRoot and current_scene != w):
		return check(false, "NY world loaded")
	w = current_scene
	story = w.get_node("Story")
	if index < 0:
		return check(await wait_for(func(): return is_instance_valid(story.marker)), "world has a story marker")
	return check(await wait_for(func(): return at(index)), "Continue resumes objective %d without touching the marker" % index)

func hurt(hp: DamageReceiver, amount := 999.0) -> void:
	var hit := DamageInfo.new()
	hit.amount = amount
	hit.base_damage = amount
	hp.apply_damage(hit)

func production() -> bool:
	if not await load_profile():
		return false
	if not check(story.next_mission().id == "M08_Production" and w.cash == 7500 and w.profile == 2, "M07 sale leads to M08 in profile 2"):
		return false
	if not check(await walk(-76.0, 9) and await wait_for(func(): return at(0)), "walk into the room marker"):
		return false
	var m := story.manager
	await tap("interact")
	if not check(at(0) and not m.package.is_held(), "no pickup from the other end of the block"):
		return false
	if not check(await walk(-77.5, 16.7), "walk up to supplies with regular movement"):
		return false
	hurt(w.player.health, 27)
	await pad_y()
	if not check(at(1) and m.package.is_carried() and m.checkpoint_index == 0, "pad Y picks up the supplies once on foot"):
		return false
	var saved := SaveGame.read(SLOT)
	check(VALIDATE.valid(saved.story_checkpoint, story.current) and saved.cash == 7500, "valid unpaid pickup checkpoint embedded in world")
	var invalid: Dictionary = saved.story_checkpoint.duplicate(true)
	invalid.package.state = "LOADED"
	check(not VALIDATE.valid(invalid, story.current), "reject missing cargo car at a carried checkpoint")
	invalid = saved.story_checkpoint.duplicate(true)
	invalid.player.pos[0] = "x"
	check(not VALIDATE.valid(invalid, story.current), "reject malformed coordinates before touching the world")
	hurt(m.package.health)
	check(m.state == STATE.FAILED and w.cash == 7500, "destroyed cargo fails before payout")
	await ANSWER.give(self)
	if not check(await wait_for(func(): return at(1), 200) and m.package.is_carried() and not m.package.health.is_dead, "retry restores the carried shipment"):
		return false
	if OS.get_cmdline_user_args().has("--stop-at-pickup"):
		return true
	return await delivery()

func delivery() -> bool:
	if not await load_profile(1):
		return false
	var m := story.manager
	if not check(m.package != null and m.package.is_carried() and w.player.health.health == w.player.health.max_health - 27, "reloaded health and supplies are from the checkpoint"):
		return false
	var van := m.level.get_node("Car_Supplies") as Vehicle
	if not check(await walk(-77.5, 29.7) and await walk(-78.55, 29.7), "walk down the street to the delivery van"):
		return false
	await pad_y()
	if not check(await wait_for(func(): return van.state == Vehicle.State.DRIVING and m.package.is_loaded(), 200), "pad Y boards the van and loads the real mission supplies"):
		return false
	van.global_position = Vector3(-293, 0.5, 170)
	van.linear_velocity = Vector3.ZERO
	if not check(await wait_for(func(): return at(2)), "Kings receive the cargo"):
		return false
	check(m.package == null and w.cash == 7500 and story.checkpoint_for_save().consumed, "delivery consumes cargo before dialogue and payment")
	hurt(w.player.health)
	check(m.state == STATE.FAILED and story.dialogue_cam == null, "death interrupts the handover camera")
	await ANSWER.give(self)
	if not check(await wait_for(func(): return at(2), 200) and m.package == null and w.player.vehicle == null, "retry ejects from a borrowed vehicle and keeps delivery complete"):
		return false
	var payouts: Array = []
	w.cash_changed.connect(func(_cash, delta, reason): payouts.append([delta, reason]))
	if not check(await wait_for(func(): return at(3), 720) and m.objective_text().contains("$500") and m.objective_text().contains("$2000"), "$2500 shipment shows both 20% and 80% shares"):
		return false
	# A directory where the atomic writer needs its temporary file simulates a
	# real storage error. Only our isolated save directory is touched.
	var temp := SaveGame.path(SLOT) + ".tmp"
	if not check(DirAccess.make_dir_absolute(temp) == OK, "interrupt the next atomic save"):
		return false
	var failed := await wait_for(func(): return m.state == STATE.FAILED, 285)
	var snapshot := SaveGame.read(SLOT)
	var cleared := DirAccess.remove_absolute(temp) == OK
	if not check(failed and cleared and w.cash == 7500 and payouts.is_empty() and not w.story_done.has("M08_Production") \
		and snapshot.cash == 7500 and snapshot.story_checkpoint.consumed, "blocked write keeps the previous delivery checkpoint and no payment"):
		return false
	await ANSWER.give(self)
	if not check(await wait_for(func(): return at(3), 820) and m.package == null, "retry after storage recovery does not require a second shipment"):
		return false
	if not check(await wait_for(func(): return story.marker != null, 540), "M08 ends in the same world"):
		return false
	var paid := SaveGame.read(SLOT)
	return check(w.cash == 9500 and paid.cash == 9500 and payouts == [[2000, "M08_Production"]] and paid.story.count("M08_Production") == 1 \
		and not paid.has("story_checkpoint") and not SaveGame.exists("world_ny"), "one $2000 payment, one flag, no stale snapshot or cross-profile save")

func bank() -> bool:
	if not check(story.next_mission().id == "M09_BankJob", "bank follows Production"):
		return false
	arrive(story.marker.global_position)
	if not check(await wait_for(func(): return at(0)), "Fulton marker starts M09"):
		return false
	var m := story.manager
	var crew := m.level.get_node("Crew_A") as AllyCompanion
	arrive(Vector3(193, 0.25, -90.5))
	if not check(await wait_for(func(): return at(2) and story.dialogue_cam == null, 650), "crew briefing ends with control returned"):
		return false
	check(crew.target == null and not crew.is_seated() and crew.shots_fired == 0 and crew.visible, "crew is on foot and never fires at Jason")
	var before := w.player.health.health
	await tap("interact")
	if not check(at(2) and not m.package.is_held(), "cash cannot be collected from outside"):
		return false
	if not check(await walk(188.67, -91.0) and await walk(188.67, -106.5, 390), "walk up the bank steps through the door to the counter"):
		return false
	check(absf(w.player.global_position.y - 1.2) < 0.1 and w.player.health.health == before, "standing on the lobby floor without damage")
	await tap("interact")
	if not check(at(3) and m.package.is_carried() and get_nodes_in_group("heist_cops").size() == 5, "taking the cash triggers five responding officers"):
		return false
	await wait_for(func(): return not w.player.health.invulnerable, 1200)      # nothing can hurt him during a film moment (T-MIS-08)
	hurt(w.player.health)
	check(await ANSWER.give(self), "death at the alarm is a failure")
	if not check(await wait_for(func(): return at(3), 220), "retry returns to the alarm with cash"):
		return false
	check(get_nodes_in_group("heist_cops").size() == 5 and m.package.is_carried(), "retry has a single police group")
	check(m.level.get_node("Crew_B").is_dead() and m.level.get_node("Crew_C").is_dead() and not crew.is_dead(), "exactly two crew members fall")
	for cop in get_nodes_in_group("heist_cops"):
		hurt(cop.health)
	if not check(await wait_for(func(): return at(4)), "defeating the responding officers saves the getaway checkpoint"):
		return false
	if not await load_profile(4):
		return false
	m = story.manager
	var cops := get_nodes_in_group("heist_cops")
	check(cops.size() == 5 and cops.all(func(c): return c.is_dead()) and m.level.get_node("Crew_B").is_dead() \
		and m.level.get_node("Crew_C").is_dead() and m.package.is_carried(), "Continue reconstructs fallen crew, cleared police and cash")
	if not check(await walk(188.67, -91.0, 420), "walk out through the streamed bank doorway after Continue"):
		return false
	m.mission_car.health = 0
	if not check(await wait_for(func(): return m.state == STATE.FAILED), "wrecked getaway car fails M09"):
		return false
	await ANSWER.give(self, false)          # T-MIS-10: "Quit mission" on the screen, no longer a hidden Y
	await frames(20)
	var saved := SaveGame.read(SLOT)
	if not check(not story.is_active() and story.marker != null and w.player.input_enabled and w.player.camera_rig.camera.current \
		and w.cash == 9500 and not saved.has("story_checkpoint") and not saved.story.has("M09_BankJob"), "leave failed heist for the open world with no money or stale checkpoint"):
		return false
	if not await load_profile():
		return false
	await frames(20)
	return check(not story.is_active() and story.next_mission().id == "M09_BankJob" and w.cash == 9500, "Continue offers M09 again and preserves the M08 payout")

func _run() -> void:
	var resume := OS.get_cmdline_user_args().has("--from-pickup")
	var stop := OS.get_cmdline_user_args().has("--stop-at-pickup")
	if OS.get_environment("UW_SAVE_DIR").is_empty() or SaveGame.exists(SLOT) != resume:
		check(false, "isolated save directory required")
	else:
		if not resume:
			check(SaveGame.write(SLOT, {"kind": "world_ny", "cash": 7500, "story": AFTER_SALE, "player": [-76, 0.2, 14]}) == OK, "fixture immediately after M07")
		var passed := await delivery() if resume else await production()
		if passed and not stop:
			await bank()
	if is_instance_valid(w):
		w.queue_free()
		await frames(4)
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	await AudioDirector.quit_game(self, 0 if failures == 0 else 1)
