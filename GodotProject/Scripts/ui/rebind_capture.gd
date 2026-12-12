# UNDERWORLD - captures the next key / mouse button (or pad button / stick / trigger) for a rebind
# in the settings view (T-UI-02). Esc (keyboard) or Start (pad) cancels; 8 s without input cancels.
# Runs while the tree is paused (pause menu).
class_name RebindCapture
extends Node

var list: Control
var action := ""
var pad := false
var button: Button
var _t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func waiting() -> bool:
	return action != ""

func begin(act: String, is_pad: bool, b: Button) -> void:
	action = act
	pad = is_pad
	button = b
	_t = 8.0
	b.text = "Press a button... (Start cancels)" if is_pad else "Press a key... (Esc cancels)"

func cancel() -> void:
	if button != null:
		button.text = UWSettings.label_of(UWSettings.current(action, pad))
	action = ""

func _process(delta: float) -> void:
	if waiting():
		_t -= delta
		if _t <= 0.0:
			cancel()

func _input(e: InputEvent) -> void:
	if not waiting():
		return
	var take: InputEvent = null
	if pad:
		if e is InputEventJoypadButton and (e as InputEventJoypadButton).pressed:
			if (e as InputEventJoypadButton).button_index == JOY_BUTTON_START:
				cancel()
				get_viewport().set_input_as_handled()
				return
			take = e
		elif e is InputEventJoypadMotion and absf((e as InputEventJoypadMotion).axis_value) > 0.6:
			take = e
	else:
		if e is InputEventKey and (e as InputEventKey).pressed and not (e as InputEventKey).echo:
			if (e as InputEventKey).physical_keycode == KEY_ESCAPE or (e as InputEventKey).keycode == KEY_ESCAPE:
				cancel()
				get_viewport().set_input_as_handled()
				return
			take = e
		elif e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
			take = e
	if take == null:
		return
	get_viewport().set_input_as_handled()
	var act := action
	action = ""
	UWSettings.rebind(act, take, get_tree())
	if list != null:
		UWSettings.refresh(list)
	if button != null:
		button.grab_focus()
