extends SceneTree
## T-PIPE-08: what Godot sees in a vehicle .glb - nodes, size, triangles per level, front axis, contract.
##   UW_PROBE_GLB=/abs/x.glb|res://x.glb godot --headless --path GodotProject --script res://Tests/tools/probe_vehicle_glb.gd
## A file path is read with GLTFDocument (no import), a res:// path through the project's importer.

const NEEDED := ["Body", "Interior", "Hood", "Bumper_F", "Bumper_R", "Door_FL", "Door_FR",
	"Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR", "SOCKET_Seat_Driver", "SOCKET_SteeringWheel", "SOCKET_Exit_Left",
	"SOCKET_Exit_Right", "SOCKET_Enter_Left", "SOCKET_Enter_Right", "SOCKET_Headlight_L", "SOCKET_Taillight_L"]
var _fails := 0


func _initialize() -> void:
	var path := OS.get_environment("UW_PROBE_GLB")
	var car := _load(path)
	if car == null:
		_check(false, "loads: '%s'" % path)
	else:
		root.add_child(car)
		_probe(car)
	print("[GPTEST] RESULT: %s (%d)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)


func _load(path: String) -> Node3D:
	if path.begins_with("res://"):
		var scene := load(path) as PackedScene
		return scene.instantiate() as Node3D if scene else null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if not FileAccess.file_exists(path) or doc.append_from_file(path, state) != OK:
		return null
	return doc.generate_scene(state) as Node3D


func _probe(car: Node3D) -> void:
	var tris := {}
	var box := AABB()
	var first := true
	for n: Node in car.find_children("*", "", true, false):
		var line := "[PROBE] %s (%s)" % [n.name, n.get_class()]
		if n is Node3D:
			line += " at %v" % _pos(car, n)
		var mesh := _mesh(n)
		if mesh:
			var count := 0
			for s in mesh.get_surface_count():
				var arr := mesh.surface_get_arrays(s)
				var idx: Variant = arr[Mesh.ARRAY_INDEX]
				count += (idx.size() if idx != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
			var name := String(n.name)
			if not name.begins_with("UCX_"):
				var level := name.right(1).to_int() if name.contains("_LOD") else 0
				tris[level] = tris.get(level, 0) + count
				var part := _xform(car, n) * mesh.get_aabb()
				box = part if first else box.merge(part)
				first = false
			line += " tris=%d" % count
		print(line)
	print("[PROBE] AABB min %v size %v" % [box.position, box.size])
	print("[PROBE] triangles per level %s" % tris)
	var missing := NEEDED.filter(func(p: String) -> bool: return car.find_child(p, true, false) == null)
	_check(missing.is_empty(), "contract nodes present, missing: %s" % [missing])
	if not missing.is_empty():
		return
	_check(car.find_children("UCX_*", "", true, false).size() + car.find_children("*", "StaticBody3D", true, false).size() > 0, "collision present")
	var fl := _at(car, "Wheel_FL")
	_check(fl.z > _at(car, "Wheel_RL").z and _at(car, "SOCKET_Headlight_L").z > _at(car, "SOCKET_Taillight_L").z, "front is +Z")
	_check(fl.x > 0.0 and _at(car, "Wheel_FR").x < 0.0 and _at(car, "SOCKET_Seat_Driver").x > 0.0, "left side is +X, driver sits left")
	_check(absf(box.position.y) < 0.02, "stands on the ground (y=%.3f)" % box.position.y)
	_check(box.size.z > box.size.x and box.size.z < 7.0, "long axis is Z, in metres (%.2f m)" % box.size.z)
	_check(tris.get(0, 0) > tris.get(1, 0) and tris.get(1, 0) > tris.get(2, 0) and tris.get(2, 0) > 0, "three falling levels %s" % tris)


func _mesh(n: Node) -> Mesh:
	if n is MeshInstance3D:
		return n.mesh
	return n.mesh.get_mesh() if n is ImporterMeshInstance3D and n.mesh else null


func _xform(car: Node3D, n: Node) -> Transform3D:
	var t := Transform3D()
	while n != car and n is Node3D:
		t = n.transform * t
		n = n.get_parent()
	return t


func _pos(car: Node3D, n: Node) -> Vector3:
	return _xform(car, n).origin


func _at(car: Node3D, part: String) -> Vector3:
	return _pos(car, car.find_child(part, true, false))


func _check(ok: bool, text: String) -> void:
	_fails += 0 if ok else 1
	print("[GPTEST][%s] %s" % ["PASS" if ok else "FAIL", text])
