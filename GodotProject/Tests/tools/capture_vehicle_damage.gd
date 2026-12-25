extends SceneTree
## T-VEH-09 - the stages of a damaged car as the player sees them: through the chase camera with the HUD on, and from
## the pavement: light smoke, dark smoke, fire, black shell. Then the car among bins and chairs it has knocked over.
##   UW_CAPTURE_DIR=/abs/dir … --script res://Tests/tools/capture_vehicle_damage.gd   (UW_SHOTS=light,dark,fire,shell,props)
var out := OS.get_environment("UW_CAPTURE_DIR")
var cam: Camera3D
var car: Vehicle

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func save(id: String) -> void:
	await frames(4)
	root.get_viewport().get_texture().get_image().save_png(out.path_join(id + ".png"))
	print("[DMGCAP] ", id)

func both(id: String) -> void:
	car.chase_camera.make_current()
	await save(id + "_chase")
	cam.make_current()
	cam.global_position = car.global_transform * Vector3(3.6, 1.7, 5.4)
	cam.look_at(car.global_transform * Vector3(0, 1.1, 0.6))
	await save(id + "_kerb")

func _run() -> void:
	var wanted: PackedStringArray = OS.get_environment("UW_SHOTS").split(",", false)
	var world := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	world.save_slot = ""
	root.add_child(world)
	current_scene = world
	(world.get_node("TimeOfDay") as Node).call("set_hour", 15.0)
	(world.get_node("Traffic") as TrafficSystem).suspended = true
	var streamer := world.get_node("WorldStreamer") as WorldStreamer
	var base := WorldLayout.lane_point(Vector2i(3, 4), Vector2i(4, 4), 0.5)
	world.player.global_position = base + Vector3(0, 0.4, 3)
	await frames(10)
	var until := Time.get_ticks_msec() + 240000
	while Time.get_ticks_msec() < until and not streamer.settled():
		await process_frame
	cam = Camera3D.new()
	cam.fov = 45
	world.add_child(cam)
	car = streamer.make_car("VH_Sedan_01", Transform3D(Basis(Vector3.UP, PI * 0.5), base + Vector3(0, 0.3, 0)))
	world.vehicles_root.add_child(car)
	await frames(10)
	world.player.global_position = car.global_transform * Vector3(2.0, 0.1, 0.4)
	await frames(3)
	car.enter(world.player)
	await frames(45)
	var full := car.data.max_health
	for step: Array in [["light", 0.55], ["dark", 0.35], ["fire", 0.2]]:
		if not wanted.is_empty() and not wanted.has(step[0]):
			continue
		car.take_damage(car.health - full * float(step[1]), null, 12.0)
		CarFire.of(car).set_physics_process(false)            # a slow picture must not burn the car down
		await frames(50)
		await both(step[0])
	if wanted.is_empty() or wanted.has("props"):
		car.repair()
		await frames(4)
		var i := 0
		for id: String in ["SM_LA_TrashCan", "SM_LA_LawnChair", "SM_LA_TirePile", "SM_LA_NewspaperBox"]:
			var path := "res://Assets/Environment/LA/%s/%s.glb" % [id, id]
			if not ResourceLoader.exists(path):
				print("[DMGCAP] missing ", path)
				continue
			var thing := (load(path) as PackedScene).instantiate() as Node3D
			streamer.get_parent().add_child(thing)
			thing.global_position = car.global_transform * Vector3(-0.9 + 0.6 * i, 0, 9.0 + 1.5 * i)
			i += 1
		await frames(4)
		car.roll_on(car.global_basis.z * 9.0)
		await frames(14)
		await both("props")
	if wanted.is_empty() or wanted.has("shell"):
		car.eject_driver()
		await frames(4)
		world.player.global_position = car.global_position + Vector3(-14, 0.3, 6)
		car.take_damage(9999.0)
		CarFire.of(car).set_physics_process(true)
		CarFire.of(car).fuse = 0.1
		await frames(90)
		cam.make_current()
		cam.global_position = car.global_position + Vector3(4.5, 1.9, 5.0)
		cam.look_at(car.global_position + Vector3(0, 0.7, 0))
		await save("shell_kerb")
	await AudioDirector.quit_game(self)
