extends SceneTree
## B-010 capture - over-the-shoulder aim camera with the player's back close to a wall.
## Run once with UW_CAMERA_SABOTAGE=1 for the pre-fix behaviour and once without
## it for the fixed behaviour; the printed nearest_depth values are comparable.
##   UW_CAPTURE_DIR=/abs/dir Tools/godot_phase8_capture.sh --renderer compat --res 960x540 --fixed-fps 30 \
##       --script res://Tests/tools/capture_camera_wall.gd
## Renderer: gl_compatibility on Mesa llvmpipe (CPU), NOT the shipping renderer.
const SUN := preload("res://Scripts/game/sun_preset.gd")
const PLAYER_SCENE := "res://Scenes/Player/Player.tscn"
const WALL_GAP := 0.30   # metres between the player's back and the wall
const WALL_THICKNESS := 0.20

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	# Physics warm-up does not need hundreds of expensive CPU-renderer frames.
	# _shot() enables 3D only for the frames that are actually captured.
	root.get_viewport().disable_3d = true
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out == "":
		out = "/tmp/uw_camera_wall"
	DirAccess.make_dir_recursive_absolute(out)
	var stage := Node3D.new()
	root.add_child(stage)
	stage.add_child(SUN.make_sun("midday"))
	var we := WorldEnvironment.new()
	we.environment = (SUN.environment("midday") as Environment).duplicate()
	stage.add_child(we)

	var floor_body := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(20, 1, 20)
	fs.shape = fbox
	floor_body.add_child(fs)
	floor_body.position = Vector3(0, -0.5, 0)
	stage.add_child(floor_body)

	# Wall behind the player (the player looks towards -Z, so the wall sits at +Z).
	var wall := StaticBody3D.new()
	var ws := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(8, 4, WALL_THICKNESS)
	ws.shape = wbox
	wall.add_child(ws)
	var wm := MeshInstance3D.new()
	wm.mesh = BoxMesh.new()
	wm.mesh.size = wbox.size
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.55, 0.5, 0.45)
	wmat.roughness = 0.9
	wm.material_override = wmat
	wall.add_child(wm)
	stage.add_child(wall)

	# The wall is placed BEFORE the player spawns, so the player is never pushed
	# into it: the back (capsule radius 0.35) stays WALL_GAP metres in front.
	wall.position = Vector3(0, 2, 0.35 + WALL_GAP + WALL_THICKNESS * 0.5)

	var p: PlayerController = (load(PLAYER_SCENE) as PackedScene).instantiate()
	stage.add_child(p)
	p.global_position = Vector3.ZERO
	var rig: CameraRig = p.camera_rig
	for i in 12:
		await physics_frame

	# 1) Upward aim with the wall behind. At +15 degrees the lower-body AABBs
	# cross the near plane while their upper edges remain in the camera frame.
	rig.pitch = deg_to_rad(15.0)
	rig._apply_rotation()
	Input.action_press("aim")
	for i in 45:
		await physics_frame
	await frames(4)
	await _shot(out, "01_aim_up_wall", p, rig)

	# 2) Aiming with the default pitch, wall behind.
	rig.pitch = deg_to_rad(-12.0)
	rig._apply_rotation()
	for i in 30:
		await physics_frame
	await frames(4)
	await _shot(out, "02_aim_level_wall", p, rig)

	# 3) Reference: aiming without a wall behind.
	wall.position = Vector3(0, 2, 6.0)
	for i in 45:
		await physics_frame
	await frames(4)
	await _shot(out, "03_aim_open", p, rig)

	# 4) Reference: explore framing with the wall behind.
	Input.action_release("aim")
	wall.position = Vector3(0, 2, p.capsule_radius + WALL_GAP + WALL_THICKNESS * 0.5)
	for i in 60:
		await physics_frame
	await frames(4)
	await _shot(out, "04_explore_wall", p, rig)

	quit(0)

func _shot(out: String, name: String, p: PlayerController, rig: CameraRig) -> void:
	var viewport := root.get_viewport()
	viewport.disable_3d = false
	await frames(2)
	await RenderingServer.frame_post_draw
	var path := out.path_join(name + ".png")
	viewport.get_texture().get_image().save_png(path)
	viewport.disable_3d = true
	var box := _visual_aabb(p.get_node("Visual"))
	var depth := _nearest_depth(rig.camera, box)
	print("[CAM_WALL] %s cam=%s spring_hit=%.4f nearest_depth=%.4f clearance=%.4f visible_meshes=%d -> %s" % [
		name, str(rig.camera.global_position), rig.spring_arm.get_hit_length(), depth,
		_closest(rig.camera.global_position, box), _mesh_count(p.get_node("Visual")), path])

func _mesh_count(node: Node) -> int:
	var n := 0
	for c in _meshes(node):
		if (c as MeshInstance3D).visible:
			n += 1
	return n

func _nearest_depth(camera: Camera3D, world_box: AABB) -> float:
	var inverse := camera.global_transform.affine_inverse()
	var closest := INF
	for x in [world_box.position.x, world_box.end.x]:
		for y in [world_box.position.y, world_box.end.y]:
			for z in [world_box.position.z, world_box.end.z]:
				closest = minf(closest, -(inverse * Vector3(x, y, z)).z)
	return closest

func _closest(pt: Vector3, box: AABB) -> float:
	var c := box.get_center()
	var e := box.size * 0.5
	var clamped := Vector3(
		clampf(pt.x, c.x - e.x, c.x + e.x),
		clampf(pt.y, c.y - e.y, c.y + e.y),
		clampf(pt.z, c.z - e.z, c.z + e.z))
	return pt.distance_to(clamped)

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
