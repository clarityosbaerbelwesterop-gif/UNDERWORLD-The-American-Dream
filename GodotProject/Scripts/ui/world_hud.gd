# UNDERWORLD - open-world HUD layer (T-OW-01): minimap with roads, blocks and blips (side jobs,
# job target, police), cash, wanted stars, notices, side-job objective + timer, area name, and the
# ambient-dialogue subtitles. Built in code (like hud.gd); the combat HUD (health, ammo,
# crosshair) stays in hud.gd.
# T-UI-02: the read-outs live under `info_root` (and the WASTED title under `top_root`), so the
# player's "No HUD" setting hides them in one switch, independent of cinema mode; only the fade and
# the letterbox bars (they belong to the camera) stay. Subtitle size/background/on-off come from
# UWSettings and every subtitle stays up long enough to read.
# T-UI-03: everything sits on HudLayout's 1920x1080 reference canvas, scaled onto the window; the
# minimap leaves room for the combat HUD's health bar under it, the objective line and the subtitle
# band share one bottom-centre stack, and cash / stars / timer / clock one top-right stack.
class_name WorldHUD
extends CanvasLayer

const MAP_SIZE := HudLayout.MAP
const MAP_RANGE := 150.0        # metres from the centre to the map edge
var root_control: Control
var info_root: Control
var top_root: Control
var map_holder: Control
var map: Control
var cash_label: Label
var stars_label: Label
var notice_label: Label
var objective_label: Label
var timer_label: Label
var area_label: Label
var clock_label: Label
var subtitle_label: Label
var _world: WorldRoot
var _notice_t := 0.0
var _sub_t := 0.0
var _area_t := 0.0
var _area := ""
var _target := Vector3.ZERO
var _has_target := false
var _shown_cash := 0
var stars := 0

func _ready() -> void:
	layer = 5
	_build()
	add_to_group(UWSettings.GROUP)
	_on_settings_applied()
	await get_tree().process_frame
	_world = WorldRoot.of(self)
	if _world == null:
		return
	_world.cash_changed.connect(func(c: int, d: int, _r: String): _set_cash(c, d))
	_world.notice.connect(show_notice)
	_set_cash(_world.cash, 0)
	var wanted := _world.get_node_or_null("Wanted") as WantedSystem
	if wanted != null:
		wanted.level_changed.connect(func(s: int, _r: String): stars = s; _update_stars())
	var jobs := _world.get_node_or_null("SideJobs") as SideJobManager
	if jobs != null:
		jobs.objective.connect(func(t: String, p: Vector3):
			objective_label.text = t
			_target = p
			_has_target = t != "")
	var barks := _world.get_node_or_null("Barks") as BarkSystem
	if barks != null:
		barks.line.connect(show_subtitle)

## T-OW-08: cinema bars for dialogue cameras.
var _bars: Array = []
func set_letterbox(on: bool) -> void:
	if _bars.is_empty():
		for top in [true, false]:
			var r := ColorRect.new()
			r.color = Color(0, 0, 0, 1)
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
			r.anchor_left = 0.0
			r.anchor_right = 1.0
			r.offset_top = 0.0 if top else -96.0
			r.offset_bottom = 96.0 if top else 0.0
			root_control.add_child(r)
			root_control.move_child(r, 0)
			_bars.append(r)
	for r in _bars:
		(r as Control).visible = on
	set_hud_hidden(on)

## Cinema mode (dialogue bars, WASTED/BUSTED): only bars, titles and subtitles stay; the combat HUD
## (crosshair, ammo, health) and the world read-outs (cash, stars, clock, map, objective) step aside
## and come back exactly as they were.
func set_hud_hidden(on: bool) -> void:
	var parts: Array = [map, cash_label, stars_label, objective_label, timer_label, area_label, clock_label]
	var combat := get_parent().get_node_or_null("HUD") as CanvasLayer if get_parent() != null else null
	if on and _saved_vis.is_empty():
		for c in parts:
			_saved_vis[c] = (c as CanvasItem).visible
			(c as CanvasItem).visible = false
		if combat != null:
			_saved_vis[combat] = combat.visible
			combat.visible = false
	elif not on and not _saved_vis.is_empty():
		for c in _saved_vis:
			if is_instance_valid(c):
				c.visible = bool(_saved_vis[c])
		_saved_vis.clear()
