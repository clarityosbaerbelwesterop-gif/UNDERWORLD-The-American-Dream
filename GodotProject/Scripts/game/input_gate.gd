## T-MIS-10: after a failure, a death or an arrest nothing he still holds down may act in the game that comes back.
## Shut from the moment it happens; when play returns, it opens as soon as every button, trigger and the walking
## stick he held at that moment was let go once. PlayerController.input_enabled, Vehicle and Aircraft ask closed().
## Negative control (debug builds): UW_CHECKPOINT_SABOTAGE=hot_input  the gate never shuts (as shipped before).
class_name InputGate
extends Node

static var _gate: InputGate
var _sealed := true
var _held := {}

static func closed() -> bool:
	return is_instance_valid(_gate) and not _gate.is_queued_for_deletion() \
		and not (OS.is_debug_build() and OS.get_environment("UW_CHECKPOINT_SABOTAGE") == "hot_input")

static func seal(tree: SceneTree) -> void:
	if not is_instance_valid(_gate) or _gate.is_queued_for_deletion():
		_gate = InputGate.new()
		_gate.name = "InputGate"
		_gate.process_mode = Node.PROCESS_MODE_ALWAYS
		_gate.process_physics_priority = -1000
		tree.root.add_child.call_deferred(_gate)
	_gate._sealed = true
	_gate._held.clear()

## The game is his again, as soon as his hands are off what they were holding.
static func release() -> void:
	if not is_instance_valid(_gate):
		return
	_gate._sealed = false
	for a in InputMap.get_actions():
		if not String(a).begins_with("look_") and (not String(a).begins_with("ui_") or a == &"ui_accept") and Input.is_action_pressed(a):
			_gate._held[a] = true
	if _gate._held.is_empty():
		_gate._open()

## A script that was driving for him lets go as well. That the car brakes, stays and does not listen to him while the
## gate is shut is the car's own rule: Vehicle.taken_away().
static func stop_car(player: PlayerController) -> void:
	var car := player.vehicle as Vehicle if player != null else null
	if car != null and closed():
		if CarTakeover.sabotage("dead_hands"):       # as shipped: nothing on a stolen car, reverse gear on his own
			car.set_controls(0.0, 0.7, 0.0)
		else:
			CarTakeover.release(car)

func _physics_process(_delta: float) -> void:
	if _sealed:
		return
	for a in _held.keys():
		if not Input.is_action_pressed(a):
			_held.erase(a)
	if _held.is_empty():
		_open()

func _open() -> void:
	_gate = null
	queue_free()
