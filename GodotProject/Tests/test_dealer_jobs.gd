extends SceneTree
## T-OW-15. Actual Brooklyn, interaction input and files. Stage long journeys,
## damage and clock boundaries; no direct transition or completion calls.
## UW_TRADE_SABOTAGE=early unlocks both labs too soon; stock pays without a debit.

const BEFORE := ["M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid", "M05_Wings", "M06_NewYork", "M07_Brooklyn"]
const AFTER := BEFORE + ["M08_Production"]
const SLOT := "campaign2_world_ny"
const OTHER := "campaign3_world_ny"
var w: WorldRoot
var jobs: SideJobManager
var hud: WorldHUD
var wanted: WantedSystem
var story: StoryMissions
var failures := 0

func check(ok: bool, text: String) -> bool:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", text)
	if not ok:
		failures += 1
	return ok

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _open(profile: int) -> void:
	if is_instance_valid(w):
		w.queue_free()
		await _frames(5)
	CampaignSlots.active = profile
	w = (load(CampaignSlots.NY_SCENE) as PackedScene).instantiate() as WorldRoot
	# Load the entire fixture before staging travel across the city.
	w.get_node("WorldStreamer").load_radius = 3
	w.get_node("WorldStreamer").unload_radius = 3
	root.add_child(w)
	await _frames(6)
	jobs = w.get_node("SideJobs")
	hud = w.get_node("WorldHUD")
	wanted = w.get_node("Wanted")
	story = w.get_node("Story")
	check(not w._save_blocked and w.profile == profile and CampaignSlots.inspect(profile).state == "ready", "readable Brooklyn profile %d" % profile)

func _visible(id: String) -> bool:
	return jobs.markers.has(id) and jobs.markers[id].is_visible_in_tree()

func _move(pos: Vector3) -> void:
	w.player.global_position = pos + Vector3.UP * 0.12
	w.player.velocity = Vector3.ZERO
	await _frames(2)
	for i in 30:
		if w.player.is_on_floor():
			break
		await physics_frame
	check(w.player.is_on_floor() and w.player.global_position.distance_to(pos) < 1.25, "reachable sidewalk %s" % pos)

func _tap() -> void:
	Input.action_press("interact")
	await physics_frame
	Input.action_release("interact")
	await _frames(3)

func _start(id: String) -> bool:
	if not check(_visible(id), "%s is offered" % id):
		return false
	await _move(jobs.markers[id].global_position)
	check(not jobs.is_active() and hud.target_blip() == null and hud.interaction_label.text.contains(jobs.interact_hint()), "nearby offer is voluntary with a current binding")
	await preload("res://Tests/tools/side_job_pad.gd").tap_y(self)
	return check(jobs.active.get("id") == id and not _visible(id) and hud.target_blip() == jobs.target and hud.timer_label.text != "", "%s starts with objective, GPS and timer" % id)

func _retry(id: String) -> void:
	check(not jobs.is_active() and not _visible(id) and jobs.cooldown.has(id) and jobs._spawned.is_empty() and hud.target_blip() == null, "%s cleaned up and locked" % id)
	jobs._physics_process(float(jobs.cooldown.get(id, 0)) + 0.1)
	await _frames(2)

func _hit(hp: DamageReceiver) -> void:
	var damage := DamageInfo.new()
	damage.amount = 1000.0
	damage.base_damage = damage.amount
	hp.apply_damage(damage)

func _fight() -> bool:
	if jobs.stage == "approach":
		await _move(jobs.target - Vector3(0, 0, 14))
	var guards := get_nodes_in_group(&"job_targets")
	if not check(jobs.stage == "fight" and guards.size() == 2 and guards.all(func(g): return g.is_active() and g.is_physics_processing() and g.target == w.player and g.has_last_known), "two live guards alerted to Jason"):
		return false
	_hit(guards.front().health)
	await _frames(3)
	check(jobs.stage == "fight", "one defender left blocks completion")
	_hit(guards.back().health)
	await _frames(3)
	if not check(jobs.stage == "claim", "clearing guards requires another interaction"):
		return false
	await _move(jobs.target + Vector3(0, 0, 1.35))
	await _tap()
	return check(not jobs.is_active() and get_nodes_in_group(&"job_targets").is_empty(), "claim removes the encounter")

func _choose(port: bool) -> bool:
	if not check(jobs.stage == "choose" and jobs._dealer._choices.size() == 2, "two buyers before commitment"):
		return false
	var at := jobs.target
	await _tap()
	check(jobs.stage == "choose", "a second press between the offers is harmless")
	await _move(at + Vector3(0, 0, 3 if port else -3))
	await preload("res://Tests/tools/side_job_pad.gd").tap_y(self)
	return check(jobs.stage == "deliver" and wanted.stars == (1 if port else 0) and jobs.target == WorldLayout.v3(jobs.active["port" if port else "local"]), "waterfront draws police; local route stays quiet")

