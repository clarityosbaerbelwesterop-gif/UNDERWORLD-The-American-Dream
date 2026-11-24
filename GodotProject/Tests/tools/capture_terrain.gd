extends SceneTree
## T-TERR-01 - TR_LA_SanArdo in engine (Forward Plus, golden hour, LA grade): aerial overview and a
## ground-level view up a slope, with the splat shader (MaterialPass) and heightfield collision
## (TerrainTile) - the camera stands ON the collision. Look only (lavapipe).
##   UW_CAPTURE_DIR=/abs/dir Tools/godot_phase8_capture.sh --renderer fwdplus --res 960x540 \
##       --script res://Tests/tools/capture_terrain.gd
func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out == "":
		out = "/tmp/uw_terrain"
	DirAccess.make_dir_recursive_absolute(out)
	var world := Node3D.new()
	root.add_child(world)
	var t := (load("res://Assets/Environment/LA/TR_LA_SanArdo/TR_LA_SanArdo.glb") as PackedScene).instantiate() as Node3D
	world.add_child(t)
	MaterialPass.apply(t)
	TerrainTile.setup(t, "TR_LA_SanArdo")
	print("[TERRAIN_SHOT] scattered ", TerrainTile.scatter(t, "TR_LA_SanArdo"), " plants")
	world.add_child(SunPreset.make_sun("golden_hour"))
	var we := WorldEnvironment.new()
	we.environment = SunPreset.graded_environment("golden_hour")
	world.add_child(we)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.far = 2000.0
	cam.make_current()
	for i in 4:
		await physics_frame
	var space := world.get_world_3d().direct_space_state
	var ground := func(x: float, z: float) -> float:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 400, z), Vector3(x, -50, z)))
		return (hit.position as Vector3).y if not hit.is_empty() else 0.0
	var shots := [["aerial", Vector3(-260, 190, 260), Vector3(0, 30, 0), 60.0],
		["ground", Vector3(-60, 0, 80), Vector3(40, 0, -60), 65.0]]
	for s in shots:
		var p: Vector3 = s[1]
		var q: Vector3 = s[2]
		if s[0] == "ground":
			p.y = ground.call(p.x, p.z) + 1.7
			q.y = ground.call(q.x, q.z) + 8.0
		cam.fov = s[3]
		cam.global_position = p
		cam.look_at(q, Vector3.UP)
		await frames(30)
		root.get_viewport().get_texture().get_image().save_png(out.path_join("TR_LA_SanArdo_%s.png" % s[0]))
		print("[TERRAIN_SHOT] ", s[0], " cam y ", snappedf(p.y, 0.1))
	quit(0)
