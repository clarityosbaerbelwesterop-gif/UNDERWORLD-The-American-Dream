extends SceneTree
## T-OW-04 - open-world New York (Brooklyn) in engine (Forward Plus, NY overcast grade): aerial,
## brownstone street, Flatbush, BK downtown.
## T-BUILD-02 (2026-12-14): each shot now waits until ambient traffic and pedestrians have built up
## around the new position (up to 15 s). Before, the shot came < 1 s after the teleport, so the
## streets looked empty although the game runs 10 cars and 18 pedestrians there (measured).
##   UW_CAPTURE_DIR=/abs/dir Tools/godot_phase8_capture.sh --renderer fwdplus --res 1280x720 \
##       --script res://Tests/tools/capture_world_ny.gd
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
	w.player.visible = false        # street cameras stand at Jason's head; his broken LODs (REQ_L12_JASON_LOD) cut across the lens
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
		var tr := w.get_node("Traffic") as TrafficSystem
		var pd := w.get_node("Pedestrians") as PedestrianSystem
		for i in 900:                                     # let traffic drive in (spawns 70-170 m out)
			await physics_frame
			if i > 360 and tr.drivers.size() >= tr.max_cars - 2 and pd.peds.size() >= 12:
				break
		cam.fov = s[3]
		cam.global_position = p
		cam.look_at(s[2], Vector3.UP)
		cam.make_current()
		await frames(25)
		root.get_viewport().get_texture().get_image().save_png(out.path_join("NY_World_%s.png" % s[0]))
		print("[WORLD_SHOT] ", s[0], " cells loaded ", streamer.loaded.size(), " traffic ", (w.get_node("Traffic") as TrafficSystem).drivers.size(),
			" peds ", (w.get_node("Pedestrians") as PedestrianSystem).peds.size())
	quit(0)
