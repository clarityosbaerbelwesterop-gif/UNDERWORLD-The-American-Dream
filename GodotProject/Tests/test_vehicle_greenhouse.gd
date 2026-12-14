extends SceneTree
## T-VEH-06 - the greenhouse of every profile-built car sits ON the body (GPU acceptance bug #14).
## Before: the side glass stood vertical at the roof half-width, 20 cm inboard of the belt (an open
## shelf over the doors), and the pillars were round posts - the B post ran diagonally outside the
## glass, the cars read as roll cages. Measured on the IMPORTED model (what the game draws):
##   1. shelf: the gap between the body's top edge and the side-glass base is < 7 cm on both sides;
##   2. pillars: every Frame vertex between the roof's front and rear edge, above the belt and below
##      the roof, is < 4.5 cm from the glass (pillars are shells on the glass, not posts in the air).
##   3. side panels shade flat: on every Cabin triangle that faces sideways (|n.x| > 0.8) the three
##      vertex normals stay within 20 deg of each other. Welded to the smooth roof, the van's opaque
##      cargo side bent 58 deg at its top-rear corner - a dark smear in the engine (capture 06).
## Negative control: UW_VEH_SABOTAGE=greenhouse moves the measured side glass 20 cm inboard, the
## pillar vertices 12 cm outward (= the old geometry) and tilts the side normals 45 deg up
## -> all three checks fail for every car.

const SHELF_MAX := 0.07
const HUG_MAX := 0.045
const NORMAL_DEV_MAX := 20.0
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run()

func _fleet() -> Array:
	var path := ProjectSettings.globalize_path("res://").path_join("../Config/Content/catalog.json").simplify_path()
	var cat = JSON.parse_string(FileAccess.get_file_as_string(path))
	var out: Array = []
	for e in (cat as Dictionary).get("entries", []):
		if String(e.get("type", "")) == "vehicle" and String(e.get("status", "")) != "PLANNED" \
				and (String(e.get("generator", "")).begins_with("build-vehicles") or String(e.get("id", "")) == "VH_Sedan_01") \
				and e.has("asset"):
			out.append(e)   # the sedan's blend is a profile build too (see test_vehicle_fleet.gd)
	return out

## Base mesh (not a *_LOD<n>) whose name starts with `prefix`.
func _mesh(model: Node, prefix: String) -> MeshInstance3D:
	for c in model.find_children("*", "MeshInstance3D", true, false):
		var n := String(c.name)
		if n.begins_with(prefix) and not n.contains("_LOD") and (c as MeshInstance3D).mesh != null:
			return c
	return null

## Triangles (flat, 3 points each, global space) of the surfaces whose material name ends with `suffix`
## ("" = all surfaces).
func _tris(mi: MeshInstance3D, suffix: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	var xf := mi.global_transform
	for si in mi.mesh.get_surface_count():
		var m := mi.get_active_material(si)
		if suffix != "" and (m == null or not m.resource_name.ends_with(suffix)):
			continue
		var arr := mi.mesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx = arr[Mesh.ARRAY_INDEX]
		if idx == null or (idx as PackedInt32Array).is_empty():
			for p in v:
				out.append(xf * p)
		else:
			for i in (idx as PackedInt32Array):
				out.append(xf * v[i])
	return out

## Worst spread (deg) between the vertex normals of one sideways Cabin triangle.
func _side_normal_dev(mi: MeshInstance3D, tilt: bool) -> Vector2:
	var worst := 0.0
	var n_tri := 0
	var basis := mi.global_transform.basis
	for si in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx = arr[Mesh.ARRAY_INDEX]
		var ids := PackedInt32Array()
		if idx == null or (idx as PackedInt32Array).is_empty():
			for i in v.size():
				ids.append(i)
		else:
			ids = idx
		for t in range(0, ids.size() - 2, 3):
			var a := basis * v[ids[t]]
			var b := basis * v[ids[t + 1]]
			var c := basis * v[ids[t + 2]]
			var fn := (b - a).cross(c - a)
			if fn.length() < 1e-8:
				continue
			fn = fn.normalized()
			if absf(fn.x) < 0.8:
				continue
			n_tri += 1
			# spread of the three vertex normals: ~0 on a flat-shaded panel, large where a corner
			# normal is bent toward the roof (the welded van side: 58 deg at its top-rear corner)
			var vn: Array[Vector3] = []
			for k in 3:
				vn.append((basis * nr[ids[t + k]]).normalized())
			if tilt:
				vn[0] = (vn[0] + Vector3.UP).normalized()       # one corner bent 45 deg toward the roof
			for i in 3:
				for j in range(i + 1, 3):
					worst = maxf(worst, rad_to_deg(vn[i].angle_to(vn[j])))
	return Vector2(worst, n_tri)

func _verts(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var xf := mi.global_transform
	for si in mi.mesh.get_surface_count():
		for p in (mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			out.append(xf * p)
	return out

func _dist_to_tris(p: Vector3, tris: PackedVector3Array) -> float:
	var best := INF
	for t in range(0, tris.size(), 3):
		var a := tris[t]
		var b := tris[t + 1]
		var c := tris[t + 2]
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-12:
			continue
		n = n.normalized()
		var d := (p - a).dot(n)
		var q := p - n * d
		# inside test (same side of all three edges)
		var c0 := (b - a).cross(q - a).dot(n)
		var c1 := (c - b).cross(q - b).dot(n)
		var c2 := (a - c).cross(q - c).dot(n)
		if c0 >= 0.0 and c1 >= 0.0 and c2 >= 0.0:
			best = minf(best, absf(d))
		else:
			for e in [[a, b], [b, c], [c, a]]:
				best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, e[0], e[1])))
	return best

