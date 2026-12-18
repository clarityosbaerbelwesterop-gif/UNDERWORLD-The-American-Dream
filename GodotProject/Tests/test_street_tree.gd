extends SceneTree
## T-VEG-02 (C12) - the Brooklyn street tree fits the street it is made for. SM_Veg_PlaneTree_01 is
## checked where it will stand: at every kerb tree pit of the generated NY cells (L9 places
## SM_Veg_OakTree_01 there today; Docs/Handoffs/REQ_L9_NY_STREET_TREE.md asks for this tree), with the
## placement the REQ proposes - turned to the road (rot_road) +-0.17 rad, scale 0.8-0.9 - at its
## extremes. Once L9 places planes in the cells, their own transforms are checked instead.
##   1. no part of the tree inside a building or closer than 0.1 m to it (the AABB of the building's
##      meshes, in its own space); all three LODs, the decimated LODs reach 6 cm further than LOD0
##   2. over the carriageway (road surface y = 0) nothing hangs lower than the tallest traffic body
##      + 0.5 m; all LODs
##   3. the sidewalk loop the pedestrians walk (WorldLayout.sidewalk_loop, 6.8 m from the road centre)
##      stays clear: no LOD0 part below head height and no collision within a civilian's radius of it
##      (LOD1/2 only show from 40 m on: their decimated root flare is 5-7 cm wider, see T-VEG-02.md)
##   4. collision is the trunk only: World-layer bodies around the bole, nothing in the crown
##   5. triangles within the Environment budget (Config/asset_budgets.json), LODs within their fractions
## Negative controls (debug builds only), UW_TREE_SABOTAGE=
##   oak     today's kerb oaks, as the cells place them              -> FAIL
##   turned  the plane with its crown to the houses (rot_road + PI)  -> FAIL (in the facades)
##   big     the plane at scale 1.15                                 -> FAIL (in the facades)

const PLANE := "res://Assets/Environment/Vegetation/SM_Veg_PlaneTree_01/SM_Veg_PlaneTree_01.glb"
const OAK := "res://Assets/Environment/Vegetation/SM_Veg_OakTree_01/SM_Veg_OakTree_01.glb"
const TURNS := [-0.17, -0.085, 0.0, 0.085, 0.17]   # REQ: rot_road + randf_range(-0.17, 0.17)
const SCALES := [0.8, 0.9]                         # REQ: randf_range(0.8, 0.9)
const CAR_MARGIN := 0.5          # m between the lowest branch over the road and the tallest body
const HEAD := 2.1                # civilian capsule 1.8 m (PT_NPC_Civilian) + 0.3
const PED_R := 0.35              # civilian capsule radius (PT_NPC_Civilian)
const PED_LINE := 1.8            # WorldLayout.sidewalk_loop: ROAD_HALF + 1.8 from the road centre
const CROWN_HALF := 4.7          # m along the street either side of the trunk (asset AABB, scale 1)
const FACADE_CLEAR := 0.1       # m every part keeps off a building (shading reads contact closer)
const MIN_PITS := 200            # the NY cells have 443; far fewer means the pit search broke

var fails := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("[GPTEST][PASS] ", msg)
	else:
		fails += 1
		print("[GPTEST][FAIL] ", msg)

func _initialize() -> void:
	_run()

## Every vertex of every LOD in the asset's own space (deduplicated to 1 cm) and of LOD0 alone, the
## lowest leaf, the collision hull points, triangles per mesh.
func _asset(path: String) -> Dictionary:
	var n := (load(path) as PackedScene).instantiate() as Node3D
	root.add_child(n)
	var inv := n.global_transform.affine_inverse()
	var seen := {}
	var pts := PackedVector3Array()
	var pts0 := PackedVector3Array()
	var leaf_low := INF
	var tris := {}
	for node in n.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var lod0 := not (String(mi.name).ends_with("_LOD1") or String(mi.name).ends_with("_LOD2"))
		var xf := inv * mi.global_transform
		var t := 0
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = xf * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			t += (idx.size() if idx.size() > 0 else v.size()) / 3
			var mat := mi.mesh.surface_get_material(s)
			var leaf := mat != null and mat.resource_name.to_lower().contains("lea")
			for p in v:
				var k := Vector3i((p * 100.0).round())
				if not seen.has(k):
					seen[k] = true
					pts.append(p)
					if lod0:
						pts0.append(p)
				if leaf:
					leaf_low = minf(leaf_low, p.y)
		tris[String(mi.name)] = t
	var hull := PackedVector3Array()
	var bodies := 0
	var world_layer := true
	for node in n.find_children("*", "CollisionShape3D", true, false):
		var cs := node as CollisionShape3D
		var body := cs.get_parent() as CollisionObject3D
		bodies += 1
		world_layer = world_layer and body != null and (body.collision_layer & 1) != 0
		var shape := cs.shape as ConvexPolygonShape3D
		if shape != null:
			hull.append_array((inv * cs.global_transform) * shape.points)
	n.free()
	return {"pts": pts, "pts0": pts0, "leaf_low": leaf_low, "tris": tris, "hull": hull, "bodies": bodies, "layer": world_layer}

