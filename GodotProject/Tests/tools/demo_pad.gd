## Use SDL-style device events so InputMap, shared bindings, dead zones and the
## viewport all participate. No physical controller is required for the test.
extends RefCounted

static func button(id: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = id
	e.pressed = down
	e.pressure = 1.0 if down else 0.0
	Input.parse_input_event(e)
	Input.flush_buffered_events()

static func tap(id: JoyButton) -> void:
	button(id, true)
	button(id, false)

static func axis(id: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = id
	e.axis_value = clampf(value, -1.0, 1.0)
	Input.parse_input_event(e)
	Input.flush_buffered_events()

static func move(stick: Vector2) -> void:
	axis(JOY_AXIS_LEFT_X, stick.x)
	axis(JOY_AXIS_LEFT_Y, stick.y)

static func look(stick: Vector2) -> void:
	axis(JOY_AXIS_RIGHT_X, stick.x)
	axis(JOY_AXIS_RIGHT_Y, stick.y)
