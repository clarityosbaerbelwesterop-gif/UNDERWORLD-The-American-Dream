# UNDERWORLD - the HUD scales with the window (T-UI-03, GPU-report bug 16).
#   godot --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_hud_scale.gd
# The open world's two HUD layers (combat HUD + world HUD) and the pause menu are built side by side
# inside a SubViewport, the way LA_World holds them, and the SubViewport is set to real window
# sizes. Every check reads the controls' screen rectangles, not the layout constants:
#   1. uniform scale s = min(w / 1920, h / 1080); each layer's canvas covers the window exactly
#   2. every read-out keeps its share of the screen at 960x540, 1280x720, 1920x1080 and 3840x2160
#   3. no two read-outs that can be on screen together overlap - 16:9, 21:9, 16:10, 4:3 and 5:4,
#      every label filled with long text, the subtitle at its Large size over several lines
#   4. every read-out lies inside the window
#   5. the subtitle band hugs a short line, stops at its maximum width, and the combat HUD's
#      subtitles go to the world HUD's band in the open world (never two bands)
#   6. crosshair, GPS marker and pause panel land where they should at half scale
#   7. the combat HUD on its own (story level M01, no world HUD) keeps the same rules
# Negative controls (debug builds): UW_HUD_SABOTAGE=scale (no scaling, the band never hugs) and
# UW_HUD_SABOTAGE=layout (the minimap back on top of the health bar) -> FAIL.
extends SceneTree

const WATCHDOG := 60 * 120
const SIZES_169 := [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(3840, 2160)]
const SIZES_OTHER := [Vector2i(2560, 1080), Vector2i(1920, 1200), Vector2i(1024, 768), Vector2i(1280, 1024)]
const LONG_SUB := "She said the audition went great. They always say that, and then nobody calls back for a month and I am the one who drives them home again."
const SHARE_TOL := 0.002          # 0.2 % of the window
const OVERLAP_TOL := 1.0          # px^2: touching edges are fine

var failures: Array[String] = []
var _frames := 0
var _done := false

func check(cond: bool, msg: String) -> void:
	if cond:
		print("[GPTEST][PASS] ", msg)
	else:
		print("[GPTEST][FAIL] ", msg)
		failures.append(msg)

func _initialize() -> void:
	_run_all()

func _process(_d: float) -> bool:
	_frames += 1
	if _frames > WATCHDOG and not _done:
		print("[GPTEST][FAIL] watchdog")
		quit(1)
	return false

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _run_all() -> void:
	await frames(2)
	await _build_world()
	await test_scale_share_and_overlap()
	await test_subtitle_band()
	await test_crosshair_marker_menu()
	await test_combat_hud_alone()
	UWSettings.values["subtitle_size"] = 1
	_done = true
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[GPTEST]   - ", f)
		quit(1)

# --- fixture -------------------------------------------------------------------

var sv: SubViewport
var hud: HUD
var whud: WorldHUD
var menu: PauseMenu
var cam: Camera3D
var target: Node3D

func _viewport(size: Vector2i) -> SubViewport:
	var v := SubViewport.new()
	v.size = size
	v.own_world_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(v)
	return v

func _build_world() -> void:
	sv = _viewport(Vector2i(1920, 1080))
	var world := Node3D.new()          # HUD, WorldHUD and PauseMenu are siblings, as in LA_World
	world.name = "World"
	sv.add_child(world)
	cam = Camera3D.new()
	cam.current = true
	world.add_child(cam)
	target = Node3D.new()
	target.position = Vector3(2.0, 0.0, -12.0)
	world.add_child(target)
	hud = HUD.new()
	hud.name = "HUD"
	world.add_child(hud)
	whud = WorldHUD.new()
	whud.name = "WorldHUD"
	world.add_child(whud)
	menu = PauseMenu.new()
	menu.name = "PauseMenu"
	world.add_child(menu)
	await frames(3)
	_fill(hud, whud)