## The tallest body the traffic and the police drive (model AABB top; the models stand on y = 0).
func _tallest_car() -> Array:
	var best := ["", 0.0]
	for id in TrafficSystem.BODIES + ["VH_Police_01"]:
		var p := "res://Assets/Vehicles/%s/%s.glb" % [id, id]
		if not ResourceLoader.exists(p):
			continue
		var n := (load(p) as PackedScene).instantiate() as Node3D
		root.add_child(n)
		for node in n.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			var top := (mi.global_transform * mi.get_aabb()).end.y
			if top > best[1]:
				best = [id, top]
		n.free()
	return best

## The way to the road from a kerb tree pit (1 m behind the kerb, ROAD_HALF + 1 from a road centre
## line), or ZERO for a tree that does not stand in a pit (yards, parks).
func _to_road(g: Vector3) -> Vector3:
	var rx := WorldLayout.road_coord(roundi((g.x - WorldLayout.ORIGIN) / WorldLayout.PITCH))
	var rz := WorldLayout.road_coord(roundi((g.z - WorldLayout.ORIGIN) / WorldLayout.PITCH))
	if absf(absf(g.x - rx) - (WorldLayout.ROAD_HALF + 1.0)) < 0.6:
		return Vector3(-signf(g.x - rx), 0.0, 0.0)
	if absf(absf(g.z - rz) - (WorldLayout.ROAD_HALF + 1.0)) < 0.6:
		return Vector3(0.0, 0.0, -signf(g.z - rz))
	return Vector3.ZERO

## Distance of (x, z) from the block's sidewalk loop (a rectangle PED_LINE in from the road edges).
func _loop_dist(p: Vector3, b: Vector2i) -> float:
	var x0 := WorldLayout.road_coord(b.x) + WorldLayout.ROAD_HALF + PED_LINE
	var x1 := WorldLayout.road_coord(b.x + 1) - WorldLayout.ROAD_HALF - PED_LINE
	var z0 := WorldLayout.road_coord(b.y) + WorldLayout.ROAD_HALF + PED_LINE
	var z1 := WorldLayout.road_coord(b.y + 1) - WorldLayout.ROAD_HALF - PED_LINE
	var dx := maxf(maxf(x0 - p.x, p.x - x1), 0.0)
	var dz := maxf(maxf(z0 - p.z, p.z - z1), 0.0)
	if dx > 0.0 or dz > 0.0:
		return Vector2(dx, dz).length()
	return minf(minf(p.x - x0, x1 - p.x), minf(p.z - z0, z1 - p.z))

## Gap from the pit to a building's near face, straight back from the road (axis-aligned grid), or INF
## when the building is not behind the crown.
func _gap(g: AABB, pit: Vector3, to_road: Vector3) -> float:
	if to_road.x != 0.0:
		if pit.z + CROWN_HALF < g.position.z or pit.z - CROWN_HALF > g.end.z:
			return INF
		return (g.position.x - pit.x) if to_road.x < 0.0 else (pit.x - g.end.x)
	if pit.x + CROWN_HALF < g.position.x or pit.x - CROWN_HALF > g.end.x:
		return INF
	return (g.position.z - pit.z) if to_road.z < 0.0 else (pit.z - g.end.z)

## Splits a placed tree: "back" = all-LOD points more than 1 m behind the pit (only those can reach a
## facade; with their AABB and deepest reach), "low" = all-LOD points under thr (only those can hang
## into the road), "walk" = LOD0 points under head height (the walk line).
func _split(all: PackedVector3Array, all0: PackedVector3Array, pit: Vector3, to_road: Vector3, thr: float) -> Dictionary:
	var back := PackedVector3Array()
	var low := PackedVector3Array()
	var walk := PackedVector3Array()
	var box := AABB()
	var reach := 0.0
	for q in all:
		var behind := -(q - pit).dot(to_road)
		if behind > 1.0:
			box = AABB(q, Vector3.ZERO) if back.is_empty() else box.expand(q)
			back.append(q)
			reach = maxf(reach, behind)
		if q.y < thr:
			low.append(q)
	for q in all0:
		if q.y - pit.y < HEAD:
			walk.append(q)
	return {"back": back, "back_aabb": box, "reach": reach, "low": low, "walk": walk}

