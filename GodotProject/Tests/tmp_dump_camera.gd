extends SceneTree
# TEMPORARY dump (delete before commit).

const PLAYER_SCENE := "res://Scenes/Player/Player.tscn"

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
	wbox.size = Vector3(6, 4, 0.2)
	ws.shape = wbox
	wall.add_child(ws)
	wall.position = Vector3(0, 2, 0.35 + 0.3 + 0.1)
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
	for pitch_deg in [-12.0, 25.0, 50.0]:
		rig.pitch = deg_to_rad(pitch_deg)
		rig._apply_rotation()
		for i in 20:
			await physics_frame
		var cam := rig.camera
		print("=== pitch %.1f cam=%s near=%.3f hit=%.4f pivot=%s" % [pitch_deg, str(cam.global_position), cam.near, rig.spring_arm.get_hit_length(), str(rig.global_position)])
		var inv := cam.global_transform.affine_inverse()
		for n in _meshes(p.get_node("Visual")):
			var m := n as MeshInstance3D
			if not m.visible:
				continue
			var a := m.global_transform * m.get_aabb()
			var lo := INF
			var hi := -INF
			var lo_pt := Vector3.ZERO
			var hi_pt := Vector3.ZERO
			for x in [a.position.x, a.end.x]:
				for y in [a.position.y, a.end.y]:
					for z in [a.position.z, a.end.z]:
						var wp := Vector3(x, y, z)
						var d := -(inv * wp).z
						if d < lo:
							lo = d
							lo_pt = wp
						if d > hi:
							hi = d
							hi_pt = wp
			print("  %-26s aabb=%s depth=[%.3f..%.3f] lo_pt=%s hi_pt=%s local_mid=%s" % [
				String(m.name), str(a), lo, hi, str(lo_pt), str(hi_pt), str(inv * a.get_center())])
	quit(0)

func _meshes(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		out.append_array(_meshes(c))
	return out
