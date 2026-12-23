extends SceneTree
## T-UI-06 evidence: scouting and still pictures of the title world.
## UW_VIEWS="x,y,z>x,y,z@fov;..." films free views instead of the shots.
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	UWSettings.load_and_apply(self)
	var w := TitleWorld.new()
	root.add_child(w)
	await w.ready_to_show
	w._veil.visible = false
	w.set_process(false)
	for i in 60:
		await process_frame
	var views: Array = []
	if OS.get_environment("UW_VIEWS") != "":
		for v in OS.get_environment("UW_VIEWS").split(";"):
			var a := v.split("@")
			var p := a[0].split(">")
			var vec := func(s: String) -> Vector3: return Vector3(float(s.split(",")[0]), float(s.split(",")[1]), float(s.split(",")[2]))
			views.append({"name": "view%d" % views.size(), "from": [vec.call(p[0]), vec.call(p[1])], "to": [vec.call(p[0]), vec.call(p[1])], "fov": float(a[1])})
	else:
		for s: Dictionary in TitleWorld.SHOTS:
			views.append(s)
	for s in views:
		w._frame(s, 0.5)
		for i in 14:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png(out.path_join(s.name + ".png"))
		print("[TITLE_CAP] ", s.name)
	quit()
