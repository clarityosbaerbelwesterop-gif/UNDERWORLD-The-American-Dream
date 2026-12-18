extends SceneTree
## T-BUILD-02b / T-OW-11 (C1/C6) - how much street life does the CAMERA see? The logs said "10 cars,
## 18 pedestrians" around Jason, yet the street shots looked empty. This tool counts what is in the
## frame with the same measure as Tests/test_street_life.gd (StreetView.count_seen: inside the view
## frustum, closer than 150 m, a free sight line through the static world) and the same set-up: lens in
## a lane centre 1.6 m up, Jason waiting on the sidewalk 5 m to the side and hidden (in the lane he holds
## up the cars behind him; his broken LODs cut across the lens, REQ_L12_JASON_LOD), HUD hidden, clock
## held, dry weather, 15 s to fill the street, then 24 samples over 12 s. The PNG is the sampled frame
## whose count is closest to the average - a typical moment, not the best one.
##   UW_CAPTURE_DIR=/abs/dir Tools/godot_phase8_capture.sh --renderer fwdplus --res 1280x720 \
##       --script res://Tests/tools/capture_street_life.gd
## Before/after of T-OW-11: run once with UW_TRAFFIC_SABOTAGE=uniform UW_PEDS_SABOTAGE=uniform (the
## old even spread) and once without. Prints [STREET_LIFE] <city> <shot> alive / in view avg, min, max.

const SAMPLES := 24                                     # one every 0.5 s = 12 s per street
var out := "/tmp/uw_street_life"

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func seconds(t: float) -> void:
	for i in int(t * 60.0):
		await physics_frame

func _street(city: String, w: WorldRoot, cam: Camera3D, name: String, at: Vector3, look: Vector3) -> void:
	var streamer := w.get_node("WorldStreamer") as WorldStreamer
	var tr := w.get_node("Traffic") as TrafficSystem
	var pd := w.get_node("Pedestrians") as PedestrianSystem
	w.player.global_position = Vector3(at.x + 5.0, 0.5, at.z)
	cam.fov = 62.0
	cam.global_position = at
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	for i in 600:
		await physics_frame
		if streamer.pending.is_empty():
			break
	await seconds(15.0)
	var counts: Array[int] = []
	var shots: Array[Image] = []
	var c_all: Array[int] = []
	var p_all: Array[int] = []
	for k in SAMPLES:
		await seconds(0.5)
		var c := int(StreetView.count_seen(cam, tr.active_cars())["n"])
		var p := int(StreetView.count_seen(cam, pd.alive())["n"])
		c_all.append(c)
		p_all.append(p)
		counts.append(c + p)
		await process_frame
		shots.append(root.get_viewport().get_texture().get_image())
	var c_avg := float(c_all.reduce(func(s, v): return s + v, 0)) / SAMPLES
	var p_avg := float(p_all.reduce(func(s, v): return s + v, 0)) / SAMPLES
	var best := 0
	for k in SAMPLES:
		if absf(counts[k] - (c_avg + p_avg)) < absf(counts[best] - (c_avg + p_avg)):
			best = k
	shots[best].save_png(out.path_join("street_life_%s_%s.png" % [city, name]))
	print("[STREET_LIFE] %s %s alive cars %d peds %d | in view cars avg %.1f min %d max %d | peds avg %.1f min %d max %d | frame %d: %d cars %d peds" % [
		city, name, tr.drivers.size(), pd.peds.size(), c_avg, c_all.min(), c_all.max(), p_avg, p_all.min(), p_all.max(),
		best, c_all[best], p_all[best]])

func _city(scene: String, city: String, streets: Array) -> void:
	var w := (load(scene) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(3)
	w.player.visible = false
	for hud in ["HUD", "WorldHUD"]:
		var l := w.get_node_or_null(hud) as CanvasLayer
		if l != null:
			l.visible = false
	(w.get_node("Weather") as Weather).set_rain(0.0)
	(w.get_node("TimeOfDay") as TimeOfDay).day_minutes = 1.0e6     # hold the city's start hour
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.far = 3000.0
	for s in streets:
		await _street(city, w, cam, s[0], s[1], s[2])
	w.queue_free()
	await frames(10)

func _run() -> void:
	var d := OS.get_environment("UW_CAPTURE_DIR")
	if d != "":
		out = d
	DirAccess.make_dir_recursive_absolute(out)
	await _city("res://Scenes/World/LA_World.tscn", "LA", [
		["street", Vector3(-82.0, 1.6, 70.0), Vector3(-84.0, 4.0, -90.0)],
		["street_turned", Vector3(-82.0, 1.6, 70.0), Vector3(-80.0, 4.0, 230.0)]])
	await _city("res://Scenes/World/NY_World.tscn", "NY", [
		["brownstones", Vector3(-82.0, 1.6, -150.0), Vector3(-84.0, 5.0, -300.0)],
		["flatbush", Vector3(-82.0, 1.6, 70.0), Vector3(-84.0, 5.0, -90.0)]])
	WorldLayout.set_city("LA")
	quit(0)
