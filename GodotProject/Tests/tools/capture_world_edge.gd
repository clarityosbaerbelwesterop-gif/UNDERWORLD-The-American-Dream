extends SceneTree
## T-QA-28 - the end of the land in pictures: what Jason sees 30 m before it, the step over it, the title, and
## where the game puts him and his car. UW_CAPTURE_DIR, UW_CITY=LA|NY.
func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(shot: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(OS.get_environment("UW_CAPTURE_DIR").path_join(shot + ".png"))
	print("[EDGE_SHOT] ", shot)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_environment("UW_CAPTURE_DIR"))
	var city := "NY" if OS.get_environment("UW_CITY") == "NY" else "LA"
	var w := (load("res://Scenes/World/%s_World.tscn" % city) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(5)
	(w.get_node("TimeOfDay") as TimeOfDay).day_minutes = 1.0e6
	w.cash = 1000
	var p := w.player
	var rs := w.get_node("Respawn") as RespawnSystem
	var car := w.get_node("PlayerCar") as Vehicle
	p.facing_yaw = 0.0
	p.global_position = Vector3(0, 0.1, 1170)
	p.camera_rig.set_yaw(PI)
	await frames(30)
	await _shot(city + "_1_before_the_edge")
	p.global_position = Vector3(0, 0.1, 1196)
	car.global_position = Vector3(4, -14, 1210)          # his car went first
	rs.slowmo_seconds = 400.0
	Input.action_press(&"move_forward")
	while p.global_position.y > -2.0:
		await process_frame
	await _shot(city + "_2_over_the_edge")
	Input.action_release(&"move_forward")
	var hud := w.get_node("WorldHUD") as WorldHUD
	while hud.title_text() != "WASTED":
		await process_frame
	await frames(2)
	await _shot(city + "_3_title")
	rs.slowmo_seconds = 0.0
	while rs.busy:
		await process_frame
	await frames(40)
	await _shot(city + "_4_hospital")
	print("[EDGE_SHOT] car at ", car.global_position)
	p.global_position = car.global_position + Vector3(3.5, 0.2, 6.0)
	p.camera_rig.set_yaw(0.35)
	await frames(60)
	await _shot(city + "_5_his_car_at_home")
	quit(0)
