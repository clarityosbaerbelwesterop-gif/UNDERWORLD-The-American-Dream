extends "res://Tests/tools/side_job_drive.gd"
## T-OW-17. UW_GARAGE_SABOTAGE=repair|stock|duplicate disables repairs, tuning or recovery.
## UW_PLAYTHROUGH_SABOTAGE=1 disables the real interact input.

const SHOP := Vector3(91, 0.16, 207.5)
const MUSCLE := &"special_muscle"
const PICKUP := &"special_pickup"

func _initialize() -> void:
	_run.call_deferred()

func _available(id: StringName) -> bool:
	return jobs.markers.has(id) and jobs.markers[id].visible

func _start(id: String) -> bool:
	if not check(_available(id), "%s offered" % id):
		return false
	if not await walk(SHOP):
		return false
	await tap()
	return check(jobs.active.get("id") == id and hud.target_blip() == jobs.target and hud.timer_label.text != "",
		"%s starts voluntarily at the workshop with GPS and timer" % id)

func _run() -> void:
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").is_empty() or CampaignSlots.inspect(2).state != "empty" or CampaignSlots.inspect(3).state != "empty":
		quit(2)
		return
	check(SaveGame.write(SLOT, {"kind": "world_ny", "cash": 4500, "story": FLAGS}) == OK, "post-M06 campaign")
	await open_world(2, SHOP)
	await _exercise()
	await finish()

func _exercise() -> void:
	check(not _available("garage_02") and not _available(MUSCLE) and w.settle_activity("garage_03", 1, 1250, 0) == ERR_INVALID_DATA,
		"no early special car or out-of-order settlement")
	if not await _start("garage_01"):
		return
	var lost: Vehicle = jobs._garage._car
	lost.apply_hit_damage(4000.0, lost.global_position)
	await frames(3)
	check(not jobs.is_active() and not is_instance_valid(lost) and w.cash == 4500 and w.completed_jobs.is_empty()
		and not _available("garage_01") and hud.target_blip() == null, "van destroyed: no payout, cleanup and retry delay")
	jobs._physics_process(20.1)
	if not await _start("garage_01") or not await _deliver(4950):
		return
	await open_world(2, SHOP)
	check(not _available("garage_01") and w.cash == 4950 and w.settle_activity("garage_01", 2, 450, 0) == ERR_INVALID_DATA,
		"new world keeps van receipt; even a higher run number cannot pay again")
	if not await _start("garage_02"):
		return
	var pickup: Vehicle = jobs._garage._car
	check(jobs.stage == "tools" and pickup.is_wrecked() and not _available("garage_03"), "pickup cannot drive until repaired")
	if not await walk(Vector3(91.75, 0.16, 264)) or not await walk(Vector3(90.1, 0.16, 265), 0.35):
		return
	await tap()
	if not check(jobs.stage == "board" and is_equal_approx(pickup.health / pickup.data.max_health, 0.6)
		and jobs.active.reward == 600, "field patch restores less health and skips the bonus"):
		return
	jobs.time_left = 0.01
	await frames(3)
	check(not jobs.is_active() and w.cash == 4950 and not is_instance_valid(pickup) and not _available("garage_03"),
		"timeout discards pending repair; van receipt remains")
	await open_world(2, SHOP)
	if not await _start("garage_02"):
		return
	pickup = jobs._garage._car
	pickup.take_damage(12.0, null, 3.0)       # somebody scratches it while he fetches the tools
	await frames(330)
	if not check(jobs.stage == "tools" and pickup.health > 0.0 and not CarFire.of(pickup).burnt and CarFire.of(pickup).fuse < 0.0,
		"a scratched customer car does not blow up beside the man who repairs it"):
		return
	if not await walk(jobs.target, 1.55):
		return
	await tap()
	check(jobs.stage == "fix" and w.cash == 4950 and pickup.is_wrecked(), "taking parts alone cannot move or pay")
	if not await walk(Vector3(91.75, 0.16, 264)) or not await walk(Vector3(90.1, 0.16, 265), 0.35):
		return
	await tap()
	if not check(jobs.stage == "board" and pickup.health == pickup.data.max_health and jobs.active.reward == 900, "full repair restores engine and earns a pending bonus"):
		return
	await frames(5)
	check(CarFire.of(pickup) == null and pickup.condition() == VehicleDamage.Stage.SOUND, "repaired: no smoke, no soot")
	if not await _deliver(5850):
		return
	await open_world(2, SHOP)
	if not await _start("garage_03") or not await _deliver(7100, true):
		return
	await open_world(2, SHOP)
	if not await _start("garage_03") or not await _deliver(7100):
		return
	check(_available(MUSCLE) and _available(PICKUP) and w.completed_jobs.size() == 3, "road test opens both bays")
	await open_world(3, SHOP)
	check(not _available(MUSCLE) and not _available(PICKUP) and not _available("garage_01") and w.cash == 0,
		"unrelated profile has no money, offers or keys")
	await open_world(2, SHOP)
	check(_available(MUSCLE) and _available(PICKUP) and not _available("garage_03") and w.cash == 7100,
		"collection still unlocked after re-entry; no second test reward")
	# Return from the far test checkpoint to the workshop. The saved position
	# was loaded after the streamer's synchronous initial ring.
	w.player.global_position = SHOP + Vector3.UP * 0.25
	var streamer := w.get_node("WorldStreamer") as WorldStreamer
	for i in 300:
		await physics_frame
		if streamer.loaded.has(WorldLayout.cell_of(SHOP)) and streamer.pending.is_empty() and w.player.is_on_floor():
			break
	await _collect()

