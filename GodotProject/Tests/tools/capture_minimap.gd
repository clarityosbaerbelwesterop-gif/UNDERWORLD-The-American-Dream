extends SceneTree
## T-UI-04 evidence (GPU-report bug 10): the minimap in the LA world at noon, the camera turned
## 55 degrees off north, once heading-up (default) and once north-up (setting off). Saves the full
## frame and a crop of the minimap for each.
##   UW_CAPTURE_DIR=/tmp/x Tools/godot_phase8_capture.sh --renderer fwdplus --res 1920x1080 --script res://Tests/tools/capture_minimap.gd

var out := "user://captures/minimap"

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(whud: WorldHUD, name: String) -> void:
	await frames(6)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	var r := HudLayout.screen_rect(whud.map)
	var crop := img.get_region(Rect2i(Vector2i(r.position.round()), Vector2i(r.size.round())))
	crop.save_png(out.path_join(name + "_map.png"))
	print("[MAP_CAP] ", name, " map rect ", r, " rot ", (whud.map as WorldHUD.Minimap).rot)

func _run() -> void:
	await process_frame
	var d := OS.get_environment("UW_CAPTURE_DIR")
	if d != "":
		out = d
	DirAccess.make_dir_recursive_absolute(out)
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(10)
	var tod := w.get_node_or_null("TimeOfDay") as TimeOfDay
	if tod != null:
		tod.set_hour(12.0)
		tod._place_lamps()
	var st := w.get_node("WorldStreamer") as WorldStreamer
	for i in 120:
		await process_frame
		if st.pending.is_empty():
			break
	await frames(30)
	var whud := w.get_node("WorldHUD") as WorldHUD
	w.player.camera_rig.set_yaw(deg_to_rad(-55.0))
	UWSettings.values["minimap_rotate"] = true
	await _shot(whud, "minimap_heading_up")
	UWSettings.values["minimap_rotate"] = false
	await _shot(whud, "minimap_north_up")
	UWSettings.values["minimap_rotate"] = true
	quit(0)