## Long but realistic text in every read-out, the subtitle at its Large size.
func _fill(h: HUD, w: WorldHUD) -> void:
	UWSettings.values["frame_times"] = true
	h._on_settings_applied()
	h.frame_label.text = "Bild: 100.7 ms   ·   Spitze: 500.0 ms"
	h.control_hints.text = "[L3]  Vollgas\n[B]  Gas weg\n[Linker Stick runter]  Hochziehen\n[Linker Stick hoch]  Nase senken\n[Linker Stick links / Linker Stick rechts]  Rollen"
	h.control_hints.show()
	h.control_hints.reset_size()
	h.health_label.text = "100"
	h.weapon_label.text = "ASSAULT RIFLE"
	h.ammo_label.text = "999 / 999"
	h.objective_label.text = "Follow the courier to the drop and collect the package"
	UWSettings.values["subtitle_size"] = 2
	if w != null:
		w.cash_label.text = "$9,999,999"
		w.stars_label.text = "★★★★★"
		w.timer_label.text = "12:59"
		w.clock_label.text = "23:59"
		w.notice_label.text = "MISSION FAILED - The courier got away"
		w.objective_label.text = "Deliver the package to the Harbor District before the timer runs out"
		w.area_label.text = "Downtown Brooklyn"
		UWSettings.style_subtitle(w.subtitle_label)
	UWSettings.style_subtitle(h.subtitle_label)
	h._on_subtitle("MARCUS", LONG_SUB)

func _resize(v: SubViewport, size: Vector2i) -> void:
	v.size = size
	await frames(3)                     # size_changed -> fit, then the containers sort

## The read-outs that can be on screen together, by name (only the ones drawing something count).
func _elements(h: HUD, w: WorldHUD) -> Dictionary:
	var d := {"health": h.get_node("Root/HealthBox"), "weapon": h.weapon_label, "ammo": h.ammo_label,
		"objective_top": h.objective_label, "subtitle_combat": h.subtitle_label, "frame_times": h.frame_label,
		"controller": h.control_hints}
	if w != null:
		d.merge({"minimap": w.map, "cash": w.cash_label, "stars": w.stars_label, "timer": w.timer_label,
			"clock": w.clock_label, "notice": w.notice_label, "objective": w.objective_label,
			"area": w.area_label, "subtitle": w.subtitle_label})
	var out := {}
	for k in d:
		var c := d[k] as Control
		if c == null or not c.is_visible_in_tree():
			continue
		if c is Label and (c as Label).text.strip_edges() == "":
			continue
		out[k] = HudLayout.screen_rect(c)
	return out

func _overlaps(r: Dictionary) -> Array:
	var bad := []
	var keys := r.keys()
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			var a := r[keys[i]] as Rect2
			var b := r[keys[j]] as Rect2
			var x := a.intersection(b)
			if x.get_area() > OVERLAP_TOL:
				bad.append("%s/%s %.0fx%.0f px" % [keys[i], keys[j], x.size.x, x.size.y])
	return bad

func _outside(r: Dictionary, size: Vector2i) -> Array:
	var bad := []
	var view := Rect2(Vector2(-0.5, -0.5), Vector2(size) + Vector2.ONE)
	for k in r:
		if not view.encloses(r[k] as Rect2):
			bad.append("%s %s" % [k, r[k]])
	return bad

func _norm(r: Dictionary, size: Vector2i) -> Dictionary:
	var out := {}
	var v := Vector2(size)
	for k in r:
		var q := r[k] as Rect2
		out[k] = Rect2(q.position / v, q.size / v)
	return out

func _check_roots(size: Vector2i, roots: Array, tag: String) -> void:
	var s := minf(size.x / 1920.0, size.y / 1080.0)
	var bad := []
	for c in roots:
		var root_c := c as Control
		if root_c == null:
			bad.append("a layer has no canvas root")
			continue
		var r := HudLayout.screen_rect(root_c)
		if absf(root_c.scale.x - s) > 1e-4 or absf(root_c.scale.y - s) > 1e-4 \
				or r.position.length() > 0.5 or (r.size - Vector2(size)).length() > 1.0:
			bad.append("%s scale %.3f rect %s" % [root_c.name, root_c.scale.x, r])
	check(bad.is_empty(), "%s %dx%d: canvas scaled by %.3f and covering the window %s" % [tag, size.x, size.y, s, bad])