var _saved_vis := {}

## T-OW-09: WASTED / BUSTED title and a full-screen fade (both run on real time, not game time).
var _title: Label
var _fade: ColorRect
func show_title(text: String, col: Color) -> void:
	if _title == null:
		_title = _label("", 104, col, HORIZONTAL_ALIGNMENT_CENTER)
		_title.name = "BigTitle"
		_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_title.offset_left = -600
		_title.offset_right = 600
		_title.offset_top = -80
		_title.offset_bottom = 80
		_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_title.add_theme_constant_override("outline_size", 14)
		top_root.add_child(_title)
	_title.add_theme_color_override("font_color", col)
	_title.text = text
	_title.visible = true
	set_hud_hidden(true)
	_title.modulate.a = 0.0
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_title, "modulate:a", 1.0, 0.35)

func hide_title() -> void:
	if _title != null and _title.visible:
		_title.visible = false
		set_hud_hidden(false)

func title_text() -> String:
	return _title.text if _title != null and _title.visible else ""

func fade_to(alpha: float, seconds: float) -> void:
	if _fade == null:
		_fade = ColorRect.new()
		_fade.name = "Fade"
		_fade.color = Color(0, 0, 0, 0)
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
		root_control.add_child(_fade)
	root_control.move_child(_fade, root_control.get_child_count() - 1)
	root_control.move_child(top_root, root_control.get_child_count() - 1)
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_fade, "color:a", alpha, seconds)

func fade_alpha() -> float:
	return _fade.color.a if _fade != null else 0.0

func letterbox_on() -> bool:
	return not _bars.is_empty() and (_bars[0] as Control).visible

## T-OW-02: a story mission's MissionManager drives the objective line, subtitles and the target blip.
var _mission: MissionManager
func bind_mission(m: MissionManager) -> void:
	_mission = m
	m.objective_text_changed.connect(func(t: String): objective_label.text = t)
	m.subtitle.connect(show_subtitle)
	m.mission_failed.connect(func(r: String): show_notice("MISSION FAILED - " + r, 3.0))
	objective_label.text = m.objective_text()

func _label(text: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _build() -> void:
	root_control = Control.new()
	root_control.name = "WorldHUDRoot"
	root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_control)
	# T-UI-03: laid out on the 1920x1080 reference canvas (HudLayout), scaled onto the window.
	HudLayout.fit(root_control)
	if not get_viewport().size_changed.is_connected(_on_view_resized):
		get_viewport().size_changed.connect(_on_view_resized)
	info_root = _layer("Info")
	map_holder = _layer("MapHolder")
	info_root.add_child(map_holder)
	map = Minimap.new()
	map.name = "Minimap"
	map.hud = self
	# Bottom-left, above the combat HUD's health bar (UW_HUD_SABOTAGE=layout: back on top of it).
	HudLayout.dock_bottom(map, false, MAP_SIZE, MAP_SIZE,
		HudLayout.MARGIN if HudLayout.sabotage("layout") else HudLayout.MAP_BOTTOM)
	map_holder.add_child(map)
	# Top-right: cash, wanted stars, side-job timer, clock - one stack, so lines never overlap.
	var top_right := VBoxContainer.new()
	top_right.name = "TopRight"
	top_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_right.add_theme_constant_override("separation", 0)
	top_right.anchor_left = 1.0
	top_right.anchor_right = 1.0
	top_right.offset_left = -HudLayout.MARGIN - 300.0
	top_right.offset_right = -HudLayout.MARGIN
	top_right.offset_top = 18.0
	top_right.offset_bottom = 18.0
	top_right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	info_root.add_child(top_right)
	cash_label = _label("$0", 30, Color(0.55, 0.95, 0.55), HORIZONTAL_ALIGNMENT_RIGHT)
	top_right.add_child(cash_label)
	stars_label = _label("", 30, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_RIGHT)
	top_right.add_child(stars_label)
	timer_label = _label("", 26, Color(1, 0.9, 0.5), HORIZONTAL_ALIGNMENT_RIGHT)
	top_right.add_child(timer_label)
	clock_label = _label("", 22, Color(0.9, 0.92, 0.95), HORIZONTAL_ALIGNMENT_RIGHT)
	top_right.add_child(clock_label)
	notice_label = _label("", 34, Color(1, 0.85, 0.3), HORIZONTAL_ALIGNMENT_CENTER)
	notice_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	notice_label.offset_left = -500
	notice_label.offset_right = 500
	notice_label.offset_top = 90
	notice_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	info_root.add_child(notice_label)
	# Bottom-centre: the side-job / mission objective above the subtitle band. One stack growing
	# upward, so a long subtitle pushes the objective up instead of covering it.
	var bottom := HudLayout.bottom_centre(info_root)
	objective_label = _label("", 24, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER)
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bottom.add_child(objective_label)
	subtitle_label = _label("", 22, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER)
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bottom.add_child(subtitle_label)
	UWSettings.set_subtitle(subtitle_label, "")
	# Bottom-right: area name under the combat HUD's ammo counter.
	area_label = _label("", 30, Color(1, 1, 1, 0.95), HORIZONTAL_ALIGNMENT_RIGHT)
	area_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	HudLayout.dock_bottom(area_label, true, HudLayout.RIGHT_W, HudLayout.AREA_H, HudLayout.MARGIN)
	info_root.add_child(area_label)
	top_root = _layer("Top")

