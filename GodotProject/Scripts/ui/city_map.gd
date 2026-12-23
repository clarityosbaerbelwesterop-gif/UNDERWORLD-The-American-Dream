## T-OW-22: the city map (M, pad Back). The world stands still while it is open. Wheel / triggers zoom,
## dragging, WASD or the left stick move it, a click or pad A sets the route, a click on the pin or
## pad X takes it away again. What is marked: him, his car, the objective, story and jobs on offer,
## shops one can walk into, hospital and police. Streets and houses are the minimap's own drawing.
## Negative control (debug builds only): UW_CITYMAP_SABOTAGE=mirror (the click lands on the mirrored
## place), =open (opens in the middle of a cutscene as well).
class_name CityMap
extends CanvasLayer

const C_GOAL := Color(1.0, 0.86, 0.2)
const C_WAY := Color(0.95, 0.3, 0.95)
const KIND := {
	"you": Color.WHITE, "goal": C_GOAL, "way": C_WAY, "story": Color(0.95, 0.2, 0.15), "job": Color(1.0, 0.62, 0.12),
	"shop": Color(0.35, 0.85, 0.5), "safe": Color(0.35, 0.75, 1.0), "hospital": Color(0.9, 0.12, 0.12), "police": Color(0.2, 0.38, 0.95)}
const LETTER := {"story": "S", "job": "J", "shop": "$", "safe": "C", "hospital": "+", "police": "P"}
const ZOOM_MIN := 1.0
const ZOOM_MAX := 5.5
const PANEL_W := 360.0
const SNAP_PX := 20.0                 # a click this close to a sign means the sign

var open := false
var zoom := 1.38                      # reference pixels per metre
var middle := Vector2.ZERO            # world XZ in the middle of the picture
var cursor := Vector2.ZERO            # reference pixels
var canvas: Control
var signs: Array = []                 # {"kind", "at": Vector3, "name"}
var _world: WorldRoot
var _root: Control
var _drag := false
var _moved := 0.0
var _mouse_before := Input.MOUSE_MODE_CAPTURED
var _pad := false