# --- 1-4. scale, share, overlap, inside ----------------------------------------

func test_scale_share_and_overlap() -> void:
	print("[GPTEST] == open world HUDs: scale, share of the screen, no overlap, on screen")
	await _resize(sv, Vector2i(1920, 1080))
	_fill(hud, whud)
	await frames(2)
	var ref := _elements(hud, whud)
	check(ref.size() >= 13, "reference 1920x1080: %d read-outs drawing (%s)" % [ref.size(), ", ".join(ref.keys())])
	check(not ref.has("subtitle_combat") and ref.has("subtitle"),
		"open world: the combat HUD's subtitle went to the world HUD's band (one band on screen)")
	_check_roots(Vector2i(1920, 1080), [hud.root_control, whud.root_control, menu.get_node_or_null("Root")], "1080p")
	var o := _overlaps(ref)
	check(o.is_empty(), "1920x1080: no two read-outs overlap %s" % [o])
	var out := _outside(ref, Vector2i(1920, 1080))
	check(out.is_empty(), "1920x1080: every read-out inside the window %s" % [out])
	var ref_n := _norm(ref, Vector2i(1920, 1080))
	for size in SIZES_169 + SIZES_OTHER:
		await _resize(sv, size)
		_fill(hud, whud)
		await frames(2)
		var r := _elements(hud, whud)
		_check_roots(size, [hud.root_control, whud.root_control, menu.get_node_or_null("Root")], "open world")
		o = _overlaps(r)
		check(o.is_empty(), "%dx%d: no two read-outs overlap %s" % [size.x, size.y, o])
		out = _outside(r, size)
		check(out.is_empty(), "%dx%d: every read-out inside the window %s" % [size.x, size.y, out])
		if size in SIZES_169:
			var n := _norm(r, size)
			var drift := []
			for k in ref_n:
				if not n.has(k):
					drift.append("%s missing" % k)
					continue
				var a := ref_n[k] as Rect2
				var b := n[k] as Rect2
				var d := maxf(maxf(absf(a.position.x - b.position.x), absf(a.position.y - b.position.y)),
					maxf(absf(a.size.x - b.size.x), absf(a.size.y - b.size.y)))
				if d > SHARE_TOL:
					drift.append("%s %.1f%%" % [k, d * 100.0])
			check(drift.is_empty(), "%dx%d: every read-out keeps its 1080p share of the screen (tol %.1f%%) %s"
				% [size.x, size.y, SHARE_TOL * 100.0, drift])

# --- 5. subtitle band ----------------------------------------------------------

func test_subtitle_band() -> void:
	print("[GPTEST] == subtitle band hugs its line, stops at its maximum width")
	for size in [Vector2i(960, 540), Vector2i(1920, 1080)]:
		await _resize(sv, size)
		var s := minf(size.x / 1920.0, size.y / 1080.0)
		whud.show_subtitle("", "Hey.")
		await frames(2)
		var r := HudLayout.screen_rect(whud.subtitle_label)
		check(r.size.x > 0.0 and r.size.x < 200.0 * s,
			"%dx%d: a short line gets a short band (%.0f px wide, max %.0f)" % [size.x, size.y, r.size.x, 200.0 * s])
		check(absf(r.get_center().x - size.x * 0.5) <= 1.0,
			"%dx%d: the band is centred (%.1f px off)" % [size.x, size.y, r.get_center().x - size.x * 0.5])
		whud.show_subtitle("MARCUS", LONG_SUB)
		await frames(2)
		r = HudLayout.screen_rect(whud.subtitle_label)
		var line := whud.subtitle_label.get_line_height() * s
		check(absf(r.size.x - HudLayout.SUB_MAX_W * s) <= 1.0 and whud.subtitle_label.get_line_count() >= 2,
			"%dx%d: a long line stops at %.0f px and wraps (%.0f px, %d lines)"
			% [size.x, size.y, HudLayout.SUB_MAX_W * s, r.size.x, whud.subtitle_label.get_line_count()])
		var obj := HudLayout.screen_rect(whud.objective_label)
		check(obj.end.y <= r.position.y + 0.5 and r.end.y <= size.y - (HudLayout.SUB_BOTTOM - 1.0) * s and line > 0.0,
			"%dx%d: the objective line sits above the %d-line band (objective ends %.0f, band starts %.0f)"
			% [size.x, size.y, whud.subtitle_label.get_line_count(), obj.end.y, r.position.y])

