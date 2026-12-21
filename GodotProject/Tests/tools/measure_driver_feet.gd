extends SceneTree
## Run headless with --fixed-fps 60. Optional arguments after -- :
## --both-seats repeats the measurement with Jason in the passenger seat.
## --require-fit exits 1 on penetration (not a test for pedal contact).
## Compare with UW_FOOT_IK_SABOTAGE=1 (existing debug switch, separate process).
## All lengths in metres. Vehicle axes: +X driver side, +Y up, +Z forward.

const LEVEL := "res://Scenes/Levels/LA_CallowayAve.tscn"
const RANGE := "res://Scenes/Test/PT_VehicleTestRange.tscn"
const SEDAN := "VH_Sedan_01"
const SIDES := ["Left", "Right"]
var _ticks := 0
var _through_floor := 0
var _through_road := 0


func _initialize() -> void:
	_run.call_deferred()


func _process(_delta: float) -> bool:
	_ticks += 1
	if _ticks > 3600:
		push_error("Driver feet: no complete measurement within 3600 frames")
		quit(2)
	return false


func _run() -> void:
	var ids: Array = [SEDAN, "VH_Police_01"]
	var both := "--both-seats" in OS.get_cmdline_user_args()
	for id in TrafficSystem.BODIES:
		if id not in ids:
			ids.append(id)
	print("[FEET] UW_FOOT_IK_SABOTAGE=", OS.get_environment("UW_FOOT_IK_SABOTAGE"))
	for id in ids:
		for passenger in ([false, true] if both else [false]):
			var scene := (load(LEVEL if id == SEDAN else RANGE) as PackedScene).instantiate()
			var car := scene.get_node(SEDAN) as Vehicle
			if id != SEDAN:
				var factory := WorldStreamer.new()
				var other := factory.make_car(id, car.transform)
				factory.free()
				car.free()
				car = other
				if car != null:
					scene.add_child(car)
			root.add_child(scene)
			var ok := car != null and await _measure(scene, car, id, passenger)
			scene.queue_free()
			await process_frame
			await process_frame
			if not ok:
				push_error("Incomplete feet data for %s passenger=%s" % [id, passenger])
				quit(2)
				return
	print("[FEET] measured=", ids.size(), " through_floor=", _through_floor, " through_road=", _through_road)
	var violated := _through_floor > 0 or _through_road > 0
	quit(1 if violated and "--require-fit" in OS.get_cmdline_user_args() else 0)


# Find the surveyed 3 mm heel tray in the imported production Interior.
func _floor_pan(car: Vehicle, seat: Node3D, passenger: bool) -> AABB:
	var interior := car.model.find_child("Interior", true, false) as MeshInstance3D
	if interior == null or interior.mesh == null:
		return AABB()
	var xf := car.global_transform.affine_inverse() * interior.global_transform
	var faces := interior.mesh.get_faces()
	var h := car.to_local(seat.global_position)
	var y := h.y - (0.239 if passenger else 0.255)
	var min_x := h.x - 0.240 if passenger else 0.0
	var max_x := 0.0 if passenger else h.x + 0.211
	var pan := AABB()
	for i in range(0, faces.size(), 3):
		var a := xf * faces[i]
		var b := xf * faces[i + 1]
		var c := xf * faces[i + 2]
		var bounds := AABB(a, Vector3.ZERO).expand(b).expand(c)
		if bounds.size.y < 0.0002 and absf(bounds.position.y - y) < 0.0002 \
				and bounds.position.z >= h.z + 0.440 \
				and bounds.end.z <= h.z + (0.824 if passenger else 0.702) \
				and bounds.position.x >= min_x - 0.0002 and bounds.end.x <= max_x + 0.0042:
			pan = bounds if pan.size.x == 0.0 else pan.merge(bounds)
	return pan


# interior.py: the firewall is a 4 cm box across the full cabin, from floor
# to dash. Recover its two faces from the imported mesh, independent of profile.
func _firewall(car: Vehicle, seat: Node3D, passenger: bool) -> AABB:
	var interior := car.model.find_child("Interior", true, false) as MeshInstance3D
	if interior == null or interior.mesh == null:
		return AABB()
	var xf := car.global_transform.affine_inverse() * interior.global_transform
	var faces := interior.mesh.get_faces()
	var h := car.to_local(seat.global_position)
	var z := h.z + (0.820 if passenger else 0.890)
	var wall := AABB()
	for i in range(0, faces.size(), 3):
		var a := xf * faces[i]
		var b := xf * faces[i + 1]
		var c := xf * faces[i + 2]
		var bounds := AABB(a, Vector3.ZERO).expand(b).expand(c)
		var wall_shape := bounds.size.y > (0.25 if passenger else 0.15) \
				and ((passenger and bounds.end.x <= 0.004) \
				or (not passenger and bounds.position.x >= -0.004))
		if bounds.size.z < 0.0002 and wall_shape \
				and (absf(bounds.position.z - z) < 0.0002 \
				or absf(bounds.position.z - z - 0.003) < 0.0002):
			wall = bounds if wall.size.x == 0.0 else wall.merge(bounds)
	return wall