## T-UI-03: the window changed size - put the canvas back on it.
func _on_view_resized() -> void:
	HudLayout.fit(root_control)

func _layer(n: String) -> Control:
	var c := Control.new()
	c.name = n
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if n != "MapHolder":
		root_control.add_child(c)
	return c

## UWSettings listener: "No HUD", minimap, subtitle size / background / on-off. The fade and the
## letterbox bars stay, they are part of the camera, not the HUD.
func _on_settings_applied() -> void:
	var v := UWSettings.values
	var on := bool(v.get("hud", true))
	info_root.visible = on
	top_root.visible = on
	map_holder.visible = bool(v.get("minimap", true))
	UWSettings.style_subtitle(subtitle_label)
	if not on or not bool(v.get("subtitles", true)):
		UWSettings.set_subtitle(subtitle_label, "")
	if not on:
		notice_label.text = ""

## Number of HUD elements actually drawn (visible in the tree with something to show): the
## zero-HUD proof counts this, not pixels by eye. Fade and letterbox bars are not HUD.
func drawn_elements() -> int:
	var n := 0
	for c in [map, cash_label, stars_label, notice_label, objective_label, timer_label, area_label, clock_label, subtitle_label, _title]:
		if c == null or not (c as CanvasItem).is_visible_in_tree():
			continue
		if c is Label and (c as Label).text.strip_edges() == "":
			continue
		n += 1
	return n

func _set_cash(c: int, d: int) -> void:
	_shown_cash = c
	cash_label.text = "$%s" % _thousands(c)
	if d > 0:
		show_notice("+$%s" % _thousands(d), 2.0)

static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

func _update_stars() -> void:
	stars_label.text = "★".repeat(stars) + "☆".repeat(maxi(0, 5 - stars)) if stars > 0 else ""

func show_notice(text: String, seconds := 3.0) -> void:
	if not bool(UWSettings.values.get("hud", true)):
		return		# zero HUD raises no toasts
	notice_label.text = text
	_notice_t = seconds

func show_subtitle(speaker: String, text: String) -> void:
	if not UWSettings.subtitles_on():
		UWSettings.set_subtitle(subtitle_label, "")
		return
	UWSettings.set_subtitle(subtitle_label, ("%s: %s" % [speaker, text]) if speaker != "" else text)
	_sub_t = UWSettings.subtitle_seconds(subtitle_label.text)

func area_name(pos: Vector3) -> String:
	if pos.z < WorldLayout.MIN_XZ:
		return "San Ardo Hills" if WorldLayout.city == "LA" else "Prospect Heights"
	var bx := clampi(int(floor((pos.x - WorldLayout.ORIGIN) / WorldLayout.PITCH)), 0, WorldLayout.BLOCKS - 1)
	var bz := clampi(int(floor((pos.z - WorldLayout.ORIGIN) / WorldLayout.PITCH)), 0, WorldLayout.BLOCKS - 1)
	return {"crestmont": "Crestmont Hills", "harbor": "Harbor District", "downtown": "Downtown", "east_hollow": "East Hollow",
		"park_slope": "Brownstone Row", "flatbush": "Flatbush", "bk_downtown": "Downtown Brooklyn", "waterfront": "The Waterfront"}[WorldLayout.zone(bx, bz)]

