extends SceneTree
## T-QA-04 - one kit piece alone: WHERE does its collision differ from its picture, in the piece's own
## coordinates (Godot: +X right, +Y up, +Z = Blender -Y = front, TD-004)? The world audit
## (Tests/test_world_collision.gd) says which piece is wrong; this says which part of it.
##   UW_PIECES="res://Assets/Environment/LA/SM_LA_Bush/SM_LA_Bush.glb,..."
## Prints, per piece, walk-through hits (drawn face, no solid behind it within 0.35 m) and invisible
## hits (solid, nothing drawn) bucketed on a 0.5 m grid, biggest buckets first. Only LOD0 is probed.
const PROBE_LAYER := 1 << 19
const GRID := 0.5
const RAY := 3.0
const TOL := 0.35
const HEIGHTS := [0.5, 1.4]

func _initialize() -> void:
	_run()

func _run() -> void:
	var list := OS.get_environment("UW_PIECES").split(",", false)
	for path in list:
		await _audit(path.strip_edges())
	quit(0)

func _audit(path: String) -> void:
	if not ResourceLoader.exists(path):
		print("[PIECE] missing ", path)
		return
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	root.add_child(inst)
	await physics_frame
	var box := AABB()
	var first := true
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or String(m.name).begins_with("UCX") or m.visibility_range_begin > 0.0:
			continue
		var shape := m.mesh.create_trimesh_shape()
		if shape == null:
			continue
		var body := StaticBody3D.new()
		body.collision_layer = PROBE_LAYER
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		m.add_child(body)
		var b := m.global_transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	await physics_frame
	await physics_frame
	var space := inst.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.new()
	q.hit_back_faces = true
	var pq := PhysicsPointQueryParameters3D.new()
	pq.collision_mask = 1
	var walk := {}
	var invis := {}
	var nw := 0
	var ni := 0
	var x := box.position.x - 2.0
	while x <= box.end.x + 2.0:
		var z := box.position.z - 2.0
		while z <= box.end.z + 2.0:
			for h in HEIGHTS:
				var from := Vector3(x, h, z)
				pq.position = from
				if not space.intersect_point(pq, 1).is_empty():
					continue                       # inside a solid: a body cannot stand here
				for k in 8:
					var dir := Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0))
					q.from = from
					q.to = from + dir * RAY
					q.collision_mask = 1
					var rs := space.intersect_ray(q)
					q.collision_mask = PROBE_LAYER
					var rv := space.intersect_ray(q)
					var ds: float = from.distance_to(rs["position"]) if not rs.is_empty() else INF
					var dv: float = from.distance_to(rv["position"]) if not rv.is_empty() else INF
					if dv < RAY and ds > dv + TOL:
						nw += 1
						var key := _key(rv["position"])
						walk[key] = int(walk.get(key, 0)) + 1
					elif ds < RAY and dv > ds + TOL:
						ni += 1
						var key2 := _key(rs["position"])
						invis[key2] = int(invis.get(key2, 0)) + 1
			z += GRID
		x += GRID
	print("[PIECE] %s  size %s  walk-through %d  invisible %d" % [path.get_file(), str(box.size.snapped(Vector3(0.01, 0.01, 0.01))), nw, ni])
	_top("walk-through (drawn, not solid)", walk)
	_top("invisible (solid, not drawn)", invis)
	inst.queue_free()
	await physics_frame

func _key(p: Vector3) -> Vector3:
	return p.snapped(Vector3(GRID, GRID, GRID))

func _top(title: String, d: Dictionary) -> void:
	if d.is_empty():
		return
	var keys := d.keys()
	keys.sort_custom(func(a, b): return d[a] > d[b])
	var parts := []
	for k in keys.slice(0, 12):
		parts.append("%s x%d" % [str(k), d[k]])
	print("    %s: %s" % [title, ", ".join(parts)])
