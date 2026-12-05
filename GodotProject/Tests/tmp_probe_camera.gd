# TEMPORARY probe (deleted before commit) - measures the B-010 camera geometry.
extends SceneTree

const PLAYER_SCENE := "res://Scenes/Player/Player.tscn"
const WALL_GAPS := [0.30, 0.40, 0.50]
const WALL_THICKNESS := 0.20

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var floor_body := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(20, 1, 20)
	fs.shape = fbox
	floor_body.add_child(fs)
	floor_body.position = Vector3(0, -0.5, 0)
	root.add_child(floor_body)

	var wall := StaticBody3D.new()
	var ws := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(6, 4, WALL_THICKNESS)
	ws.shape = wbox
	wall.add_child(ws)
	root.add_child(wall)

	var p: PlayerController = (load(PLAYER_SCENE) as PackedScene).instantiate()
	root.add_child(p)
	p.global_position = Vector3.ZERO
	var rig: CameraRig = p.camera_rig
	for i in 12:
		await physics_frame

	Input.action_press("aim")
	for i in 60:
		await physics_frame

	for gap in WALL_GAPS:
		# wall front face = player back (root z + capsule radius) + gap
		wall.position = Vector3(0, 2, p.capsule_radius + gap + WALL_THICKNESS * 0.5)
		p.global_position = Vector3.ZERO
		p.velocity = Vector3.ZERO
		for i in 30:
			await physics_frame
		print("[PROBE] ===== back gap %.2f m =====" % gap)
		_report(p, rig, wall)

	# Variant scan: spring arm shape radius / margin, aim arm length.
	for radius in [0.2, 0.1, 0.05]:
		for margin in [0.1, 0.05, 0.02]:
			rig.spring_arm.shape = SphereShape3D.new()
			(rig.spring_arm.shape as SphereShape3D).radius = radius
			rig.spring_arm.margin = margin
			wall.position = Vector3(0, 2, p.capsule_radius + 0.30 + WALL_THICKNESS * 0.5)
			p.global_position = Vector3.ZERO
			for i in 30:
				await physics_frame
			var box := _visual_aabb(p.get_node("Visual"))
			print("[PROBE] radius=%.2f margin=%.2f -> hit=%.4f cam=%s depth=%.4f inside=%s" % [
				radius, margin, rig.spring_arm.get_hit_length(), str(rig.camera.global_position),
				_nearest_depth(rig.camera, box), str(box.has_point(rig.camera.global_position))])
	quit(0)

func _report(p: PlayerController, rig: CameraRig, wall: StaticBody3D) -> void:
	var cam := rig.camera
	var box := _visual_aabb(p.get_node("Visual"))
	var wall_front := wall.global_position.z - WALL_THICKNESS * 0.5
	print("[PROBE] player root z=%.4f back z=%.4f wall front z=%.4f actual gap=%.4f" % [
		p.global_position.z, p.global_position.z + p.capsule_radius, wall_front,
		wall_front - (p.global_position.z + p.capsule_radius)])
	print("[PROBE] cam pos=%s near=%.3f fov=%.1f aim_blend=%.3f" % [str(cam.global_position), cam.near, cam.fov, rig.aim_blend])
	print("[PROBE] spring arm: origin=%s spring=%.3f hit=%.4f cam_dist_to_wall=%.4f" % [
		str(rig.spring_arm.global_position), rig.spring_arm.spring_length,
		rig.spring_arm.get_hit_length(), cam.global_position.z - wall_front])
	print("[PROBE] char aabb=%s" % str(box))
	print("[PROBE] camera inside aabb=%s nearest_depth=%.4f (near=%.3f)" % [
		str(box.has_point(cam.global_position)), _nearest_depth(cam, box), cam.near])
	var worst := ""
	var worst_d := INF
	for n in _meshes(p.get_node("Visual")):
		var m := n as MeshInstance3D
		if not m.visible:
			continue
		var a := m.global_transform * m.get_aabb()
		var d := _nearest_depth(cam, a)
		if d < worst_d:
			worst_d = d
			worst = String(m.name)
	print("[PROBE] worst per-mesh: %s depth=%.4f" % [worst, worst_d])

func _nearest_depth(camera: Camera3D, world_box: AABB) -> float:
	var inverse := camera.global_transform.affine_inverse()
	var closest := INF
	for x in [world_box.position.x, world_box.end.x]:
		for y in [world_box.position.y, world_box.end.y]:
			for z in [world_box.position.z, world_box.end.z]:
				closest = minf(closest, -(inverse * Vector3(x, y, z)).z)
	return closest

func _visual_aabb(node: Node) -> AABB:
	var out := AABB()
	var first := true
	for n in _meshes(node):
		var m := n as MeshInstance3D
		if not m.visible:
			continue
		var a := m.global_transform * m.get_aabb()
		if first:
			out = a
			first = false
		else:
			out = out.merge(a)
	return out

func _meshes(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		out.append_array(_meshes(c))
	return out
