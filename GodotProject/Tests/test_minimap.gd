extends SceneTree
## T-UI-04 (GPU report bug 10) - the minimap shows the city as it is built and turns with the camera.
##   1. heading-up: what the camera looks at is straight up, what is right of it is right (8 headings),
##      the N marker shows world north, the options switch gives north-up
##   2. range: 150 m on foot, opening to 240 m in a fast car
##   3. footprints: every building of the builder's JSON (LA and NY) is drawn, on its lot, none on a road
##   4. in the LA world: the live minimap follows the active camera and the setting
## Negative controls (debug builds only):
##   UW_MINIMAP_SABOTAGE=rotation (or 1) -> the map turns the wrong way          -> FAIL (1, 4)
##   UW_MINIMAP_SABOTAGE=footprints      -> rects read as centres, not corners   -> FAIL (3)
const HZ := 60.0
const M := WorldHUD.Minimap
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func seconds(s: float) -> void:
	for i in int(s * HZ):
		await physics_frame

func _initialize() -> void:
	_run()

func _run() -> void:
	print("[GPTEST] == minimap (T-UI-04)")
	await process_frame                # the root window enters the tree after _initialize
	UWSettings.values = UWSettings.DEFAULTS.duplicate(true)
	_heading_up()
	_range()
	_footprints()
	await _in_world()
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)

# --- 1. heading-up -----------------------------------------------------------------------------
func _heading_up() -> void:
	var c := Vector2(115, 115)
	var k := 115.0 / 150.0
	var focus := Vector3(12, 0, -40)
	var worst_up := 0.0
	var worst_right := 0.0
	for i in 8:
		var a := TAU * i / 8.0
		var fwd := Vector3(sin(a), 0, -cos(a))        # i = 0 north (-Z), i = 2 east (+X)
		var right := Vector3(cos(a), 0, sin(a))       # the camera's right hand
		var r := M.rotation_for(fwd)
		var ahead := M.map_point(focus + fwd * 50.0, focus, r, k, c)
		var side := M.map_point(focus + right * 50.0, focus, r, k, c)
		worst_up = maxf(worst_up, ahead.distance_to(c + Vector2(0, -50.0 * k)))
		worst_right = maxf(worst_right, side.distance_to(c + Vector2(50.0 * k, 0)))
	check(worst_up < 0.01, "what the camera looks at is straight up on the map, 8 headings (worst %.3f px off)" % worst_up)
	check(worst_right < 0.01, "what is right of the camera is right on the map, not mirrored (worst %.3f px off)" % worst_right)
	var s := Vector2(230, 230)
	var n_up := M.north_marker(0.0, s)
	var n_east := M.north_marker(M.rotation_for(Vector3(1, 0, 0)), s)
	check(n_up.distance_to(Vector2(115, 10)) < 0.01, "north-up: the N marker sits at the top of the rim %s" % str(n_up))
	check(n_east.distance_to(Vector2(10, 115)) < 0.01, "looking east: the N marker sits on the left rim %s" % str(n_east))
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 2, 0), Vector3(10, 2, 0))     # looking east
	check(UWSettings.DEFAULTS.get("minimap_rotate", false) == true, "the map turns with the camera by default")
	var on := M.view_rotation(cam)
	UWSettings.values["minimap_rotate"] = false
	var off := M.view_rotation(cam)
	UWSettings.values["minimap_rotate"] = true
	check(absf(angle_difference(on, -PI * 0.5)) < 0.001 and absf(off) < 1e-6,
		"setting on: looking east turns the map a quarter turn (%.3f), off: north-up (%.3f)" % [on, off])
	cam.free()
	var pnl := UWSettings.build_panel()
	var row: CheckButton = null
	for n in pnl.find_children("*", "CheckButton", true, false):
		if String(n.get_meta("uw_key", "")) == "minimap_rotate":
			row = n
	check(row != null and row.button_pressed, "the options panel has the switch \"%s\"" % (row.text if row != null else "?"))
	pnl.free()

# --- 2. range ----------------------------------------------------------------------------------
func _range() -> void:
	var foot := M.range_for_speed(0.0)
	var jog := M.range_for_speed(6.0)
	var city := M.range_for_speed(19.0)
	var fast := M.range_for_speed(30.0)
	var flat_out := M.range_for_speed(80.0)
	check(is_equal_approx(foot, 150.0) and is_equal_approx(jog, 150.0), "on foot the map shows 150 m to the edge (%.0f / %.0f)" % [foot, jog])
	check(city > 150.0 and city < 240.0, "at 19 m/s (68 km/h) the range is in between (%.0f m)" % city)
	check(is_equal_approx(fast, 240.0) and is_equal_approx(flat_out, 240.0), "from 30 m/s (108 km/h) it shows 240 m, never more (%.0f / %.0f)" % [fast, flat_out])

# --- 3. footprints -----------------------------------------------------------------------------
func _footprints() -> void:
	for c in ["LA", "NY"]:
		WorldLayout.set_city(c)
		var want := 0
		for b in WorldLayout.data().get("buildings", []):
			if ((b as Dictionary).get("rect", []) as Array).size() == 4:
				want += 1
		var rects := M.footprints()
		var off_lot := 0
		var example := ""
		for r in rects:
			var on_lot := false
			for bz in WorldLayout.BLOCKS:
				for bx in WorldLayout.BLOCKS:
					if WorldLayout.block_rect(bx, bz).grow(0.5).encloses(r):
						on_lot = true
			if not on_lot:
				off_lot += 1
				if example == "":
					example = str(r)
		check(want > 100 and rects.size() == want, "%s: every building of the builder's JSON is on the map (%d of %d)" % [c, rects.size(), want])
		check(off_lot == 0, "%s: every footprint sits on a building lot, none on a road (%d off, e.g. %s)" % [c, off_lot, example])
	WorldLayout.set_city("LA")

# --- 4. the live minimap in the LA world -------------------------------------------------------
func _in_world() -> void:
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await seconds(2.0)
	var hud := w.get_node_or_null("WorldHUD") as WorldHUD
	check(hud != null and hud.map != null and hud.map.is_visible_in_tree(), "the LA world shows a minimap")
	if hud == null or hud.map == null:
		return
	var mm := hud.map as M
	var p := w.focus_position()
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.look_at_from_position(p + Vector3(0, 3, 0), p + Vector3(10, 3, 0))    # looking east
	cam.make_current()
	await process_frame
	await process_frame
	var rot_on := mm.rot
	UWSettings.values["minimap_rotate"] = false
	await process_frame
	await process_frame
	var rot_off := mm.rot
	UWSettings.values["minimap_rotate"] = true
	check(absf(angle_difference(rot_on, -PI * 0.5)) < 0.01, "in the world: the camera looks east, the minimap turns a quarter turn (%.3f, -1.571 expected)" % rot_on)
	check(absf(rot_off) < 1e-6, "in the world: setting off, the minimap stays north-up (%.3f)" % rot_off)
	check(is_equal_approx(mm.range_m, 150.0), "in the world: on foot the minimap shows 150 m (%.1f)" % mm.range_m)
	w.queue_free()
	await process_frame
