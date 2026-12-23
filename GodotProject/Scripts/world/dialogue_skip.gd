## T-MIS-08 - a conversation in the player's own time: a tap goes on to the next line, holding the key leaves the
## scene. Lives on the dialogue camera and goes with it. Keys held since before the scene do not count, and a tap
## counts when it is released, so the press that skips never makes Jason jump afterwards.
## Negative control: UW_SKIP_SABOTAGE=deaf (debug builds).
class_name DialogueSkip
extends Node

const KEYS := ["interact", "ui_accept", "jump"]
const FROM := 0.35                     ## seconds of the scene before a key counts
const HOLD := 0.65                     ## seconds a key is held to leave the scene
var manager: MissionManager
var skipped := 0
var _t := 0.0
var _down := {}                        ## key -> seconds held, -1 = held since before

static func roll(cam: Node, m: MissionManager, hud: WorldHUD) -> DialogueSkip:
	var s := DialogueSkip.new()
	s.name = "Skip"
	s.manager = m
	cam.add_child(s)
	if hud != null:
		hud.show_skip_hint(UWSettings.label_of(UWSettings.current("interact", false)), UWSettings.label_of(UWSettings.current("interact", true)))
	return s

func _ready() -> void:
	for k in KEYS:
		if InputMap.has_action(k) and Input.is_action_pressed(k):
			_down[k] = -1.0

func _physics_process(delta: float) -> void:
	_t += delta
	if manager == null or not is_instance_valid(manager) or OS.is_debug_build() and OS.get_environment("UW_SKIP_SABOTAGE") == "deaf":
		return
	for k: String in KEYS:
		if not InputMap.has_action(k):
			continue
		if not Input.is_action_pressed(k):
			var held: float = _down.get(k, 0.0)
			_down.erase(k)
			if held > 0.0:
				_next(false)
				return
		elif not _down.has(k):
			if _t > FROM:
				_down[k] = delta
			else:
				_down[k] = -1.0
		elif _down[k] >= 0.0:
			_down[k] += delta
			if _down[k] >= HOLD:
				_next(true)
				return

func _next(all: bool) -> void:
	skipped += 1
	if all:
		set_physics_process(false)
	manager.skip_lines(all)
