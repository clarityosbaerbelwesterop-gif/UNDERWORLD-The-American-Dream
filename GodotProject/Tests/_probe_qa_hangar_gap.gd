extends SceneTree
## QA probe (scratch): independent ray measurement of the SM_LA_Bldg_Hangar mesh-vs-collider
## gap. Loads the kit piece directly, adds a probe trimesh on layer 19 (like
## test_world_collision.gd does) and compares drawn face vs solid (layer 1) hit distance
## for many rays, plus prints the exact AABBs of the visible mesh and of the collider.
const PROBE_LAYER := 1 << 19
const SEE_LAYER := 1 << 20
const GLB := "res://Assets/Environment/LA/SM_LA_Bldg_Hangar/SM_LA_Bldg_Hangar.glb"

func _initialize() -> void:
	_run()

func _run() -> void:
	var ps := (load(GLB) as PackedScene).instantiate() as Node3D
	root.add_child(ps)
	await physics_frame
	await physics_frame
	# 1) AABB of the visible mesh vs the collider shape
	for mi in ps.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		print("MESH %-32s aabb=%s" % [m.name, str(m.get_aabb())])
	for cs in ps.find_children("*", "CollisionShape3D", true, false):
		var c := cs as CollisionShape3D
		if c.shape == null:
			continue
		print("COLL %-32s shape=%s aabb=%s" % [c.get_parent().name, c.shape.get_class(), str(c.get_aabb())])
	# 2) ray measurement: probe trimesh for the visible LOD0 mesh
	var probe_owner := {}
	for mi in ps.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or String(m.name).begins_with("UCX") or not m.is_visible_in_tree():
			continue
		if m.visibility_range_begin > 0.0:
			continue
		var shape := m.mesh.create_trimesh_shape()
		if shape == null:
			continue
		var body := StaticBody3D.new()
		body.collision_layer = PROBE_LAYER
		body.collision_mask = 0
		var c := CollisionShape3D.new()
		c.shape = shape
		body.add_child(c)
		m.add_child(body)
		probe_owner[body.get_rid()] = m.name
	await physics_frame
	await physics_frame
	var space := ps.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.new()
	q.hit_back_faces = true
	var gaps := []
	var walk := 0
	var invis := 0
	var total := 0
	for deg in range(0, 360, 5):
		for h in [0.5, 1.4]:
			for radius in [16.0, 17.0, 18.0, 19.0]:
				var a := deg * PI / 180.0
				var from := Vector3(cos(a) * radius, h, sin(a) * radius)
				var to := Vector3(-cos(a) * radius, h, -sin(a) * radius)
				q.from = from
				q.to = to
				q.collision_mask = PROBE_LAYER
				var rv := space.intersect_ray(q)
				if rv.is_empty():
					continue
				q.collision_mask = 1
				var rs := space.intersect_ray(q)
				total += 1
				var dv := from.distance_to(rv["position"])
				var ds := from.distance_to(rs["position"]) if not rs.is_empty() else INF
				if ds > dv + 0.35:
					walk += 1
				elif ds < dv - 0.35:
					invis += 1
				if not gaps.is_empty() and gaps.size() < 40:
					gaps.append("deg=%d h=%.1f r=%.0f dv=%.3f ds=%.3f gap=%s" % [deg, h, radius, dv, ds, ("%.3f" % (ds - dv)) if is_finite(ds) else "inf"])
	print("RAYS hitting the drawn hangar: %d -> walk-through(gap>0.35): %d, invisible(solid first): %d" % [total, walk, invis])
	for g in gaps:
		print("   ", g)
	quit(0)
