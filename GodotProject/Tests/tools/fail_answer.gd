## T-MIS-10: suites and autopilots answer the failure screen the way a player does, with the keyboard.
##   const ANSWER := preload("res://Tests/tools/fail_answer.gd")
##   await ANSWER.give(self)            "Retry from checkpoint"       await ANSWER.give(self, false)    "Quit mission"
extends RefCounted

static func _key(tree: SceneTree, code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await tree.process_frame
		await tree.physics_frame

static func give(tree: SceneTree, retry := true) -> bool:
	for i in 480:
		if FailScreen.up() and FailScreen.current.armed:
			break
		await tree.physics_frame
	if not FailScreen.up() or not FailScreen.current.armed:
		return false
	if not retry:
		await _key(tree, KEY_DOWN)
	await _key(tree, KEY_ENTER)
	for i in 1500:
		if not FailScreen.up() and not InputGate.closed():
			return true
		await tree.physics_frame
	return false
