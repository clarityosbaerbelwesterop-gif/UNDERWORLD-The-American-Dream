extends SceneTree
## T-UI-03 evidence (GPU-report bug 16): the open-world HUD at the window size the capture runs at.
## Same street and line as the acceptance drive video (the subtitle ran across the ammo counter and
## the health bar sat on the minimap at 960x540). Run once per window size:
##   UW_CAPTURE_DIR=/tmp/x Tools/godot_phase8_capture.sh --renderer fwdplus --res 960x540 --script res://Tests/tools/capture_hud_scale.gd
##   UW_CAPTURE_DIR=/tmp/x Tools/godot_phase8_capture.sh --renderer fwdplus --res 1920x1080 --script res://Tests/tools/capture_hud_scale.gd

const LINE := "She said the audition went great. They always say that."
var out := "user://captures/hud_scale"

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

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
	var hud := w.get_node("HUD") as HUD
	whud.show_subtitle("", LINE)
	whud.objective_label.text = "Deliver the package to the Harbor District"
	hud.weapon_label.text = "PISTOL"
	await frames(6)
	var size := root.get_visible_rect().size
	var name := "hud_%dx%d" % [int(size.x), int(size.y)]
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("[HUD_CAP] ", name, " canvas scale ", hud.root_control.scale.x)
	quit(0)
