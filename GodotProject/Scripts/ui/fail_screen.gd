## T-MIS-10: a mission that fails says so. The picture slows and loses its colour, the title and the reason stand on it,
## then it holds still and asks: go on from the last step, or leave the mission. Only the answer moves the game on.
## Same look and timing as WASTED / BUSTED (RespawnSystem). Used by StoryMissions and by GameBoot (Dead Drop).
##   FailScreen.raise(host, reason, retry, quit)      retry and quit run behind the black
## `ready_to_show` (optional) says when the place he comes back to can be looked at.
class_name FailScreen
extends CanvasLayer

const SLOWMO := 0.45
const HOLD := 1.7                 # s, a lost car or a lost partner
const HOLD_DEATH := 2.8           # s, his fall is played out
const FADE := 0.35
const ARM := 0.3                  # s the answers wait, so a hammered button answers nothing
const PATIENCE := 20.0            # s behind the black at most
const RED := Color(0.78, 0.12, 0.10)

static var current: FailScreen

var reason := ""
var retry: Callable
var quit: Callable
var ready_to_show: Callable
var armed := false
var answered := false
var retry_button: Button
var quit_button: Button
var _root: Control
var _black: ColorRect
var _box: VBoxContainer
var _hint: Label
var _reason_label: Label
var _pad := false
var _env: Environment
var _was := [false, 1.0]
var _hidden: Array[CanvasLayer] = []
var _paused_by_me := false
var _gave_back := false
signal _tick                      # own clock: a wait that ends with this node, whatever happens to the scene

static func up() -> bool:
	return is_instance_valid(current) and not current.is_queued_for_deletion()

## What the player reads for a reason of the mission machinery.
static func plain(why: String) -> String:
	var key := "fail_" + why.to_lower().replace(".", "").replace(" ", "_")
	if why.begins_with("gone:"):
		var who := "who_" + why.trim_prefix("gone:").to_lower()
		return UWSettings.text("fail_gone") % (UWSettings.text(who) if UWSettings.TEXT_EN.has(who) else why.trim_prefix("gone:"))
	return UWSettings.text(key) if UWSettings.TEXT_EN.has(key) else why

static func raise(host: Node, why: String, on_retry: Callable, on_quit: Callable, stands := Callable()) -> FailScreen:
	if up():
		return current
	var s := FailScreen.new()
	s.name = "FailScreen"
	s.reason = why
	s.retry = on_retry
	s.quit = on_quit
	s.ready_to_show = stands
	s.layer = 40
	s.process_mode = Node.PROCESS_MODE_ALWAYS
	current = s
	InputGate.seal(host.get_tree())
	host.add_child(s)
	return s

func _ready() -> void:
	add_to_group(UWSettings.LOCALE_GROUP)
	_pad = not Input.get_connected_joypads().is_empty()
	_build()
	get_viewport().size_changed.connect(func() -> void: HudLayout.fit(_root))
	_drain(true)
	Engine.time_scale = SLOWMO
	var look := _root.create_tween().set_ignore_time_scale(true)
	_box.modulate.a = 0.0
	look.tween_property(_box, "modulate:a", 1.0, FADE)
	await _seconds(HOLD_DEATH if reason == "Jason died" else HOLD)
	Engine.time_scale = 1.0
	_paused_by_me = not get_tree().paused
	get_tree().paused = true
	for b: Button in [retry_button, quit_button]:
		b.show()
	_hint.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _seconds(ARM)
	while Input.is_action_pressed("ui_accept") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		await _tick                                  # what he hammered in the fight is no answer
	armed = true
	for b: Button in [retry_button, quit_button]:
		b.disabled = false
	retry_button.grab_focus()

func _physics_process(_delta: float) -> void:
	_tick.emit()

func _exit_tree() -> void:
	if not _gave_back:
		Engine.time_scale = 1.0
		if _paused_by_me:
			get_tree().paused = false
	_give_back()
	if current == self:
		current = null

func _give_back() -> void:
	if _gave_back:
		return
	_gave_back = true
	_drain(false)
	for l in _hidden:
		if is_instance_valid(l):
			l.show()
	InputGate.release()

func _seconds(s: float) -> void:
	var t := create_tween().set_ignore_time_scale(true)
	t.tween_interval(s)
	await t.finished