# --- 6. crosshair, marker, pause panel -----------------------------------------

func test_crosshair_marker_menu() -> void:
	print("[GPTEST] == crosshair, GPS marker and pause panel at half scale")
	menu.panel.visible = true
	await _resize(sv, Vector2i(1920, 1080))
	var p_ref := HudLayout.screen_rect(menu.panel)
	await _resize(sv, Vector2i(960, 540))
	var p := HudLayout.screen_rect(menu.panel)
	check(p.get_center().distance_to(Vector2(480, 270)) <= 2.0,
		"960x540: the pause panel is centred (%.1f px off)" % p.get_center().distance_to(Vector2(480, 270)))
	check(absf(p.size.y / 540.0 - p_ref.size.y / 1080.0) <= SHARE_TOL and absf(p.size.x / 960.0 - p_ref.size.x / 1920.0) <= SHARE_TOL,
		"960x540: the pause panel keeps its 1080p share (%.3f vs %.3f of the height)" % [p.size.y / 540.0, p_ref.size.y / 1080.0])
	menu.panel.visible = false
	hud._process(0.0)
	var ch := hud.crosshair.get_global_transform_with_canvas().origin
	check(ch.distance_to(Vector2(480, 270)) <= 1.0, "960x540: the crosshair sits on the screen centre (%s)" % ch)
	var line_px := (hud.crosshair.get_node("L") as Control).size.y * hud.root_control.scale.y
	check(line_px >= 0.999, "960x540: crosshair lines stay at least 1 screen pixel thick (%.2f px)" % line_px)
	hud.camera = cam
	hud.set("_marker_target", target)
	hud._process(0.0)
	var expected := cam.unproject_position(target.global_position + Vector3(0, 2.0, 0))
	var got := hud.marker.get_global_transform_with_canvas() * Vector2(20, 17)
	check(hud.marker.visible and got.distance_to(expected) <= 2.0,
		"960x540: the GPS marker sits on the projected target (%.1f px off)" % got.distance_to(expected))
	hud.set("_marker_target", null)

# --- 7. combat HUD alone (story level) -----------------------------------------

func test_combat_hud_alone() -> void:
	print("[GPTEST] == combat HUD on its own (M01 story level, no world HUD)")
	var v := _viewport(Vector2i(1920, 1080))
	var h := HUD.new()
	h.name = "HUD"
	v.add_child(h)
	await frames(3)
	_fill(h, null)
	await frames(2)
	var ref := _elements(h, null)
	check(ref.has("subtitle_combat"), "story level: the combat HUD shows its own subtitle band")
	var ref_n := _norm(ref, Vector2i(1920, 1080))
	for size in [Vector2i(960, 540), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		await _resize(v, size)
		_fill(h, null)
		await frames(2)
		var r := _elements(h, null)
		_check_roots(size, [h.root_control], "story level")
		var o := _overlaps(r)
		check(o.is_empty(), "story level %dx%d: no two read-outs overlap %s" % [size.x, size.y, o])
		var out := _outside(r, size)
		check(out.is_empty(), "story level %dx%d: every read-out inside the window %s" % [size.x, size.y, out])
		if size == Vector2i(960, 540):
			var sub := (_norm(r, size).get("subtitle_combat", Rect2()) as Rect2)
			var sub_ref := ref_n["subtitle_combat"] as Rect2
			check(absf(sub.size.x - sub_ref.size.x) <= SHARE_TOL and absf(sub.position.y - sub_ref.position.y) <= SHARE_TOL,
				"story level 960x540: the subtitle band keeps its 1080p share (%.3f vs %.3f wide)" % [sub.size.x, sub_ref.size.x])
	v.queue_free()
	await frames(1)
