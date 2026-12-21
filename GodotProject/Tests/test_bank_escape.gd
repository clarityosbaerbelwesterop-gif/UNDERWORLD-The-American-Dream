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
	await _escape()
	await finish()

func _escape() -> void:
	var start := Vector3(212.6, 0.16, -77.2)
	await open_world(2, start - Vector3.RIGHT, Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(217.3, 0.12, -80.2)))
	var car := w.get_node("PlayerCar") as Vehicle
	var original := car.global_position
	var cleared: Array[Vector3] = []
	wanted.evaded.connect(func(): cleared.append(w.focus_position()))
	await tap()
	if not check(jobs.stage == "start_bank" and wanted.stars == 0 and w.player.vehicle == null, "Y opens the offer without an alarm"):
		return
	await tap()
	if not check(jobs.stage == "collect" and wanted.stars == 2 and not wanted.cruisers.is_empty(), "second Y starts a real two-star pursuit"):
		return
	if not await walk(jobs.target, 0.6):
		return
	check(car.get_enter_distance(w.player) < INF, "cash bag and driver's door are simultaneously in reach")
	await tap()
	if not check(jobs.stage == "escape" and w.player.vehicle == null and car.is_in_group(&"vehicles") and w.cash == 4500,
		"Y collects cash on foot and leaves the car available"):
		return
	if not await board(car):
		return
	check(wanted.stars > 0 and w.cash == 4500 and hud.target_blip() == jobs.target, "chase camera retains the active route; no payout at the curb")
	if not await drive(car, Vector3(193, 0, -85.3), 12, false):
		return
	if not await drive(car, Vector3(82, 0, -85.4), 31, false):
		return
	if not await drive(car, Vector3(6, 0, -86), 8, false):
		return
	if not await drive(car, Vector3(2, 0, -101), 6, false):
		return
	if not await drive(car, Vector3(3.2, 0, -144), 14, true):
		return
	for frame in 60 * 27:
		if not jobs.is_active():
			break
		await physics_frame
	var saved := SaveGame.read(SLOT)
	check(original.distance_to(car.global_position) > 200 and car.driver == w.player and not car.is_wrecked() and not car.control_override,
		"one intact player-driven sedan, over 200 metres from the bank")
	check(not jobs.is_active() and cleared.size() == 1 and wanted.stars == 0 and saved.get("cash") == 6100
		and saved.get("jobs") == ["bank_north"] and saved.get("job_runs", {}).get("bank_north") == 1 and saved.story == FLAGS,
		"police evaded and $1600 paid once at the drop, story unchanged")
	if not await exit_car(car):
		return
	check((w.get_node("Story") as StoryMissions).next_mission().get("id") == "M07_Brooklyn" and hud.target_blip() == null,
		"return on foot to the next story offer without a stale job route")
