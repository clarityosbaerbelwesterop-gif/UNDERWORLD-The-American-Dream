extends SceneTree
## UW_PED_REPATH_SABOTAGE=burst restores synchronous replanning on a streamed
## map revision. Measure actual NavigationAgent signals, not host-dependent times.

var failures := 0
var refreshed := {}
var record := false

func check(ok: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", msg)
	if not ok:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _path_changed(id: int) -> void:
	if record and not refreshed.has(id):
		refreshed[id] = Engine.get_physics_frames()

func _run() -> void:
	var world := (load(PerfBench.WORLD_SCENE) as PackedScene).instantiate() as WorldRoot
	world.save_slot = ""
	root.add_child(world)
	var stream := world.get_node("WorldStreamer") as WorldStreamer
	var pedestrians := world.get_node("Pedestrians") as PedestrianSystem
	var map := world.get_world_3d().navigation_map
	var expected := 0
	for cell in stream.loaded.values():
		expected += (cell.get_node("NavRegion") as NavigationRegion3D).navigation_mesh.get_polygon_count()
	for i in 2400:
		await physics_frame
		if pedestrians.peds.size() == pedestrians.max_peds and NavigationServer3D.get_process_info(NavigationServer3D.INFO_POLYGON_COUNT) >= expected:
			break
	var previous := NavigationServer3D.map_get_iteration_id(map)
	check(previous > 0 and stream.loaded.size() == 9 and pedestrians.peds.size() == 18, "real LA spawn ring with all 18 pedestrian slots occupied")
	# One real additional cell inside the retention ring; its async merge is the
	# trigger, even though the paths are on the original streets.
	var extra := Vector2i(3, 1)
	stream._attach(extra, load(WorldLayout.cell_path(extra)) as PackedScene)
	# Walkers reach their corners in step, so one revision can fall into the moment when most of them
	# are about to arrive (T-CHAR-02: 1 to 6 of 18 measurable). The same cell then publishes another one.
	var walkers: Array[NPCController] = []
	var published := false
	for attempt in 6:
		for i in 2400:
			await physics_frame
			if NavigationServer3D.map_get_iteration_id(map) != previous:
				published = true
				break
		walkers.clear()
		for npc: NPCController in pedestrians.alive():
			if npc._moving and npc._route_next.is_finite() and npc._flat_dist(npc._move_target) > 1.3:
				walkers.append(npc)
		if walkers.size() >= 7:
			break
		for i in 90:
			await physics_frame
		previous = NavigationServer3D.map_get_iteration_id(map)
		var region := (stream.loaded[extra] as Node).get_node("NavRegion") as NavigationRegion3D
		region.enabled = not region.enabled
	check(stream.loaded.has(extra) and published, "navigation map published a new revision with the extra cell")
	var start := Engine.get_physics_frames()
	var positions := {}
	for npc in walkers:
		positions[npc] = npc.global_position
		npc.agent.path_changed.connect(_path_changed.bind(npc.get_instance_id()))
	record = true
	for i in 6:
		await physics_frame
	record = false
	var batches := [0, 0, 0, 0, 0, 0]
	for tick in refreshed.values():
		batches[tick - start] += 1
	var moving := 0
	var eligible := 0
	var resumed := 0
	for npc in walkers:
		if not is_instance_valid(npc):
			continue
		eligible += 1
		if refreshed.has(npc.get_instance_id()):
			resumed += 1
		if npc.global_position.distance_to(positions[npc]) > 0.02:
			moving += 1
	check(eligible >= 7 and resumed == eligible, "all active sidewalk routes refresh within six ticks (%d/%d)" % [resumed, eligible])
	check(batches.max() <= 3 and batches.max() > 0, "at most three first replans per tick: %s" % str(batches))
	check(moving * 2 >= eligible and moving > 0, "walkers keep moving on their existing routes during refresh (%d)" % moving)
	var runner := pedestrians.alive().back() as NPCController
	if runner != null:
		runner.schedule_sidewalk_refresh(Engine.get_physics_frames(), 5)
		runner.hear_noise(runner.global_position + Vector3.RIGHT, 10.0, world.player, "gunshot")
		await physics_frame
	check(is_instance_valid(runner) and runner.get_state() == "flee" and (runner.is_cowering or runner._route_next.is_finite()),
		"a gunshot bypasses sidewalk scheduling on the very next tick")
	world.queue_free()
	await process_frame
	await process_frame
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