func _handoff() -> bool:
	var cash := w.cash
	var before := w.trade.duplicate()
	await _move(jobs.target)
	if wanted.stars > 0:
		await _tap()
		check(jobs.stage == "deliver" and w.cash == cash and w.trade == before, "pursuit blocks hand-off and payment")
		for i in 60 * 16:
			if wanted.stars == 0:
				break
			await physics_frame
		if not check(wanted.stars == 0 and jobs.is_active(), "police lost the trail before delivery"):
			return false
	await _tap()
	return check(not jobs.is_active() and hud.target_blip() == null, "delivery clears route")

func _episodes() -> bool:
	if not check(not _visible("dealer_01") and not _visible("dealer_02") and not _visible("dealer_03") and not _visible("lab_west") and not _visible("lab_east"), "nothing before Production"):
		return false
	check(w.settle_activity("dealer_01", 1, 300, 0) == ERR_INVALID_DATA and w.cash == 4500, "save rejects premature story progress")
	w.story_done.append("M08_Production")
	story.story_mission_completed.emit("M08_Production")
	check(_visible("dealer_01") and not _visible("dealer_02") and not _visible("lab_east"), "M08 unlocks only the first contact")
	if not await _start("dealer_01"):
		return false
	await _move(jobs.target)
	check(hud.interaction_label.text.contains("Bag"), "ledger bag visible within reach")
	await _tap()
	check(jobs.stage == "return" and w.cash == 4500 and not _visible("dealer_02"), "collecting the ledger gives no advance")
	await _move(jobs.target)
	await _tap()
	if not check(w.cash == 4800 and not _visible("dealer_01") and _visible("dealer_02") and not _visible("dealer_03"), "ledger handed back; next contact unlocked"):
		return false
	if not await _start("dealer_02"):
		return false
	await _move(jobs.target - Vector3(0, 0, 12))
	var runner := jobs._dealer._runner as NPCController
	if not check(is_instance_valid(runner) and not runner.is_dead(), "runner present by the pier"):
		return false
	_hit(runner.health)
	await _frames(3)
	check(not jobs.is_active() and not is_instance_valid(runner) and get_nodes_in_group(&"job_targets").is_empty() and not _visible("dealer_03") and w.cash == 4800, "runner death loses the attempt and removes both guards")
	await _retry("dealer_02")
	if not await _start("dealer_02") or not await _fight():
		return false
	check(w.cash == 5350 and _visible("dealer_03") and not _visible("lab_west"), "runner rescued, no early lab")
	check(SaveGame.write(OTHER, SaveGame.read(SLOT)) == OK, "branch the third episode into a separate profile")
	return true

func _consignment(port: bool) -> bool:
	if not await _start("dealer_03"):
		return false
	await _move(jobs.target)
	await _tap()
	if not await _choose(port):
		return false
	check(w.trade.is_empty() and w.save() == OK and SaveGame.read(w.save_slot).trade.is_empty(), "pending buyer is not saved")
	if not await _handoff():
		return false
	return check(w.cash == (6450 if port else 6000) and w.trade.get("buyer") == ("port" if port else "local") and _visible("lab_west") and _visible("lab_east") and not _visible("dealer_03") and Array(w.story_done) == AFTER, "third payment, buyer and both operations unlock together")

func _reject_invalid() -> void:
	var saved := SaveGame.read(SLOT)
	var before := FileAccess.get_sha256(SaveGame.path(SLOT))
	for bad in [-1, 4, 2.25, INF, NAN, true, "2", null]:
		var broken := saved.duplicate(true)
		broken.trade.lab_west = bad
		check(not CampaignSlots.valid_world(broken, CampaignSlots.NY) and w.settle_activity("lab_west", 2, 520, 12, true, {"stock": bad}) == ERR_INVALID_DATA, "reject invalid lab stock %s" % str(bad))
	for id in ["dealer_01", "dealer_02", "dealer_03", "lab_west"]:
		var broken := saved.duplicate(true)
		broken.jobs.erase(id)
		check(not CampaignSlots.valid_world(broken, CampaignSlots.NY), "trade invalid without %s" % id)
	check(w.settle_activity("lab_west", 2, 520, 12) == ERR_INVALID_DATA and w.settle_activity("lab_west", 2, 520, 12, true, {"stock": 1}) == ERR_INVALID_DATA and w.settle_activity("dealer_03", 2, 650, 12, true, {"buyer": "port"}) == ERR_INVALID_DATA and FileAccess.get_sha256(SaveGame.path(SLOT)) == before, "no skipped stock, missing debit or repeat buyer change")

