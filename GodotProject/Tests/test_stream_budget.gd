extends SceneTree
## Real LA cell transitions. UW_STREAM_SABOTAGE=burst performs every step at once.
## UW_STREAM_SABOTAGE=resume omits the saved position at startup.
## UW_STREAM_SABOTAGE=park_burst builds a cell's cars synchronously instead of queuing them.
## UW_STREAM_SABOTAGE=park_far continues building cars outside the active ring.
## Check units of work per frame instead of timings that depend on the host.

var failures := 0
var stream: WorldStreamer
var world: WorldRoot
var changes := 0
var max_changes := 0
var stages := 0
var car_spawns := 0
var max_car_spawns := 0
var _last_spawn_frame := -1
var _frame_spawns := 0
var atomic := true
var unloaded := 0

func check(ok: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", msg)
	if not ok:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _published(cell: Vector2i, n: Node3D) -> void:
	changes += 1
	var nav := n.get_node("NavRegion") as NavigationRegion3D
	var count := mini(stream.cars_per_cell, n.get_node("Parked").get_child_count())
	atomic = atomic and stream.loaded.get(cell) == n and not stream.pending.has(cell) \
		and nav.is_inside_tree() and nav.navigation_mesh != null and nav.navigation_mesh.get_polygon_count() > 0 \
		and stream.parked[cell].is_empty() and stream._park_queue.get(cell, []).size() == count \
		and n.find_child("UCX_Detail", true, false) != null \
		and n.find_child("WallOccluder", true, false) != null

func _parked_spawned(cell: Vector2i, car: Vehicle) -> void:
	car_spawns += 1
	changes += 1
	var frame := Engine.get_process_frames()
	_frame_spawns = _frame_spawns + 1 if frame == _last_spawn_frame else 1
	_last_spawn_frame = frame
	max_car_spawns = maxi(max_car_spawns, _frame_spawns)
	atomic = atomic and stream.loaded.has(cell) and car.get_meta(&"uw_cell") == cell \
		and car.is_inside_tree() and car.collision_shape != null and car.wheels.size() == 4 \
		and stream.parked[cell].has(car) and stream.last_parked_spawn_count == _frame_spawns

func _spots(cell: Vector2i) -> int:
	return mini(stream.cars_per_cell, stream.loaded[cell].get_node("Parked").get_child_count())

func _filled(cell: Vector2i) -> bool:
	if not stream.loaded.has(cell) or stream._park_queue.has(cell) or stream.parked[cell].size() != _spots(cell):
		return false
	var markers := stream.loaded[cell].get_node("Parked") as Node3D
	for i in _spots(cell):
		var car: Vehicle = stream.parked[cell][i]
		if not is_instance_valid(car) or car.data.id != markers.get_child(i).get_meta(&"uw_car") or car.collision_shape == null:
			return false
	return true

func _unloaded(_cell: Vector2i) -> void:
	changes += 1
	unloaded += 1

func _step() -> void:
	await process_frame
	if stream.last_prepare_us > 0:
		stages += 1
		changes += 1
		atomic = atomic and stream.pending.size() == 1 and stream._staged != null and not stream._staged.is_inside_tree() \
			and not stream.loaded.has(stream.pending.keys()[0]) and not stream.parked.has(stream.pending.keys()[0])
	max_changes = maxi(max_changes, changes)
	changes = 0

func _settle() -> void:
	for i in 480:
		await _step()
		if stream._settled and stream.pending.is_empty():
			break
	check(stream._settled and stream.pending.is_empty() and stream.wanted_cells().all(_filled),
		"all requested cells arrive; no work left in flight at %s" % stream._center)

func _resume(scene: String, profile: int, kind: String, pos: Vector3) -> void:
	CampaignSlots.active = profile
	var slot := CampaignSlots.key(profile, kind)
	var data := {"kind": kind, "player": SaveGame.vec3_to_json(pos), "cash": 117,
		"weapons": {"current": "WPN_Revolver_01", "owned": {"WPN_Revolver_01": {"ammo": 3, "reserve": 17}}}}
	check(SaveGame.write(slot, data) == OK, "%s scratch profile %d saved" % [kind, profile])
	var w := (load(scene) as PackedScene).instantiate() as WorldRoot
	var st := w.get_node("WorldStreamer") as WorldStreamer
	stream = st
	check(st.cars_per_cell == 6, "%s production parking budget stays at six cars per cell" % kind)
	var initial: Array[Vector2i] = []
	st.cell_loaded.connect(func(c, _n): initial.append(c))
	st.parked_car_spawned.connect(_parked_spawned)
	root.add_child(w)
	# Observe the first synchronous state, before a single step of streaming or interpolation.
	var spawn := pos + Vector3.UP * 0.3
	var wanted := st._ring(WorldLayout.cell_of(spawn))
	var missing := wanted.filter(func(c): return not initial.has(c))
	var extra := initial.filter(func(c): return not wanted.has(c))
	check(w.profile == profile and w.save_slot == slot and w.player.global_position.is_equal_approx(spawn)
		and w.cash == 117, "%s restores the selected profile at %s" % [kind, w.player.global_position])
	check(wanted.size() == 6 and missing.is_empty() and extra.is_empty() and initial.size() == wanted.size()
		and st.loaded.size() == wanted.size() and st.pending.is_empty() and st.parked.size() == wanted.size(),
		"%s spawn ring: %d cells at %s, missing %s, extra %s" % [kind, initial.size(), WorldLayout.cell_of(spawn), missing, extra])
	var rig := w.player.camera_rig
	var pivot := spawn + Vector3.UP * rig.pivot_height
	check(rig.global_position.is_equal_approx(pivot) and rig._pivot.is_equal_approx(pivot),
		"%s camera starts at the saved street, pivot %s" % [kind, rig.global_position])
	var inv := w._weapons_save()
	check(inv.get("current") == "WPN_Revolver_01" and inv.owned[inv.current].ammo == 3 and inv.owned[inv.current].reserve == 17,
		"%s weapon controller restores saved rounds after assembly" % kind)
	await process_frame
	await process_frame
	check(not st._settled and st.parking_backlog() > 0 and st.last_parked_spawn_count == 1
		and st.pending.is_empty() and initial.size() == wanted.size() and not st.parked.get(WorldLayout.cell_of(spawn), []).is_empty(),
		"%s stages parked cars after cells, at most one per process frame" % kind)
	await _settle()
	check(st._park_queue.is_empty() and initial.size() == wanted.size() and wanted.all(_filled),
		"%s completes every parked spawn without corrective cell loads" % kind)
	w.free()
	await process_frame

func _run() -> void:
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").strip_edges().is_empty() \
		or CampaignSlots.inspect(3).state != "empty" or CampaignSlots.inspect(2).state != "empty":
		push_error("Streaming test requires empty scratch profiles")
		quit(2)
		return
	world = (load(PerfBench.WORLD_SCENE) as PackedScene).instantiate() as WorldRoot
	world.save_slot = ""
	stream = world.get_node("WorldStreamer")
	check(stream.cars_per_cell == 6, "production parking budget stays at six cars per cell")
	stream.cell_loaded.connect(_published)
	stream.cell_unloaded.connect(_unloaded)
	stream.parked_car_spawned.connect(_parked_spawned)
	root.add_child(world)
	world.player.set_physics_process(false)
	var old := world.player.global_position
	var expected := 0
	for c in stream.loaded:
		expected += _spots(c)
	check(stream.loaded.size() == 9 and stream.parked.size() == 9 and stream.parked.values().all(func(list): return list.is_empty())
		and expected == 48 and stream.parking_backlog() == expected,
		"full spawn ring publishes synchronously; parking is queued (%d cars)" % stream.parking_backlog())
	changes = 0
	# Contract the radius without unloading any cell. Only six centre spots are
	# needed now, and the other eight cells must keep their exact remaining work.
	stream.load_radius = 0
	var centre := WorldLayout.cell_of(old)
	await _settle()
	check(_filled(centre) and car_spawns == _spots(centre) and stream.parking_backlog() == expected - car_spawns,
		"only the centre is populated, %d retained spots deferred" % stream.parking_backlog())
	var held_count := car_spawns
	for i in 4:
		await _step()
	check(stream._settled and car_spawns == held_count, "deferred parking leaves the current street idle")
	stream.load_radius = 1
	await _settle()
	check(stream._settled and stream._park_queue.is_empty() and stream.loaded.keys().all(_filled) and car_spawns == expected,
		"spawn parking completes one car per process frame (%d spawned, peak %d/frame)" % [car_spawns, max_car_spawns])
	check(max_car_spawns == 1,
		"parked vehicle construction is bounded to one per process frame (observed %d)" % max_car_spawns)
	if stream.parked.get(Vector2i(0, 3), []).is_empty():
		check(false, "no parked car available for ownership test")
		world.free()
		quit(1)
		return
	var keep: Vehicle = stream.parked[Vector2i(0, 3)][0]
	keep.add_to_group(&"player_owned")
	world.player.global_position = WorldLayout.cell_center(Vector2i(3, 0))
	await _settle()
	check(stages >= 4 and unloaded >= 4 and max_changes == 1, "at most one new cell phase or unload per process frame (peak %d, staged %d, unloaded %d)" % [max_changes, stages, unloaded])
	check(is_instance_valid(keep) and keep.is_inside_tree() and not keep.has_meta(&"uw_cell"), "owned vehicle survives staggered unload")
	stream.load_radius = 3
	stream.unload_radius = 3
	await _settle()
	check(atomic and stream.loaded.size() == 16 and stream.parked.size() == 16
		and stream.loaded.keys().all(_filled) and max_car_spawns == 1 and max_changes == 1,
		"all 16 cells have navigation, precise hulls, occlusion and their full fleet, one operation per frame")
	stream.load_radius = 1
	stream.unload_radius = 1
	await _settle()
	check(stream.loaded.size() == 4, "radius contraction drains distant cells without moving the player")
	var lamps_ok := stream.streetlights.keys() == stream.loaded.keys() and stream._wet_cells.keys() == stream.loaded.keys()
	for cell in stream.loaded:
		var props: Node3D = stream.loaded[cell].get_node("Props")
		var lamps := props.get_children().filter(func(n): return n.scene_file_path.contains("Streetlight"))
		lamps_ok = lamps_ok and lamps == stream.streetlights[cell]
	check(lamps_ok, "lamp order and weather bindings match the remaining cells after unloading")
	world.player.global_position = old
	for i in 300:
		await _step()
		if stream._staged != null:
			break
	var discarded := stream._staged
	world.player.global_position = WorldLayout.cell_center(Vector2i(3, 0))
	await _settle()
	check(not is_instance_valid(discarded) and stream.loaded.size() == 4, "turning around drops an obsolete off-tree cell")
	stream.load_radius = 2
	for i in 300:
		await _step()
		if stream._staged != null:
			break
	var prepared := stream._staged
	var held := is_instance_valid(prepared)
	world.free()
	await process_frame
	check(held and not is_instance_valid(prepared), "returning to the menu frees off-tree preparation")
	await _resume(CampaignSlots.LA_SCENE, 3, CampaignSlots.LA, Vector3(-75.81, 0.0, -169.53))
	await _resume(CampaignSlots.NY_SCENE, 2, CampaignSlots.NY, Vector3(76.17, 0.16, 182.86))
	CampaignSlots.active = 1
	WorldLayout.set_city("LA")
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
