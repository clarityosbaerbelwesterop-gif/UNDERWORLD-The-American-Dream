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
# T-UI-04 (GPU report bug 10): the minimap draws the city as it is built - road bands, sidewalks,
# lots by district and every building footprint from the world builder's JSON - turned so the
# camera's view points up (setting "minimap_rotate", off = north up), with an N marker on the rim
# and a range that opens from 150 m on foot to 240 m in a fast car.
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
const NOTICE_TOP := 90.0
var objective_label: Label
var timer_label: Label
var interaction_label: Label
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
	HudLayout.sub_w = HudLayout.SUB_MAX_W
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
		barks.line.connect(show_remark)

## T-OW-08: cinema bars for dialogue cameras.
const BAR := 131.0                  # height of a cinema bar, reference pixels: 1920 x 1080 becomes 2.35 : 1
const LINE_IN_BAR := 14.0          # reference pixels from the lower edge while the bars are on
var _bottom: VBoxContainer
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
			r.visible = false
			root_control.add_child(r)
			root_control.move_child(r, 0)
			_bars.append(r)
	for i in _bars.size():
		var bar := _bars[i] as Control
		if on and not bar.visible:                    # they close like shutters, they do not just appear
			bar.offset_bottom = 0.0
			bar.offset_top = 0.0
			var side := "offset_bottom" if i == 0 else "offset_top"
			bar.create_tween().tween_property(bar, side, BAR if i == 0 else -BAR, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		bar.visible = on
	# in a scene the lines stand in the lower bar, not half on it and half on the picture
	if _bottom != null:
		_bottom.offset_top = -LINE_IN_BAR if on else -HudLayout.SUB_BOTTOM
		_bottom.offset_bottom = _bottom.offset_top
		HudLayout.sub_w = HudLayout.SUB_SCENE_W if on else HudLayout.SUB_MAX_W
		_bottom.offset_left = -HudLayout.sub_w * 0.5
		_bottom.offset_right = HudLayout.sub_w * 0.5
	if notice_label != null:                          # "THREE WEEKS LATER" stands in the upper bar, not across its edge
		notice_label.offset_top = (BAR - 48.0) * 0.5 if on else NOTICE_TOP
		notice_label.offset_bottom = notice_label.offset_top + 48.0
	set_hud_hidden(on)

## T-MIS-08: small print at the right end of the lower bar: how to go on. Fades after a few seconds.
var skip_hint: Label
func show_skip_hint(key: String, pad: String) -> void:
	if _bars.is_empty():
		return
	if skip_hint == null:
		skip_hint = Label.new()
		skip_hint.name = "SkipHint"
		skip_hint.add_theme_font_size_override("font_size", 20)
		skip_hint.add_theme_color_override("font_color", Color(0.72, 0.72, 0.70))
		skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		skip_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		(_bars[1] as Control).add_child(skip_hint)
		skip_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		skip_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		skip_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
		skip_hint.offset_right = -44.0
		skip_hint.offset_bottom = -12.0
	skip_hint.text = "%s / %s   next line    hold to skip" % [key, pad]
	skip_hint.modulate.a = 0.0
	var tw := skip_hint.create_tween()
	tw.tween_property(skip_hint, "modulate:a", 0.9, 0.4).set_delay(0.5)
	tw.tween_property(skip_hint, "modulate:a", 0.0, 0.8).set_delay(4.0)

## Cinema mode (dialogue bars, WASTED/BUSTED): only bars, titles and subtitles stay; the combat HUD
## (crosshair, ammo, health) and the world read-outs (cash, stars, clock, map, objective) step aside
## and come back exactly as they were.
func set_hud_hidden(on: bool) -> void:
	var parts: Array = [map, cash_label, stars_label, objective_label, timer_label, interaction_label, area_label, clock_label]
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
	var combat := get_parent().get_node_or_null("HUD") as HUD
	if combat != null and combat.mission != m:
		combat.control_hints.bind_mission(m)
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
	notice_label.offset_top = NOTICE_TOP
	notice_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	info_root.add_child(notice_label)
	interaction_label = _label("", 25, Color(1, 0.87, 0.42), HORIZONTAL_ALIGNMENT_CENTER)
	interaction_label.name = "NearbyInteraction"
	info_root.add_child(interaction_label)
	# Bottom-centre: the side-job / mission objective above the subtitle band. One stack growing
	# upward, so a long subtitle pushes the objective up instead of covering it.
	var bottom := HudLayout.bottom_centre(info_root)
	_bottom = bottom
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
	for c in [map, cash_label, stars_label, notice_label, objective_label, timer_label, interaction_label, area_label, clock_label, subtitle_label, _title]:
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
	var spoken := VoiceOver.hold(speaker, text)          # T-AUD-04: never gone before the last word
	speaker = speaker.get_slice("_", 0)                  # "Crew_A" is a name for the script, not for the screen
	UWSettings.set_subtitle(subtitle_label, ("%s: %s" % [speaker, text]) if speaker != "" else text)
	_sub_t = maxf(UWSettings.subtitle_seconds(subtitle_label.text), spoken) if text != "" else 0.0

## Somebody on the street says something: only while nobody of the story is speaking.
func show_remark(speaker: String, text: String) -> void:
	if _sub_t <= 0.0:
		show_subtitle(speaker, text)
		if VoiceOver.instance != null:
			_sub_t = maxf(_sub_t, VoiceOver.instance.time_left())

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
	if waypoint != null:
		var way: Vector3 = waypoint - _world.focus_position()
		if Vector2(way.x, way.z).length() < ARRIVED:
			waypoint = null
			show_notice(UWSettings.text("map_arrived"), 2.5)
	var tod := _world.get_node_or_null("TimeOfDay") as TimeOfDay
	if tod != null:
		clock_label.text = tod.clock_text()
	var jobs := _world.get_node_or_null("SideJobs") as SideJobManager
	var timer := ""
	if jobs != null and jobs.is_active() and (jobs.active.type == "courier" or jobs.active.get("manual", false)) and jobs.time_left > 0.0:
		var left := ceili(jobs.time_left)
		timer = "%d:%02d" % [left / 60, left % 60]
		var bonus := jobs.bonus_seconds()
		if bonus > 0:
			timer = "Bonus %ds   •   %s" % [bonus, timer]
	timer_label.text = timer
	if interaction_label.is_visible_in_tree():
		_show_interaction(jobs)
	if map.is_visible_in_tree():
		map.queue_redraw()

## Project onto the HUD so columns cannot cut off a key binding. Keep the
## prompt clear of the minimap, subtitles and the cash / wanted stack.
func _show_interaction(jobs: SideJobManager) -> void:
	var hint := jobs.nearby_hint() if jobs != null else {}
	var interiors := _world.get_node_or_null("Interiors") as InteriorSystem
	if hint.is_empty() and jobs != null and interiors != null:
		hint = interiors.nearby_hint()
	var camera := get_viewport().get_camera_3d()
	if hint.is_empty() or camera == null or HudLayout.sabotage("hint"):
		interaction_label.text = ""
		return
	var at: Vector3 = hint.at
	var distance := at.distance_to(_world.focus_position())
	var action := "[%s]" % jobs.interact_hint() if distance <= hint.reach else "%d m" % ceili(distance)
	var anchor := at + Vector3.UP * float(hint.get("height", 0.95))
	var view := root_control.size
	var xform := root_control.get_global_transform_with_canvas().affine_inverse()
	var behind := camera.is_position_behind(anchor)
	var screen := Vector2.ZERO if behind else xform * camera.unproject_position(anchor)
	var line := "%s  %s" % [hint.text, action]
	if behind:
		screen = Vector2(view.x * 0.5, view.y - 350)
		line = "Behind you  •  " + line
	elif screen.x < 0:
		line = "←  " + line
	elif screen.x > view.x:
		line += "  →"
	if interaction_label.text != line:
		interaction_label.text = line
		interaction_label.reset_size()
	var size := interaction_label.size
	interaction_label.position = (screen - size * Vector2(0.5, 1)).clamp(
		Vector2(HudLayout.MARGIN, 200), view - size - Vector2(HudLayout.MARGIN, 330))

## T-OW-22: a point he marked on the city map. The route leads there first; the objective stays marked.
var waypoint: Variant = null
const ARRIVED := 14.0

func set_waypoint(p: Variant) -> void:
	waypoint = p

func target_blip() -> Variant:
	return waypoint if waypoint != null else objective_blip()

func objective_blip() -> Variant:
	if _mission != null and is_instance_valid(_mission) and _mission.state == MissionManager.State.RUNNING:
		var obj := _mission.current_objective()
		if obj != null and is_instance_valid(_mission.level):
			var path := obj.marker_path if not obj.marker_path.is_empty() else obj.target_path
			if path.is_empty() and obj.has_meta(&"uw_require_in"):
				path = NodePath(str(obj.get_meta(&"uw_require_in")))
			var n := _mission.level.get_node_or_null(path) as Node3D if not path.is_empty() else null
			if n != null and not n.is_queued_for_deletion():
				return n.global_position
	return _target if _has_target else null


## Minimap (T-UI-04, GPU-report bug 10: it was a placeholder grid). Drawn in world metres around
## the player and turned with the camera, so "up" on the map is where the camera looks (the genre
## default; the player can pick north-up in the settings). Layers, bottom to top: ground, lots
## tinted by district, sidewalks, carriageways, the building footprints the world was built from
## (Data/World/<city>.json, 562 in LA, 801 in NY), blips, the N marker and the player arrow.
## In a car the view widens with speed (150 m -> 240 m from the centre to the edge).
## Negative control UW_MINIMAP_SABOTAGE=1 (debug builds): the map turns the wrong way.
class Minimap extends Control:
	const C_GROUND := Color(0.05, 0.06, 0.07, 0.88)
	const C_SIDEWALK := Color(0.34, 0.35, 0.36)
	const C_ROAD := Color(0.56, 0.57, 0.58)
	const C_BUILDING := Color(0.17, 0.18, 0.20)
	const C_EDGE := Color(1, 1, 1, 0.35)
	const LOT := {"crestmont": Color(0.20, 0.27, 0.16), "harbor": Color(0.24, 0.23, 0.22),
		"downtown": Color(0.23, 0.24, 0.28), "east_hollow": Color(0.26, 0.24, 0.21),
		"park_slope": Color(0.24, 0.22, 0.22), "flatbush": Color(0.23, 0.23, 0.25), "bk_downtown": Color(0.21, 0.22, 0.26),
		"waterfront": Color(0.20, 0.22, 0.24)}
	const RANGE_MAX := 240.0       ## metres, centre to edge, at full speed in a car
	var hud: WorldHUD
	var rot := 0.0                 ## map rotation (rad) used for the last frame
	var range_m := WorldHUD.MAP_RANGE
	const C_ROUTE := Color(0.12, 0.88, 1.0)
	const C_TARGET := Color(0.95, 0.3, 0.95)
	var gps := GPSRoute.new()
	var road_pixels := PackedVector2Array()
	static var _rects: Array[Rect2] = []
	static var _rects_city := ""
	static var _sabotage := "?"

	## Negative control (debug builds only): UW_MINIMAP_SABOTAGE=rotation (or 1) turns the map the
	## wrong way, =footprints reads the builder's rect as a centre instead of a corner.
	static func sabotage(mode: String) -> bool:
		if _sabotage == "?":
			var e := OS.get_environment("UW_MINIMAP_SABOTAGE").strip_edges()
			_sabotage = ("rotation" if e == "1" else e) if OS.is_debug_build() else ""
		return _sabotage == mode

	## Map rotation that puts a world direction `fwd` (the camera's view, XZ) at the top of the map.
	## Screen y grows downward, world +X is screen right and world -Z (north) screen up when rot = 0.
	static func rotation_for(fwd: Vector3) -> float:
		var v := Vector2(fwd.x, fwd.z)
		if v.length_squared() < 1e-8:
			return 0.0
		var r := -PI * 0.5 - v.angle()
		return -r if sabotage("rotation") else r

	## This frame's rotation: heading-up from the camera, north-up if the player switched it off.
	static func view_rotation(cam: Camera3D) -> float:
		if cam == null or not bool(UWSettings.values.get("minimap_rotate", true)):
			return 0.0
		return rotation_for(-cam.global_basis.z)

	## Where the N marker sits on a map of size `s` turned by `r`: on the rim, towards world -Z.
	static func north_marker(r: float, s: Vector2) -> Vector2:
		return s * 0.5 + Vector2(0, -1).rotated(r) * (minf(s.x, s.y) * 0.5 - 10.0)

	## World point -> map pixel (c = map centre, k = pixels per metre, r = map rotation).
	static func map_point(p: Vector3, focus: Vector3, r: float, k: float, c: Vector2) -> Vector2:
		return c + Vector2(p.x - focus.x, p.z - focus.z).rotated(r) * k

	## View range (metres, centre to edge) at a ground speed (m/s): on foot 150 m, 240 m from 30 m/s.
	static func range_for_speed(speed: float) -> float:
		return lerpf(WorldHUD.MAP_RANGE, RANGE_MAX, clampf((speed - 8.0) / 22.0, 0.0, 1.0))

	## Building footprints (min corner + size, metres) of the current city, cached per city.
	static func footprints() -> Array[Rect2]:
		if _rects_city != WorldLayout.city or _rects.is_empty():
			_rects.clear()
			for b in WorldLayout.data().get("buildings", []):
				var q: Array = (b as Dictionary).get("rect", [])
				if q.size() == 4:
					var r := Rect2(float(q[0]), float(q[1]), float(q[2]), float(q[3]))
					if sabotage("footprints"):
						r.position -= r.size * 0.5
					_rects.append(r)
			_rects_city = WorldLayout.city
		return _rects

	func _ready() -> void:
		clip_contents = true       # the turned map is cut to the square
		visibility_changed.connect(_clear_gps)

	func _clear_gps() -> void:
		gps.clear()
		road_pixels.clear()

	## Streets, lots and houses in metres relative to `o`, on whatever canvas (minimap, city map).
	static func paint_city(on: Control, o: Vector2, reach: Rect2) -> void:
		var first := WorldLayout.road_coord(0) - WorldLayout.ROAD_HALF - WorldLayout.SIDEWALK
		var last := WorldLayout.road_coord(WorldLayout.ROADS - 1) + WorldLayout.ROAD_HALF + WorldLayout.SIDEWALK
		var district := Rect2(first, first, last - first, last - first)
		if district.intersects(reach):
			on.draw_rect(Rect2(district.position - o, district.size), C_SIDEWALK)
		for bz in WorldLayout.BLOCKS:
			for bx in WorldLayout.BLOCKS:
				var r := WorldLayout.block_rect(bx, bz)
				if r.intersects(reach):
					on.draw_rect(Rect2(r.position - o, r.size), LOT.get(WorldLayout.zone(bx, bz), C_SIDEWALK))
		for i in WorldLayout.ROADS:
			var rc := WorldLayout.road_coord(i)
			var hw := WorldLayout.ROAD_HALF
			var along_z := Rect2(rc - hw, first, 2.0 * hw, last - first)
			var along_x := Rect2(first, rc - hw, last - first, 2.0 * hw)
			if along_z.intersects(reach):
				on.draw_rect(Rect2(along_z.position - o, along_z.size), C_ROAD)
			if along_x.intersects(reach):
				on.draw_rect(Rect2(along_x.position - o, along_x.size), C_ROAD)
		for r in footprints():
			if r.intersects(reach):
				on.draw_rect(Rect2(r.position - o, r.size), C_BUILDING)

	## Rotation and range for this frame: the active camera's view direction, the car's speed.
	func _update_view(w: WorldRoot) -> void:
		rot = view_rotation(get_viewport().get_camera_3d() if get_viewport() != null else null)
		var speed := 0.0
		if w.player != null and w.player.vehicle != null and w.player.vehicle is RigidBody3D:
			var lv := (w.player.vehicle as RigidBody3D).linear_velocity
			speed = Vector2(lv.x, lv.z).length()
		var target := range_for_speed(speed)
		range_m = lerpf(range_m, target, 0.05) if absf(range_m - target) > 0.5 else target

	func _draw() -> void:
		var w := hud._world if hud != null else null
		var s := size
		var c := s * 0.5
		draw_rect(Rect2(Vector2.ZERO, s), C_GROUND)
		if w == null:
			return
		_update_view(w)
		var focus := w.focus_position()
		var k := (s.x * 0.5) / range_m
		var o := Vector2(focus.x, focus.z)
		var reach := Rect2(o - Vector2.ONE * range_m * 1.5, Vector2.ONE * range_m * 3.0)   # turned square
		# world layers, in metres relative to the focus, turned with the camera
		draw_set_transform(c, rot, Vector2(k, k))
		paint_city(self, o, reach)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var to_map := func(p: Vector3) -> Vector2: return map_point(p, focus, rot, k, c)
		# T-UI-05: resolve once per visible frame, below every blip and the player arrow.
		var t = hud.target_blip()
		var goal_px := Vector2.ZERO
		if t != null:
			goal_px = to_map.call(t)
			gps.update(o, Vector2(t.x, t.z))
			_draw_gps(focus, c, k, goal_px)
		else:
			_clear_gps()
		if hud.waypoint != null:
			var goal = hud.objective_blip()
			if goal != null:
				_blip(to_map.call(goal), CityMap.C_GOAL, 6.0, true)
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
		# N marker on the rim, in the direction of world north (-Z)
		var np := north_marker(rot, s)
		if t != null:
			var pin := target_pin(goal_px, s)
			if pin.distance_to(np) < 18.0:
				np = np.move_toward(c, 20.0)
			if pin == goal_px:
				_blip(pin, C_TARGET, 7.0, false)
			else:
				var d := (goal_px - c).normalized()
				var side := d.orthogonal() * 7.0
				var arrow := PackedVector2Array([pin + d * 9.0, pin - d * 6.0 + side, pin - d * 6.0 - side])
				draw_colored_polygon(arrow, C_TARGET)
				arrow.append(arrow[0])
				draw_polyline(arrow, Color.BLACK, 1.5, true)
		draw_circle(np, 8.0, Color(0, 0, 0, 0.75))
		draw_string(get_theme_default_font(), np + Vector2(-4.5, 5.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1))
		# player arrow: body / car heading, turned with the map
		var yaw := 0.0
		if w.player != null:
			yaw = w.player.facing_yaw if w.player.vehicle == null else (w.player.vehicle as Node3D).global_rotation.y
		var fwd := Vector2(sin(yaw), cos(yaw)).rotated(rot)
		var rgt := Vector2(-fwd.y, fwd.x)
		draw_colored_polygon(PackedVector2Array([c + fwd * 9.0, c - fwd * 6.0 + rgt * 6.0, c - fwd * 3.0, c - fwd * 6.0 - rgt * 6.0]), Color(1, 1, 1))
		draw_rect(Rect2(Vector2.ZERO, s), C_EDGE, false, 2.0)
	func _blip(p: Vector2, col: Color, r: float, clamp_edge: bool) -> void:
		if clamp_edge:
			p = p.clamp(Vector2(r, r), size - Vector2(r, r))
		elif not Rect2(Vector2.ZERO, size).has_point(p):
			return
		draw_circle(p, r, col)
		draw_arc(p, r, 0, TAU, 16, Color(0, 0, 0, 0.8), 1.5)

	## A bearing-preserving rim pin. Clamping X and Y independently would put most far
	## targets in a corner. The road itself is clipped by the existing Control instead.
	static func target_pin(p: Vector2, s: Vector2) -> Vector2:
		var c := s * 0.5
		var d := p - c
		var extent := d.abs() / (c - Vector2.ONE * 11.0)
		var ratio := maxf(extent.x, extent.y)
		return c + d / ratio if ratio > 1.0 else p

	## Reproject at most four points with the exact blip transform. Keep the width in
	## HUD pixels across both zoom levels, with a dark casing against the light roads.
	func _draw_gps(focus: Vector3, c: Vector2, k: float, goal_px: Vector2) -> void:
		road_pixels.resize(gps.road.size())
		for i in gps.road.size():
			var p := gps.road[i]
			road_pixels[i] = map_point(Vector3(p.x, 0, p.y), focus, rot, k, c)
		if road_pixels.is_empty():
			_approach(c, goal_px)
			return
		_approach(c, road_pixels[0])
		if road_pixels.size() > 1:
			draw_polyline(road_pixels, Color(0.02, 0.09, 0.14, 0.95), 6.0, true)
			draw_polyline(road_pixels, C_ROUTE, 3.5, true)
		_approach(road_pixels[-1], goal_px)

	func _approach(a: Vector2, b: Vector2) -> void:
		if a.distance_squared_to(b) > 4.0:
			draw_dashed_line(a, b, C_ROUTE, 2.5, 5.0)
