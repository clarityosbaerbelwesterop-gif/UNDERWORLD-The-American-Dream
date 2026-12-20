extends "res://Tests/tools/measure_driver_feet.gd"
## Dump the imported shell and applied Jason geometry for test_footwell.py.
## UW_FOOTWELL_DIR=<empty temporary directory> UW_FOOT_IK_SABOTAGE=1
## --headless --fixed-fps 60 --script res://Tests/tools/measure_footwell.gd -- --both-seats

func _initialize() -> void:
	if not OS.get_environment("UW_FOOTWELL_DIR").is_absolute_path() or \
			"--both-seats" not in OS.get_cmdline_user_args() or OS.get_environment("UW_FOOT_IK_SABOTAGE") != "1":
		push_error("Need absolute UW_FOOTWELL_DIR, UW_FOOT_IK_SABOTAGE=1 and --both-seats")
		quit(2)
		return
	super._initialize()


func _sample(car: Vehicle, vis: CharacterVisual, sk: Skeleton3D, boots: MeshInstance3D,
		pan: AABB, wall: AABB, sample: int, reference: PackedFloat32Array) -> bool:
	if not super._sample(car, vis, sk, boots, pan, wall, sample, reference):
		return false
	if vis.foot_ik.get_applied_foot_positions().valid:
		return false
	var inv := car.global_transform.affine_inverse()
	var seat := car.get_socket(Vehicle.SEAT_SOCKET if vis.seated_slot == "sit_driver" else Vehicle.PASSENGER_SOCKET)
	var stem := OS.get_environment("UW_FOOTWELL_DIR").path_join(str(car.data.id))
	if sample == 0 and vis.seated_slot == "sit_driver":
		if not _write_production_meshes(car, stem, ["Body", "Body_LOD1", "Body_LOD2",
				"Interior", "Interior_LOD1", "Interior_LOD2"]):
			return false
	# Retain indices: a shoe triangle may cross a boundary between its vertices.
	var binds: Array[Transform3D] = []
	for i in boots.skin.get_bind_count():
		var joint := boots.skin.get_bind_bone(i)
		if not boots.skin.get_bind_name(i).is_empty():
			joint = sk.find_bone(boots.skin.get_bind_name(i))
		binds.append(inv * sk.global_transform * sk.get_bone_global_pose(joint) * boots.skin.get_bind_pose(i))
	var points := PackedVector3Array([inv * seat.global_position, pan.end, wall.position])
	for surface in boots.mesh.get_surface_count():
		var data := boots.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var stride := bones.size() / vertices.size()
		for i in vertices.size():
			var v := Vector3.ZERO
			for k in range(i * stride, (i + 1) * stride):
				v += (binds[bones[k]] * vertices[i]) * weights[k]
			vertices[i] = v
		for index in indices:
			points.append(vertices[index])
	return points.size() > 3 and _write_points(stem + "_%s_%d.f32" % [vis.seated_slot, sample], points)
