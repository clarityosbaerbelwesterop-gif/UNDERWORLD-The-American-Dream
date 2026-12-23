extends SceneTree
## T-LOOK-11 - the land between the houses, close, across a yard and from a roof. UW_CITY=LA|NY, UW_CAPTURE_DIR.
##   Tools/godot_phase8_capture.sh --renderer fwdplus --res 1280x720 --script res://Tests/tools/capture_ground.gd
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	var city := "NY" if OS.get_environment("UW_CITY") == "NY" else "LA"
	var w := (load("res://Scenes/World/%s_World.tscn" % city) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	for layer in w.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var cam := Camera3D.new()
	w.add_child(cam)
	var streamer := w.get_node("WorldStreamer") as WorldStreamer
	var shots := {
		"yard": [Vector3(-42, 1.7, -42), Vector3(-20, 0.6, -46)], "close": [Vector3(-42, 1.6, -38), Vector3(-40.4, 0.0, -36)],
		"roof": [Vector3(-60, 26, -20), Vector3(-30, 0, -60)], "north": [Vector3(-42, 1.7, -210), Vector3(-20, 1.0, -215)],
		"harbor": [Vector3(-42, 1.7, 210), Vector3(-10, 1.0, 222)], "east": [Vector3(210, 1.7, 42), Vector3(228, 0.8, 34)]}
	var only := OS.get_environment("UW_SHOTS").split(",", false)
	for n in shots:
		if not only.is_empty() and not only.has(n):
			continue
		w.player.global_position = shots[n][0] + Vector3(0, -1.2, 3)
		w.player.visible = false
		cam.global_position = shots[n][0]
		cam.look_at(shots[n][1])
		cam.make_current()
		for i in 40:
			await process_frame
		var began := Time.get_ticks_msec()
		while not streamer.pending.is_empty() and Time.get_ticks_msec() - began < 30000:
			await process_frame
		for i in 12:
			await process_frame
		root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [city, n]))
		print("[GROUND] ", city, " ", n)
	quit()