func _write_production_meshes(car: Vehicle, path: String, names: Array[String]) -> bool:
	for mesh_name in names:
		var mi := car.model.find_child(mesh_name, true, false) as MeshInstance3D
		if mi == null or mi.mesh == null:
			push_error("Missing generated mesh " + mesh_name)
			return false
		var xf := car.global_transform.affine_inverse() * mi.global_transform
		var faces := mi.mesh.get_faces()
		for i in faces.size():
			faces[i] = xf * faces[i]
		if faces.is_empty() or not _write_points(path + "_" + mesh_name.to_lower() + ".f32", faces):
			return false
	return true


func _write_points(path: String, points: PackedVector3Array) -> bool:
	if FileAccess.file_exists(path):
		push_error("Choose a fresh measurement directory: " + path)
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var ok := file.store_buffer(points.to_byte_array())
	file.close()
	return ok


func _measure(scene: Node, car: Vehicle, id: String, passenger: bool) -> bool:
	var player := scene.get_node("Player") as PlayerController
	for i in 18:
		await physics_frame
	var seat := car.get_socket(Vehicle.PASSENGER_SOCKET if passenger else Vehicle.SEAT_SOCKET)
	var slot := "sit_passenger" if passenger else "sit_driver"
	var vis := player.visual
	if seat == null:
		return false
	if passenger:
		# Separate scene, mission stopped so Marco cannot occupy the seat.
		if not car.enter_passenger(player):
			return false
		player.set_in_vehicle(car)
		vis.visible = vis.set_seated(slot, seat)
	else:
		if id == SEDAN:
			(scene.get_node("MissionManager") as MissionManager).start()
		player.global_position = car.get_socket(&"SOCKET_Exit_Left").global_position
		for i in 6:
			await physics_frame
		if not car.enter(player):
			return false
		for i in ceili((car.enter_duration() + 1.0) * Engine.physics_ticks_per_second):
			await physics_frame
			if car.state == Vehicle.State.DRIVING:
				break
	car.control_override = true
	var sk := vis.find_skeleton()
	if sk == null or vis.foot_ik == null:
		return false
	# Armature also has a Node3D of this name holding the unskinned LODs.
	var boots := sk.get_node_or_null("SK_Jason_Boots") as MeshInstance3D
	var pan := _floor_pan(car, seat, passenger)
	var wall := _firewall(car, seat, passenger)
	print("[FEET] ", id, " seat=", car.to_local(seat.global_position), " pan=", pan,
		" clip=", vis.animation_player.current_animation)
	if vis.seated_slot != slot or boots == null or boots.skin == null \
			or not boots.is_visible_in_tree() or absf(pan.size.y) > 0.0002 \
			or pan.size.x < 0.20 or pan.size.z < 0.20 or absf(wall.size.z - 0.003) > 0.0002:
		print("[FEET] missing sit pose, boot skin, heel tray or firewall: ", vis.seated_slot, " ", sk, " ", boots,
			" pan=", pan, " wall=", wall)
		return false
	print("[WALL] ", id, " ", slot, " ", wall)
	# Sample at the end of the modifier stack, before Godot restores the clip pose.
	for sample in 3:
		for i in 30:
			await physics_frame
		# Outside skeleton_updated Godot exposes the original, restored clip pose.
		var reference := PackedFloat32Array()
		for side in SIDES:
			var ankle := sk.get_bone_global_pose(sk.find_bone(side + "Foot")).origin
			var knee := sk.get_bone_global_pose(sk.find_bone(side + "LowerLeg")).origin
			reference.append((sk.global_basis * (ankle - knee)).length())
		await sk.skeleton_updated
		if vis.seated_slot != slot or vis.global_position.distance_to(seat.global_position) > 0.005:
			return false
		if not _sample(car, vis, sk, boots, pan, wall, sample, reference):
			return false
	return true