func _run() -> void:
	print("[GPTEST] == vehicle greenhouse (T-VEH-06)")
	var sabotage := OS.is_debug_build() and OS.get_environment("UW_VEH_SABOTAGE") == "greenhouse"
	var fleet := _fleet()
	check(fleet.size() >= 5, "catalogue lists %d profile-built cars (>= 5)" % fleet.size())
	for e in fleet:
		var id := String(e["id"])
		var ps := load("res://" + String(e["asset"])) as PackedScene
		check(ps != null, "%s loads" % id)
		if ps == null:
			continue
		var model := ps.instantiate()
		root.add_child(model)
		await process_frame
		var body := _mesh(model, "Body")
		var cabin := _mesh(model, "Cabin")
		var frame := _mesh(model, "Frame")
		check(body != null and cabin != null and frame != null, "%s: Body, Cabin and Frame meshes present" % id)
		if body == null or cabin == null or frame == null:
			model.queue_free()
			continue
		var glass := _tris(cabin, "_Glass")
		var roof := _tris(cabin, "_Paint")
		var bverts := _verts(body)
		check(glass.size() >= 3 and roof.size() >= 3, "%s: cabin has glass (%d tris) and a painted roof (%d tris)" % [id, glass.size() / 3, roof.size() / 3])
		if glass.size() < 3 or roof.size() < 3:
			model.queue_free()
			continue
		var max_x := 0.0
		for p in glass:
			max_x = maxf(max_x, absf(p.x))
		var belt_h := INF
		for p in glass:
			if absf(p.x) > max_x * 0.6:
				belt_h = minf(belt_h, p.y)
		var roof_h := -INF
		for p in roof:
			roof_h = maxf(roof_h, p.y)
		# roof = painted cabin vertices in the top quarter of the greenhouse (the van's roof rises 6 cm)
		var roof_zmin := INF
		var roof_zmax := -INF
		for p in roof:
			if p.y > belt_h + 0.75 * (roof_h - belt_h):
				roof_zmin = minf(roof_zmin, p.z)
				roof_zmax = maxf(roof_zmax, p.z)
		if sabotage:      # the old geometry: side glass at the roof width, posts outside the glass
			for i in glass.size():
				if absf(glass[i].x) > max_x * 0.6:
					glass[i].x *= 0.78
		# 1. no shelf between the body's top edge and the side-glass base (both sides)
		var worst_gap := 0.0
		var n_base := 0
		for p in glass:
			if absf(p.x) < max_x * 0.6 or p.y > belt_h + 0.04:
				continue
			n_base += 1
			var top_x := 0.0
			for b in bverts:
				if signf(b.x) == signf(p.x) and absf(b.z - p.z) < 0.10 and b.y > p.y + 0.01 and b.y < p.y + 0.06:
					top_x = maxf(top_x, absf(b.x))
			if top_x > 0.0:
				worst_gap = maxf(worst_gap, top_x - absf(p.x))
		check(n_base >= 4 and worst_gap < SHELF_MAX,
			"%s: side glass sits on the belt (worst body-to-glass gap %.3f m < %.2f, %d base points)" % [id, worst_gap, SHELF_MAX, n_base])
		# 2. pillars lie on the glass (Frame between the roof edges, above the belt, under the roof)
		var worst_hug := 0.0
		var n_pil := 0
		for p in _verts(frame):
			if p.z <= roof_zmin or p.z >= roof_zmax or p.y < belt_h + 0.10 or p.y > roof_h - 0.02 or absf(p.x) < 0.3:
				continue
			var q := p
			if sabotage:
				q.x += signf(p.x) * 0.12
			n_pil += 1
			worst_hug = maxf(worst_hug, _dist_to_tris(q, glass))
		check(n_pil >= 8 and worst_hug < HUG_MAX,
			"%s: pillars lie on the glass (%d vertices, worst %.3f m from the glass < %.3f)" % [id, n_pil, worst_hug, HUG_MAX])
		# 3. side panels shade flat (no smooth-normal smear from the roof)
		var dev := _side_normal_dev(cabin, sabotage)
		check(dev.y >= 4 and dev.x < NORMAL_DEV_MAX,
			"%s: cabin side panels shade flat (%d sideways tris, worst vertex-normal spread %.1f deg < %.0f)" % [id, int(dev.y), dev.x, NORMAL_DEV_MAX])
		model.queue_free()
		await process_frame
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)