func _run() -> void:
	await process_frame                  # the root is in the tree from the first frame on
	var mode := OS.get_environment("UW_TREE_SABOTAGE") if OS.is_debug_build() else ""
	if mode != "":
		print("[TREE] sabotage mode: ", mode)
	var plane := _asset(PLANE)
	var tree: Dictionary = _asset(OAK) if mode == "oak" else plane
	var pts: PackedVector3Array = tree["pts"]
	var pts0: PackedVector3Array = tree["pts0"]
	var hull: PackedVector3Array = tree["hull"]

	# 4. collision = the trunk: close round the bole, from the ground to under the crown
	var p_hull: PackedVector3Array = plane["hull"]
	var c_r := 0.0
	var c_low := INF
	var c_top := -INF
	for q in p_hull:
		c_r = maxf(c_r, Vector2(q.x, q.z).length())
		c_low = minf(c_low, q.y)
		c_top = maxf(c_top, q.y)
	check(plane["bodies"] >= 1 and plane["layer"], "the plane collides on the World layer (%d convex bodies)" % plane["bodies"])
	check(c_r <= 0.45 and c_low <= 0.05 and c_top >= 2.5 and c_top <= plane["leaf_low"],
		"collision is the trunk only: within %.2f m of the axis (<= 0.45; bole 0.31, root flare 0.44), %.2f-%.2f m high (ground to >= 2.5 m, under the leaves from %.2f m)" % [c_r, c_low, c_top, plane["leaf_low"]])

	# 5. budget
	var bpath := ProjectSettings.globalize_path("res://").path_join("../Config/asset_budgets.json").simplify_path()
	var budgets = JSON.parse_string(FileAccess.get_file_as_string(bpath)) if FileAccess.file_exists(bpath) else null
	if not budgets is Dictionary:
		check(false, "Config/asset_budgets.json readable (%s)" % bpath)
	else:
		var max_t := int(budgets["max_triangles"]["Environment"])
		var frac: Dictionary = budgets["lod_triangle_fraction_max"]
		var tris: Dictionary = plane["tris"]
		var lod0 := 0
		var lods_ok := true
		for k in tris:
			var mesh_name := String(k)
			if mesh_name.ends_with("_LOD1"):
				lods_ok = lods_ok and tris[k] <= max_t * float(frac["LOD1"])
			elif mesh_name.ends_with("_LOD2"):
				lods_ok = lods_ok and tris[k] <= max_t * float(frac["LOD2"])
			else:
				lod0 = tris[k]
		check(lod0 > 0 and lod0 <= max_t and lods_ok, "triangles %s within the Environment budget %d (LOD1 x%.2f, LOD2 x%.2f)" % [str(tris), max_t, float(frac["LOD1"]), float(frac["LOD2"])])

	# the street: every kerb pit of the NY cells
	WorldLayout.set_city("NY")
	var cells: Array = []
	for cx in WorldLayout.CELLS:
		for cz in WorldLayout.CELLS:
			var cp := WorldLayout.cell_dir() + "Cell_%d_%d.tscn" % [cx, cz]
			if ResourceLoader.exists(cp):
				var c := (load(cp) as PackedScene).instantiate() as Node3D
				root.add_child(c)
				cells.append(c)
	await process_frame
	var buildings: Array = []
	var trees: Array = []
	for c in cells:
		for node in (c as Node).find_children("*", "Node3D", true, false):
			var n3 := node as Node3D
			var src := n3.scene_file_path
			if src.contains("_Bldg_"):
				var binv := n3.global_transform.affine_inverse()
				var box := AABB()
				var first := true
				for m in n3.find_children("*", "MeshInstance3D", true, false):
					var mi := m as MeshInstance3D
					var a := (binv * mi.global_transform) * mi.get_aabb()
					box = a if first else box.merge(a)
					first = false
				if not first:
					buildings.append({"inv": binv, "box": box, "g": n3.global_transform * box})
			elif src.contains("SM_Veg_OakTree_01") or src.contains("SM_Veg_PlaneTree_01"):
				if _to_road(n3.global_position) != Vector3.ZERO:
					trees.append(n3)
	print("[TREE] NY cells %d, buildings %d, kerb tree pits %d" % [cells.size(), buildings.size(), trees.size()])
	check(trees.size() >= MIN_PITS and buildings.size() > 0, "kerb tree pits found in the NY cells: %d (>= %d), buildings %d" % [trees.size(), MIN_PITS, buildings.size()])

	var car: Array = _tallest_car()
	var low_y: float = float(car[1]) + CAR_MARGIN
	var thr := low_y + 1.0                     # higher points cannot hang into the road
	# the REQ placements in the pit's own frame (pit at the origin, the road toward +Z), split once
	var req: Array = []
	for s in SCALES:
		for a in TURNS:
			var turn: float = a + (PI if mode == "turned" else 0.0)
			var sc: float = 1.15 if mode == "big" else float(s)
			var xc := Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * sc), Vector3.ZERO)
			var sp := _split(xc * pts, xc * pts0, Vector3.ZERO, Vector3(0, 0, 1), thr)
			sp["hull"] = xc * hull
			req.append(sp)
	var in_house := 0
	var worst_in := 0.0
	var reach := 0.0
	var gap := INF
	var low_road := 0
	var lowest_road := INF
	var on_walk := 0
	var nearest_walk := INF
	var placements := 0
	var example := ""
	for t in trees:
		var n3 := t as Node3D
		var pit := n3.global_position
		var to_road := _to_road(pit)
		var road_c := Vector3(WorldLayout.road_coord(roundi((pit.x - WorldLayout.ORIGIN) / WorldLayout.PITCH)), 0.0,
			WorldLayout.road_coord(roundi((pit.z - WorldLayout.ORIGIN) / WorldLayout.PITCH)))
		var kerb := absf((road_c - pit).dot(to_road)) - WorldLayout.ROAD_HALF     # pit -> kerb, ~1 m
		var block := Vector2i(floori((pit.x - WorldLayout.ORIGIN) / WorldLayout.PITCH), floori((pit.z - WorldLayout.ORIGIN) / WorldLayout.PITCH))
		var near: Array = []
		for b in buildings:
			var g: AABB = b["g"]
			if g.grow(12.0).has_point(pit):
				near.append(b)
				gap = minf(gap, _gap(g, pit, to_road))
		var sets: Array = []
		if mode == "oak" or n3.scene_file_path.contains("SM_Veg_PlaneTree_01"):
			var placed: Transform3D = n3.global_transform        # as the cell places it
			var tr := _split(placed * pts, placed * pts0, pit, to_road, thr)
			tr["hull"] = placed * hull
			sets.append(tr)
		else:
			var xr := Transform3D(Basis(Vector3.UP, atan2(to_road.x, to_road.z)), pit)
			for r in req:
				var b_aabb: AABB = r["back_aabb"]
				sets.append({"back": xr * (r["back"] as PackedVector3Array), "back_aabb": xr * b_aabb, "reach": r["reach"],
					"low": xr * (r["low"] as PackedVector3Array), "walk": xr * (r["walk"] as PackedVector3Array),
					"hull": xr * (r["hull"] as PackedVector3Array)})
		for st in sets:
			placements += 1
			reach = maxf(reach, float(st["reach"]))
			# 1. inside a building
			var back: PackedVector3Array = st["back"]
			var span: AABB = st["back_aabb"]
			for b in near:
				var g: AABB = b["g"]
				if back.is_empty() or not g.intersects(span.grow(0.01)):
					continue
				var box: AABB = (b["box"] as AABB).grow(FACADE_CLEAR)
				var binv: Transform3D = b["inv"]
				var hit := false
				for q in binv * back:
					if box.has_point(q):
						hit = true
						worst_in = maxf(worst_in, minf(minf(q.x - box.position.x, box.end.x - q.x), minf(q.z - box.position.z, box.end.z - q.z)))
				if hit:
					in_house += 1
					if example == "":
						example = "pit %s" % str(pit.snapped(Vector3.ONE * 0.1))
			# 2. low over the carriageway (road surface y = 0)
			for q in (st["low"] as PackedVector3Array):
				if (q - pit).dot(to_road) > kerb:
					lowest_road = minf(lowest_road, q.y)
					if q.y < low_y:
						low_road += 1
			# 3. the walk line: LOD0 under head height and the collision
			for q in (st["walk"] as PackedVector3Array) + (st["hull"] as PackedVector3Array):
				if (q - pit).dot(to_road) > kerb:
					continue
				var d := _loop_dist(q, block)
				nearest_walk = minf(nearest_walk, d)
				if d < PED_R:
					on_walk += 1
	check(placements > 0 and in_house == 0,
		"no tree in a building or within %.1f m of one: %d of %d placements (crown up to %.2f m behind the trunk, nearest facade %.2f m behind a pit; deepest %.2f m past that line%s)" % [FACADE_CLEAR, in_house, placements, reach, gap, worst_in, ("; first at " + example) if example != "" else ""])
	check(placements > 0 and low_road == 0,
		"over the road nothing hangs below %.2f m (%s %.2f m + %.1f): lowest part over the road %s, %d points under" % [low_y, car[0], car[1], CAR_MARGIN, ("%.2f m" % lowest_road) if lowest_road < INF else ("above %.1f m" % thr), low_road])
	check(placements > 0 and on_walk == 0,
		"the pedestrians' sidewalk line stays clear: nearest trunk part below %.1f m or collision %.2f m from it (>= %.2f, civilian radius), %d points closer" % [HEAD, nearest_walk, PED_R, on_walk])
	for c in cells:
		(c as Node).queue_free()
	WorldLayout.set_city("LA")
	await process_frame
	if fails == 0:
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % fails)
		quit(1)
