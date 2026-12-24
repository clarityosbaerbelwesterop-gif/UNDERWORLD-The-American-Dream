## T-MIS-07 - how a mission begins. The title card names it, and Dead Drop opens on the street while the
## call comes in: down from the roofs onto the car, Marco beside the wheel, Jason listening. Any key that
## plays the game ends the pictures at once; the mission clock never waits for them.
class_name MissionOpening
extends Node

const CARD_SECONDS := 4.2
const BAR := WorldHUD.BAR
const PLAY := ["move_forward", "move_back", "move_left", "move_right", "jump", "interact", "enter_vehicle", "fire", "aim", "sprint", "crouch", "ui_accept"]

var manager: MissionManager
var player: PlayerController
var car: Node3D
var friend: Node3D
var cam: Camera3D
var shot := -1
var shots: Array[Dictionary] = []
var _at := 0.0
var _layer: CanvasLayer
var _dimmed: Array[CanvasItem] = []
var _bottom: Control
var _bottom_was := 0.0
var _speaker: FaceTalk
var _still_down := {}              # keys held since the menu do not count

## Dead Drop from its first second. Null when the level has nobody to show.
static func dead_drop(m: MissionManager) -> MissionOpening:
	var level := m.level
	var who := level.get_node_or_null("Player") as PlayerController if level != null else null
	var ride := level.get_node_or_null("VH_Sedan_01") as Node3D if level != null else null
	if who == null or ride == null or who.camera_rig == null:
		return null
	var o := MissionOpening.new()
	o.name = "MissionOpening"
	o.manager = m
	o.player = who
	o.car = ride
	o.friend = m.ally
	level.add_child(o)
	return o

## The mission's name, bottom left, for four seconds.
static func card(parent: Node, title: String, chapter: String) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "MissionCard"
	layer.layer = 12
	parent.add_child(layer)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	HudLayout.fit(root)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_left = 96.0
	box.offset_top = -HudLayout.MAP - 150.0
	box.offset_bottom = box.offset_top
	box.add_theme_constant_override("separation", 0)
	root.add_child(box)
	for row: Array in [[chapter, 22, Color(0.95, 0.72, 0.34)], [title.to_upper(), 64, Color(1, 1, 1)]]:
		var l := Label.new()
		var face := FontVariation.new()
		face.base_font = ThemeDB.fallback_font
		face.variation_embolden = 0.9 if row[1] > 40 else 0.3
		face.spacing_glyph = 3 if row[1] > 40 else 5
		l.text = row[0]
		l.add_theme_font_override("font", face)
		l.add_theme_font_size_override("font_size", row[1])
		l.add_theme_color_override("font_color", row[2])
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
		l.add_theme_constant_override("shadow_offset_x", 2)
		l.add_theme_constant_override("shadow_offset_y", 3)
		box.add_child(l)
	box.modulate.a = 0.0
	var t := layer.create_tween()
	t.tween_property(box, "modulate:a", 1.0, 0.5)
	t.parallel().tween_property(box, "offset_left", 108.0, CARD_SECONDS)
	t.tween_property(box, "modulate:a", 0.0, 0.6)
	t.tween_callback(layer.queue_free)
	root.visible = bool(UWSettings.values.get("hud", true))
	return layer

func _ready() -> void:
	for action: String in PLAY:
		if Input.is_action_pressed(action):
			_still_down[action] = true
	shots = [{"what": "street", "until": 3.0}, {"what": "friend", "until": 6.0}, {"what": "jason", "until": 8.0}]
	var lines := manager.current_objective().subtitles if manager.current_objective() != null else []
	if lines.size() == shots.size():                 # T-AUD-04: a picture stands as long as its line is spoken
		var at := 0.0
		for i in shots.size():
			at += MissionManager.line_seconds(lines[i])
			shots[i].until = at
	if friend == null:
		shots.remove_at(1)
	# the game starts looking where Jason looks, not into his face
	var ahead := _flat(player.visual.global_basis.z if player.visual != null else -player.global_basis.z, Vector3.BACK)
	player.camera_rig.set_yaw(atan2(-ahead.x, -ahead.z))
	cam = Camera3D.new()
	cam.name = "OpeningCam"
	add_child(cam)
	cam.make_current()
	_frame()
	manager.subtitle.connect(_on_line)
	manager.objective_started.connect(func(_i: int, _o: ObjectiveData) -> void: finish())
	card(manager.level, manager.mission.title, "CALLOWAY AVENUE, LOS ANGELES")

func _exit_tree() -> void:
	_put_back()

func _flat(v: Vector3, otherwise: Vector3) -> Vector3:
	v.y = 0.0
	return v.normalized() if v.length() > 0.01 else otherwise

func _both_sides(a: Vector3, side_a: Vector3, b: Vector3, side_b: Vector3) -> Array:
	return [[a + side_a, b + side_b], [a - side_a, b - side_b]]

