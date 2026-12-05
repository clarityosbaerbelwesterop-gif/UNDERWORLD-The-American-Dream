# TEMPORARY probe (deleted before commit) - measures the B-010 camera geometry.
extends SceneTree

const PLAYER_SCENE := "res://Scenes/Player/Player.tscn"
const WALL_GAPS := [0.30, 0.40, 0.50]
const WALL_THICKNESS := 0.20
const PITCHES := [-70.0, -50.0, -12.0, 0.0, 25.0, 50.0]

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
	wall.position = Vector3(0, 2, 5.0)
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
		wall.position = Vector3(0, 2, p.capsule_radius + gap + WALL_THICKNESS * 0.5)
		for pitch_deg in PITCHES:
			p.global_position = Vector3.ZERO
			p.velocity = Vector3.ZERO
			rig.pitch = deg_to_rad(pitch_deg)
			rig._apply_rotation()
			for i in 30:
				await physics_frame
			var box := _visual_aabb(p.get_node("Visual"))
			var worst := ""
			var worst_d := INF
			for n in _meshes(p.get_node("Visual")):
				var m := n as MeshInstance3D
				if not m.visible:
					continue
				var a := m.global_transform * m.get_aabb()
				var d := _nearest_depth(rig.camera, a)
				if d < worst_d:
					worst_d = d
					worst = String(m.name)
			print("[PROBE] gap=%.2f pitch=%+6.1f root_z=%+.4f cam=%s hit=%.4f wallfront=%.3f depth=%.4f worst=%s inside=%s" % [
				gap, pitch_deg, p.global_position.z, str(rig.camera.global_position),
				rig.spring_arm.get_hit_length(), wall.position.z - WALL_THICKNESS * 0.5,
				worst_d, worst, str(box.has_point(rig.camera.global_position))])
	quit(0)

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
