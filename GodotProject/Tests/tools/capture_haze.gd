extends SceneTree
## T-LOOK-04 (C12, GPU report item 6) - before/after shots of the open-world haze. Same cameras as the
## GPU report: LA aerial at golden hour (report shot 06), LA street at golden hour, LA aerial at midday
## (control: midday was not criticised), NY aerial + brownstone street on an overcast afternoon.
## The clock is held, weather is dry, so only the fog differs between two runs.
##   UW_CAPTURE_DIR=/abs/dir Tools/godot_phase8_capture.sh --renderer fwdplus --res 1280x720 \
##       --script res://Tests/tools/capture_haze.gd
## Writes <dir>/haze_<shot>.png and prints the live fog density per shot.

var out := "/tmp/uw_haze"

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _world(scene: String, hour: float) -> WorldRoot:
	var w := (load(scene) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(3)
	var wx := w.get_node_or_null("Weather") as Weather
	if wx != null:
		wx.set_rain(0.0)
		wx.intensity = 0.0
	for hud in ["HUD", "WorldHUD"]:        # world look only: no minimap / money / clock in the frame
		var l := w.get_node_or_null(hud) as CanvasLayer
		if l != null:
			l.visible = false
	w.player.visible = false          # the camera stands where Jason stands; his broken LODs (REQ_L12_JASON_LOD) cut across the lens
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	tod.day_minutes = 1.0e6           # hold the clock
	tod.weather_fog = 1.0
	tod.set_hour(hour)
	return w

func _shot(w: WorldRoot, cam: Camera3D, name: String, at: Vector3, look: Vector3, fov: float, hour: float) -> void:
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	tod.set_hour(hour)
	var streamer := w.get_node("WorldStreamer") as WorldStreamer
	w.player.global_position = Vector3(at.x, 0.5, at.z)
	for i in 120:
		await process_frame
		if streamer.pending.is_empty():
			break
	await frames(10)
	cam.fov = fov
	cam.global_position = at
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	await frames(25)
	root.get_viewport().get_texture().get_image().save_png(out.path_join("haze_%s.png" % name))
	var env := (w.get_node("Lighting/WorldEnvironment") as WorldEnvironment).environment
	print("[HAZE_SHOT] %s %s fog_density %.5f visibility %.0f m colour %s" % [name, tod.clock_text(), env.fog_density,
		3.912 / maxf(env.fog_density, 0.000001), str(env.fog_light_color)])

func _run() -> void:
	var d := OS.get_environment("UW_CAPTURE_DIR")
	if d != "":
		out = d
	DirAccess.make_dir_recursive_absolute(out)
	var w := await _world("res://Scenes/World/LA_World.tscn", 18.6)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.far = 3000.0
	await _shot(w, cam, "la_aerial_golden", Vector3(-150, 140, 120), Vector3(-30, 0, -40), 60.0, 18.6)
	await _shot(w, cam, "la_street_golden", Vector3(-82.0, 1.6, 70.0), Vector3(-84.0, 4.0, -90.0), 62.0, 18.6)
	await _shot(w, cam, "la_aerial_midday", Vector3(-150, 140, 120), Vector3(-30, 0, -40), 60.0, 12.0)
	w.queue_free()
	await frames(10)
	var ny := await _world("res://Scenes/World/NY_World.tscn", 13.0)
	var cny := Camera3D.new()
	ny.add_child(cny)
	cny.far = 3000.0
	# same cameras as capture_world_ny.gd (aerial, street_brownstones)
	await _shot(ny, cny, "ny_aerial_overcast", Vector3(-150, 120, 120), Vector3(-30, 0, -40), 60.0, 13.0)
	await _shot(ny, cny, "ny_street_overcast", Vector3(-82.0, 1.6, -150.0), Vector3(-84.0, 5.0, -300.0), 62.0, 13.0)
	WorldLayout.set_city("LA")
	quit(0)
