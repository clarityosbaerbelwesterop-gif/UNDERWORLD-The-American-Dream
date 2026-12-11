extends SceneTree
## T-BLDG-03 review shots: M01 garage (outside + inside) and the stucco shop in the real level.
##
##   UW_CAPTURE_DIR=/abs/dir Tools/godot_phase8_capture.sh --renderer fwdplus \
##       --script res://Tests/tools/capture_garage_m01.gd --res 1280x720
##
## Loads Scenes/Levels/LA_CallowayAve.tscn on its own (no menu, no mission). Run it once on the
## old and once on the new GLBs for a before/after; lavapipe, so judge shape, scale and
## clipping - not the final lighting.

var out_dir := "/tmp/uw_garage_capture"
var cam: Camera3D

func _initialize() -> void:
	var d := OS.get_environment("UW_CAPTURE_DIR")
	if d != "":
		out_dir = d
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(name: String) -> void:
	await frames(6)
	var img := root.get_viewport().get_texture().get_image()
	var p := out_dir.path_join(name + ".png")
	img.save_png(p)
	print("[CAP] wrote ", p, " ", img.get_size())

func look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.make_current()

func _find(n: Node, want: String) -> Node:
	if n.name == want:
		return n
	for c in n.get_children():
		var r := _find(c, want)
		if r != null:
			return r
	return null

func _run() -> void:
	var level := (load("res://Scenes/Levels/LA_CallowayAve.tscn") as PackedScene).instantiate()
	root.add_child(level)
	for n in ["Player", "MissionManager"]:          # keep the shot still: no input, no mission timers
		var x := level.get_node_or_null(n)
		if x != null:
			x.process_mode = Node.PROCESS_MODE_DISABLED
	await frames(20)
	cam = Camera3D.new()
	cam.fov = 62.0
	level.add_child(cam)
	var garage := _find(level, "Bldg_GarageM01") as Node3D
	if garage == null:
		push_error("[CAP] Bldg_GarageM01 not found")
		quit(1)
		return
	var g := garage.global_position
	var fwd := garage.global_basis.z.normalized()      # kit front (bay) = local +Z (TD-004)
	var side := garage.global_basis.x.normalized()
	print("[CAP] garage at ", g, " bay dir ", fwd)
	look(g + fwd * 15.0 + side * 7.0 + Vector3(0, 3.2, 0), g + Vector3(0, 2.0, 0))
	await shot("garage_outside")
	look(g + fwd * 4.6 + Vector3(0, 1.7, 0), g - fwd * 4.0 + Vector3(0, 1.0, 0))
	await shot("garage_inside_bench")
	look(g - fwd * 3.5 + side * 3.5 + Vector3(0, 1.7, 0), g + fwd * 5.0 + Vector3(0, 1.4, 0))
	await shot("garage_inside_out")
	var shop := _find(level, "Bldg_Shop_03") as Node3D
	if shop != null:
		var s := shop.global_position
		var sf := shop.global_basis.z.normalized()
		look(s + sf * 13.0 + shop.global_basis.x * 6.0 + Vector3(0, 2.4, 0), s + Vector3(0, 3.0, 0))
		await shot("shop_front")
	quit(0)