func answer(again: bool) -> void:
	if answered or not armed:
		return
	answered = true
	for b: Button in [retry_button, quit_button]:
		b.release_focus()
		b.disabled = true
	var to_black := create_tween().set_ignore_time_scale(true)
	to_black.tween_property(_black, "color:a", 1.0, FADE)
	await to_black.finished
	_box.hide()
	_drain(false)
	get_tree().paused = false
	_paused_by_me = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	(retry if again else quit).call()
	for i in 8:                                      # bodies, cameras and the streamer take their new places
		await _tick
	var from := Time.get_ticks_msec()
	while ready_to_show.is_valid() and not ready_to_show.call() and Time.get_ticks_msec() - from < PATIENCE * 1000.0:
		await _tick
	_give_back()
	var to_play := create_tween().set_ignore_time_scale(true)
	to_play.tween_property(_black, "color:a", 0.0, FADE)
	current = null                                   # the next failure has its own screen
	await to_play.finished
	queue_free()

## Nothing but the two answers: no pause menu, no map, no HUD switch while it is up.
func _input(event: InputEvent) -> void:
	if current != self:
		return
	var pad := event is InputEventJoypadButton or event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.45
	if (pad or event is InputEventKey or event is InputEventMouseButton) and pad != _pad:
		_pad = pad
		_on_locale_changed()
	for a in InputMap.get_actions():
		if not String(a).begins_with("ui_") and event.is_action(a, true) and not _drives_menu(event):
			get_viewport().set_input_as_handled()
			return
	if answered or not armed:
		get_viewport().set_input_as_handled()

static func _drives_menu(event: InputEvent) -> bool:
	return event is InputEventMouse or ["ui_accept", "ui_up", "ui_down", "ui_left", "ui_right", "ui_focus_next", "ui_focus_prev"].any(
		func(a: String) -> bool: return event.is_action(a))

func _on_locale_changed() -> void:
	(_box.get_node("Title") as Label).text = UWSettings.text("fail_title")
	_reason_label.text = plain(reason)
	retry_button.text = UWSettings.text("fail_retry")
	quit_button.text = UWSettings.text("fail_quit")
	_hint.text = UWSettings.text("fail_hint_pad" if _pad else "fail_hint_keys")

## Anchors alone keep the size a control has, and a new one has none: the shade and the black were never drawn.
## Negative control (debug builds): UW_CHECKPOINT_SABOTAGE=bare_screen  anchors only, as shipped before.
static func _fill(c: Control) -> void:
	if OS.is_debug_build() and OS.get_environment("UW_CHECKPOINT_SABOTAGE") == "bare_screen":
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		return
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	HudLayout.fit(_root)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.35)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.name = "Shade"
	_root.add_child(shade)
	_fill(shade)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 16)
	_root.add_child(_box)
	_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_box.custom_minimum_size = Vector2(1200, 420)
	for row: Array in [["Title", 104, RED, 14], ["Reason", 34, Color(0.96, 0.92, 0.86), 6]]:
		var l := Label.new()
		l.name = row[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", row[1])
		l.add_theme_color_override("font_color", row[2])
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("outline_size", row[3])
		_box.add_child(l)
	_reason_label = _box.get_node("Reason") as Label
	var gap := Control.new()
	gap.custom_minimum_size.y = 26
	_box.add_child(gap)
	retry_button = _button("Retry", answer.bind(true))
	quit_button = _button("Quit", answer.bind(false))
	_hint = Label.new()
	_hint.name = "Hint"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 21)
	_hint.add_theme_color_override("font_color", Color("fff1da"))
	_hint.hide()
	_box.add_child(_hint)
	_black = ColorRect.new()
	_black.name = "Black"
	_black.color = Color(0, 0, 0, 0)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_black)
	_fill(_black)
	_on_locale_changed()
	UISounds.wire(self)
	for l: Node in get_parent().find_children("*", "CanvasLayer", true, false):
		if (l is HUD or l is WorldHUD) and (l as CanvasLayer).visible:
			_hidden.append(l)
			(l as CanvasLayer).hide()

func _button(label: String, does: Callable) -> Button:
	var b := Button.new()
	b.name = label
	b.disabled = true
	b.hide()
	b.custom_minimum_size = Vector2(460, 56)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 26)
	b.pressed.connect(does)
	_box.add_child(b)
	return b

func _drain(on: bool) -> void:
	if on:
		for we: WorldEnvironment in get_parent().find_children("*", "WorldEnvironment", true, false):
			_env = we.environment
		if _env != null:
			_was = [_env.adjustment_enabled, _env.adjustment_saturation]
			_env.adjustment_enabled = true
			_env.adjustment_saturation = 0.15
	elif _env != null:
		_env.adjustment_enabled = _was[0]
		_env.adjustment_saturation = _was[1]
		_env = null
