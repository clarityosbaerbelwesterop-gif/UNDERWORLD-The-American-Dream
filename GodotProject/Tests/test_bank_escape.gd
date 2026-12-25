extends "res://Tests/tools/side_job_drive.gd"
## T-OW-14. A post-M06 visit with Jason's sedan already parked on the curb.
## All movement after boot is input, including entry and the police escape.
## UW_ACTIVITY_SABOTAGE=door: the nearby car steals the pickup. UW_BANK_SABOTAGE=silent: no pursuit.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").is_empty() or CampaignSlots.inspect(2).state != "empty":
		quit(2)
		return
	check(SaveGame.write(SLOT, {"kind": "world_ny", "cash": 4500, "story": FLAGS}) == OK, "profile ready after M06")
	await _escape(false)
	if failures == 0:
		var data := SaveGame.read(SLOT)
		# Stage the next bank visit in the same profile. Retain all receipts.
		data.player = [288.98, 0.16, 77.2]
		check(SaveGame.write(SLOT, data) == OK, "return to Brooklyn in the same campaign")
		await _escape(true)
	await finish()

func _escape(south: bool) -> void:
	var start := Vector3(288.98, 0.16, 77.2) if south else Vector3(211.6, 0.16, -77.2)
	var bay := Vector3(283.2, 0.12, 80.2) if south else Vector3(217.3, 0.12, -80.2)
	var before := 6100 if south else 4500
	var reward := 2400 if south else 1600
	var id := "bank_south" if south else "bank_north"
	await open_world(2, start, Transform3D(Basis(Vector3.UP, -PI / 2), bay))
	if south:
		check(w.cash == before and not jobs.markers.has("bank_north") and jobs.markers.bank_south.visible and w.job_cooldowns.get("bank_north", 0) > 0,
			"reload retains north payout and cooldown without closing the south branch")
	var car := w.get_node("PlayerCar") as Vehicle
	var original := car.global_position
	var cleared: Array[Vector3] = []
	wanted.evaded.connect(func(): cleared.append(w.focus_position()))
	await tap()
	if not check(jobs.stage == "start_bank" and wanted.stars == 0 and w.player.vehicle == null, "Y opens the offer without an alarm"):
		return
	await tap()
	if not check(jobs.stage == "collect" and wanted.stars == (3 if south else 2) and not wanted.cruisers.is_empty(), "second Y starts the police pursuit at %s" % id):
		return
	if not await walk(jobs.target, 0.6):
		return
	check(car.get_enter_distance(w.player) < INF, "cash bag and car door are simultaneously in reach")
	await tap()
	if not check(jobs.stage == "escape" and w.player.vehicle == null and car.is_in_group(&"vehicles") and w.cash == before,
		"Y collects cash on foot and leaves the car available"):
		return
	if not await board(car):
		return
	check(wanted.stars > 0 and w.cash == before and hud.target_blip() == jobs.target, "chase camera retains the active route; no payout at the curb")
	var route := [Vector3(193, 0, -85.3), Vector3(82, 0, -85.4), Vector3(6, 0, -86), Vector3(2, 0, -101), Vector3(3.2, 0, -144)]
	if south:
		# He shakes them off first, as a player has to: west along the avenue at full speed, round the block, and to
		# the drop from the other side. Straight there at 14 m/s a cruiser that does its job stays in his mirror, and
		# this check only passed as long as all three hung on house walls.
		route = [Vector3(257, 0, 86.3), Vector3(165, 0, 86.3), Vector3(-90, 0, 85.4), Vector3(-164, 0, 85.4), Vector3(-170, 0, 100),
			Vector3(-170, 0, 190), Vector3(-170, 0, 248), Vector3(-152, 0, 254), Vector3(20, 0, 254), Vector3(80, 0, 254), Vector3(86, 0, 238), Vector3(87, 0, 226)]
	var speeds := [12, 31, 8, 6, 14] if not south else [12, 31, 31, 8, 6, 25, 8, 6, 25, 8, 6, 8]
	for i in route.size():
		if not await drive(car, route[i], speeds[i], i == route.size() - 1):
			return
	for frame in 60 * 27:
		if not jobs.is_active():
			break
		await physics_frame
	var saved := SaveGame.read(SLOT)
	check(original.distance_to(car.global_position) > 200 and car.driver == w.player and not car.is_wrecked() and not car.control_override,
		"one intact player-driven sedan, over 200 metres from the bank")
	var receipts := ["bank_north", "bank_south"] if south else ["bank_north"]
	check(not jobs.is_active() and cleared.size() == 1 and wanted.stars == 0 and saved.get("cash") == before + reward
		and saved.get("jobs") == receipts and saved.get("job_runs", {}).get(id) == 1 and saved.story == FLAGS,
		"police evaded and $%d paid once at the drop, story unchanged" % reward)
	if not await exit_car(car):
		return
	check((w.get_node("Story") as StoryMissions).next_mission().get("id") == "M07_Brooklyn" and hud.target_blip() == null,
		"return on foot to the next story offer without a stale job route")
