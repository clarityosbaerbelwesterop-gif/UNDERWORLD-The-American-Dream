extends SceneTree
## T-VEH-09 - the stages of a damaged sedan on a plain floor (for machines whose memory does not hold the city):
## UW_CAPTURE_DIR=/abs/dir … --script res://Tests/tools/capture_damage_stages.gd   Pictures: sound, light, dark, fire, shell.
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var ground := CSGBox3D.new()
	ground.size = Vector3(80, 1, 80)
	ground.position.y = -0.5
	ground.use_collision = true
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.32, 0.32, 0.33)
	ground.material = grey
	stage.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.shadow_enabled = true
	stage.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = Sky.new()
	env.environment.sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	stage.add_child(env)
	var car := (load("res://Scenes/Vehicles/VH_Sedan_01.tscn") as PackedScene).instantiate() as Vehicle
	stage.add_child(car)
	car.set_controls(0, 0, 0)
	var cam := Camera3D.new()
	cam.fov = 45
	stage.add_child(cam)
	cam.global_position = Vector3(-3.4, 2.6, -7.5)       # behind and above, as the driver's camera sees it
	cam.look_at(Vector3(0, 1.2, 0.8))
	cam.make_current()
	for step: Array in [["sound", 1.0], ["light", 0.55], ["dark", 0.35], ["fire", 0.2], ["shell", 0.0]]:
		if step[1] < 1.0:
			car.take_damage(car.health - car.data.max_health * float(step[1]), null, 12.0)
			CarFire.of(car).set_physics_process(step[0] == "shell")     # a slow picture must not burn the car down
			if step[0] == "shell":
				CarFire.of(car).fuse = 0.1
		for i in (90 if step[0] == "shell" else 60):
			await process_frame
		root.get_viewport().get_texture().get_image().save_png(OS.get_environment("UW_CAPTURE_DIR").path_join(step[0] + ".png"))
		print("[DMGCAP] ", step[0])
	await AudioDirector.quit_game(self)
