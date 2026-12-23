extends SceneTree
## UW_OCCLUSION_SABOTAGE=missing drops all blockers, =oversize protrudes beyond the walls.
var failures := 0

func check(ok: bool, message: String) -> void:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", message)
	if not ok:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for city in ["LA", "NY"]:
		WorldLayout.set_city(city)
		var old := root.use_occlusion_culling
		var streamer := WorldStreamer.new()
		streamer.cars_per_cell = 0
		root.add_child(streamer)
		check(root.use_occlusion_culling, city + " viewport culling enabled")
		var seen := {}
		var covered := 0
		var total := 0
		var walk_in: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string(InteriorSystem.DATA)) as Dictionary).types
		var fitted := true
		var shared := true
		var skipped := true
		for z in WorldLayout.CELLS:
			for x in WorldLayout.CELLS:
				var c := Vector2i(x, z)
				streamer._attach(c, load(WorldLayout.cell_path(c)) as PackedScene)
				var cell: Node3D = streamer.loaded[c]
				streamer.occlusion.prepare(cell) # repeat must not duplicate blockers
				for b in cell.get_node("Buildings").get_children():
					var id := b.scene_file_path.get_file().get_basename()
					if walk_in.has(id):          # T-OW-19: one looks and walks into these, they must never hide the street
						skipped = skipped and b.find_children("*", "OccluderInstance3D", true, false).is_empty()
						continue
					total += 1
					var blocks := b.find_children("*", "OccluderInstance3D", true, false)
					if id in ["SM_LA_Bldg_GasStation", "SM_LA_Bldg_GarageM01", "SM_LA_Bldg_Hangar"]:
						skipped = skipped and blocks.is_empty()
					if blocks.is_empty():
						continue
					var blocker := blocks[0] as OccluderInstance3D
					var box := blocker.occluder as BoxOccluder3D
					if box == null or blocks.size() != 1:
						fitted = false
						continue
					var local := AABB(blocker.position - box.size * 0.5, box.size)
					var mesh := b.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
					var bounds: AABB = (b.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
					fitted = fitted and bounds.encloses(local) and local.position.y >= 0.2 and box.size.y > 3.5
					shared = shared and seen.get(id, box) == box
					seen[id] = box
					covered += 1
		check(covered > 0 and covered >= total * 0.55, "%s: %d/%d closed shells occlude" % [city, covered, total])
		check(fitted and covered > 0, city + " one inset box per covered shell")
		check(shared and seen.size() < covered, city + " resource reused across cells")
		check(skipped, city + " no occlusion over forecourts or vehicle entrances")
		streamer.free()
		check(root.use_occlusion_culling == old, city + " previous viewport setting restored on unload")
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
