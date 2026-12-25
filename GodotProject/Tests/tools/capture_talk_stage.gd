extends SceneTree
## T-CINE-01 - pictures of Sam's opening talk with two passers-by on the mark, as one contact sheet.
## Before: UW_STAGE_SABOTAGE=open (no stage rule). OUT=<png>
func _initialize() -> void:
	_run()

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func _run() -> void:
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	current_scene = w
	var st := w.get_node("Story") as StoryMissions
	await ticks(120)
	w.player.global_position = st.marker.global_position + Vector3(0, 0.2, 0)
	while st.manager == null or st.manager.state != MissionManager.State.RUNNING:
		await physics_frame
	await ticks(60)
	var sam := (st.set_root.get_node("Sam") as Node3D).global_position
	w.player.global_position = sam + Vector3(8, 0.2, 0)
	await ticks(20)
	var peds := w.get_node("Pedestrians") as PedestrianSystem
	peds.spawn_at(Vector2i(1, 6), 1, sam + Vector3(1.5, 0.15, 0.1), Vector3.ZERO, 1)
	peds.spawn_at(Vector2i(1, 6), 1, sam + Vector3(-1.1, 0.15, 0), Vector3.ZERO, -1)
	w.player.global_position = sam + Vector3(3.0, 0.2, 0)
	var shots: Array[Image] = []
	var seen := ""
	var since := 0
	var next := 20
	for i in 60 * 60:
		await physics_frame
		if not is_instance_valid(st.dialogue_cam):
			if not shots.is_empty():
				break
			continue
		if st._line[1] != seen:
			seen = st._line[1]
			since = 0
			next = 20
		since += 1
		if seen != "" and since >= next and shots.size() < 9:
			next = since + 110
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.resize(640, 360)
			img.convert(Image.FORMAT_RGB8)
			shots.append(img)
			print("[SHOT] %d %s: %s" % [shots.size(), st._line[0], seen])
	var sheet := Image.create(640 * 3, 360 * int(ceil(shots.size() / 3.0)), false, Image.FORMAT_RGB8)
	for k in shots.size():
		sheet.blit_rect(shots[k], Rect2i(0, 0, 640, 360), Vector2i(k % 3 * 640, k / 3 * 360))
	sheet.save_png(OS.get_environment("OUT"))
	quit()
