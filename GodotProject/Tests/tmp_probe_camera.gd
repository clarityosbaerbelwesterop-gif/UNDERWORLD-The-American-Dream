# TEMPORARY probe (deleted before commit) - measures the B-010 camera geometry.
extends SceneTree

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
	var nearest := INF
	var nearest_name := ""
	var cut: Array[String] = []
	var behind: Array[String] = []
	for n in _meshes(p.get_node("Visual")):
		var m := n as MeshInstance3D
		if not m.visible:
			continue
		var a := m.global_transform * m.get_aabb()
		var d := _closest_distance(cam.global_position, a)
		if d < nearest:
			nearest = d
			nearest_name = String(m.name)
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
			behind.append(String(m.name))
		elif lo < cam.near:
			cut.append("%s[%.3f..%.3f]" % [String(m.name), lo, hi])
	print("[PROBE] gap=%.2f pitch=%+6.1f cam=%s hit=%.4f nearest=%.4f (%s)" % [
		gap, pitch_deg, str(cam.global_position), rig.spring_arm.get_hit_length(), nearest, nearest_name])
	print("[PROBE]    cut=%s behind=%s" % [str(cut), str(behind)])

func _closest_distance(pt: Vector3, box: AABB) -> float:
	var c := box.get_center()
	var e := box.size * 0.5
	var clamped := Vector3(
		clampf(pt.x, c.x - e.x, c.x + e.x),
		clampf(pt.y, c.y - e.y, c.y + e.y),
		clampf(pt.z, c.z - e.z, c.z + e.z))
	return pt.distance_to(clamped)

func _meshes(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		out.append_array(_meshes(c))
	return out
