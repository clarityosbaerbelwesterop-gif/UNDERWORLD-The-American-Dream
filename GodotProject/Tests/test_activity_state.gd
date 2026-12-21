extends SceneTree
## T-OW-13: actual job settlement, fresh world reload, interrupted writes and city transfer.
## UW_ACTIVITY_SABOTAGE=duplicate lets an already paid run settle twice.
## =checkpoint drops the optional story data during a normal world save.

class CheckpointSource extends Node:
	var snapshot: Dictionary = {}
	func checkpoint_for_save() -> Dictionary:
		return snapshot

const SLOT := "campaign2_world_la"
const JOB := "SJ_Courier_01"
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

func _new_world() -> WorldRoot:
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	root.add_child(w)
	await frames(4)
	return w

func _unload() -> void:
	# The last hand-off crosses several cells. Let the threaded loader deliver
	# every requested resource to its owner before tearing down this world.
	var streamer := world.get_node("WorldStreamer") as WorldStreamer
	var attached := func(cell: Vector2i): return streamer.loaded.has(cell)
	for i in 600:
		if streamer.pending.is_empty() and streamer.wanted_cells().all(attached):
			break
		await process_frame
	check(streamer.pending.is_empty() and streamer.wanted_cells().all(attached), "all requested cells attached before unload")
	world.queue_free()
	await frames(4)

## Exercise the storage contract separately from the story lane's mission tests.
func _checkpoint_contract() -> void:
	const NY := "campaign2_world_ny"
	world = (load(CampaignSlots.NY_SCENE) as PackedScene).instantiate() as WorldRoot
	world.get_node("Story").free()
	var source := CheckpointSource.new()
	source.name = "Story"
	world.add_child(source)
	root.add_child(world)
	await frames(4)
	check(not world._world_data().has("story_checkpoint"), "empty checkpoint is omitted")
	# JSON decodes numbers as floats, including nested checkpoint fields.
	source.snapshot = {"mission_id": "M08_Production", "progress": {"step": 2.0}}
	var snapshot := world._world_data()
	check(world.save() == OK and SaveGame.read(NY).get("story_checkpoint") == source.snapshot,
		"manual save retains the current NY checkpoint")
	source.snapshot.progress.step = 3.0
	check(snapshot.get("story_checkpoint", {}).get("progress", {}).get("step") == 2, "snapshot owns a deep copy")
	var tmp := SaveGame.path(NY) + ".tmp"
	check(DirAccess.make_dir_absolute(tmp) == OK, "block retry save")
	check(world.save() != OK and SaveGame.read(NY).get("story_checkpoint") == snapshot.get("story_checkpoint"),
		"failed save keeps the previous checkpoint on disk")
	DirAccess.remove_absolute(tmp)
	check(world.settle_activity("SJ_Courier_NY_01", 1, 350, 45) == OK and SaveGame.read(NY).get("story_checkpoint") == source.snapshot,
		"activity commit includes the latest retry snapshot")
	source.snapshot.clear()
	check(world.save() == OK and not SaveGame.read(NY).has("story_checkpoint") and SaveGame.read(NY).jobs.has("SJ_Courier_NY_01"),
		"cleared story snapshot disappears on next save; activity stays")
	await _unload()

func _run() -> void:
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").strip_edges().is_empty():
		push_error("activity state test needs UW_SAVE_DIR")
		quit(2)
		return
	if CampaignSlots.inspect(2).state != "empty":
		quit(2)
		return
	CampaignSlots.active = 2
	check(SaveGame.write(SLOT, {"kind": "world_la", "cash": 400, "story": ["M00_Arrival"]}) == OK,
		"legacy save without activity fields")
	world = await _new_world()
	check(world.save_slot == SLOT and world.cash == 400 and world.job_runs.is_empty(), "legacy campaign loaded")
	var jobs := world.get_node("SideJobs") as SideJobManager
	var job: Dictionary = jobs.jobs.filter(func(j): return j.id == JOB).front()
	var events: Array[int] = []
	world.cash_changed.connect(func(_cash: int, delta: int, _reason: String): events.append(delta))
	jobs.job_completed.connect(func(_j: Dictionary, _cash: int): jobs.complete())
	jobs.start(job)
	world.player.global_position = jobs.target + Vector3.UP * 0.3
	await frames(3)
	check(jobs.stage == "deliver" and not world.completed_jobs.has(JOB), "pickup alone does not pay")
	world.player.global_position = jobs.target + Vector3.UP * 0.3
	await frames(3)
	var saved := SaveGame.read(SLOT)
	check(not jobs.is_active() and events == [600] and saved.cash == 1000 and saved.get("jobs") == [JOB],
		"courier reward and completion written once before any other save, even on a repeated callback")
	check(saved.get("job_runs", {}).get(JOB) == 1 and saved.get("job_cooldowns", {}).get(JOB, 0) > 44,
		"payment counter and cooldown in the same payload")
	check(CampaignSlots.inspect(2).state == "ready" and CampaignSlots.inspect(1).state == "empty", "profile stays readable and isolated")
	await _unload()
	world = await _new_world()
	jobs = world.get_node("SideJobs") as SideJobManager
	jobs.start(job)
	check(world.cash == 1000 and world.completed_jobs.has(JOB) and not jobs.is_active() and not jobs.markers[JOB].visible,
		"fresh world keeps cooldown, completion and cash")
	var before := FileAccess.get_sha256(SaveGame.path(SLOT))
	check(world.settle_activity(JOB, 1, 600, 45) == ERR_ALREADY_EXISTS and world.cash == 1000
		and FileAccess.get_sha256(SaveGame.path(SLOT)) == before, "replaying a saved run cannot pay twice")
	var tmp := SaveGame.path(SLOT) + ".tmp"
	check(DirAccess.make_dir_absolute(tmp) == OK, "simulate a blocked temporary file")
	check(world.settle_activity("SJ_Bounty_01", 1, 1200, 45) != OK and world.cash == 1000
		and not world.job_runs.has("SJ_Bounty_01") and not world.completed_jobs.has("SJ_Bounty_01")
		and FileAccess.get_sha256(SaveGame.path(SLOT)) == before, "write failure retains both live and saved progress")
	DirAccess.remove_absolute(tmp)
	check(world.settle_activity("SJ_Bounty_01", 1, 1200, 45) == OK and world.cash == 2200, "same run can be retried after storage recovery")
	check(CampaignSlots.arrive_in_ny(2, world.cash, ["M05_Wings"]) == OK, "first Brooklyn handoff")
	var arrival := SaveGame.read("campaign2_world_ny")
	var runs: Dictionary = arrival.get("job_runs", {})
	check(arrival.get("jobs") == [JOB, "SJ_Bounty_01"] and runs.size() == 2 and runs.get(JOB) == 1
		and runs.get("SJ_Bounty_01") == 1 and not arrival.has("player"),
		"Brooklyn inherits activity history without LA coordinates")
	for bad in [-1, 0.25, INF, NAN, "1", true, null]:
		check(not CampaignSlots.valid_activity_state({"job_runs": {JOB: bad}}), "reject invalid payout counter %s" % str(bad))
	check(not CampaignSlots.valid_activity_state({"job_cooldowns": {JOB: -0.5}}), "negative saved cooldown rejected")
	await _unload()
	await _checkpoint_contract()
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
