## Inject the shared pad action through Godot so both Use and Enter see the press.
extends RefCounted

static func tap_y(tree: SceneTree) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = JOY_BUTTON_Y
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await tree.physics_frame
		await tree.physics_frame