func _deliver(expected: int, block_save := false) -> bool:
	var car: Vehicle = jobs._garage._car
	var id: String = jobs.active.id
	var before := w.cash
	if id == "garage_01" and not await walk(Vector3(91.75, 0.16, 310)):
		return false
	if not await walk(Vector3(90.0, 0.16, car.global_position.z), 0.45) or not await board(car):
		return false
	# Pull into the travel lane before the pickup parked near z=286.
	if id == "garage_01" and not await drive(car, Vector3(85.4, 0, 302), 8.0, false):
		return false
	if id == "garage_02" and not await drive(car, Vector3(86, 0, 250), 8.0, false):
		return false
	for number in jobs.active.get("route", []).size():
		var point := WorldLayout.v3(jobs.active.route[number])
		if not check(jobs.stage == "trial" and jobs.target == point, "road test checkpoint %d in order" % (number + 1)):
			return false
		if not await drive(car, point, 16.0, false):
			return false
	if not check(jobs.stage == "park" and w.cash == before, "assigned driver reached parking phase; no payout yet"):
		return false
	if not await drive(car, jobs.target, 14.0, true) or not await exit_car(car):
		return false
	if not check(jobs.stage == "handover" and not w.completed_jobs.has(id) and SaveGame.read(SLOT).cash == before, "parked undamaged; requires key handover on foot"):
		return false
	if block_save:
		var tmp := SaveGame.path(SLOT) + ".tmp"
		var hash_before := FileAccess.get_sha256(SaveGame.path(SLOT))
		check(DirAccess.make_dir_absolute(tmp) == OK, "block the atomic temporary file at final handover")
		await tap()
		DirAccess.remove_absolute(tmp)
		return check(not jobs.is_active() and w.cash == before and not w.completed_jobs.has(id) and not w.job_runs.has(id)
			and not _available(MUSCLE) and FileAccess.get_sha256(SaveGame.path(SLOT)) == hash_before,
			"failed write leaves old profile, money and keys untouched")
	await tap()
	var saved := SaveGame.read(SLOT)
	return check(not jobs.is_active() and not is_instance_valid(car) and saved.cash == expected and saved.story == FLAGS
		and saved.jobs.has(id) and saved.job_runs.get(id) == 1 and hud.target_blip() == null, "%s pays once, clears loan and retains story" % id)

