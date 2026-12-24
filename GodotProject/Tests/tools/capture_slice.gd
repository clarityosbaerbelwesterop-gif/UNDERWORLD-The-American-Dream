extends SceneTree
## Core Rework, stage 3 (benchmark): the Brooklyn block of the bank job - Fulton between the avenues at
## x = 168 and x = 252, the bank "Holloway & Stern Savings" on its south side - from fixed cameras by
## day and by night. The same cameras are shot before and after every pass over the block, so the
## pictures can be laid side by side.
##   UW_CAPTURE_DIR=/abs/dir [UW_SLICE_HOURS=13,22.5] [UW_SLICE_ONLY=bank_front,east]
##   godot --path GodotProject --rendering-method forward_plus --script res://Tests/tools/capture_slice.gd
## Software renderer on this machine: looks only, never frame rates.
const SHOTS := [
	["west", Vector3(171.0, 1.65, -86.5), Vector3(245.0, 5.0, -90.0), 58.0],            # along the street, from the corner
	["bank_front", Vector3(190.0, 1.65, -76.5), Vector3(189.0, 5.5, -101.0), 62.0],     # the bank from the far sidewalk
	["sidewalk", Vector3(214.0, 1.65, -91.0), Vector3(184.0, 2.6, -93.5), 55.0],        # where the crew waits
	["east", Vector3(249.0, 1.65, -82.0), Vector3(178.0, 4.5, -88.0), 58.0],            # along the street, the other way
	["north_side", Vector3(206.0, 1.65, -91.0), Vector3(218.0, 6.0, -70.0), 62.0],      # the houses across the street
	["roof", Vector3(162.0, 24.0, -58.0), Vector3(206.0, 0.0, -96.0), 55.0],            # the whole block from above
]

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out == "":
		out = "/tmp/uw_slice"
	DirAccess.make_dir_recursive_absolute(out)
	var hours: Array = []
	for h in OS.get_environment("UW_SLICE_HOURS").split(",", false):
		hours.append(float(h))
	if hours.is_empty():
		hours = [13.0, 22.5]
	var only := OS.get_environment("UW_SLICE_ONLY").split(",", false)
	var w := (load("res://Scenes/World/NY_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(20)
	w.player.visible = false
	w.player.input_enabled = false
	var streamer := w.get_node("WorldStreamer") as WorldStreamer
	var tod := w.get_node_or_null("TimeOfDay") as TimeOfDay
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.far = 3000.0
	w.player.global_position = Vector3(200.0, 0.5, -90.5)
	for i in 240:
		await process_frame
		if streamer.pending.is_empty() and i > 20:
			break
	var tr := w.get_node("Traffic") as TrafficSystem
	var pd := w.get_node("Pedestrians") as PedestrianSystem
	for i in 900:                                     # traffic drives in from 70-170 m away
		await physics_frame
		if i > 360 and tr.drivers.size() >= tr.max_cars - 2 and pd.peds.size() >= 12:
			break
	for h in hours:
		if tod != null:
			tod.day_minutes = 100000.0                # the clock stands while the block is shot
			tod.set_hour(h)
		await frames(30)                              # lamps, windows and exposure follow the hour
		for s in SHOTS:
			if not only.is_empty() and not only.has(s[0]):
				continue
			cam.fov = s[3]
			cam.global_position = s[1]
			cam.look_at(s[2], Vector3.UP)
			cam.make_current()
			await frames(12)
			var name := "slice_%s_%s.png" % [s[0], ("%04.1f" % h).replace(".", "")]
			root.get_viewport().get_texture().get_image().save_png(out.path_join(name))
			print("[SLICE_SHOT] ", name, " traffic ", tr.drivers.size(), " peds ", pd.peds.size())
	quit(0)
