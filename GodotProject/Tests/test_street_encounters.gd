extends SceneTree
## T-OW-16: district/time-gated street courier encounter, deterministic placement, expiry,
## streamed-cell cleanup, and atomically persisted reward. Sabotage:
## UW_ENCOUNTER_SABOTAGE=spawn prevents the real spawn path; =reward removes the real payout.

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
	await _finish()

func _finish() -> void:
	if world != null and is_instance_valid(world):
		world.queue_free()
		await frames(4)
	SaveGame.delete(SLOT)
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
