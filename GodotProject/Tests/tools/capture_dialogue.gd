extends SceneTree
## T-OW-08 - the dialogue two-shot of M00 (Sam at the hangar) in engine (lavapipe).
func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out == "":
		out = "/tmp/uw_dialogue"
	DirAccess.make_dir_recursive_absolute(out)
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(5)
	var st := w.get_node("Story") as StoryMissions
	(w.get_node("TimeOfDay") as TimeOfDay).day_minutes = 1.0e6
	w.player.global_position = st.marker.global_position + Vector3(0, 0.3, 0)
	await frames(60)
	print("[DIALOGUE_SHOT] active ", st.is_active(), " obj ", st.manager.objective_text() if st.manager else "-")
	var sam := st.set_root.get_node("Sam") as Node3D
	w.player.global_position = sam.global_position + Vector3(1.8, 0.3, 0.6)
	for i in 600:
		await physics_frame
		if st.dialogue_cam != null:
			break
	print("[DIALOGUE_SHOT] obj ", st.manager.objective_text() if st.manager else "-")
	await frames(20)
	root.get_viewport().get_texture().get_image().save_png(out.path_join("M00_Sam_twoshot.png"))
	print("[DIALOGUE_SHOT] cam ", st.dialogue_cam != null)
	quit(0)
