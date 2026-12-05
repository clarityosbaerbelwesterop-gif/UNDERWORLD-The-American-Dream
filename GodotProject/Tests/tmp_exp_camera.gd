extends SceneTree
# TEMPORARY parameter experiment (delete before commit).

const PLAYER_SCENE := "res://Scenes/Player/Player.tscn"
const WALL_GAPS := [0.30, 0.40, 0.50]
const WALL_THICKNESS := 0.20
const PITCHES := [-50.0, -12.0, 0.0, 25.0, 50.0]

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

	# shoulder_offset, aim_pivot_raise, arm_length, spring shape radius, margin, near
	var configs := [
		{"so": 0.6, "raise": 0.05, "arm": 1.3, "rad": 0.2, "margin": 0.1, "near": 0.05},
		{"so": 0.75, "raise": 0.05, "arm": 1.3, "rad": 0.2, "margin": 0.1, "near": 0.05},
		{"so": 0.9, "raise": 0.05, "arm": 1.3, "rad": 0.2, "margin": 0.1, "near": 0.05},
		{"so": 1.0, "raise": 0.05, "arm": 1.3, "rad": 0.2, "margin": 0.1, "near": 0.05},
		{"so": 0.6, "raise": 0.30, "arm": 1.3, "rad": 0.2, "margin": 0.1, "near": 0.05},
		{"so": 0.75, "raise": 0.30, "arm": 1.3, "rad": 0.2, "margin": 0.1, "near": 0.05},
		{"so": 0.9, "raise": 0.30, "arm": 1.3, "rad": 0.2, "margin": 0.1, "near": 0.05},
		{"so": 0.6, "raise": 0.55, "arm": 1.3, "rad": 0.2, "margin": 0.1, "near": 0.05},
		{"so": 0.75, "raise": 0.55, "arm": 1.3, "rad": 0.2, "margin": 0.1, "near": 0.05},
		{"so": 0.6, "raise": 0.05, "arm": 1.3, "rad": 0.1, "margin": 0.05, "near": 0.05},
		{"so": 0.6, "raise": 0.05, "arm": 1.3, "rad": 0.05, "margin": 0.02, "near": 0.05},
		{"so": 0.6, "raise": 0.05, "arm": 1.3, "rad": 0.05, "margin": 0.02, "near": 0.02},
	]

	for cfg in configs:
		rig.aim_shoulder_offset = cfg["so"]
		rig.aim_pivot_raise = cfg["raise"]
		rig.aim_arm_length = cfg["arm"]
		rig.camera.near = cfg["near"]
		var sphere := rig.spring_arm.shape as SphereShape3D
		sphere.radius = cfg["rad"]
		rig.spring_arm.margin = cfg["margin"]
		print("=== CONFIG so=%.2f raise=%.2f arm=%.2f rad=%.2f margin=%.2f near=%.3f" % [
			cfg["so"], cfg["raise"], cfg["arm"], cfg["rad"], cfg["margin"], cfg["near"]])
		for gap in WALL_GAPS:
			wall.position = Vector3(0, 2, p.capsule_radius + gap + WALL_THICKNESS * 0.5)
			for pitch_deg in PITCHES:
				p.global_position = Vector3.ZERO
				p.velocity = Vector3.ZERO
				rig.pitch = deg_to_rad(pitch_deg)
				rig._apply_rotation()
				for i in 30:
					await physics_frame
				_report(p, rig, gap, pitch_deg)
	quit(0)

func _report(p: PlayerController, rig: CameraRig, gap: float, pitch_deg: float) -> void:
	var cam := rig.camera
	var inverse := cam.global_transform.affine_inverse()
	var cut: Array[String] = []
	var worst_depth := INF
	var behind := 0
	for n in _meshes(p.get_node("Visual")):
		var m := n as MeshInstance3D
		if not m.visible:
			continue
		var a := m.global_transform * m.get_aabb()
		var depths: Array[float] = []
		for x in [a.position.x, a.end.x]:
			for y in [a.position.y, a.end.y]:
				for z in [a.position.z, a.end.z]:
					depths.append(-(inverse * Vector3(x, y, z)).z)
		var lo: float = depths[0]
		var hi: float = depths[0]
		for v in depths:
			lo = minf(lo, v)
			hi = maxf(hi, v)
		if hi <= 0.0:
			behind += 1
		elif lo < cam.near - 0.001:
			cut.append("%s[%.3f..%.3f]" % [String(m.name), lo, hi])
			worst_depth = minf(worst_depth, lo)
	print("[EXP] gap=%.2f pitch=%+6.1f cam=%s hit=%.4f cut=%s behind=%d worstlo=%.4f" % [
		gap, pitch_deg, str(cam.global_position), rig.spring_arm.get_hit_length(), str(cut), behind, worst_depth])

func _meshes(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		out.append_array(_meshes(c))
	return out
