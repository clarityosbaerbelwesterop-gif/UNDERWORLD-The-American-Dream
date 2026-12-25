extends SceneTree
## T-OW-23 - pictures of the queue behind the player's van on the street of the buyer (Downtown Los Angeles):
## 1 the first car has stopped a car length back, 2 it swings out over the free lane, 3 it is past, the next waits.
##   UW_CAPTURE_DIR=/abs/dir   UW_CITY=LA|NY
## The street is played without drawing in between; only the kept moments are rendered.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out == "":
		out = "/tmp/uw_traffic_queue"
	DirAccess.make_dir_recursive_absolute(out)
	var city := "NY" if OS.get_environment("UW_CITY") == "NY" else "LA"
	var road := 7 if city == "LA" else 3
	var w := (load("res://Scenes/World/%s_World.tscn" % city) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	Engine.max_physics_steps_per_frame = 30
	RenderingServer.render_loop_enabled = false
	var tr := w.get_node("Traffic") as TrafficSystem
	var streamer := w.get_node("WorldStreamer") as WorldStreamer
	tr.max_cars = 0
	for i in 3:
		await process_frame
	(w.get_node("Weather") as Weather).set_rain(0.0)
	(w.get_node("TimeOfDay") as TimeOfDay).day_minutes = 1.0e6
	for hud in ["HUD", "WorldHUD"]:
		(w.get_node(hud) as CanvasLayer).visible = false
	var a := Vector2i(road, 3)
	var b := Vector2i(road, 4)
	var spot := WorldLayout.lane_point(a, b, 0.55)
	w.player.global_position = spot + Vector3(-5.0, 0.4, 0)
	w.player.visible = false
	for i in 1800:
		await physics_frame
		if i > 60 and streamer.settled():
			break
	var van := streamer.make_car("VH_Van_01", Transform3D(Basis.IDENTITY, spot + Vector3.UP * 0.1))
	w.vehicles_root.add_child(van)
	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.far = 1500.0
	w.add_child(cam)
	cam.make_current()
	cam.look_at_from_position(spot + Vector3(9.5, 4.2, 12.0), spot + Vector3(0.6, 0.6, -7.0))
	for t: float in [0.32, 0.20, 0.10]:
		tr._spawn_car(a, b, WorldLayout.lane_point(a, b, t), Vector3(0, 0, 1))
		tr.drivers[-1]["next"] = Vector2i(road, 5)
		(tr.drivers[-1]["car"] as Vehicle).linear_velocity = Vector3(0, 0, 4)
	var first: Vehicle = tr.drivers[0]["car"]
	var seen := 0
	var still := 0
	for i in 3600:
		await physics_frame
		if not is_instance_valid(first):
			break
		still = still + 1 if absf(first.forward_speed) < 0.2 else 0
		var z := first.global_position.z - van.global_position.z
		if (seen == 0 and still > 120) or (seen == 1 and z > -6.0) or (seen == 2 and z > 9.0):
			seen += 1
			RenderingServer.render_loop_enabled = true
			Engine.max_physics_steps_per_frame = 1
			for k in 6:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("%s_queue_%d.png" % [city, seen]))
			print("[QUEUE] %s %d: first car %.1f m behind the van (centre to centre)" % [city, seen, -z])
			RenderingServer.render_loop_enabled = false
			Engine.max_physics_steps_per_frame = 30
			if seen == 3:
				break
	WorldLayout.set_city("LA")
	quit(0 if seen == 3 else 1)
