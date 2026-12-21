extends SceneTree
## T-QA-04 - collision is the picture, in both directions, over the whole open world (LA, 16 cells).
## For every cell: every drawn opaque mesh gets a temporary trimesh on a probe layer (20); from a
## grid of reachable points (ground found below, not inside a solid) horizontal rays at knee and
## chest height go out in 8 directions and the first DRAWN face is compared with the first SOLID
## (World layer 1, the colliders the game really uses):
##   drawn, not solid  -> a body or a round passes a wall / prop the player sees ("walk-through")
##   solid, not drawn  -> an invisible wall (a solid behind a see-through face - fence, glass, leaf
##                        card - is counted apart as "see-through solid": it blocks bodies by design)
## Counts are attributed to the placed kit piece and gated against Tests/Data/world_collision_
## baseline.json: they may only go down. UW_COLLISION_WRITE_BASELINE=1 rewrites the baseline.
## Negative control (manual): UW_COLLISION_SABOTAGE=1 strips the UCX colliders of one kit piece
## (SM_LA_TrashCan) before the sweep -> its walk-through count rises above the baseline -> FAIL.
const PROBE_LAYER := 1 << 19       ## opaque drawn faces
const SEE_LAYER := 1 << 20         ## see-through drawn faces (chain-link, glass, leaf cards)
const GRID := 4.0
const RAY := 5.0
const TOL := 0.35
const HEIGHTS := [0.5, 1.4]
const BASELINE := "res://Tests/Data/world_collision_baseline.json"
## another CPU may round a ray at the 0.35 m edge the other way: allow 0.5 % + 2 rays of noise
static func _cap(n: int) -> int:
	return n + 2 + int(n * 0.005)
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run()

func _owner_of(n: Node, cell: Node) -> String:
	var w := n
	while w != null and w.get_parent() != cell and w.get_parent() != null:
		if w.scene_file_path.ends_with(".glb"):
			return w.scene_file_path.get_file().get_basename()
		w = w.get_parent()
	if w != null and w.scene_file_path.ends_with(".glb"):
		return w.scene_file_path.get_file().get_basename()
	return String(w.name) if w != null else "?"

func _is_ground(c: Object) -> bool:
	return c is Node and (String((c as Node).name) == "Ground" or String((c as Node).get_path()).to_lower().contains("terrain"))

