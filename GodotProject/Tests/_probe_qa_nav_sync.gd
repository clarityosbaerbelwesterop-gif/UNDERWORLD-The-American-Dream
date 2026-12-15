extends SceneTree
## QA probe (scratch, /tmp): does the NavigationServer map report regions BEFORE it has
## queryable polygons? Replicates test_level.gd load_level() exactly and samples the map
## state every frame, to catch the race window.
const LEVEL := "res://Scenes/Levels/LA_CallowayAve.tscn"
const PROBE := Vector3(-24.0, 0.3, 40.0)

func _initialize() -> void:
	_run()

func _run() -> void:
	print("has map_changed signal: ", NavigationServer3D.has_signal("map_changed"))
	var level: Node = (load(LEVEL) as PackedScene).instantiate()
	var map: RID = root.get_world_3d().navigation_map
	var iter0 := NavigationServer3D.map_get_iteration_id(map)
	root.add_child(level)
	await process_frame
	for i in 3:
		await physics_frame
	var broke_at := -1
	for i in 240:
		var it := NavigationServer3D.map_get_iteration_id(map)
		var regs := NavigationServer3D.map_get_regions(map)
		var cp := NavigationServer3D.map_get_closest_point(map, PROBE)
		var path := NavigationServer3D.map_get_path(map, PROBE, Vector3(24.0, 0.3, -40.0), true)
		print("frame %3d iter=%d regions=%d closest=%s pathpts=%d" % [i, it, regs.size(), str(cp), path.size()])
		if it > iter0 and not regs.is_empty():
			broke_at = i
			print("WAIT-LOOP would break here (iter>iter0 and regions non-empty); closest=%s pathpts=%d" % [str(cp), path.size()])
			break
		await physics_frame
	# after the break: how many extra frames until the map really answers?
	for j in range(0, 120):
		var cp := NavigationServer3D.map_get_closest_point(map, PROBE)
		var path := NavigationServer3D.map_get_path(map, PROBE, Vector3(24.0, 0.3, -40.0), true)
		if cp != Vector3.ZERO or path.size() >= 2:
			print("MAP-ANSWER after %d extra frames: closest=%s pathpts=%d" % [j, str(cp), path.size()])
			print("VERDICT: race_window=%s" % ("YES" if broke_at >= 0 and (broke_at >= 0) else "no"))
			quit(0)
			return
		await physics_frame
	print("VERDICT: map never answered within 120 frames")
	quit(0)
