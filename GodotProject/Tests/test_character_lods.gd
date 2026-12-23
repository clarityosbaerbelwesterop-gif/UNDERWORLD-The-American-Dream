extends SceneTree
## T-PERF-09 - far away a character is ONE coarse body that walks, not a full one with a stiff doll inside it.
## For every body in Assets/Characters: each level of detail hangs on the skeleton, and at any distance up to 60 m
## every part of the body is drawn exactly once.
## Negative control: UW_LOD_SABOTAGE=1 takes the range off the base meshes, as they were imported before.
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	var stiff := PackedStringArray()
	var twice := PackedStringArray()
	var gone := PackedStringArray()
	var bodies := 0
	var near := 0
	var far := 0
	for id in DirAccess.get_directories_at("res://Assets/Characters"):
		var path := "res://Assets/Characters/%s/%s.glb" % [id, id]
		if not id.begins_with("SK_") or not ResourceLoader.exists(path):
			continue
		bodies += 1
		var model := (load(path) as PackedScene).instantiate()
		var parts := {}
		for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var part := String(m.name).get_slice("_LOD", 0)
			if OS.is_debug_build() and OS.get_environment("UW_LOD_SABOTAGE") == "1" and part == String(m.name):
				m.visibility_range_end = 0.0
			if m.skin == null or not (m.get_node_or_null(m.skeleton) is Skeleton3D):
				stiff.append(m.name)
			(parts.get_or_add(part, []) as Array).append(m)
		for part: String in parts:
			for d: float in [2.0, 14.0, 20.0, 34.0, 50.0]:
				var drawn := (parts[part] as Array).filter(func(m: MeshInstance3D) -> bool:
					return d >= m.visibility_range_begin and (m.visibility_range_end == 0.0 or d < m.visibility_range_end))
				if drawn.size() > 1:
					twice.append("%s at %.0f m" % [part, d])
				elif drawn.is_empty() and d < 35.0:
					gone.append("%s at %.0f m" % [part, d])
				for m: MeshInstance3D in drawn:
					var tris := _tris(m.mesh)
					near += tris if d == 2.0 else 0
					far += tris if d == 50.0 else 0
		model.free()
	check(bodies >= 27, "every character looked at (%d)" % bodies)
	check(stiff.is_empty(), "all levels of detail move with the skeleton (%d do not) %s" % [stiff.size(), stiff.slice(0, 4)])
	check(twice.is_empty(), "nothing is drawn twice (%d) %s" % [twice.size(), twice.slice(0, 4)])
	check(gone.is_empty(), "nothing is missing within 35 m (%d) %s" % [gone.size(), gone.slice(0, 6)])
	check(far * 4 < near, "at 50 m a body costs less than a quarter (%d of %d triangles on average)" % [far / maxi(bodies, 1), near / maxi(bodies, 1)])
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)

func _tris(mesh: Mesh) -> int:
	var n := 0
	for i in mesh.get_surface_count():
		n += (mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n
