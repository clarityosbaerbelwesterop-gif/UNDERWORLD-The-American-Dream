extends SceneTree
## T-VEG-02 - Brooklyn street tree before/after in engine (Forward Plus, NY overcast 13:00, dry, no HUD,
## Jason hidden). Each frame is taken twice with the world frozen in between: once with the street
## trees the NY cells place today (SM_Veg_OakTree_01, a Californian live oak at scale 0.55-0.75) and
## once with every kerb tree swapped at runtime for SM_Veg_PlaneTree_01 (London plane) the way
## REQ_L9_NY_STREET_TREE.md proposes it to L9: scale 0.8-0.9 (from the oak's 0.55-0.75), turned to the
## road like the streetlights (crown over the road, cut back on the facade side) +-10 degrees. Trees in
## the yards stay oaks. The swap exists only in this capture; the cells change when L9 changes the
## pick in build_world_la.gd.
##   UW_CAPTURE_DIR=/abs/dir Tools/godot_phase8_capture.sh --renderer fwdplus --res 1280x720 \
##       --script res://Tests/tools/capture_street_tree.gd
## Writes <dir>/before/street_tree_<shot>.png and <dir>/after/street_tree_<shot>.png.
const OAK := "SM_Veg_OakTree_01"
const PLANE := "res://Assets/Environment/Vegetation/SM_Veg_PlaneTree_01/SM_Veg_PlaneTree_01.glb"
var out := "/tmp/uw_street_tree"

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _find_oaks(n: Node, acc: Array) -> void:
	if n.scene_file_path.contains(OAK):
		acc.append(n)
		return
	for c in n.get_children():
		_find_oaks(c, acc)

## The way to the road from a kerb tree pit (1 m behind the kerb = 6 m from a road centre line), or
## ZERO for a tree that does not stand in a pit (yards, parks).
func _to_road(g: Vector3) -> Vector3:
	var rx := WorldLayout.road_coord(roundi((g.x - WorldLayout.ORIGIN) / WorldLayout.PITCH))
	var rz := WorldLayout.road_coord(roundi((g.z - WorldLayout.ORIGIN) / WorldLayout.PITCH))
	if absf(absf(g.x - rx) - (WorldLayout.ROAD_HALF + 1.0)) < 0.6:
		return Vector3(-signf(g.x - rx), 0.0, 0.0)
	if absf(absf(g.z - rz) - (WorldLayout.ROAD_HALF + 1.0)) < 0.6:
		return Vector3(0.0, 0.0, -signf(g.z - rz))
	return Vector3.ZERO

## Puts a plane tree on every loaded kerb oak (oak hidden). Returns the new instances.
func _swap(w: WorldRoot, plane: PackedScene) -> Array:
	var oaks: Array = []
	_find_oaks(w, oaks)
	var made: Array = []
	for o in oaks:
		var oak := o as Node3D
		var to_road := _to_road(oak.global_position)
		if to_road == Vector3.ZERO:
			continue
		var t := plane.instantiate() as Node3D
		oak.get_parent().add_child(t)
		t.global_position = oak.global_position
		# the oak's own random turn, folded to +-10 degrees: the same jitter on both pictures' runs
		t.rotation.y = atan2(to_road.x, to_road.z) + wrapf(oak.global_rotation.y, -PI, PI) / PI * deg_to_rad(10.0)
		t.scale = Vector3.ONE * (0.8 + clampf((oak.scale.x - 0.55) / 0.2, 0.0, 1.0) * 0.1)
		oak.visible = false
		made.append(t)
	return made

func _unswap(w: WorldRoot, made: Array) -> void:
	for t in made:
		(t as Node).queue_free()
	var oaks: Array = []
	_find_oaks(w, oaks)
	for o in oaks:
		(o as Node3D).visible = true

func _save(sub: String, name: String) -> void:
	DirAccess.make_dir_recursive_absolute(out.path_join(sub))
	root.get_viewport().get_texture().get_image().save_png(out.path_join(sub).path_join("street_tree_%s.png" % name))

func _run() -> void:
	var d := OS.get_environment("UW_CAPTURE_DIR")
	if d != "":
		out = d
	var plane := load(PLANE) as PackedScene
	var w := (load("res://Scenes/World/NY_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(3)
	var wx := w.get_node_or_null("Weather") as Weather
	if wx != null:
		wx.set_rain(0.0)
		wx.intensity = 0.0
	for hud in ["HUD", "WorldHUD"]:
		var l := w.get_node_or_null(hud) as CanvasLayer
		if l != null:
			l.visible = false
	w.player.visible = false
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	tod.day_minutes = 1.0e6           # hold the clock
	tod.set_hour(13.0)
	var streamer := w.get_node("WorldStreamer") as WorldStreamer
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.far = 3000.0
	var shots := [
		# the GPU report's brownstone street (same camera as capture_world_ny / capture_street_life)
		["brownstones", Vector3(-82.0, 1.6, -150.0), Vector3(-84.0, 5.0, -300.0), 62.0],
		# on the sidewalk, along the line of tree pits
		["sidewalk", Vector3(-75.8, 1.7, -150.0), Vector3(-78.6, 4.0, -215.0), 62.0],
		# over the street, so the crowns read against the houses
		["above", Vector3(-58.0, 24.0, -140.0), Vector3(-84.0, 2.0, -205.0), 60.0],
	]
	for s in shots:
		var at: Vector3 = s[1]
		w.player.global_position = Vector3(-82.0, 0.5, at.z)   # Jason on the road centre line, hidden
		for i in 120:
			await process_frame
			if streamer.pending.is_empty():
				break
		for i in 300:                     # 5 s: traffic and pedestrians fill in
			await physics_frame
		cam.fov = s[3]
		cam.global_position = at
		cam.look_at(s[2], Vector3.UP)
		cam.make_current()
		Engine.time_scale = 0.0           # same frame for both pictures
		await frames(20)
		_save("before", s[0])
		var made := _swap(w, plane)
		await frames(20)
		_save("after", s[0])
		print("[STREET_TREE] %s kerb oaks swapped %d (plane scale 0.8-0.9, turned to the road +-10 deg)" % [s[0], made.size()])
		_unswap(w, made)
		Engine.time_scale = 1.0
		await frames(5)
	WorldLayout.set_city("LA")
	quit(0)