func _sample(car: Vehicle, vis: CharacterVisual, sk: Skeleton3D, boots: MeshInstance3D,
		pan: AABB, wall: AABB, sample: int, reference: PackedFloat32Array) -> bool:
	# Reconstruct the deformed LOD0 vertices on CPU, including toe and shin weights.
	# The headless renderer has no GPU skin buffer. Joint indices address Skin binds.
	var skin := boots.skin
	var matrices: Array[Transform3D] = []
	var side_of: Array[int] = []
	var to_car := car.global_transform.affine_inverse() * sk.global_transform
	for bind in skin.get_bind_count():
		var joint := skin.get_bind_bone(bind)
		if not skin.get_bind_name(bind).is_empty():
			joint = sk.find_bone(skin.get_bind_name(bind))
		if joint < 0:
			print("[FEET] unresolved joint ", bind, " ", skin.get_bind_name(bind))
			return false
		matrices.append(to_car * sk.get_bone_global_pose(joint) * skin.get_bind_pose(bind))
		var bone := sk.get_bone_name(joint)
		side_of.append(0 if bone.begins_with("Left") else (1 if bone.begins_with("Right") else -1))
	var low: Array[Vector3] = [Vector3.INF, Vector3.INF]
	var count := [0, 0]
	var outside := [0, 0]
	var boot_hits := [0, 0]
	var boxes: Array[AABB] = [AABB(), AABB()]
	var outsole: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	# clothing.py:_build_one_boot: bottom rings at 0/7/8 mm in bind space.
	var bottom := boots.mesh.get_aabb().position.y + 0.010
	for surface in boots.mesh.get_surface_count():
		var data := boots.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = data[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		var stride := joints.size() / vertices.size()
		for i in vertices.size():
			var v := Vector3.ZERO
			# A few vertices are weighted to both legs. Keep every influence
			# for skinning and use the summed weights only to label the boot.
			var left_weight := 0.0
			var total := 0.0
			for k in range(i * stride, (i + 1) * stride):
				if weights[k] <= 0.0:
					continue
				var j := joints[k]
				if side_of[j] < 0:
					print("[FEET] unclassified joint ", j)
					return false
				if side_of[j] == 0:
					left_weight += weights[k]
				v += (matrices[j] * vertices[i]) * weights[k]
				total += weights[k]
			if absf(total - 1.0) > 0.001:
				print("[FEET] invalid skin weight sum ", total)
				return false
			var side := 0 if left_weight >= 0.5 * total else 1
			boxes[side] = AABB(v, Vector3.ZERO) if count[side] == 0 else boxes[side].expand(v)
			if wall.has_point(v):
				boot_hits[side] += 1
			count[side] += 1
			if vertices[i].y <= bottom:
				outsole[side].append(v)
			if v.y < low[side].y:
				low[side] = v
			if v.x < pan.position.x or v.x > pan.end.x or v.z < pan.position.z or v.z > pan.end.z:
				outside[side] += 1
	var applied := vis.foot_ik.get_applied_foot_positions()
	var ik_active := vis.foot_ik.active and bool(applied.valid)
	for side in 2:
		if count[side] == 0 or outsole[side].is_empty():
			return false
		if not pan.has_point(Vector3(low[side].x, pan.get_center().y, low[side].z)):
			print("[FEET] lowest point outside the floor pan: ", low[side])
			return false
		var foot := sk.find_bone(SIDES[side] + "Foot")
		var ankle := (to_car * sk.get_bone_global_pose(foot)).origin
		var knee := (to_car * sk.get_bone_global_pose(sk.find_bone(SIDES[side] + "LowerLeg"))).origin
		if ik_active and car.to_global(ankle).distance_to(applied[SIDES[side].to_lower()]) > 0.001:
			push_error("Skeleton sample disagrees with applied FootIK")
			return false
		var world := car.to_global(low[side])
		var ray := PhysicsRayQueryParameters3D.create(world + Vector3.UP, world + Vector3.DOWN, 1)
		var hit := car.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			print("[FEET] no world hit at ", world)
			return false
		var road := world.y - (hit.position as Vector3).y
		var gap := low[side].y - pan.end.y
		if gap < -0.005:
			_through_floor += 1
		if road < 0.0:
			_through_road += 1
		var length := knee.distance_to(ankle)
		var label := "%s %s %d %s" % [car.data.id, vis.seated_slot, sample, SIDES[side]]
		print("[FEET] %s ik=%s ankle=%s sole=%s shin=%.5f clip_shin=%.5f delta=%.6f floor_gap=%.4f road_gap=%.4f outside=%d/%d" % [
			label, ik_active, ankle, low[side], length, reference[side], length - reference[side],
			gap, road, outside[side], count[side]])
		_print_outsole(label, outsole[side], pan, wall, boxes[side], boot_hits[side])
	return true


func _print_outsole(label: String, points: PackedVector3Array, pan: AABB, wall: AABB,
		boot: AABB, boot_hits: int) -> void:
	# Heel and toe = lowest point in the rear and front 20% of the sole's +Z span.
	var bounds := AABB(points[0], Vector3.ZERO)
	var outside := 0
	var hits := 0
	for point in points:
		bounds = bounds.expand(point)
		if wall.has_point(point):
			hits += 1
		if not pan.has_point(Vector3(point.x, pan.get_center().y, point.z)):
			outside += 1
	var heel := Vector3.INF
	var toe := Vector3.INF
	for point in points:
		if point.z <= bounds.position.z + bounds.size.z * 0.2 and point.y < heel.y:
			heel = point
		if point.z >= bounds.end.z - bounds.size.z * 0.2 and point.y < toe.y:
			toe = point
	var lateral := minf(bounds.position.x - pan.position.x, pan.end.x - bounds.end.x)
	print("[SOLE] %s heel=%s toe=%s front_margin=%.4f rear_margin=%.4f side_margin=%.4f outside=%d/%d" % [
		label, heel, toe, pan.end.z - bounds.end.z, bounds.position.z - pan.position.z,
		lateral, outside, points.size()])
	print("[WALL_FIT] %s sole_gap=%.5f boot_gap=%.5f sole_inside=%d boot_inside=%d min=%s max=%s" % [
		label, wall.position.z - bounds.end.z, wall.position.z - boot.end.z, hits, boot_hits,
		boot.position, boot.end])
