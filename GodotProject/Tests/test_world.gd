extends SceneTree
## T-OW-01 - open-world LA, part 1: generated layout, cell streaming, traffic, pedestrians, menus.
## Negative controls (manual, see Docs/Reports/BERICHT_T-OW-01.md):
##   UW_WORLD_SABOTAGE=stream   -> the streamer stops loading           -> FAIL (cells)
##   UW_WORLD_SABOTAGE=fleet    -> base scene released between spawns    -> FAIL (car cache)
##   UW_WORLD_SABOTAGE=stack    -> a kerb car is put onto one that already stands there -> FAIL (left car)
##   UW_TRAFFIC_SABOTAGE=lights -> cars ignore red signals              -> FAIL (red-light stops)
##   UW_PEDS_SABOTAGE=1         -> no pedestrians spawn                 -> FAIL (pedestrians)
##   UW_PEDS_SABOTAGE=cold      -> pedestrian assets load during movement instead of world setup
const HZ := 60.0
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func seconds(s: float) -> void:
	for i in int(s * HZ):
		await physics_frame

func _initialize() -> void:
	_run()

func _teleport(w: WorldRoot, p: Vector3) -> void:
	w.player.global_position = p + Vector3(0, 0.3, 0)
	w.player.velocity = Vector3.ZERO

