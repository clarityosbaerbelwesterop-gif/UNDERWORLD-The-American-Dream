# UNDERWORLD - pause menu (T-OW-01 / M7): Esc pauses the tree; Resume, Save, Settings (volume,
# mouse sensitivity, field of view, graphics quality), Main Menu, Quit. Settings persist in
# user://settings.cfg (UWSettings).
class_name PauseMenu
extends CanvasLayer

const MAIN_MENU := "res://Scenes/UI/MainMenu.tscn"
var panel: PanelContainer
var settings_box: VBoxContainer
var open := false

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(420, 0)
	panel.visible = false
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	v.add_child(title)
	for b in [["Resume", toggle], ["Save", _save], ["Settings", _toggle_settings], ["Main Menu", _main_menu], ["Quit", func(): get_tree().quit()]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.custom_minimum_size = Vector2(0, 44)
		btn.pressed.connect(b[1])
		v.add_child(btn)
	settings_box = UWSettings.build_panel()
	settings_box.visible = false
	v.add_child(settings_box)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		toggle()
		get_viewport().set_input_as_handled()

func toggle() -> void:
	open = not open
	panel.visible = open
	get_tree().paused = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED

func _save() -> void:
	var w := WorldRoot.of(self)
	if w != null:
		w.save()
		w.show_notice("Game saved.", 2.0)

func _toggle_settings() -> void:
	settings_box.visible = not settings_box.visible

func _main_menu() -> void:
	var w := WorldRoot.of(self)
	if w != null:
		w.save()
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU)