## Where the lens goes, worked out when its turn comes: Marco is only getting into the car at the start.
func _set_up(s: Dictionary) -> void:
	var fwd := _flat(car.global_basis.z, Vector3.FORWARD)
	var right := Vector3.UP.cross(fwd).normalized()
	var at := car.global_position
	match s.what:
		"street":
			s.aim = at + Vector3.UP * 0.9
			s.fov = 42.0
			s.options = _both_sides(at + fwd * 25.0 + Vector3.UP * 11.0, right * 6.0, at + fwd * 13.0 + Vector3.UP * 3.2, right * 3.4)
		"friend":
			var head := DialogueDirector.head_of(friend)
			var beside := right * (signf((head - at).dot(right)) if absf((head - at).dot(right)) > 0.05 else 1.0)
			s.aim = head - Vector3.UP * 0.05
			s.fov = 24.0
			s.options = [[head + beside * 1.7 + fwd * 1.5 + Vector3.UP * 0.1, head + beside * 1.55 + fwd * 1.25 + Vector3.UP * 0.08]]
		"jason":
			var face := DialogueDirector.head_of(player)
			var facing := _flat(player.visual.global_basis.z if player.visual != null else -player.global_basis.z, fwd)
			s.aim = face - Vector3.UP * 0.06
			s.fov = 25.0
			s.options = _both_sides(face + facing * 1.9, facing.cross(Vector3.UP) * 0.8, face + facing * 1.6, facing.cross(Vector3.UP) * 0.7)
	s.way = _free_side(s)

## Bars top and bottom; everything of the HUD but the lines steps back.
func _frame() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 0
	add_child(_layer)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(root)
	HudLayout.fit(root)
	for top: bool in [true, false]:
		var r := ColorRect.new()
		r.color = Color.BLACK
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		r.offset_top = 0.0 if top else -BAR
		r.offset_bottom = BAR if top else 0.0
		root.add_child(r)
	for hud in get_tree().get_nodes_in_group(&"hud") + manager.level.find_children("*", "HUD", true, false):
		if not hud is HUD or (hud as HUD).root_control == null or _bottom != null:
			continue
		_bottom = (hud as HUD).subtitle_label.get_parent() as Control
		_bottom_was = _bottom.offset_bottom
		_bottom.offset_top = -10.0
		_bottom.offset_bottom = -10.0
		for part in (hud as HUD).root_control.get_children():
			if part is CanvasItem and part != _bottom:
				_dimmed.append(part)
				(part as CanvasItem).modulate.a = 0.0

func _put_back() -> void:
	for part in _dimmed:
		if is_instance_valid(part):
			part.modulate.a = 1.0
	_dimmed.clear()
	if is_instance_valid(_bottom):
		_bottom.offset_top = -HudLayout.SUB_BOTTOM
		_bottom.offset_bottom = _bottom_was
	_bottom = null
	if is_instance_valid(_speaker):
		_speaker.leave()
	if is_instance_valid(cam) and cam.current and is_instance_valid(player) and player.camera_rig != null:
		player.camera_rig.camera.make_current()

func finish() -> void:
	if is_queued_for_deletion() or (OS.is_debug_build() and OS.get_environment("UW_OPENING_SABOTAGE") == "stay"):
		return
	_put_back()
	set_process(false)
	queue_free()

func _on_line(speaker: String, text: String) -> void:
	if is_instance_valid(_speaker):
		_speaker.hush()
	if speaker == "Marco" and friend != null:
		_speaker = FaceTalk.of(friend)
		if _speaker != null:
			_speaker.speak(text, manager._subtitle_left, VoiceOver.seconds(speaker, text))

func _process(delta: float) -> void:
	for action: String in PLAY:
		if not Input.is_action_pressed(action):
			_still_down.erase(action)
		elif not _still_down.has(action):
			finish()
			return
	if not is_instance_valid(player) or player.is_dead():
		finish()
		return
	_at += delta
	var i := 0
	while i < shots.size() and _at >= float(shots[i].until):
		i += 1
	if i >= shots.size():
		finish()
		return
	var s := shots[i]
	if i != shot:
		shot = i
		_set_up(s)
		cam.fov = s.fov
	var from := float(shots[i - 1].until) if i > 0 else 0.0
	var t := smoothstep(0.0, 1.0, (_at - from) / (float(s.until) - from) * 0.5 + 0.25) if i > 0 else smoothstep(0.0, 1.0, _at / float(s.until))
	cam.global_position = (s.way[0] as Vector3).lerp(s.way[1], t)
	cam.look_at(s.aim, Vector3.UP)

func _free_side(s: Dictionary) -> Array:
	var space := cam.get_world_3d().direct_space_state
	for way: Array in s.options:
		var free := true
		for p: Vector3 in way:
			free = free and space.intersect_ray(PhysicsRayQueryParameters3D.create(s.aim + (p - s.aim).normalized() * 0.3, p, 1)).is_empty()
		if free:
			return way
	return s.options[0]
