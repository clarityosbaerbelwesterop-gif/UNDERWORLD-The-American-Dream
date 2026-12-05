extends SceneTree
## T-OW-01 - open-world LA in engine (Forward Plus, golden hour, LA grade): aerial over East
## Hollow, street level, Crestmont toward the San Ardo hills, Downtown, the minimap HUD.
##   UW_CAPTURE_DIR=/abs/dir Tools/godot_phase8_capture.sh --renderer fwdplus --res 1280x720 \
##       --script res://Tests/tools/capture_world.gd
func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out == "":
		out = "/tmp/uw_world"
	DirAccess.make_dir_recursive_absolute(out)
	var w := (load("res://Scenes/World/NY_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(20)
	var streamer := w.get_node("WorldStreamer") as WorldStreamer
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.far = 3000.0
	var shots := [
		["aerial", Vector3(-150, 120, 120), Vector3(-30, 0, -40), 60.0],
		["street_brownstones", Vector3(-82.0, 1.6, -150.0), Vector3(-84.0, 5.0, -300.0), 62.0],
		["street_flatbush", Vector3(-82.0, 1.6, 70.0), Vector3(-84.0, 5.0, -90.0), 62.0],
		["downtown_bk", Vector3(120, 25, 40), Vector3(230, 10, -60), 62.0],
	]
	for s in shots:
		var p: Vector3 = s[1]
		w.player.global_position = Vector3(p.x, 0.5, p.z)   # stream around the shot
		for i in 90:
			await process_frame
			if streamer.pending.is_empty():
				break
		await frames(10)
		cam.fov = s[3]
		cam.global_position = p
		cam.look_at(s[2], Vector3.UP)
		cam.make_current()
		await frames(25)
		root.get_viewport().get_texture().get_image().save_png(out.path_join("NY_World_%s.png" % s[0]))
		print("[WORLD_SHOT] ", s[0], " cells loaded ", streamer.loaded.size(), " traffic ", (w.get_node("Traffic") as TrafficSystem).drivers.size(),
			" peds ", (w.get_node("Pedestrians") as PedestrianSystem).peds.size())
	quit(0)
