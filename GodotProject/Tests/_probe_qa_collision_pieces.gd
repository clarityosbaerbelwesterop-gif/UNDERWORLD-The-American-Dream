extends SceneTree
## QA probe (scratch): independent recomputation of the per-piece collision deltas.
## Mirrors GodotProject/Tests/test_world_collision.gd geometry 1:1 (same grid, same rays,
## same attribution) but writes the FULL per-piece table to /tmp - never to the repo baseline.
const PROBE_LAYER := 1 << 19
const SEE_LAYER := 1 << 20
const GRID := 4.0
const RAY := 5.0
const TOL := 0.35
const HEIGHTS := [0.5, 1.4]
const OUT := "/tmp/l13_r42_qa/pieces_new.json"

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
			return false
	return true

func _run() -> void:
	var totals := {"walk": 0, "invisible": 0, "see_through": 0, "rays": 0, "points": 0}
	var where := {}
	var by_piece := {}
	for cz in 4:
		for cx in 4:
			var path := "res://Scenes/World/LA/Cell_%d_%d.tscn" % [cx, cz]
			if not ResourceLoader.exists(path):
				continue
			var cell := (load(path) as PackedScene).instantiate() as Node3D
			root.add_child(cell)
			await physics_frame
			var probe_owner := {}
			for mi in cell.find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				if m.mesh == null or String(m.name).begins_with("UCX") or not m.is_visible_in_tree():
					continue
				if m.visibility_range_begin > 0.0:
					continue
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
										if (where.get(o, []) as Array).size() < 8:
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
											if (where.get(o2 + "#inv", []) as Array).size() < 8:
												where[o2 + "#inv"] = where.get(o2 + "#inv", []) + [rs["position"]]
					z += GRID
				x += GRID
			totals["walk"] += walk
			totals["invisible"] += invis
			cell.queue_free()
			await physics_frame
	var data := {"walk": totals["walk"], "invisible": totals["invisible"], "points": totals["points"], "rays": totals["rays"], "see_through": totals["see_through"], "pieces": by_piece, "where": where}
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t", true))
	f.close()
	print("written %s: walk=%d invisible=%d points=%d rays=%d pieces=%d" % [OUT, totals["walk"], totals["invisible"], totals["points"], totals["rays"], by_piece.size()])
	quit(0)
