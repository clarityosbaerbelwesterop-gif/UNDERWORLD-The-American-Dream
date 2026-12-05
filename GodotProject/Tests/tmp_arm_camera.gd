extends SceneTree
# TEMPORARY B-010 arm-length probe; remove before the lane handoff.

const PLAYER_SCENE := "res://Scenes/Player/Player.tscn"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(20, 1, 20)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0, -0.5, 0)
	root.add_child(floor_body)
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(6, 4, 0.2)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	wall.position = Vector3(0, 2, 0.75)
	root.add_child(wall)
	var player := (load(PLAYER_SCENE) as PackedScene).instantiate() as PlayerController
	root.add_child(player)
	var rig := player.camera_rig
	for i in 12:
		await physics_frame
	Input.action_press("aim")
	for i in 60:
		await physics_frame
	for arm_length in [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.7, 1.0, 1.3]:
		rig.aim_arm_length = arm_length
		for pitch_deg in [-12.0, 0.0, 25.0, 50.0]:
			player.global_position = Vector3.ZERO
			player.velocity = Vector3.ZERO
			rig.pitch = deg_to_rad(pitch_deg)
			rig._apply_rotation()
			for i in 30:
				await physics_frame
			_report(player, rig, arm_length, pitch_deg)
	quit(0)

func _report(player: PlayerController, rig: CameraRig, arm_length: float, pitch_deg: float) -> void:
	var cam := rig.camera
	var inverse := cam.global_transform.affine_inverse()
	var cut: Array[String] = []
	for node in _meshes(player.get_node("Visual")):
		var mesh := node as MeshInstance3D
		if not mesh.visible:
			continue
		var box := mesh.global_transform * mesh.get_aabb()
		var low := INF
		var high := -INF
		for x in [box.position.x, box.end.x]:
			for y in [box.position.y, box.end.y]:
				for z in [box.position.z, box.end.z]:
					var depth := -(inverse * Vector3(x, y, z)).z
					low = minf(low, depth)
					high = maxf(high, depth)
		if high > 0.0 and low < cam.near:
			cut.append("%s[%.3f..%.3f]" % [mesh.name, low, high])
	print("[ARM] length=%.2f pitch=%+6.1f cam=%s hit=%.4f cut=%s" % [
		arm_length, pitch_deg, cam.global_position, rig.spring_arm.get_hit_length(), cut])

func _meshes(node: Node) -> Array:
	var result: Array = []
	if node is MeshInstance3D:
		result.append(node)
	for child in node.get_children():
		result.append_array(_meshes(child))
	return result
