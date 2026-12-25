extends SceneTree
## T-GP-06 - pictures: the edge that shows where a hit came from, the low-health border, impact effects over time, a dead man's gun.
func _initialize() -> void:
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(OS.get_environment("UW_CAPTURE_DIR").path_join(name))

func _hit(p: PlayerController, by: Node3D, amount: float) -> void:
	var i := DamageInfo.new()
	i.amount = amount
	i.source = by
	i.direction = (p.global_position - by.global_position).normalized()
	i.distance = 14.0
	p.health.apply_damage(i)

func _run() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.62, 0.66)
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	w.add_child(sun)
	var floor_box := CSGBox3D.new()
	floor_box.size = Vector3(80, 1, 80)
	floor_box.position.y = -0.5
	floor_box.use_collision = true
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.31, 0.3)
	floor_box.material = mat
	w.add_child(floor_box)
	var p := (load("res://Scenes/Player/Player.tscn") as PackedScene).instantiate() as PlayerController
	w.add_child(p)
	var hud := (load("res://Scripts/ui/hud.gd") as GDScript).new() as CanvasLayer
	w.add_child(hud)
	var g := (load("res://Scenes/NPC/PT_NPC_Gunman.tscn") as PackedScene).instantiate() as MissionEnemy
	g.active = false
	g.position = Vector3(5, 0.02, -7)
	w.add_child(g)
	await frames(20)
	g.visible = true
	p.camera_rig.camera.current = true
	_hit(p, g, 25.0)
	(hud as Node).get("hit_feedback").set_process(false)
	await frames(2)
	await _shot("1_edge.png")
	(hud as Node).get("hit_feedback").set_process(true)
	_hit(p, g, 55.0)
	(hud as Node).get("hit_feedback").set_process(false)
	await frames(2)
	await _shot("2_low.png")
	(hud as Node).get("hit_feedback").set_process(true)
	(hud as Node).set("visible", false)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.fov = 50.0
	cam.current = true
	# a kill
	cam.look_at_from_position(Vector3(8.5, 1.5, -5.0), Vector3(5, 0.3, -7))
	g.activate()
	await frames(5)
	var i := DamageInfo.new()
	i.amount = 500.0
	i.source = p
	i.direction = Vector3(0, 0, -1)
	i.hit_bone_name = "Chest"
	g.health.apply_damage(i)
	for k in 4:
		for n in 40:
			await physics_frame
		await _shot("4_kill_%d.png" % k)
	quit(0)
