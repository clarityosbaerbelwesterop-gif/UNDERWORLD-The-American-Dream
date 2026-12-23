extends SceneTree
## T-OW-20 - the people in the cars, seen from the pavement and from behind the wheel height; then a shot car
## burning and its shell; and people at 20 to 45 m (T-PERF-09, levels of detail that walk).
##   UW_CAPTURE_DIR=/abs/dir Tools/godot_phase8_capture.sh --renderer fwdplus --res 1280x720 --script res://Tests/tools/capture_car_crew.gd
var out := OS.get_environment("UW_CAPTURE_DIR")
var cam: Camera3D

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(id: String, at: Vector3, look: Vector3, fov := 40.0) -> void:
	cam.fov = fov
	cam.global_position = at
	cam.look_at(look)
	await frames(6)
	root.get_viewport().get_texture().get_image().save_png(out.path_join(id + ".png"))
	print("[CREWCAP] ", id)

func _run() -> void:
	var world := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	root.add_child(world)
	current_scene = world
	var streamer := world.get_node("WorldStreamer") as WorldStreamer
	var traffic := world.get_node("Traffic") as TrafficSystem
	var until := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < until and not streamer.pending.is_empty():
		await process_frame
	traffic.suspended = true
	cam = Camera3D.new()
	world.add_child(cam)
	cam.make_current()
	var base := WorldLayout.lane_point(Vector2i(3, 4), Vector2i(4, 4), 0.5)
	world.player.global_position = base + Vector3(-14, 0.4, 8)
	var cars: Array[Vehicle] = []
	var ids := ["VH_Sedan_01", "VH_Taxi_NY_01", "VH_Muscle_01"]
	for i in ids.size():
		var car := streamer.make_car(ids[i], Transform3D(Basis(Vector3.UP, PI * 0.5), base + Vector3(-7.0 * i, 0.3, 0)))
		world.vehicles_root.add_child(car)
		car.add_to_group(&"traffic")
		traffic._crew(car)
		if CarCrew.of(car, CarCrew.PASSENGER) == null and i < 2:
			CarCrew.seat(car, traffic.looks.pick(traffic.crew_rng), traffic.looks, CarCrew.PASSENGER)
		cars.append(car)
	await frames(40)
	var wanted: PackedStringArray = OS.get_environment("UW_SHOTS").split(",", false)
	for i in cars.size():
		var c := cars[i]
		if wanted.is_empty() or wanted.has("side%d" % i):
			await shot("side%d" % i, c.global_transform * Vector3(3.4, 1.25, 1.2), c.global_transform * Vector3(0, 1.0, 0.1), 38)
		if wanted.is_empty() or wanted.has("front%d" % i):
			await shot("front%d" % i, c.global_transform * Vector3(1.4, 1.5, 4.6), c.global_transform * Vector3(0, 1.0, 0.2), 34)
	if wanted.is_empty() or wanted.has("far"):
		var peds := world.get_node("Pedestrians") as PedestrianSystem
		for k in 5:
			var ped := peds.put_out(peds.looks.pick(peds.rng), base + Vector3(6.0 + k * 9.0, 0.0, 3.0 + (k % 2) * 1.6), base + Vector3(-40, 0, 3))
			ped.velocity = Vector3(3, 0, 0)
		await frames(12)
		await shot("far", base + Vector3(-12, 1.7, 5), base + Vector3(30, 1.0, 4), 22)
	if wanted.is_empty() or wanted.has("palms"):
		await shot("palms_street", base + Vector3(-22, 1.7, 0.5), base + Vector3(40, 5.0, 0), 55)
		var near: Node3D = null
		for p: Node3D in world.find_children("PalmTree*", "Node3D", true, false):
			if p.scene_file_path.contains("PalmTree") and (near == null or p.global_position.distance_to(base) < near.global_position.distance_to(base)):
				near = p
		if near != null:
			var top := near.global_position + Vector3(0, 10.0 * near.scale.y, 0)
			await shot("palm_crown", top + Vector3(-5.5, -2.0, 4.5), top + Vector3(0, -0.4, 0), 45)
			await shot("palm_under", near.global_position + Vector3(-3.4, 1.6, 3.0), top + Vector3(0, -2.0, 0), 70)
	if wanted.is_empty() or wanted.has("fire"):
		var c := cars[2]
		c.apply_hit_damage(c.health - 200.0, c.global_position + Vector3(0, 0.2, 0), world.player)
		await frames(60)
		await shot("burning", c.global_transform * Vector3(4.2, 1.8, 5.0), c.global_transform * Vector3(0, 0.9, 0.4), 45)
		c.apply_hit_damage(500.0, c.global_position + Vector3(0, 0.2, 0), world.player)
		CarFire.of(c).fuse = 0.1
		await frames(14)
		await shot("blast", c.global_transform * Vector3(7.2, 2.6, 8.0), c.global_transform * Vector3(0, 1.2, 0), 50)
		await frames(120)
		await shot("shell", c.global_position + Vector3(4.5, 1.9, 5.0), c.global_position + Vector3(0, 0.7, 0), 45)
	await AudioDirector.quit_game(self)