func _run() -> void:
	print("[GPTEST] == open world LA (T-OW-01) part 1")
	# --- A. layout data ------------------------------------------------------------------
	var d := WorldLayout.data()
	var blds: Array = d.get("buildings", [])
	check(blds.size() >= 400, "layout: %d buildings placed (>= 400)" % blds.size())
	var outside := 0
	var zones := {}
	for b in blds:
		var br := WorldLayout.block_rect(int(b["block"][0]), int(b["block"][1])).grow(0.6)
		var r := Rect2(float(b["rect"][0]), float(b["rect"][1]), float(b["rect"][2]), float(b["rect"][3]))
		if not br.encloses(r):
			outside += 1
		zones[b["zone"]] = int(zones.get(b["zone"], 0)) + 1
	check(outside == 0, "no building reaches into a road or sidewalk (%d outside their block)" % outside)
	check(zones.size() == 4, "all four districts are built: %s" % str(zones))
	check((d.get("side_jobs", []) as Array).size() >= 3 and (d.get("parking", []) as Array).size() >= 60,
		"side jobs (%d) and kerb parking (%d) recorded" % [(d.get("side_jobs", []) as Array).size(), (d.get("parking", []) as Array).size()])
	var kerb: Array = d.get("parking", [])
	var stacked := PackedStringArray()
	for i in kerb.size():
		for j in i:
			var a := Vector2(kerb[i]["pos"][0], kerb[i]["pos"][2])
			var b := Vector2(kerb[j]["pos"][0], kerb[j]["pos"][2])
			if a.distance_to(b) < 6.5:
				stacked.append("%s / %s" % [a, b])
	check(stacked.is_empty(), "no two kerb cars are placed inside each other (%d pairs%s)" % [stacked.size(), "" if stacked.is_empty() else ": " + ", ".join(stacked)])
	check(WorldLayout.signal_green(1.0, true) and not WorldLayout.signal_green(1.0, false) and WorldLayout.signal_green(16.0, false),
		"four-way signal: N-S green first, E-W green after amber")
	for direction in WorldLayout.DIRS:
		var turn := Vector2i(-direction.y, direction.x)
		check(TrafficSystem.reached_turn(WorldLayout.LANE_OFFSET, direction, turn)
			and not TrafficSystem.reached_turn(WorldLayout.LANE_OFFSET, direction, direction)
			and not TrafficSystem.reached_turn(WorldLayout.INTERSECTION_HALF, direction, turn),
			"right turn hands over at the outgoing lane, clear of the red stop line (%s)" % direction)
	# --- B. boot + streaming ---------------------------------------------------------------
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	# _initialize can run before the viewport has entered the tree. Wait for child
	# _ready methods, still before the first physics tick can spawn a pedestrian.
	if not w.is_node_ready():
		await w.ready
	var ps := w.get_node("Pedestrians") as PedestrianSystem
	check(ps.peds.is_empty() and ResourceLoader.has_cached(PedestrianSystem.SCENE)
		and ResourceLoader.has_cached(CharacterVisual.SHARED_LIBRARY), "civilian and shared clips ready before the first pedestrian")
	var ready_models := true
	for id: String in PedLooks.new().bodies:
		ready_models = ready_models and ResourceLoader.has_cached("res://Assets/Characters/%s/%s.glb" % [id, id])
	check(ready_models, "all weighted body choices loaded before the first spawn")
	await seconds(4.0)
	var st := w.get_node("WorldStreamer") as WorldStreamer
	var cached: WeakRef = weakref(st._car_scene) if st._car_scene != null else null
	var taxi := st.make_car("VH_Taxi_NY_01", Transform3D.IDENTITY)
	var police := st.make_car("VH_Police_01", Transform3D.IDENTITY)
	check(taxi != null and police != null and taxi.data != police.data and taxi.data.id == "VH_Taxi_NY_01"
		and police.data.id == "VH_Police_01" and taxi.data.model_scene != police.data.model_scene,
		"shared vehicle scene still creates independent taxi and cruiser bodies")
	if taxi != null:
		taxi.free()
	if police != null:
		police.free()
	var spawn_cell := WorldLayout.cell_of(w.player.global_position)
	check(st.loaded.size() >= 9 and st.loaded.has(spawn_cell), "spawn: %d cells streamed in around cell %s" % [st.loaded.size(), str(spawn_cell)])
	check(w.player.global_position.y > -0.3 and w.player.global_position.y < 1.5 and w.player.is_on_floor(),
		"player stands on the street at spawn (y %.2f)" % w.player.global_position.y)
	# T-OW-23: the player took a kerb car of cell 0,3 and left it right there; the cell goes and comes back
	var left: Vehicle = (st.parked.get(Vector2i(0, 3), []) as Array).front()
	left.add_to_group(&"player_owned")
	_teleport(w, WorldLayout.cell_center(Vector2i(3, 0)) + Vector3(0, 0, 0))
	await seconds(6.0)
	check(st.loaded.has(Vector2i(3, 0)) and not st.loaded.has(Vector2i(0, 3)),
		"moving 500 m north-east streams cell 3,0 in and cell 0,3 out (loaded %s)" % str(st.loaded.keys()))
	check(st.pending.is_empty(), "no threaded load left pending")
	check(cached != null and cached.get_ref() != null and cached.get_ref() == st._car_scene
		and ResourceLoader.has_cached(WorldStreamer.CAR_SCENE), "car scene survives spawns and cell changes")
	check(w.player.global_position.y > -0.5, "player did not fall through the world while streaming (y %.2f)" % w.player.global_position.y)
	# --- C. traffic -----------------------------------------------------------------------------
	_teleport(w, WorldLayout.v3(d["anchors"]["spawn"]))
	await seconds(6.0)
	var there := get_nodes_in_group(&"parked_cars").filter(func(c): return c.global_position.distance_to(left.global_position) < 5.0)
	check(st.loaded.has(Vector2i(0, 3)) and there == [left], "a car left on its kerb gets no second one on top when the cell comes back (%d there)" % there.size())
	var tr := w.get_node("Traffic") as TrafficSystem
	var speeds := []
	var lateral := []
	var peak := 0
	for i in 40:
		await seconds(1.0)
		peak = maxi(peak, tr.drivers.size())
		for dd in tr.drivers:
			if not is_instance_valid(dd["car"]):
				continue
			var car: Vehicle = dd["car"]
			speeds.append(car.forward_speed)
			var a: Vector2i = dd["a"]
			var b: Vector2i = dd["b"]
			var pa := WorldLayout.lane_point(a, b, 0.0)
			var pb := WorldLayout.lane_point(a, b, 1.0)
			var seg := pb - pa
			var t := (car.global_position - pa).dot(seg) / seg.length_squared()
			if t > 0.25 and t < 0.75 and car.forward_speed > 2.0:
				var closest := pa + seg * t
				lateral.append(Vector2(car.global_position.x - closest.x, car.global_position.z - closest.z).length())
	speeds.sort()
	lateral.sort()
	var med_speed: float = speeds[speeds.size() / 2] if not speeds.is_empty() else 0.0
	var med_lat: float = lateral[lateral.size() / 2] if not lateral.is_empty() else 99.0
	check(peak >= 5, "traffic: up to %d cars driving around the player (>= 5)" % peak)
	check(med_speed > 3.0, "traffic moves (median %.1f m/s)" % med_speed)
	var p90: float = lateral[int(lateral.size() * 0.9)] if not lateral.is_empty() else 99.0
	check(med_lat < 1.2 and p90 < 2.5, "cars keep their lane mid-block (median %.2f m, p90 %.2f m off the lane centre, %d samples)" % [med_lat, p90, lateral.size()])
	check(tr.red_light_stops >= 1, "cars stop at red signals (%d stops)" % tr.red_light_stops)
	# T-OW-10: a car freed from outside must leave the list; before the fix the typed assignment
	# aborted TrafficSystem._physics_process every frame and traffic stopped for good
	var victim: Node = null
	for dd in tr.drivers:
		if is_instance_valid(dd["car"]):
			victim = dd["car"]
			break
	var freed := victim != null           # a freed Object compares equal to null afterwards: keep a flag
	if freed:
		victim.free()
	var spawns0 := tr.drivers.size()
	await seconds(3.0)
	var stale := tr.drivers.filter(func(dd): return not is_instance_valid(dd["car"])).size()
	check(freed and stale == 0 and tr.drivers.size() >= 1,
		"a car freed from outside leaves the traffic list and traffic keeps running (%d stale, %d -> %d cars)" % [stale, spawns0, tr.drivers.size()])
	# --- D. pedestrians -------------------------------------------------------------------------
	check(ps.alive().size() >= 8, "pedestrians: %d walking near the player (>= 8)" % ps.alive().size())
	var before := {}
	for n in ps.alive():
		before[n] = (n as Node3D).global_position
	await seconds(8.0)
	var moved := 0
	for n in before:
		if is_instance_valid(n) and (n as Node3D).global_position.distance_to(before[n]) > 2.0:
			moved += 1
	check(before.size() > 0 and moved * 2 >= before.size(), "pedestrians walk their sidewalk loops (%d/%d moved > 2 m in 8 s)" % [moved, before.size()])
	var near: NPCController = null
	for n in ps.alive():
		near = n
		break
	if near != null:
		_teleport(w, near.global_position + Vector3(3, 0, 0))
		await seconds(0.5)
		AIPerception.emit_noise(self, w.player.global_position, 40.0, w.player, "gunshot")
		await seconds(1.0)
		check(is_instance_valid(near) and near.get_state() == "flee", "a pedestrian next to a gunshot flees (state %s)" % (near.get_state() if is_instance_valid(near) else "freed"))
	# --- E. menus --------------------------------------------------------------------------------
	var pm := w.get_node("PauseMenu") as PauseMenu
	pm.toggle()
	check(paused and pm.panel.visible, "pause menu pauses the game")
	pm.toggle()
	check(not paused, "resume unpauses")
	var mm := (load("res://Scenes/UI/MainMenu.tscn") as PackedScene).instantiate()
	root.add_child(mm)
	await process_frame
	var labels := mm.find_children("*", "Button", true, false).map(func(b): return (b as Button).text)
	check(labels.has("Story") and not labels.any(func(t): return String(t).to_lower().contains("free roam")),
		"Story opens the shared world, with no separate free-roam mode")
	check(mm.items_box.get_child_count() == 5 and not mm.items_box.has_node("FreeRoam"),
		"only Story, Dead Drop, settings, credits and quit are top-level actions")
	mm.queue_free()
	# --- cleanup ---------------------------------------------------------------------------------
	w.queue_free()
	await seconds(0.5)
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)
