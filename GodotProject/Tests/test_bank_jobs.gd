extends SceneTree
## T-OW-14. Real interaction input, staged travel. Police decide when the pursuit ends.
## UW_BANK_SABOTAGE=unmarked omits real bag locators; silent/clock break the alarm/bonus.
## UW_PLAYTHROUGH_SABOTAGE=1 removes interact.

const SLOT := "campaign2_world_ny"
const FLAGS := ["M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid", "M05_Wings", "M06_NewYork"]
var w: WorldRoot
var jobs: SideJobManager
var wanted: WantedSystem
var hud: WorldHUD
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, text: String) -> bool:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", text)
	failures += 0 if ok else 1
	return ok

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _move(p: Vector3) -> void:
	w.player.global_position = p + Vector3.UP * 0.1
	w.player.velocity = Vector3.ZERO
	var st := w.get_node("WorldStreamer") as WorldStreamer
	for i in 300:
		await physics_frame
		if st.loaded.has(WorldLayout.cell_of(p)) and st.pending.is_empty() and w.player.is_on_floor():
			break
	check(w.player.is_on_floor() and w.player.global_position.distance_to(p) < 1, "accessible pavement at %s" % p)

func _tap() -> void:
	Input.action_press("interact")
	await physics_frame
	Input.action_release("interact")
	await _frames(2)

func _bag_label(bag: Node3D) -> Label3D:
	return bag.get_node_or_null("CashBagLocator") as Label3D if is_instance_valid(bag) else null

func _wait_until(condition: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()

func _run() -> void:
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").is_empty() or CampaignSlots.inspect(2).state != "empty":
		quit(2)
		return
	CampaignSlots.active = 2
	check(SaveGame.write(SLOT, {"kind": "world_ny", "cash": 4500, "story": FLAGS}) == OK, "profile after M06")
	w = (load(CampaignSlots.NY_SCENE) as PackedScene).instantiate() as WorldRoot
	# The travel fixture can jump outside the initially loaded ring.
	w.get_node("WorldStreamer").load_radius = 3
	w.get_node("WorldStreamer").unload_radius = 3
	root.add_child(w)
	await _frames(6)
	jobs = w.get_node("SideJobs") as SideJobManager
	wanted = w.get_node("Wanted") as WantedSystem
	hud = w.get_node("WorldHUD") as WorldHUD
	if check(jobs != null and wanted != null and hud != null, "world systems ready"):
		await _exercise()
	w.queue_free()
	await _frames(6)
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)

