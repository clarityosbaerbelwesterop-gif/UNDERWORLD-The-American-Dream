extends SceneTree
## T-OW-16: district/time-gated street courier encounter, deterministic placement, expiry,
## streamed-cell cleanup, and atomically persisted reward. Sabotage:
## UW_ENCOUNTER_SABOTAGE=spawn prevents the real spawn path; =reward removes the real payout.
## =tools settles at the toolbox instead of after the repair. UW_PLAYTHROUGH_SABOTAGE=1 skips E.

const SLOT := "campaign3_world_la"
const EVENT_ID := "encounter_courier_la_east_hollow"
const HZ := 60.0
var failures := 0
var world: WorldRoot

func check(ok: bool, text: String) -> void:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", text)
	if not ok:
		failures += 1

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func _initialize() -> void:
	_run.call_deferred()

func _tap(at: Vector3) -> void:
	world.player.global_position = at + Vector3.UP * 0.18
	world.player.velocity = Vector3.ZERO
	await frames(3)
	await preload("res://Tests/tools/side_job_pad.gd").tap_y(self)

func _run() -> void:
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").strip_edges().is_empty():
		push_error("street encounter test needs UW_SAVE_DIR")
		quit(2)
		return
	CampaignSlots.active = 3
	SaveGame.delete(SLOT)
	world = (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	root.add_child(world)
	var time := world.get_node("TimeOfDay") as TimeOfDay
	time.set_hour(12.0)
	await frames(180)
	var encounters := world.get_node("StreetEncounters") as StreetEncounterSystem
	var streamer := world.get_node("WorldStreamer") as WorldStreamer
	check(world.save_slot == SLOT and encounters != null and streamer != null, "real LA campaign world owns the encounter system and isolated profile")
	check(encounters.event_matches({"city": "LA", "districts": ["east_hollow"], "start_hour": 17.0, "end_hour": 21.5},
		"LA", "east_hollow", 18.0), "data-driven event matches its configured city, district and evening")
	check(not encounters.event_matches({"city": "LA", "districts": ["east_hollow"], "start_hour": 17.0, "end_hour": 21.5},
		"LA", "downtown", 18.0) and not encounters.event_matches({"city": "LA", "districts": ["east_hollow"], "start_hour": 17.0, "end_hour": 21.5},
		"LA", "east_hollow", 12.0), "other districts and out-of-window hours are ineligible")
	check(encounters.event_matches({"city": "NY", "districts": ["flatbush"], "start_hour": 12.0, "end_hour": 20.0},
		"NY", "flatbush", 15.0), "Brooklyn has a separate data-defined district/time entry")
	var deterministic_a := StreetEncounterSystem.deterministic_index(37, 16017)
	var deterministic_b := StreetEncounterSystem.deterministic_index(37, 16017)
	check(deterministic_a >= 0 and deterministic_a < 37 and deterministic_a == deterministic_b,
		"seeded placement selection is stable and stays inside its candidate cap")
	check(not encounters.attempt_spawn() and not encounters.is_active(), "no event spawns outside its configured time window")
	time.set_hour(18.0)
	var spawned := encounters.attempt_spawn()
	var first_pickup := encounters.pickup_position()
	check(spawned and encounters.is_active() and encounters.event_id() == EVENT_ID,
		"event spawns in the player's configured East Hollow district and current loaded cells")
	if not spawned:
		await _finish()
		return
	check(encounters.pickup_cell() in streamer.loaded and first_pickup.distance_to(world.focus_position()) <= 105.1,
		"spawn is bounded to a loaded cell and the configured maximum sight distance")
	encounters._remaining = 0.01
	await frames(3)
	check(not encounters.is_active() and world.cash == 0 and not world.completed_jobs.has(EVENT_ID)
		and get_nodes_in_group(&"street_encounter_markers").is_empty(), "expiry removes marker and state without paying or completing")
	var second_spawned := encounters.attempt_spawn()
	check(second_spawned and encounters.pickup_position().is_equal_approx(first_pickup),
		"same campaign run and seed recreate the same sidewalk location after expiry")
	if not second_spawned:
		await _finish()
		return
	var cell := encounters.pickup_cell()
	streamer.cell_unloaded.emit(cell)
	await frames(2)
	check(not encounters.is_active() and get_nodes_in_group(&"street_encounter_markers").is_empty(),
		"WorldStreamer cell-unload signal clears the encounter's live marker")
	var third_spawned := encounters.attempt_spawn()
	check(third_spawned and encounters.pickup_position().is_equal_approx(first_pickup), "stream cleanup leaves deterministic retry placement")
	if not third_spawned:
		await _finish()
		return
	var pickup := encounters.pickup_position()
	world.player.global_position = pickup + Vector3(0.0, 0.3, 0.0)
	world.player.velocity = Vector3.ZERO
	await frames(2)
	var used := world.player.try_interact()
	check(used and encounters.is_accepted() and get_nodes_in_group(&"street_encounter_markers").size() == 1,
		"normal player interaction accepts the delivery and moves its marker to the drop-off")
	var hud := world.get_node("WorldHUD") as WorldHUD
	var jobs := world.get_node("SideJobs") as SideJobManager
	check(jobs.is_active() and jobs.target == encounters.dropoff_position() and hud.target_blip() == jobs.target,
		"acceptance takes the single ordinary side-job route")
	if used:
		world.player.global_position = encounters.dropoff_position() + Vector3(0.0, 0.3, 0.0)
		world.player.velocity = Vector3.ZERO
		await frames(4)
	var saved := SaveGame.read(SLOT)
	check(not encounters.is_active() and world.cash == 350 and world.completed_jobs.has(EVENT_ID),
		"reaching the drop-off pays the configured reward and completes the real world activity")
	check(saved.get("cash", -1) == 350 and saved.get("jobs", []).has(EVENT_ID)
		and saved.get("job_runs", {}).get(EVENT_ID, 0) == 1
		and saved.get("job_cooldowns", {}).get(EVENT_ID, 0.0) > 250.0,
		"cash, completion, run count and retry cooldown are present together in the saved profile")
	check(not encounters.attempt_spawn(), "persisted cooldown prevents immediate duplicate event spawn")
	check(not jobs.is_active() and hud.target_blip() == null, "delivery releases the GPS")
	await _breakdown()
	await _finish()

func _breakdown() -> void:
	world.queue_free()
	await frames(5)
	world = (load(CampaignSlots.NY_SCENE) as PackedScene).instantiate() as WorldRoot
	root.add_child(world)
	(world.get_node("TimeOfDay") as TimeOfDay).set_hour(9.0)
	await frames(90)
	var jobs := world.get_node("SideJobs") as SideJobManager
	var hud := world.get_node("WorldHUD") as WorldHUD
	var encounters := world.get_node("StreetEncounters") as StreetEncounterSystem
	var wanted := world.get_node("Wanted") as WantedSystem
	var cam := root.get_camera_3d()
	wanted.set_level(2, "fixture")
	check(not encounters.attempt_spawn(), "police search suppresses offers")
	wanted.clear()
	var offer := encounters.attempt_spawn()
	check(offer and encounters.event_id() == "encounter_breakdown_ny" and is_instance_valid(encounters._car)
		and not jobs.is_active() and hud.target_blip() == null, "morning breakdown uses a real parked vehicle; GPS stays free")
	if not offer:
		return
	var id := encounters.event_id()
	var at := encounters.pickup_position()
	var car := encounters._car
	var condition := car.health
	world.player.global_position = at + Vector3(155 if at.x < -60 else -155, 0.1, 0)
	await frames(2)
	check(not encounters.is_active() and car.health == condition and root.get_camera_3d() == cam
		and world.cash == 0 and not jobs.is_active(), "pass-by removes offer without vehicle, camera or job changes")
	world.player.global_position = Vector3(-77, 0.3, 18)
	await frames(4)
	if not encounters.attempt_spawn():
		check(false, "retry the ignored offer")
		return
	at = encounters.pickup_position()
	car = encounters._car
	car.apply_hit_damage(70, car.global_position)
	await _tap(at)
	check(encounters.is_accepted() and jobs.stage == "errand" and hud.target_blip() == encounters.dropoff_position()
		and world.player.vehicle == null and car.is_in_group(&"vehicles") and car.get_enter_distance(world.player) < INF
		and hud.timer_label.text != "" and car.health < car.data.max_health, "shared Y accepts a timed run for tools beside an enterable car")
	if not encounters.is_accepted():
		return
	await _tap(at + (at - car.global_position).normalized() * 1.7)
	check(jobs.stage == "errand" and world.cash == 0, "no repair before tools")
	await _tap(encounters.dropoff_position())
	check(jobs.stage == "repair" and hud.target_blip() == at and not world.completed_jobs.has(id), "collecting tools changes the route without paying")
	await _tap(at)
	var saved := SaveGame.read(world.save_slot)
	check(car.health == car.data.max_health and saved.get("cash") == 275 and saved.get("jobs") == [id]
		and saved.get("job_runs", {}).get(id) == 1 and not jobs.is_active(), "return, repair and pay once in Brooklyn")
	check(not encounters.attempt_spawn() and hud.target_blip() == null and get_nodes_in_group(&"street_encounter_markers").is_empty()
		and root.get_camera_3d() == cam, "cooldown and complete GPS/marker cleanup; camera unchanged")
	await frames(60)
	check(absf(float(world.job_cooldowns.get(id, 0)) - 239.0) < 0.15, "one cooldown clock advances exactly one second")
	check(SaveGame.read(SLOT).get("cash") == 350 and not SaveGame.exists(CampaignSlots.key(2, CampaignSlots.NY)), "two city files and other profile isolated")

func _finish() -> void:
	if world != null and is_instance_valid(world):
		world.queue_free()
		await frames(4)
	SaveGame.delete(SLOT)
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
