extends SceneTree
## T-AI-05 - people can walk through the whole city, across the edges of the streamed cells.
##   1. LA and NY: every edge between two neighbouring cells can be crossed on foot, on both pavements
##      and on the open road, in both directions
##   2. from the hospital to the police station and back: one connected walk
## Negative control: UW_NAVSEAM_SABOTAGE=gap (the regions stand 1 m apart, as they did) -> FAIL (1, 2).
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run.call_deferred()

## The way an NPC asks (NPCController.SEARCH_POLYGONS).
func _reaches(map: RID, a: Vector3, b: Vector3) -> bool:
	var q := NavigationPathQueryParameters3D.new()
	q.map = map
	q.start_position = a
	q.target_position = b
	q.path_search_max_polygons = NPCController.SEARCH_POLYGONS
	var res := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(q, res)
	var p := res.path
	return not p.is_empty() and Vector2(p[-1].x - b.x, p[-1].z - b.z).length() < 1.5

func _run() -> void:
	print("[GPTEST] == navigation across the cells (T-AI-05)")
	var gap := OS.is_debug_build() and OS.get_environment("UW_NAVSEAM_SABOTAGE") == "gap"
	for city: String in ["LA", "NY"]:
		WorldLayout.set_city(city)
		var map := NavigationServer3D.map_create()
		NavigationServer3D.map_set_cell_size(map, 0.25)
		NavigationServer3D.map_set_cell_height(map, 0.25)
		NavigationServer3D.map_set_edge_connection_margin(map, ProjectSettings.get_setting("navigation/3d/default_edge_connection_margin", 0.25))
		NavigationServer3D.map_set_use_async_iterations(map, false)
		NavigationServer3D.map_set_active(map, true)
		var regions: Array[RID] = []
		var meshes: Array = []
		for cz in WorldLayout.CELLS:
			for cx in WorldLayout.CELLS:
				var cell := (load("res://Scenes/World/%s/Cell_%d_%d.tscn" % [city, cx, cz]) as PackedScene).instantiate() as Node3D
				for n: NavigationRegion3D in cell.find_children("*", "NavigationRegion3D", true, false):
					var r := NavigationServer3D.region_create()
					NavigationServer3D.region_set_use_async_iterations(r, false)
					NavigationServer3D.region_set_transform(r, Transform3D(Basis.IDENTITY, Vector3(cx, 0, cz) if gap else Vector3.ZERO))
					NavigationServer3D.region_set_navigation_mesh(r, n.navigation_mesh)
					NavigationServer3D.region_set_map(r, map)
					regions.append(r)
					meshes.append(n.navigation_mesh)
				cell.free()
		for i in 4:
			await physics_frame
		var here := RespawnSystem.hospital_pos()
		check(regions.size() == 16 and NavigationServer3D.map_get_closest_point(map, here).distance_to(here) < 1.0 and _reaches(map, here, here + Vector3(0, 0, 9)),
			"%s: sixteen cells on one map, and one can walk on it" % city)
		var tried := 0
		var stuck := PackedStringArray()
		var edge := WorldLayout.CELL_SIZE
		for k in range(1, WorldLayout.CELLS):
			var line := WorldLayout.ORIGIN + k * edge
			for j in WorldLayout.CELLS * 2:
				# two places per block: mid-block and close to its corner
				for f: float in [0.5, 0.2]:
					var at := WorldLayout.ORIGIN + (j + f) * WorldLayout.PITCH
					for pair: Array in [[Vector3(line - 3.0, 0.1, at), Vector3(line + 3.0, 0.1, at)], [Vector3(at, 0.1, line - 3.0), Vector3(at, 0.1, line + 3.0)]]:
						tried += 1
						if not (_reaches(map, pair[0], pair[1]) and _reaches(map, pair[1], pair[0])):
							stuck.append(str(pair[0]))
		check(tried > 90 and stuck.is_empty(), "%s: all %d crossings between the cells can be walked %s" % [city, tried, stuck.slice(0, 5)])
		var a := RespawnSystem.hospital_pos()
		var b := RespawnSystem.police_pos()
		var t := Time.get_ticks_usec()
		var there := _reaches(map, a, b)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		check(there and _reaches(map, b, a), "%s: from the hospital to the police station and back (%.0f m, %.1f ms)" % [city, a.distance_to(b), ms])
		for r in regions:
			NavigationServer3D.free_rid(r)
		NavigationServer3D.free_rid(map)
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)
