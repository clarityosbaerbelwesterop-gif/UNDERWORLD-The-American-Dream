## Shared by the shipping boot, save, input-only playthrough and capture drivers.
## Select the standalone mission through the menu, with no direct mission calls.
extends RefCounted

static func press(viewport: Viewport, key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		viewport.push_input(event)

static func dead_drop(game: Node) -> bool:
	# SceneTree._initialize() can run before the root viewport has entered the tree.
	if not game.is_node_ready():
		await game.ready
	var menu := game.get_node_or_null("MainMenu") as MainMenu
	if menu == null:
		return false
	var tree := game.get_tree()
	if menu.has_node("Intro"):                    # T-UI-06: only where a window is open
		(menu.get_node("Intro") as TitleIntro).finish()
	await tree.process_frame
	await tree.process_frame
	press(tree.root, KEY_DOWN)
	if tree.root.gui_get_focus_owner() != menu.items_box.get_node("DeadDrop"):
		return false
	press(tree.root, KEY_ENTER)
	for i in 12:
		await tree.process_frame
		if game.has_node("LA_CallowayAve"):
			return true
	return false
