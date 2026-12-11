extends SceneTree
## T-OW-06 - the same East Hollow street at 12:00, 18:30 and 22:30 (Forward Plus, lavapipe).
##   UW_CAPTURE_DIR=/abs/dir Tools/godot_phase8_capture.sh --renderer fwdplus --res 1280x720 \
##       --script res://Tests/tools/capture_daycycle.gd
func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out == "":
		out = "/tmp/uw_daycycle"
	DirAccess.make_dir_recursive_absolute(out)
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(3)                       # WorldRoot._enter_tree resolves the player once the tree runs
	w.player.global_position = Vector3(-82.0, 0.5, 70.0)
	await frames(90)
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	tod.day_minutes = 1.0e6
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.far = 3000.0
	cam.fov = 62.0
	cam.global_position = Vector3(-82.0, 1.6, 70.0)
	cam.look_at(Vector3(-84.0, 4.0, -90.0), Vector3.UP)
	cam.make_current()
	var wx := w.get_node_or_null("Weather") as Weather
	for h in [12.0, 18.6, 22.5, 21.0]:
		if h == 21.0 and wx != null:          # rainy night (T-OW-07)
			wx.ramp_seconds = 0.5
			wx.set_rain(1.0)
			await frames(60)
			wx.apply_wetness()
		tod.set_hour(h)
		tod._place_lamps()
		await frames(30)
		var tag := "rain_%02d00" % int(h) if h == 21.0 else "%02d00" % int(h)
		root.get_viewport().get_texture().get_image().save_png(out.path_join("LA_Street_%s.png" % tag))
		print("[DAY_SHOT] ", tod.clock_text(), " env ", tod.env_preset, " lamps ", tod.lit_lamps())
	quit(0)
