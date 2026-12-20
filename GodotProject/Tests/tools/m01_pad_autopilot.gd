extends "res://Tests/tools/m01_autopilot.gd"
## Same navigation, cover choices and firing cadence as the keyboard run. Only
## SDL-layout button/axis events reach the game, including camera rotation.
const Pad := preload("res://Tests/tools/demo_pad.gd")
var _down := {}
var _axes := {}
var _turn := Vector2.ZERO

func _look_dir(dir: Vector3, pitch_override = null) -> void:
	var flat := Vector2(dir.x, dir.z).length()
	var yaw: float = atan2(-dir.x, -dir.z) if flat > 0.001 else rig.yaw
	var pitch: float = pitch_override if pitch_override != null else atan2(dir.y, flat)
	pitch = clampf(pitch, deg_to_rad(rig.min_pitch_deg), deg_to_rad(rig.max_pitch_deg))
	_turn = Vector2(wrapf(rig.yaw - yaw, -PI, PI), rig.pitch - pitch)

func _axis(id: JoyAxis, value: float) -> void:
	if _axes.get(id, 0.0) != value:
		Pad.axis(id, value)
		_axes[id] = value

func _button(id: JoyButton, down: bool) -> void:
	if _down.get(id, false) != down:
		Pad.button(id, down)
		_down[id] = down

# Map the desired strength back through the stick's circular dead zone.
func _stick(v: Vector2, action: StringName) -> Vector2:
	if v.length() <= 0.0001:
		return Vector2.ZERO
	return v.normalized() * lerpf(InputMap.action_get_deadzone(action), 1.0, minf(v.length(), 1.0))

func _apply_inputs() -> void:
	var move := Vector2(_pressed.get(&"move_right", 0.0) - _pressed.get(&"move_left", 0.0),
		_pressed.get(&"move_back", 0.0) - _pressed.get(&"move_forward", 0.0))
	# Strafe while panning: movement uses the heading *before* this tick's look.
	if player.vehicle == null:
		move = move.rotated(_turn.x)
	move = _stick(move, &"move_forward")
	var rate: float = rig.stick_look_speed * lerpf(1.0, rig.aim_sensitivity_scale, rig.aim_blend)
	var look := _stick(_turn * HZ / maxf(0.01, rate), &"look_right")
	_axis(JOY_AXIS_RIGHT_X, look.x)
	_axis(JOY_AXIS_RIGHT_Y, look.y)
	_axis(JOY_AXIS_LEFT_X, move.x)
	_axis(JOY_AXIS_LEFT_Y, move.y)
	_axis(JOY_AXIS_TRIGGER_RIGHT, _pressed.get(&"vehicle_accelerate", _pressed.get(&"fire", 0.0)))
	_axis(JOY_AXIS_TRIGGER_LEFT, _pressed.get(&"vehicle_brake", _pressed.get(&"aim", 0.0)))
	_button(JOY_BUTTON_Y, _pressed.has(&"interact") or _pressed.has(&"enter_vehicle"))
	_button(JOY_BUTTON_X, _pressed.has(&"reload"))
	_button(JOY_BUTTON_B, _pressed.has(&"crouch"))
	_button(JOY_BUTTON_LEFT_STICK, _pressed.has(&"sprint"))
	_turn = Vector2.ZERO
	_pressed.clear()