func _exercise() -> void:
	if not check(jobs.markers.has("bank_north") and jobs.markers.has("bank_south"), "two distinct optional Brooklyn banks"):
		return
	var north: Vector3 = jobs.markers.bank_north.global_position
	var south: Vector3 = jobs.markers.bank_south.global_position
	check(north.distance_to(south) > 150 and north.distance_to(Vector3(192, 0.16, -90.5)) > 15, "separate locations away from M09")
	await _move(north)
	check(not jobs.is_active() and wanted.stars == 0 and hud.target_blip() == null, "passing a bank is harmless")
	check(north.distance_to(Vector3(210, 0.16, -78.4)) > 2.5, "north offer clears the streetlight")
	await _frames(2)
	check(hud.interaction_label.text.contains(jobs.interact_hint()) and hud.interaction_label.text.contains("North")
		and root.get_visible_rect().encloses(HudLayout.screen_rect(hud.interaction_label)), "bank and current bindings on the HUD within reach")
	hud.set_hud_hidden(true)
	check(not hud.interaction_label.is_visible_in_tree(), "cinematics also suppress the interaction hint")
	hud.set_hud_hidden(false)
	await _tap()
	if not check(jobs.stage == "start_bank" and wanted.stars == 0, "the accepted bank offer waits for deliberate entry"):
		return
	await _move(north + Vector3(7, 0, 0))
	check(not jobs.is_active() and wanted.stars == 0 and jobs.markers.bank_north.visible and hud.target_blip() == null,
		"walking away before confirmation clears the offer without alarm or penalty")
	await _move(north)
	await preload("res://Tests/tools/side_job_pad.gd").tap_y(self)
	check(jobs.stage == "start_bank" and w.player.vehicle == null, "gamepad Y opens the north bank terms")
	await preload("res://Tests/tools/side_job_pad.gd").tap_y(self)
	if not check(jobs.stage == "collect" and wanted.stars == 2, "confirming the robbery raises a two-star alarm"):
		return
	var first_label := _bag_label(jobs._bank._bag)
	var extra_label := _bag_label(jobs._bank._extra)
	check(jobs._bank._bag.is_visible_in_tree() and first_label != null and first_label.text == "CASH"
		and first_label.is_visible_in_tree() and jobs._bank._extra != null and not jobs._bank._extra.visible
		and extra_label != null and extra_label.text == "CASH", "cash bag has a visible locator and the bonus bag stays staged")
	check(await _wait_until(func(): return not wanted.cruisers.is_empty(), 4.0), "a police cruiser is dispatched")
	check(w.cash == 4500 and hud.target_blip() == jobs.target and hud.timer_label.text != "", "target and timer, no premature cash")
	check(hud.interaction_label.text.contains("Cash bag") and jobs.nearby_hint().get("at") == jobs.target, "first bag indicated even off-screen")
	await _tap()
	check(jobs.stage == "collect", "interaction out of reach cannot take a bag")
	await _move(jobs.target)
	await preload("res://Tests/tools/side_job_pad.gd").tap_y(self)
	if not check(jobs.stage == "escape" and w.cash == 4500 and jobs.active.reward == 1600, "first bag at risk until escape"):
		return
	check(jobs._bank._extra.is_visible_in_tree() and jobs.bonus_seconds() == 8 and hud.timer_label.text.contains("Bonus 8s") and hud.timer_label.text.contains("3:00")
		and hud.interaction_label.text.contains("$900") and jobs.nearby_hint().get("at") == WorldLayout.v3(jobs.active.extra)
		and hud.target_blip() == WorldLayout.v3(jobs.active.dropoff), "second marked bag appears on pickup and leaves escape timer and GPS intact")
	await _move(WorldLayout.v3(jobs.active.extra))
	await _tap()
	check(jobs.active.reward == 2500 and wanted.stars == 3, "optional second bag increases both risk and haul")
	check(jobs.bonus_seconds() == 0 and not hud.timer_label.text.contains("Bonus") and hud.interaction_label.text == "", "collecting the second bag clears its prompt and countdown")
	await _tap()
	check(jobs.active.reward == 2500, "extra bag can only be collected once")
	await _move(jobs.target)
	check(wanted.stars > 0 and w.cash == 4500 and jobs.is_active(), "arrival while wanted does not settle")
	for i in 60 * 30:
		if not jobs.is_active():
			break
		await physics_frame
	var saved := SaveGame.read(SLOT)
	if not check(not jobs.is_active() and wanted.stars == 0 and w.cash == 7000 and saved.cash == 7000
			and saved.get("jobs") == ["bank_north"] and saved.story == FLAGS, "police lose the player, one payout, main story untouched"):
		return
	check(not jobs.markers.bank_north.visible and jobs.markers.bank_south.visible and hud.target_blip() == null,
		"only the robbed bank closes; no stale route")
	await _move(south)
	await _tap()
	check(jobs.stage == "start_bank" and wanted.stars == 0, "south branch also asks for confirmation")
	await _tap()
	if not check(jobs.stage == "collect" and wanted.stars == 3, "south branch has independent terms"):
		return
	await _move(jobs.target)
	await _tap()
	check(jobs.stage == "escape" and w.save() == OK and SaveGame.read(SLOT).cash == 7000, "manual save cannot cash out a pending haul")
	jobs._bank.tick(w.focus_position(), 8.01)
	await _frames(2)
	check(jobs.bonus_seconds() == 0 and hud.interaction_label.text == "" and not hud.timer_label.text.contains("Bonus")
		and jobs.active.reward == 2400 and wanted.stars == 3, "expired second bag clears only the optional choice")
	var damage := DamageInfo.new()
	damage.amount = 1000.0
	w.player.health.apply_damage(damage)
	await _frames(3)
	check(not jobs.is_active() and not w.completed_jobs.has("bank_south") and hud.target_blip() == null, "death forfeits the bag and clears GPS")
	var rs := w.get_node("Respawn") as RespawnSystem
	for i in 360:
		if not rs.busy:
			break
		await physics_frame
	check(not rs.busy and w.cash == 6900 and SaveGame.read(SLOT).cash == 6900, "only the hospital charge reaches the save")
