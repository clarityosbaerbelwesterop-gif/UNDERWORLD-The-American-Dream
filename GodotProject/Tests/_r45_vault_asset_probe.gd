extends SceneTree
## Independent L10 round-45 inspection of the real imported vault obstacles.

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _shape_aabb(cs: CollisionShape3D) -> AABB:
	var points := PackedVector3Array()
	if cs.shape is BoxShape3D:
		var half := (cs.shape as BoxShape3D).size * 0.5
		for x in [-half.x, half.x]:
			for y in [-half.y, half.y]:
				for z in [-half.z, half.z]:
					points.append(cs.global_transform * Vector3(x, y, z))
	elif cs.shape is ConvexPolygonShape3D:
		for p in (cs.shape as ConvexPolygonShape3D).points:
			points.append(cs.global_transform * p)
	elif cs.shape is ConcavePolygonShape3D:
		for p in (cs.shape as ConcavePolygonShape3D).get_faces():
			points.append(cs.global_transform * p)
	if points.is_empty():
		return AABB()
	var aabb := AABB(points[0], Vector3.ZERO)
	for p in points:
		aabb = aabb.expand(p)
	return aabb

func _dump_colliders(label: String, n: Node) -> void:
	if n is CollisionObject3D:
		print("[R45] ", label, " BODY ", n.get_path(), " type=", n.get_class(), " layer=", (n as CollisionObject3D).collision_layer, " mask=", (n as CollisionObject3D).collision_mask)
	if n is CollisionShape3D and (n as CollisionShape3D).shape != null:
		var cs := n as CollisionShape3D
		print("[R45] ", label, " SHAPE ", cs.get_path(), " type=", cs.shape.get_class(), " global_aabb=", _shape_aabb(cs))
	for c in n.get_children():
		_dump_colliders(label, c)

func _spawn_vehicle(id: String) -> Vehicle:
	var car := (load("res://Scenes/Vehicles/VH_Sedan_01.tscn") as PackedScene).instantiate() as Vehicle
	if id != "VH_Sedan_01":
		var data := car.data.duplicate() as VehicleData
		data.id = id
		data.model_scene = load("res://Assets/Vehicles/%s/%s.glb" % [id, id]) as PackedScene
		car.data = data
	car.freeze = true
	root.add_child(car)
	return car

func _run() -> void:
	await _frames(2)
	var fence := (load("res://Assets/Environment/LA/SM_LA_Fence_Chainlink/SM_LA_Fence_Chainlink.glb") as PackedScene).instantiate() as Node3D
	root.add_child(fence)
	await _frames(2)
	_dump_colliders("CHAINLINK", fence)
	fence.queue_free()
	await _frames(2)
	for id in ["VH_Sedan_01", "VH_Muscle_01"]:
		var car := _spawn_vehicle(id)
		await _frames(2)
		print("[R45] ", id, " assembly_errors=", car.assembly_errors)
		_dump_colliders(id, car)
		car.queue_free()
		await _frames(2)
	quit(0)
