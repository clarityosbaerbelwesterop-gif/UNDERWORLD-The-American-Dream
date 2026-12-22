extends SceneTree
## T-LOOK-07 before/after shots of the M01 "Dead Drop" garage (inside, bay, flank door) and one
## Calloway Ave street view, through the real entry scene. Same cameras on every commit, no HUD,
## no Jason in frame, so two runs can be compared side by side.
##
##   UW_CAPTURE_DIR=/abs/dir UW_SHOT_PREFIX=after Tools/godot_phase8_capture.sh --renderer fwdplus \
##       --res 1280x720 --script res://Tests/tools/capture_garage_m01.gd
##
## Renderer: whatever the wrapper names (lavapipe in the cloud = software Vulkan, not a GPU look).

var out := "/tmp/uw_garage_capture"
var prefix := "shot"

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(cam: Camera3D, name: String, at: Vector3, look: Vector3, fov: float = 62.0) -> void:
	cam.fov = fov
	cam.global_position = at
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	await frames(30)
	root.get_viewport().get_texture().get_image().save_png(out.path_join("%s_%s.png" % [prefix, name]))
	print("[GARAGE_SHOT] ", prefix, " ", name)

func _run() -> void:
	var d := OS.get_environment("UW_CAPTURE_DIR")
	if d != "":
		out = d
	var p := OS.get_environment("UW_SHOT_PREFIX")
	if p != "":
		prefix = p
	DirAccess.make_dir_recursive_absolute(out)
	var main := str(ProjectSettings.get_setting("application/run/main_scene"))
	var game := (load(main) as PackedScene).instantiate()
	root.add_child(game)
	if not await preload("res://Tests/tools/title_input.gd").dead_drop(game):
		quit(1)
		return
	await frames(30)
	var level := game.get_node("LA_CallowayAve") as Node3D
	for layer in game.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var player := level.get_node("Player") as Node3D
	player.visible = false
	var shell := level.find_child("Bldg_GarageM01", true, false) as Node3D
	if shell == null:
		push_error("garage shell Bldg_GarageM01 not found")
		quit(1)
		return
	var g := shell.global_position
	var cam := Camera3D.new()
	level.add_child(cam)
	# The bay faces west (-X); the flank door is in the north (+Z) wall at x = g.x - 2.
	await _shot(cam, "garage_inside_from_bay", g + Vector3(-4.0, 1.65, -1.2), g + Vector3(4.5, 1.1, 1.5), 70.0)
	await _shot(cam, "garage_inside_from_back", g + Vector3(3.6, 1.7, 3.2), g + Vector3(-4.5, 1.0, -3.0), 70.0)
	await _shot(cam, "garage_forecourt", g + Vector3(-15.0, 2.0, -7.0), g + Vector3(0.0, 2.0, 0.0), 60.0)
	await _shot(cam, "garage_north_side", g + Vector3(-7.0, 1.7, 11.0), g + Vector3(-1.0, 1.4, 5.0), 62.0)
	await _shot(cam, "calloway_street", Vector3(-20.0, 1.7, 70.0), Vector3(-20.0, 1.5, 0.0), 62.0)
	quit(0)
