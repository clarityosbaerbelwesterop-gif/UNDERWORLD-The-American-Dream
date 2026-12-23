extends SceneTree
## T-MIS-07 - Dead Drop's opening in engine: two pictures of each of its three shots and the hand-over.
func _initialize() -> void:
	_run()

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	GameBoot.return_scene = "res://Scenes/World/LA_World.tscn"      # past the menu
	var boot := (load("res://Scenes/Game_M01.tscn") as PackedScene).instantiate()
	root.add_child(boot)
	var o: MissionOpening = null
	for i in 2000:
		await process_frame
		var found := root.find_children("*", "MissionOpening", true, false)
		if not found.is_empty():
			o = found[0]
			break
	print("[OPENING] found ", o != null)
	var number := 0
	for at: float in [0.9, 2.7, 3.6, 5.2, 6.4, 7.6]:
		while is_instance_valid(o) and o._at < at:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png(out.path_join("opening_%d.png" % number))
		number += 1
	for i in 40:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out.path_join("opening_%d_play.png" % number))
	quit(0)
