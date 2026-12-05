# TEMPORARY probe (deleted before commit) - measures the B-010 camera geometry.
extends SceneTree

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
	wall.position = Vector3(0, 2, 0.4)   # front face at z = +0.30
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
	print("[PROBE] --- aiming, back 0.30 m from wall ---")
	_report(p, rig)

	for d in [0.5, 1.5]:
		wall.position = Vector3(0, 2, d + 0.1)
		p.global_position = Vector3.ZERO
		for i in 30:
			await physics_frame
		print("[PROBE] --- aiming, back %.2f m from wall ---" % d)
		_report(p, rig)
	quit(0)

func _report(p: PlayerController, rig: CameraRig) -> void:
	var cam := rig.camera
	print("[PROBE] cam pos      : ", cam.global_position, " near=", cam.near)
	print("[PROBE] rig pivot    : ", rig.global_position, " hit=", rig.spring_arm.get_hit_length())
	print("[PROBE] per-mesh (visible):")
	for n in _meshes(p.get_node("Visual")):
		var m := n as MeshInstance3D
		if not m.visible:
			continue
		var a := m.global_transform * m.get_aabb()
		print("   - %-28s aabb=%s  cam_dist=%.3f" % [String(m.name), str(a), _closest(cam.global_position, a)])
	print("[PROBE] bone-based current-pose AABB: %s (cam_dist=%.3f)" % [str(_bone_aabb(p)), _closest(cam.global_position, _bone_aabb(p))])
	print("[PROBE] capsule AABB: %s (cam_dist=%.3f)" % [str(_capsule_aabb(p)), _closest(cam.global_position, _capsule_aabb(p))])

func _bone_aabb(p: PlayerController) -> AABB:
	var sk: Skeleton3D = null
	var vis := p.get_node("Visual")
	for n in vis.find_children("*", "Skeleton3D", true, false):
		sk = n as Skeleton3D
		break
	if sk == null:
		return AABB()
	var out := AABB()
	var first := true
	for i in sk.get_bone_count():
		var g := sk.global_transform * sk.get_bone_global_pose(i)
		if first:
			out = AABB(g.origin, Vector3.ZERO)
			first = false
		else:
			out = out.expand(g.origin)
	return out

func _capsule_aabb(p: PlayerController) -> AABB:
	var cs := p.get_node("CollisionShape3D") as CollisionShape3D
	var cyl := cs.shape as CylinderShape3D
	var h := cyl.height
	var r := cyl.radius
	return AABB(p.global_position + Vector3(-r, 0, -r), Vector3(r * 2, h, r * 2))

func _closest(pt: Vector3, box: AABB) -> float:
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