func _collect() -> void:
	for id in [MUSCLE, PICKUP]:
		if not await walk(jobs.markers[id].global_position):
			return
		await tap()
		var car := get_first_node_in_group(id) as Vehicle
		if not check(car != null and car.is_in_group(&"player_owned") and not jobs.is_active(), "%s collected in ordinary campaign" % id):
			return
		var muscle: bool = id == MUSCLE
		check(car.data.drive == (0 if muscle else 2) and car.data.engine_force > 6500 and car.data.max_health > 1000
			and car.wheels[&"Wheel_FL"].use_as_traction == (not muscle), "distinct power, traction and durability")
		var paint := false
		for mesh: MeshInstance3D in car.model.find_children("*", "MeshInstance3D", true, false):
			for i in mesh.mesh.get_surface_count():
				var finish := mesh.get_surface_override_material(i) as StandardMaterial3D
				if finish != null and finish.clearcoat_enabled and finish.albedo_color != mesh.mesh.surface_get_material(i).albedo_color:
					paint = true
		check(paint, "distinct clear-coated body without recolouring shared traffic material")
		await tap()
		check(get_nodes_in_group(id) == [car], "same bay cannot duplicate a car")
		if not await walk(car.global_position + Vector3.RIGHT * 1.95, 0.45) or not await board(car):
			return
		if not await drive(car, car.global_position + Vector3.FORWARD * 33.0, 10, true) or not await exit_car(car):
			return
		car.apply_hit_damage(5000, car.global_position)
		check(car.is_wrecked(), "destroyed %s after driving" % id)
		# Stage the return visit after proving the car moved under its own power.
		w.player.global_position = jobs.markers[id].global_position + Vector3.UP * 0.2
		await frames(3)
		await tap()
		var replacement := get_first_node_in_group(id) as Vehicle
		check(not is_instance_valid(car) and is_instance_valid(replacement) and not replacement.is_wrecked()
			and get_nodes_in_group(id).size() == 1, "recover one intact %s without cloning" % id)
	var story := w.get_node("Story") as StoryMissions
	check(w.cash == 7100 and SaveGame.read(SLOT).cash == 7100 and story.next_mission().get("id") == "M07_Brooklyn" and story.marker != null,
		"recoveries never pay extra; the M07 marker is still available")
	if story.marker == null:
		return
	# Stage only the long return journey. Approach the red marker on foot and
	# let StoryMissions start normally in this same world, with both loan bays unlocked.
	var at := story.marker.global_position
	w.player.global_position = at + Vector3(0, 0.28, 6)
	w.player.velocity = Vector3.ZERO
	var streamer := w.get_node("WorldStreamer") as WorldStreamer
	for i in 360:
		await physics_frame
		if streamer.loaded.has(WorldLayout.cell_of(at)) and streamer.pending.is_empty() and w.player.is_on_floor():
			break
	if not await walk(at, 2.1):
		return
	for frame in 120:
		if story.manager != null and story.manager.state == MissionManager.State.RUNNING:
			break
		await physics_frame
	check(story.manager != null and story.manager.state == MissionManager.State.RUNNING and story.current.get("id") == "M07_Brooklyn"
		and not jobs.is_active() and jobs.nearby_hint().is_empty() and not jobs.try_interact(w.player)
		and not w.get_node("StreetEncounters").try_interact(w.player) and not w.get_node("StreetEncounters").attempt_spawn(),
		"walked back into M07; no competing street or workshop interaction")
	check(w.save() == OK and SaveGame.read(SLOT).jobs == WorldRoot.GARAGE_STEPS and SaveGame.read(SLOT).cash == 7100,
		"saving from the live story retains the three garage receipts and exact payout")
