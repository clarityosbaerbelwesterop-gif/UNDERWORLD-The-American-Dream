# UNDERWORLD - campaign profiles, standalone Dead Drop, separate free roam and settings.
# T-UI-02: Settings swaps the item list for the full options panel (pad/keyboard focus, B/Esc back).
class_name MainMenu
extends Control

signal standalone_selected

var items_box: VBoxContainer
var settings_box: VBoxContainer
var slots_box: VBoxContainer
var _settings_btn: Button
var _story_btn: Button
var _message: Label
var _leaving := false

func _ready() -> void:
	UWSettings.load_and_apply(get_tree())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# T-UI-03: the menu is laid out on the 1920x1080 reference canvas (HudLayout), scaled onto the
	# window, so it keeps its share of the screen at any resolution.
	HudLayout.fit(self)
	get_viewport().size_changed.connect(_on_view_resized)
	var bg := preload("res://Scripts/ui/title_skyline.gd").new()
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	add_child(v)
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.position.x = 142
	v.add_theme_constant_override("separation", 8)
	var t := Label.new()
	t.text = "UNDERWORLD"
	var face := FontVariation.new()
	face.base_font = t.get_theme_default_font()
	face.variation_embolden = 1.35
	face.spacing_glyph = -4
	t.add_theme_font_override("font", face)
	t.add_theme_font_size_override("font_size", 100)
	t.add_theme_color_override("font_color", Color("fff1da"))
	v.add_child(t)
	var st := Label.new()
	st.text = "THE AMERICAN DREAM"
	var subtitle := FontVariation.new()
	subtitle.base_font = face.base_font
	subtitle.spacing_glyph = 13
	st.add_theme_font_override("font", subtitle)
	st.add_theme_font_size_override("font_size", 27)
	st.add_theme_color_override("font_color", Color("ffac75"))
	v.add_child(st)
	var gap := Control.new()
	gap.custom_minimum_size.y = 46
	v.add_child(gap)
	items_box = VBoxContainer.new()
	items_box.name = "Items"
	items_box.add_theme_constant_override("separation", 6)
	v.add_child(items_box)
	_story_btn = _item(items_box, "Story", "Story", show_slots)
	_item(items_box, "DeadDrop", "Dead Drop  ·  Single mission", _standalone)
	_item(items_box, "FreeRoam", "Free Roam  ·  Los Angeles", _launch.bind(CampaignSlots.ROAM))
	_settings_btn = _item(items_box, "Settings", "Settings", show_settings)
	_item(items_box, "Quit", "Quit", func(): get_tree().quit())
	slots_box = VBoxContainer.new()
	slots_box.name = "Slots"
	slots_box.hide()
	slots_box.add_theme_constant_override("separation", 8)
	v.add_child(slots_box)
	for profile in range(1, CampaignSlots.COUNT + 1):
		var info := CampaignSlots.inspect(profile)
		var slot := _item(slots_box, "Slot%d" % profile, "%02d    %s" % [profile, _summary(info)], _launch.bind(profile))
		slot.disabled = info.state == "invalid"
		if slot.disabled:
			slot.focus_mode = Control.FOCUS_NONE
	_item(slots_box, "Back", "Back", back)
	settings_box = UWSettings.build_panel(back)
	settings_box.visible = false
	settings_box.custom_minimum_size = Vector2(560, 0)
	v.add_child(settings_box)
	_message = Label.new()
	_message.add_theme_font_size_override("font_size", 22)
	_message.add_theme_color_override("font_color", Color("ffb486"))
	v.add_child(_message)
	(items_box.get_child(0) as Button).grab_focus()
	UISounds.wire(self)                               # after the first focus: no hover tick at boot
	if AudioDirector.instance != null:
		AudioDirector.instance.set_music("menu")

func _item(parent: VBoxContainer, id: String, caption: String, action: Callable) -> Button:
	var b := Button.new()
	b.name = id
	b.text = caption
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(580, 63)
	b.add_theme_font_size_override("font_size", 26)
	for state in ["normal", "hover", "focus", "pressed", "disabled"]:
		var selected: bool = state in ["focus", "pressed"]
		var box := StyleBoxFlat.new()
		box.set_content_margin(SIDE_LEFT, 26)
		box.set_content_margin(SIDE_RIGHT, 20)
		box.bg_color = Color("291e21ed") if state == "hover" else Color("100f1599")
		if selected:
			box.bg_color = Color("763325f2")
		box.border_width_left = 6 if selected else 2
		box.border_color = Color("ffb477") if selected else Color("ffd9ab40")
		b.add_theme_stylebox_override(state, box)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _summary(info: Dictionary) -> String:
	if info.state == "invalid":
		return "Unreadable save  ·  File protected"
	if info.state == "empty":
		return "New story  ·  Arrival"
	var location := "New York" if info.city == CampaignSlots.NY else "Los Angeles"
	if info.checkpoint:
		location = "Dead Drop  ·  Checkpoint"
	return "Continue  ·  %s  ·  $%d" % [location, info.cash]

func show_slots() -> void:
	items_box.hide()
	slots_box.show()
	for button: Button in slots_box.get_children():
		if not button.disabled:
			button.grab_focus()
			break

func _on_view_resized() -> void:
	HudLayout.fit(self)

func _exit_tree() -> void:
	if AudioDirector.instance != null and AudioDirector.instance.music_state == "menu":
		AudioDirector.instance.set_music("")      # the theme never runs on into the game

func _unhandled_input(e: InputEvent) -> void:
	if (settings_box.visible or slots_box.visible) and e.is_action_pressed("ui_cancel"):
		back()
		get_viewport().set_input_as_handled()

func show_settings() -> void:
	items_box.visible = false
	settings_box.visible = true
	UWSettings.refresh(settings_box.get_node("Scroll/List"))     # H may have changed "hud" meanwhile
	(settings_box.get_node("Back") as Button).grab_focus()

func back() -> void:
	UISounds.play("back")
	var previous := _story_btn if slots_box.visible else _settings_btn
	slots_box.hide()
	settings_box.visible = false
	items_box.visible = true
	_message.text = ""
	previous.grab_focus()

func _standalone() -> void:
	if _leaving:
		return
	_leaving = true
	standalone_selected.emit()

func _launch(profile: int) -> void:
	if _leaving:
		return
	_leaving = true
	var result := CampaignSlots.launch(get_tree(), profile)
	if result != OK:
		_message.text = "Could not open this save. %s" % error_string(result)
		_leaving = false