func _operations() -> bool:
	for id in ["lab_west", "lab_east"]:
		if not await _start(id) or not await _fight():
			return false
		if not check(w.trade.get(id) == 3 and w.cash == 6000 and SaveGame.read(SLOT).trade.get(id) == 3, "%s secured with three units and no instant payment" % id):
			return false
	_reject_invalid()
	await _open(2)
	check(w.trade.get("buyer") == "local" and not _visible("lab_west") and w.trade.lab_east == 3 and story.next_mission().id == "M09_BankJob", "fresh world restores both labs, choice, cooldown and next story")
	await _retry("lab_west")
	if not await _start("lab_west") or not await _choose(false):
		return false
	await _move(jobs.target)
	var before := FileAccess.get_sha256(SaveGame.path(SLOT))
	var tmp := SaveGame.path(SLOT) + ".tmp"
	check(DirAccess.make_dir_absolute(tmp) == OK, "block temporary save file")
	await _tap()
	DirAccess.remove_absolute(tmp)
	check(w.cash == 6000 and w.trade.lab_west == 3 and w.job_runs.lab_west == 1 and FileAccess.get_sha256(SaveGame.path(SLOT)) == before, "storage failure keeps unit, money and run together")
	for left in [2, 1, 0]:
		await _retry("lab_west")
		if not await _start("lab_west") or not await _choose(left == 1):
			return false
		var cash := w.cash
		var price := 680 if left == 1 else 520
		if not await _handoff():
			return false
		var data := SaveGame.read(SLOT)
		if not check(w.trade.lab_west == left and data.trade.lab_west == left and data.trade.lab_east == 3 and data.cash == cash + price and w.cash == data.cash and w.job_runs.lab_west == 4 - left, "sale for $%d leaves %d units, eastern stock untouched" % [price, left]):
			return false
		check(w.settle_activity("lab_west", 4 - left, price, 12, true, {"stock": left}) == ERR_ALREADY_EXISTS, "no second settlement for a sale")
	await _retry("lab_west")
	if not await _start("lab_west"):
		return false
	check(jobs.stage == "fight" and w.trade.lab_west == 0 and w.completed_jobs.has("lab_west"), "empty lab remains owned and requires defence")
	if not await _fight():
		return false
	return check(w.trade.lab_west == 3 and w.cash == 7720 and w.job_runs.lab_west == 5, "defence refills exactly one lab without paying twice")

func _losses() -> void:
	if not await _start("lab_east") or not await _choose(false):
		return
	jobs.time_left = 0.001
	await _frames(3)
	check(not jobs.is_active() and w.trade.lab_east == 3 and w.cash == 7720, "timeout keeps the uncommitted shipment")
	for kind in ["wasted", "busted"]:
		await _retry("lab_east")
		if not await _start("lab_east") or not await _choose(kind == "busted"):
			return
		var rs := w.get_node("Respawn") as RespawnSystem
		if kind == "wasted":
			_hit(w.player.health)
		else:
			wanted._spawn_cop(w.player.global_position + Vector3(0, 0.2, 1.4))
		for i in 720:
			await physics_frame
			if not rs.busy and rs.last_kind == kind:
				break
		var saved := SaveGame.read(SLOT)
		check(not rs.busy and rs.last_kind == kind and not jobs.is_active() and saved.trade.lab_east == 3 and saved.job_runs.lab_east == 1 and saved.cash == (7620 if kind == "wasted" else 7370), "%s forfeits sale, keeps stock and charges only the fee" % kind)
	check(story.next_mission().id == "M09_BankJob" and story.marker.is_visible_in_tree() and not story.is_active() and hud.target_blip() == null, "the campaign is available again")
	var original := w.trade.duplicate(true)
	var route := story.marker.global_position
	w.player.global_position = route + Vector3.UP * 0.2
	for i in 120:
		await physics_frame
		if story.manager != null and story.manager.state == MissionManager.State.RUNNING:
			break
	check(story.current.get("id") == "M09_BankJob" and story.manager != null and story.manager.state == MissionManager.State.RUNNING
		and jobs.nearby_hint().is_empty() and not jobs.try_interact(w.player)
		and not w.get_node("StreetEncounters").try_interact(w.player) and not w.get_node("StreetEncounters").attempt_spawn(),
		"M09 starts in the same campaign without a street interaction")
	var result := w.save()
	var saved_trade: Dictionary = SaveGame.read(SLOT).get("trade", {})
	check(result == OK and saved_trade.get("buyer") == original.buyer and saved_trade.get("lab_west") == original.lab_west
		and saved_trade.get("lab_east") == original.lab_east and w.cash == 7370 and SaveGame.read(SLOT).cash == w.cash,
		"live M09 save keeps the lab stocks, buyer choice and post-arrest balance")

func _run() -> void:
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").is_empty() or CampaignSlots.inspect(2).state != "empty" or CampaignSlots.inspect(3).state != "empty":
		quit(2)
		return
	check(SaveGame.write(SLOT, {"kind": "world_ny", "story": BEFORE, "cash": 4500}) == OK, "legacy pre-M08 profile")
	await _open(2)
	if await _episodes() and await _consignment(false) and await _operations():
		await _losses()
		var first := FileAccess.get_sha256(SaveGame.path(SLOT))
		await _open(3)
		if await _consignment(true):
			check(FileAccess.get_sha256(SaveGame.path(SLOT)) == first and not w.trade.has("lab_west") and SaveGame.read(OTHER).trade.buyer == "port", "alternative buyer in profile 3 leaves profile 2 byte-identical")
	w.queue_free()
	await _frames(6)
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