func _opaque(mi: MeshInstance3D) -> bool:
	for i in mi.mesh.get_surface_count():
		var m := mi.get_active_material(i)
		if m is BaseMaterial3D and (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			return false    # glass, leaves: seen through, judged elsewhere
	return true

func _run() -> void:
	print("[GPTEST] == World collision audit (T-QA-04)")
	var sabotage := OS.is_debug_build() and OS.get_environment("UW_COLLISION_SABOTAGE") == "1"
	var totals := {"walk": 0, "invisible": 0, "see_through": 0, "rays": 0, "points": 0}
	# A world with missing GLB imports used to pass with zero violations.
	var buildings := 0
	var populated_cells := 0
	var where := {}
	var by_piece := {}
	var t0 := Time.get_ticks_msec()
	for cz in 4:
		for cx in 4:
			var path := "res://Scenes/World/LA/Cell_%d_%d.tscn" % [cx, cz]
			if not ResourceLoader.exists(path):
				continue
			var cell := (load(path) as PackedScene).instantiate() as Node3D
			var facades := cell.get_node("Buildings").get_child_count()
			buildings += facades
			if facades > 0 and cell.get_node("Props").get_child_count() > 0 and cell.has_node("Streets/MM_intersection") and cell.has_node("Streets/MM_crosswalk"):
				populated_cells += 1
			root.add_child(cell)
			await physics_frame
			if sabotage:
				for b in cell.find_children("UCX_*", "StaticBody3D", true, false):
					if _owner_of(b, cell) == "SM_LA_TrashCan":
						b.free()
			# probe trimesh for every drawn opaque mesh, tagged with its kit piece
			var probe_owner := {}
			for mi in cell.find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				if m.mesh == null or String(m.name).begins_with("UCX") or not m.is_visible_in_tree():
					continue
				if m.visibility_range_begin > 0.0:
					continue    # LOD1+ (uw_lod_post_import): not what a player at street level sees
				var shape := m.mesh.create_trimesh_shape()
				if shape == null:
					continue
				var body := StaticBody3D.new()
				body.collision_layer = PROBE_LAYER if _opaque(m) else SEE_LAYER
				body.collision_mask = 0
				var cs := CollisionShape3D.new()
				cs.shape = shape
				body.add_child(cs)
				m.add_child(body)
				probe_owner[body.get_rid()] = _owner_of(m, cell)
			await physics_frame
			await physics_frame
			var space := cell.get_world_3d().direct_space_state
			var q := PhysicsRayQueryParameters3D.new()
			q.hit_back_faces = true
			var pq := PhysicsPointQueryParameters3D.new()
			pq.collision_mask = 1
			var c0 := Vector3(WorldLayout.ORIGIN + cx * WorldLayout.CELL_SIZE, 0, WorldLayout.ORIGIN + cz * WorldLayout.CELL_SIZE)
			var walk := 0
			var invis := 0
			var x := c0.x + GRID * 0.5
			while x < c0.x + 168.0:
				var z := c0.z + GRID * 0.5
				while z < c0.z + 168.0:
					q.collision_mask = 1
					q.from = Vector3(x, 60.0, z)
					q.to = Vector3(x, -30.0, z)
					var g := space.intersect_ray(q)
					# only street level: the first hit from above must be the cell's ground / kerbs or
					# terrain, not a roof (players do not walk on roofs; their parapets are no finding)
					if not g.is_empty() and _is_ground(g["collider"]):
						var gy: float = (g["position"] as Vector3).y
						pq.position = Vector3(x, gy + 1.0, z)
						if space.intersect_point(pq, 1).is_empty():
							totals["points"] += 1
							for h in HEIGHTS:
								var from := Vector3(x, gy + h, z)
								for k in 8:
									var dir := Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0))
									q.from = from
									q.to = from + dir * RAY
									q.collision_mask = 1
									var rs := space.intersect_ray(q)
									q.collision_mask = PROBE_LAYER
									var rv := space.intersect_ray(q)
									totals["rays"] += 1
									var ds: float = from.distance_to(rs["position"]) if not rs.is_empty() else INF
									var dv: float = from.distance_to(rv["position"]) if not rv.is_empty() else INF
									if dv < RAY and ds > dv + TOL:
										walk += 1
										var o: String = probe_owner.get(rv["rid"], "?")
										by_piece[o] = by_piece.get(o, {"walk": 0, "invisible": 0})
										by_piece[o]["walk"] += 1
										if (where.get(o, []) as Array).size() < 3:
											where[o] = where.get(o, []) + [rv["position"]]
									elif ds < RAY and dv > ds + TOL:
										q.collision_mask = SEE_LAYER
										var rsee := space.intersect_ray(q)
										var o2 := _owner_of(rs["collider"] as Node, cell) if rs["collider"] is Node else "?"
										if not rsee.is_empty() and absf(from.distance_to(rsee["position"]) - ds) <= TOL:
											totals["see_through"] += 1
										else:
											invis += 1
											by_piece[o2] = by_piece.get(o2, {"walk": 0, "invisible": 0})
											by_piece[o2]["invisible"] += 1
											if (where.get(o2 + "#inv", []) as Array).size() < 3:
												where[o2 + "#inv"] = where.get(o2 + "#inv", []) + [rs["position"]]
					z += GRID
				x += GRID
			totals["walk"] += walk
			totals["invisible"] += invis
			print("   cell %d,%d: walk-through %d, invisible %d" % [cx, cz, walk, invis])
			cell.queue_free()
			await physics_frame
	print("   %d reachable points, %d ray pairs, %.1f s; solid behind see-through faces (fences, glass, leaves): %d" % [totals["points"], totals["rays"], (Time.get_ticks_msec() - t0) / 1000.0, totals["see_through"]])
	var keys := by_piece.keys()
	keys.sort_custom(func(a, b): return by_piece[a]["walk"] + by_piece[a]["invisible"] > by_piece[b]["walk"] + by_piece[b]["invisible"])
	for k in keys.slice(0, 15):
		print("   %-34s walk-through %5d  invisible %5d   e.g. %s %s" % [k, by_piece[k]["walk"], by_piece[k]["invisible"],
			str(where.get(k, []).slice(0, 2)), str(where.get(k + "#inv", []).slice(0, 2))])
	var layout: Array = WorldLayout.data()["buildings"]
	var invalid := layout.filter(func(b): return b.height <= 0 or b.rect[2] <= 0 or b.rect[3] <= 0)
	check(populated_cells == 16, "buildings, props, junctions and crossings in all 16 cells (%d)" % populated_cells)
	check(buildings == layout.size() and invalid.is_empty(), "scene buildings match nonempty footprints (%d/%d)" % [buildings, layout.size()])
	check(totals["points"] > 2000 and totals["rays"] > 20000, "the sweep covered the district (%d points)" % totals["points"])
	var data := {"walk": totals["walk"], "invisible": totals["invisible"], "pieces": by_piece}
	if OS.get_environment("UW_COLLISION_WRITE_BASELINE") == "1":
		var f := FileAccess.open(ProjectSettings.globalize_path(BASELINE), FileAccess.WRITE)
		f.store_string(JSON.stringify(data, "\t", true))
		f.close()
		print("   baseline written")
	var base = JSON.parse_string(FileAccess.get_file_as_string(BASELINE)) if FileAccess.file_exists(BASELINE) else null
	check(base is Dictionary, "a baseline exists (%s)" % BASELINE)
	if base is Dictionary:
		check(totals["walk"] <= _cap(int(base["walk"])), "walk-through rays do not grow: %d (baseline %d)" % [totals["walk"], int(base["walk"])])
		check(totals["invisible"] <= _cap(int(base["invisible"])), "invisible-wall rays do not grow: %d (baseline %d)" % [totals["invisible"], int(base["invisible"])])
		var worse := []
		for k in by_piece:
			var b: Dictionary = (base["pieces"] as Dictionary).get(k, {"walk": 0, "invisible": 0})
			if by_piece[k]["walk"] > _cap(int(b["walk"])) or by_piece[k]["invisible"] > _cap(int(b["invisible"])):
				worse.append(k)
		check(worse.is_empty(), "no kit piece got worse %s" % str(worse))
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)
