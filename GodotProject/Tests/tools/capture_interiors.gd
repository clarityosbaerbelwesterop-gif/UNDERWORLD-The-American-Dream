extends SceneTree
## T-OW-19 evidence: the walk-in shops in the running LA world.
##   UW_CAPTURE_DIR=/tmp/x Tools/godot_phase8_capture.sh --renderer fwdplus --res 1280x720 --script res://Tests/tools/capture_interiors.gd
## UW_SHOTS=street,liquor,... limits the list.
var out := "user://captures/interiors"
var w: WorldRoot
var cam: Camera3D

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _site(key: String) -> Dictionary:
	var it := w.get_node("Interiors") as InteriorSystem
	for s: String in it.config.tapes.sites:
		if it.index[s].type.key == key:
			return it.index[s]
	return {}

func shot(name: String, site: Dictionary, eye: Vector3, at: Vector3, hour := 15.0, jason := Vector3.INF) -> void:
	var want := OS.get_environment("UW_SHOTS")
	if want != "" and not name in want.split(","):
		return
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	tod.set_hour(hour)
	tod._place_lamps()
	w.player.visible = jason != Vector3.INF
	w.player.global_position = site.xform * (jason if jason != Vector3.INF else Vector3(eye.x, 0.17, eye.z))
	w.player.velocity = Vector3.ZERO
	var it := w.get_node("Interiors") as InteriorSystem
	for i in 400:
		await process_frame
		if it.open_sites.has(site.id) and (not site.type.has("clerks") or is_instance_valid(it.open_sites[site.id].clerk)):
			break
	cam.global_position = site.xform * eye
	cam.look_at(site.xform * at)
	cam.make_current()
	await frames(40)
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("[INTERIOR_CAP] ", name)

func _run() -> void:
	await process_frame
	if OS.get_environment("UW_CAPTURE_DIR") != "":
		out = OS.get_environment("UW_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	w = (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(10)
	w.player.health.invulnerable = true
	w.get_node("WorldHUD").visible = false
	cam = Camera3D.new()
	cam.fov = 68.0
	cam.far = 1500.0
	root.add_child(cam)
	var l := _site("liquor")
	var c := _site("cleaners")
	var g := _site("garage")
	await shot("liquor_street", l, Vector3(2.5, 1.7, 11.0), Vector3(0, 1.6, 4.0))
	await shot("liquor_in", l, Vector3(0.6, 1.75, 4.5), Vector3(-2.0, 1.2, -1.5), 15.0, Vector3(-1.9, 0.17, 2.4))
	await shot("liquor_clerk", l, Vector3(-1.2, 1.7, 1.2), Vector3(-5.0, 1.3, 2.6))
	await shot("liquor_aisle", l, Vector3(2.65, 1.6, 2.9), Vector3(2.65, 1.2, -4.5))
	await shot("liquor_office", l, Vector3(-3.1, 1.7, -1.4), Vector3(-4.2, 0.7, -4.6))
	await shot("liquor_night", l, Vector3(3.0, 1.7, 12.0), Vector3(0, 1.6, 4.0), 22.0)
	await shot("cleaners_street", c, Vector3(-2.2, 1.7, 10.0), Vector3(0, 1.6, 3.0))
	await shot("cleaners_in", c, Vector3(-0.5, 1.7, 3.5), Vector3(0.6, 1.1, -1.5))
	await shot("cleaners_back", c, Vector3(2.4, 1.7, -0.2), Vector3(4.2, 0.9, -2.8))
	await shot("garage_in", g, Vector3(3.6, 1.7, 3.6), Vector3(-2.5, 0.8, -3.6))
	quit(0)