func _process(delta: float) -> void:
	if _notice_t > 0.0:
		_notice_t -= delta
		if _notice_t <= 0.0:
			notice_label.text = ""
	if _sub_t > 0.0:
		_sub_t -= delta
		if _sub_t <= 0.0:
			UWSettings.set_subtitle(subtitle_label, "")
	if _world == null:
		return
	var a := area_name(_world.focus_position())
	if a != _area:
		_area = a
		area_label.text = a
		_area_t = 4.0
	if _area_t > 0.0:
		_area_t -= delta
		area_label.modulate.a = clampf(_area_t, 0.0, 1.0)
	var tod := _world.get_node_or_null("TimeOfDay") as TimeOfDay
	if tod != null:
		clock_label.text = tod.clock_text()
	var jobs := _world.get_node_or_null("SideJobs") as SideJobManager
	timer_label.text = ("%d:%02d" % [int(jobs.time_left) / 60, int(jobs.time_left) % 60]) \
		if jobs != null and jobs.is_active() and String(jobs.active.get("type", "")) == "courier" else ""
	map.queue_redraw()

func target_blip() -> Variant:
	if _mission != null and is_instance_valid(_mission) and _mission.state == MissionManager.State.RUNNING:
		var obj := _mission.current_objective()
		if obj != null and not obj.target_path.is_empty() and _mission.level != null:
			var n := _mission.level.get_node_or_null(obj.target_path) as Node3D
			if n != null:
				return n.global_position
	return _target if _has_target else null


