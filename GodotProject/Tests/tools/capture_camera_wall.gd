extends SceneTree
## B-010 capture - over-the-shoulder aim camera with the player's back close to a wall.
## Shows what the player actually sees (near-plane clipping of Jason).
##   UW_CAPTURE_DIR=/abs/dir Tools/godot_phase8_capture.sh --res 1280x720 --fixed-fps 30 \
##       --script res://Tests/tools/capture_camera_wall.gd
const SUN := preload("res://Scripts/game/sun_preset.gd")
const PLAYER_SCENE := "res://Scenes/Player/Player.tscn"
const WALL_GAP := 0.3   # metres between the player's back and the wall

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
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
	wbox.size = Vector3(8, 4, 0.3)
	ws.shape = wbox
	wall.add_child(ws)
	var wm := MeshInstance3D.new()
	wm.mesh = BoxMesh.new()
	wm.mesh.size = wbox.size
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.55, 0.5, 0.45)
	wm.material_override = wmat
	wall.add_child(wm)
	wall.position = Vector3(0, 2, WALL_GAP + 0.15)
	stage.add_child(wall)

	var p: PlayerController = (load(PLAYER_SCENE) as PackedScene).instantiate()
	stage.add_child(p)
	p.global_position = Vector3.ZERO
	var rig: CameraRig = p.camera_rig
	for i in 12:
		await physics_frame

	# Aim (over the shoulder) - the B-010 situation.
	Input.action_press("aim")
	for i in 90:
		await physics_frame
	await frames(4)
	print("[CAM_WALL] aim   cam=", rig.camera.global_position, " hit=", rig.spring_arm.get_hit_length())
	root.get_viewport().get_texture().get_image().save_png(out.path_join("camera_wall_aim_%02d.png" % int(WALL_GAP * 100)))
	# Explore framing for comparison.
	Input.action_release("aim")
	for i in 90:
		await physics_frame
	await frames(4)
	print("[CAM_WALL] explore cam=", rig.camera.global_position, " hit=", rig.spring_arm.get_hit_length())
	root.get_viewport().get_texture().get_image().save_png(out.path_join("camera_wall_explore_%02d.png" % int(WALL_GAP * 100)))
	quit(0)
