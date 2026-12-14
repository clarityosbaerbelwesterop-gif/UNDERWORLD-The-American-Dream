extends SceneTree
## T-LOOK-OWN-TEXTURES: before/after look shots, same cameras and clock, no HUD, no Jason in frame.
## Based on capture_haze.gd (Claude Code, T-LOOK-04: clock held, dry weather, player hidden).
##   UW_CAPTURE_DIR=/tmp/uw-shots UW_SHOT_PREFIX=look_before Tools/godot_phase8_capture.sh --renderer fwdplus \
##       --res 1280x720 --script res://Tests/tools/capture_look_ab.gd
## Renderer is Forward Plus on lavapipe (CPU): good for the look, never for FPS.
var out := "/tmp/uw_look_ab"
var prefix := "look"

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _world(hour: float) -> WorldRoot:
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(3)
	var wx := w.get_node_or_null("Weather") as Weather
	if wx != null:
		wx.set_rain(0.0)
		wx.intensity = 0.0
	for hud in ["HUD", "WorldHUD"]:
		var l := w.get_node_or_null(hud) as CanvasLayer
		if l != null:
			l.visible = false
	w.player.visible = false
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	tod.day_minutes = 1.0e6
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
	root.get_viewport().get_texture().get_image().save_png(out.path_join("%s_%s.png" % [prefix, name]))
	print("[LOOK_SHOT] ", prefix, " ", name, " ", tod.clock_text())

func _run() -> void:
	var d := OS.get_environment("UW_CAPTURE_DIR")
	if d != "":
		out = d
	var p := OS.get_environment("UW_SHOT_PREFIX")
	if p != "":
		prefix = p
	DirAccess.make_dir_recursive_absolute(out)
	var w := await _world(12.5)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.far = 3000.0
	await _shot(w, cam, "street_midday", Vector3(-82.0, 1.6, 70.0), Vector3(-84.0, 4.0, -90.0), 62.0, 12.5)
	await _shot(w, cam, "street_low_midday", Vector3(-80.0, 0.9, 45.0), Vector3(-92.0, 0.6, -20.0), 70.0, 12.5)
	await _shot(w, cam, "street_golden", Vector3(-82.0, 1.6, 70.0), Vector3(-84.0, 4.0, -90.0), 62.0, 18.0)
	await _shot(w, cam, "aerial_midday", Vector3(-150, 140, 120), Vector3(-30, 0, -40), 60.0, 12.5)
	quit(0)