static func sabotage(mode: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_CITYMAP_SABOTAGE").strip_edges() == mode

func _ready() -> void:
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_world = WorldRoot.of(self)
	_root = Control.new()
	_root.name = "Root"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	canvas = Canvas.new()
	canvas.name = "Canvas"
	(canvas as Canvas).map = self
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(canvas)
	_fit()
	get_viewport().size_changed.connect(_fit)

func _fit() -> void:
	HudLayout.fit(_root)
	canvas.size = _root.size
	cursor = area() * 0.5

func hud() -> WorldHUD:
	return _world.get_node_or_null("WorldHUD") as WorldHUD if _world != null else null

## The part of the screen that is map; the rest is the legend.
func area() -> Vector2:
	return Vector2(_root.size.x - PANEL_W, _root.size.y)

## Not over a menu, a cutscene, a fade or his own funeral.
func can_open() -> bool:
	if _world == null or _world.player == null or get_tree().paused or open:
		return false
	if sabotage("open"):
		return true
	var h := hud()
	return h != null and _world.player.input_enabled and not _world.player.is_dead() and not h.letterbox_on() and h.fade_alpha() < 0.05

func toggle() -> void:
	if open:
		close()
	elif can_open():
		open = true
		visible = true
		get_tree().paused = true
		_mouse_before = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var f := _world.focus_position()
		middle = Vector2(f.x, f.z)
		cursor = area() * 0.5
		_drag = false
		read_signs()
		UISounds.play("open")
		canvas.queue_redraw()

func close() -> void:
	if not open:
		return
	open = false
	visible = false
	get_tree().paused = false
	Input.mouse_mode = _mouse_before
	UISounds.play("back")

func read_signs() -> void:
	signs.clear()
	var add := func(kind: String, at: Vector3, label: String) -> void: signs.append({"kind": kind, "at": at, "name": label})
	for id: String in _shops():
		var s: Dictionary = _shops()[id]
		if s.kit != "":
			add.call("shop", s.xform.origin, String(s.type.name))
	add.call("hospital", RespawnSystem.hospital_pos(), UWSettings.text("map_hospital"))
	add.call("police", RespawnSystem.police_pos(), UWSettings.text("map_police"))
	for car in get_tree().get_nodes_in_group(&"player_owned"):
		if car is Node3D and _world.player.vehicle != car:
			add.call("safe", (car as Node3D).global_position, UWSettings.text("map_safe"))
	var jobs := _world.get_node_or_null("SideJobs") as SideJobManager
	if jobs != null:
		for id: String in jobs.markers:
			var m: Node3D = jobs.markers[id]
			if is_instance_valid(m) and m.visible:
				add.call("job", m.global_position, _sign_text(m, UWSettings.text("map_job")))
	var story := _world.get_node_or_null("Story") as StoryMissions
	if story != null and story.marker != null and is_instance_valid(story.marker):
		add.call("story", story.marker.global_position, _sign_text(story.marker, UWSettings.text("map_story")))
	var goal = hud().objective_blip() if hud() != null else null
	if goal != null:
		add.call("goal", goal, hud().objective_label.text if hud().objective_label.text != "" else UWSettings.text("map_goal"))

func _shops() -> Dictionary:
	var i := _world.get_node_or_null("Interiors") as InteriorSystem
	return i.index if i != null else {}

## The markers carry their name over their heads.
static func _sign_text(m: Node3D, fallback: String) -> String:
	for c in m.get_children():
		if c is Label3D:
			return (c as Label3D).text.get_slice("\n", 0)
	return fallback

func to_px(p: Vector3) -> Vector2:
	return area() * 0.5 + (Vector2(p.x, p.z) - middle) * zoom

func to_world(px: Vector2) -> Vector3:
	var q := middle + (px - area() * 0.5) / zoom * (Vector2(-1, 1) if sabotage("mirror") else Vector2.ONE)
	return Vector3(q.x, 0.0, q.y)

func sign_at(px: Vector2) -> Dictionary:
	var best := {}
	var near := SNAP_PX
	for s: Dictionary in signs:
		var d := to_px(s.at).distance_to(px)
		if d <= near:
			near = d
			best = s
	return best

## Click: the route leads to the sign under the cursor, or to the place itself. On the pin: no route.
func mark(px: Vector2) -> void:
	var h := hud()
	if h == null or px.x > area().x:
		return
	if h.waypoint != null and to_px(h.waypoint).distance_to(px) < SNAP_PX:
		clear_route()
		return
	var s := sign_at(px)
	h.set_waypoint(s.at if not s.is_empty() else to_world(px))
	UISounds.play("accept")
	canvas.queue_redraw()

func clear_route() -> void:
	if hud() != null:
		hud().set_waypoint(null)
	UISounds.play("back")
	canvas.queue_redraw()

func zoom_at(px: Vector2, factor: float) -> void:
	var before := middle + (px - area() * 0.5) / zoom
	zoom = clampf(zoom * factor, ZOOM_MIN, ZOOM_MAX)
	middle = before - (px - area() * 0.5) / zoom
	_keep_in_town()

func _keep_in_town() -> void:
	middle = middle.clamp(Vector2(-620, -760), Vector2(620, 620))
	canvas.queue_redraw()

func _input(e: InputEvent) -> void:
	if not open:
		return
	if e is InputEventMouseMotion:
		_pad = false
		var at := _root.get_global_transform_with_canvas().affine_inverse() * (e as InputEventMouseMotion).position
		if _drag:
			middle -= (at - cursor) / zoom
			_moved += (at - cursor).length()
			_keep_in_town()
		cursor = at
		canvas.queue_redraw()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		cursor = _root.get_global_transform_with_canvas().affine_inverse() * b.position
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_drag = true
				_moved = 0.0
			elif _drag:
				_drag = false
				if _moved < 6.0:
					mark(cursor)
		elif b.pressed and b.button_index == MOUSE_BUTTON_RIGHT:
			clear_route()
		elif b.pressed and b.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_at(cursor, 1.15)
		elif b.pressed and b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_at(cursor, 1.0 / 1.15)
	elif e is InputEventJoypadMotion or e is InputEventJoypadButton:
		if e is InputEventJoypadButton or absf((e as InputEventJoypadMotion).axis_value) > 0.3:
			_pad = true
			cursor = area() * 0.5
		if e is InputEventJoypadButton and e.is_pressed() and (e as InputEventJoypadButton).button_index == JOY_BUTTON_X:
			clear_route()
	if e.is_action_pressed("city_map") or e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel"):
		for p in get_tree().get_nodes_in_group(&"player"):
			if p is PlayerController:
				p.consume_menu_press(e)
		close()
	elif e.is_action_pressed("ui_accept") and not e.is_echo():
		mark(cursor)
	get_viewport().set_input_as_handled()

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("city_map") and not e.is_echo():
		toggle()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not open:
		return
	var push := Input.get_vector("move_left", "move_right", "move_forward", "move_back", 0.2)
	if push != Vector2.ZERO:
		middle += push * delta * 700.0 / zoom
		if _pad or cursor.x > area().x:
			cursor = area() * 0.5
		_keep_in_town()
	var pull := Input.get_axis("vehicle_brake", "vehicle_accelerate") if _pad else 0.0
	if absf(pull) > 0.1:
		zoom_at(area() * 0.5, 1.0 + pull * delta * 1.6)


class Canvas extends Control:
	const C_BACK := Color(0.10, 0.13, 0.12)
	const C_PANEL := Color(0.045, 0.05, 0.065)
	const C_TEXT := Color(0.93, 0.93, 0.9)
	const C_DIM := Color(0.62, 0.64, 0.66)
	const SHOP_ZOOM := 2.3
	var map: CityMap
	var gps := GPSRoute.new()

	func _draw() -> void:
		var h := map.hud()
		if not map.open or h == null:
			return
		var a := map.area()
		draw_rect(Rect2(Vector2.ZERO, size), C_BACK)
		var span := a / map.zoom
		draw_set_transform(a * 0.5, 0.0, Vector2.ONE * map.zoom)
		WorldHUD.Minimap.paint_city(self, map.middle, Rect2(map.middle - span * 0.5, span))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_route(h)
		var hover := map.sign_at(map.cursor)
		for s: Dictionary in map.signs:
			if s.kind == "shop":
				_sign(map.to_px(s.at), s.kind, s == hover)
		_districts()
		for s: Dictionary in map.signs:
			if s.kind != "shop":
				_sign(map.to_px(s.at), s.kind, s == hover)
		if h.waypoint != null:
			_pin(map.to_px(h.waypoint))
		_me(h)
		if map._pad:
			var c := map.cursor
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(c + d * 7, c + d * 18, Color.WHITE, 2.0)
		if not hover.is_empty() and map.cursor.x < a.x:
			_tag(map.to_px(hover.at) + Vector2(18, -14), hover.name)
		_legend(a, h)

	func _text(at: Vector2, t: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
		draw_string_outline(get_theme_default_font(), at, t, align, w, px, 5, Color(0, 0, 0, 0.7))
		draw_string(get_theme_default_font(), at, t, align, w, px, col)

	## One name per district, in the middle of its blocks.
	func _districts() -> void:
		var sum := {}
		for bz in WorldLayout.BLOCKS:
			for bx in WorldLayout.BLOCKS:
				var r := WorldLayout.block_rect(bx, bz)
				var n := map.hud().area_name(Vector3(r.get_center().x, 0, r.get_center().y))
				var v: Vector3 = sum.get(n, Vector3.ZERO)
				sum[n] = v + Vector3(r.get_center().x, r.get_center().y, 1)
		for n: String in sum:
			var v: Vector3 = sum[n]
			var p := map.to_px(Vector3(v.x / v.z, 0, v.y / v.z))
			_text(p - Vector2(200, 0), n.to_upper(), 24, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 400)

	func _route(h: WorldHUD) -> void:
		var t = h.target_blip()
		if t == null:
			gps.clear()
			return
		var f := map._world.focus_position()
		gps.update(Vector2(f.x, f.z), Vector2(t.x, t.z))
		var col := CityMap.C_WAY if h.waypoint != null else CityMap.C_GOAL
		var line := PackedVector2Array([map.to_px(f)])
		for q in gps.road:
			line.append(map.to_px(Vector3(q.x, 0, q.y)))
		line.append(map.to_px(t))
		draw_polyline(line, Color(0, 0, 0, 0.75), 9.0, true)
		draw_polyline(line, col, 5.0, true)

	func _sign(p: Vector2, kind: String, hot: bool) -> void:
		if p.x > map.area().x + 20:
			return
		if kind == "shop" and not hot and map.zoom < SHOP_ZOOM:      # 234 of them: dots until one looks closer
			draw_circle(p, 5.0, Color(0, 0, 0, 0.7))
			draw_circle(p, 3.5, CityMap.KIND[kind])
			return
		var r := 13.0 if hot else (10.0 if kind != "goal" else 11.0)
		draw_circle(p, r + 2.0, Color(0, 0, 0, 0.8))
		draw_circle(p, r, CityMap.KIND[kind])
		var l := String(CityMap.LETTER.get(kind, ""))
		if l != "":
			draw_string(get_theme_default_font(), p + Vector2(-r, 5.5), l, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 15, Color.WHITE if kind != "job" else Color.BLACK)

	func _pin(p: Vector2) -> void:
		var top := p + Vector2(0, -22)
		draw_colored_polygon(PackedVector2Array([p, top + Vector2(-9, 3), top + Vector2(9, 3)]), Color.BLACK)
		draw_circle(top, 12.0, Color.BLACK)
		draw_circle(top, 10.0, CityMap.C_WAY)
		draw_circle(top, 4.0, Color.WHITE)

	func _me(h: WorldHUD) -> void:
		var pl := h._world.player
		if pl == null:
			return
		var yaw: float = pl.facing_yaw if pl.vehicle == null else (pl.vehicle as Node3D).global_rotation.y
		var f := Vector2(sin(yaw), cos(yaw))
		var r := Vector2(-f.y, f.x)
		var c := map.to_px(h._world.focus_position())
		var shape := func(k: float) -> PackedVector2Array: return PackedVector2Array([c + f * 15 * k, c - f * 10 * k + r * 10 * k, c - f * 5 * k, c - f * 10 * k - r * 10 * k])
		draw_colored_polygon(shape.call(1.3), Color.BLACK)
		draw_colored_polygon(shape.call(1.0), Color.WHITE)

	func _tag(at: Vector2, t: String) -> void:
		var w := get_theme_default_font().get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		at.x = minf(at.x, map.area().x - w - 24)
		draw_rect(Rect2(at + Vector2(-8, -20), Vector2(w + 16, 30)), Color(0.03, 0.03, 0.05, 0.92))
		draw_string(get_theme_default_font(), at + Vector2(0, 2), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, C_TEXT)

	func _key(action: String) -> String:
		for e in InputMap.action_get_events(action):
			if UWSettings._is_pad(e) == map._pad:
				return UWSettings.label_of(UWSettings.to_dict(e))
		return "–"

	func _legend(a: Vector2, h: WorldHUD) -> void:
		draw_rect(Rect2(a.x, 0, size.x - a.x, size.y), C_PANEL)
		var x := a.x + 30
		_text(Vector2(x, 70), UWSettings.text("map_title"), 34, C_TEXT)
		_text(Vector2(x, 104), "Los Angeles" if WorldLayout.city == "LA" else "Brooklyn", 20, C_DIM)
		var y := 170.0
		var seen := {}
		for s: Dictionary in map.signs:
			seen[s.kind] = int(seen.get(s.kind, 0)) + 1
		for kind: String in ["goal", "way", "story", "job", "shop", "safe", "hospital", "police"]:
			if kind == "way" and h.waypoint == null or kind != "way" and not seen.has(kind):
				continue
			_sign_free(Vector2(x + 12, y - 7), kind)
			var n := int(seen.get(kind, 1))
			_text(Vector2(x + 38, y), UWSettings.text("map_" + kind) + ("   %d" % n if n > 1 else ""), 21, C_TEXT)
			y += 40
		y = size.y - 250
		var de := UWSettings.language() == "de"
		var rows := [["A", "map_set"], ["X", "map_clear"], ["RT / LT", "map_zoom"], ["B", "map_close"]] if map._pad \
			else [["Klick" if de else "Click", "map_set"], ["Rechtsklick" if de else "Right click", "map_clear"], ["Mausrad" if de else "Wheel", "map_zoom"], [_key("city_map") + " / Esc", "map_close"]]
		for r: Array in rows:
			_text(Vector2(x, y), r[0], 19, CityMap.C_GOAL)
			_text(Vector2(x + 140, y), UWSettings.text(r[1]), 19, C_TEXT)
			y += 36

	func _sign_free(p: Vector2, kind: String) -> void:
		draw_circle(p, 12.0, Color(0, 0, 0, 0.8))
		draw_circle(p, 10.0, CityMap.KIND[kind])
		draw_string(get_theme_default_font(), p + Vector2(-10, 5.5), String(CityMap.LETTER.get(kind, "")), HORIZONTAL_ALIGNMENT_CENTER, 20, 15, Color.WHITE if kind != "job" else Color.BLACK)