## Minimap: north-up circle-ish square, player at the centre, heading arrow.
class Minimap extends Control:
	var hud: WorldHUD
	func _draw() -> void:
		var w := hud._world if hud != null else null
		var s := size
		var c := s * 0.5
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.06, 0.07, 0.08, 0.82))
		if w == null:
			return
		var focus := w.focus_position()
		var k := (s.x * 0.5) / WorldHUD.MAP_RANGE
		var to_map := func(p: Vector3) -> Vector2: return c + Vector2(p.x - focus.x, p.z - focus.z) * k
		# blocks (lots) and buildings
		for bz in WorldLayout.BLOCKS:
			for bx in WorldLayout.BLOCKS:
				var r := WorldLayout.block_rect(bx, bz)
				var a: Vector2 = to_map.call(Vector3(r.position.x, 0, r.position.y))
				var rr := Rect2(a, r.size * k)
				if rr.intersects(Rect2(Vector2.ZERO, s)):
					var col: Color = {"crestmont": Color(0.22, 0.30, 0.17), "harbor": Color(0.26, 0.25, 0.24),
						"downtown": Color(0.25, 0.26, 0.30), "east_hollow": Color(0.28, 0.26, 0.23),
						"park_slope": Color(0.26, 0.24, 0.24), "flatbush": Color(0.25, 0.25, 0.27), "bk_downtown": Color(0.23, 0.24, 0.28),
						"waterfront": Color(0.22, 0.24, 0.26)}[WorldLayout.zone(bx, bz)]
					draw_rect(rr.intersection(Rect2(Vector2.ZERO, s)), col)
		# roads
		for i in WorldLayout.ROADS:
			var rc := WorldLayout.road_coord(i)
			var x0: Vector2 = to_map.call(Vector3(rc, 0, WorldLayout.ORIGIN))
			var x1: Vector2 = to_map.call(Vector3(rc, 0, WorldLayout.road_coord(WorldLayout.ROADS - 1)))
			_seg(x0, x1, Color(0.62, 0.62, 0.62), 10.0 * k + 1.0)
			var z0: Vector2 = to_map.call(Vector3(WorldLayout.ORIGIN, 0, rc))
			var z1: Vector2 = to_map.call(Vector3(WorldLayout.road_coord(WorldLayout.ROADS - 1), 0, rc))
			_seg(z0, z1, Color(0.62, 0.62, 0.62), 10.0 * k + 1.0)
		# side jobs
		var jobs := w.get_node_or_null("SideJobs") as SideJobManager
		if jobs != null:
			for id in jobs.markers:
				var m: Node3D = jobs.markers[id]
				if m.visible:
					_blip(to_map.call(m.global_position), Color(1.0, 0.8, 0.15), 6.0, true)
		var story := w.get_node_or_null("Story") as StoryMissions
		if story != null and story.marker != null and is_instance_valid(story.marker):
			_blip(to_map.call(story.marker.global_position), Color(0.95, 0.2, 0.15), 7.0, true)
		var t = hud.target_blip()
		if t != null:
			_blip(to_map.call(t), Color(0.95, 0.3, 0.95), 7.0, true)
		# T-OW-09: hospital (white cross) and police station (blue square) - where Jason comes back
		var hc: Vector2 = to_map.call(RespawnSystem.hospital_pos())
		if Rect2(Vector2.ZERO, size).has_point(hc):
			draw_rect(Rect2(hc - Vector2(6, 6), Vector2(12, 12)), Color(0.85, 0.1, 0.1))
			draw_rect(Rect2(hc - Vector2(1.5, 4.5), Vector2(3, 9)), Color(1, 1, 1))
			draw_rect(Rect2(hc - Vector2(4.5, 1.5), Vector2(9, 3)), Color(1, 1, 1))
		var pc: Vector2 = to_map.call(RespawnSystem.police_pos())
		if Rect2(Vector2.ZERO, size).has_point(pc):
			draw_rect(Rect2(pc - Vector2(6, 6), Vector2(12, 12)), Color(0.15, 0.3, 0.85))
			draw_rect(Rect2(pc - Vector2(6, 6), Vector2(12, 12)), Color(1, 1, 1), false, 1.5)
		# police
		var flash := int(Time.get_ticks_msec() / 250) % 2 == 0
		for n in w.get_tree().get_nodes_in_group(&"police"):
			if n is Node3D:
				_blip(to_map.call((n as Node3D).global_position), Color(1, 0.15, 0.15) if flash else Color(0.2, 0.4, 1.0), 4.5, false)
		# player arrow (camera / body yaw)
		var yaw := 0.0
		if w.player != null:
			yaw = w.player.facing_yaw if w.player.vehicle == null else (w.player.vehicle as Node3D).global_rotation.y
		var fwd := Vector2(sin(yaw), cos(yaw))
		var rgt := Vector2(fwd.y, -fwd.x)
		draw_colored_polygon(PackedVector2Array([c + fwd * 9.0, c - fwd * 6.0 + rgt * 6.0, c - fwd * 3.0, c - fwd * 6.0 - rgt * 6.0]), Color(1, 1, 1))
		draw_rect(Rect2(Vector2.ZERO, s), Color(1, 1, 1, 0.35), false, 2.0)
	func _seg(a: Vector2, b: Vector2, col: Color, wd: float) -> void:
		var r := Rect2(Vector2.ZERO, size)
		if not (r.has_point(a) or r.has_point(b) or Geometry2D.segment_intersects_segment(a, b, r.position, Vector2(r.end.x, r.position.y)) != null \
				or Geometry2D.segment_intersects_segment(a, b, r.position, Vector2(r.position.x, r.end.y)) != null \
				or Geometry2D.segment_intersects_segment(a, b, r.end, Vector2(r.end.x, r.position.y)) != null \
				or Geometry2D.segment_intersects_segment(a, b, r.end, Vector2(r.position.x, r.end.y)) != null):
			return
		a = a.clamp(Vector2.ZERO, size)
		b = b.clamp(Vector2.ZERO, size)
		draw_line(a, b, col, wd)
	func _blip(p: Vector2, col: Color, r: float, clamp_edge: bool) -> void:
		if clamp_edge:
			p = p.clamp(Vector2(r, r), size - Vector2(r, r))
		elif not Rect2(Vector2.ZERO, size).has_point(p):
			return
		draw_circle(p, r, col)
		draw_arc(p, r, 0, TAU, 16, Color(0, 0, 0, 0.8), 1.5)
