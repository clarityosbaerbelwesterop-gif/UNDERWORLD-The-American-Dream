# UNDERWORLD - each story profile contains both missions and open-world activities.
# T-UI-02: Settings swaps the item list for the full options panel (pad/keyboard focus, B/Esc back).
class_name MainMenu
extends Control

signal standalone_selected

var items_box: VBoxContainer
var settings_box: VBoxContainer
var slots_box: VBoxContainer
var credits_box: VBoxContainer
var world: TitleWorld              # T-UI-06: the live city behind the menu, null where nothing is drawn
var _credits_btn: Button
var _settings_btn: Button
var _story_btn: Button
var _message: Label
var _leaving := false

func _ready() -> void:
	UWSettings.load_and_apply(get_tree())
	add_to_group(UWSettings.LOCALE_GROUP)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# T-UI-03: the menu is laid out on the 1920x1080 reference canvas (HudLayout), scaled onto the
	# window, so it keeps its share of the screen at any resolution.
	HudLayout.fit(self)
	get_viewport().size_changed.connect(_on_view_resized)
	var bg := preload("res://Scripts/ui/title_skyline.gd").new()
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if wants_world():
		world = TitleWorld.new()
		world.ready_to_show.connect(_on_world_ready.bind(bg))
		add_child(world)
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
	_story_btn = _item(items_box, "Story", UWSettings.text("menu_story"), show_slots)
	_item(items_box, "DeadDrop", UWSettings.text("menu_dead_drop"), _standalone)
	_settings_btn = _item(items_box, "Settings", UWSettings.text("menu_settings"), show_settings)
	_credits_btn = _item(items_box, "Credits", UWSettings.text("menu_credits"), show_credits)
	_item(items_box, "Quit", UWSettings.text("menu_quit"), AudioDirector.quit_game.bind(get_tree()))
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
	_item(slots_box, "Back", UWSettings.text("menu_back"), back)
	settings_box = UWSettings.build_panel(back)
	settings_box.visible = false
	settings_box.custom_minimum_size = Vector2(560, 0)
	v.add_child(settings_box)
	credits_box = TitleCredits.build_panel(back)
	credits_box.visible = false
	v.add_child(credits_box)
	_message = Label.new()
	_message.add_theme_font_size_override("font_size", 22)
	_message.add_theme_color_override("font_color", Color("ffb486"))
	v.add_child(_message)
	(items_box.get_child(0) as Button).grab_focus()
	UISounds.wire(self)                               # after the first focus: no hover tick at boot
	if AudioDirector.instance != null:
		AudioDirector.instance.set_music("menu")
	_on_locale_changed()
	if TitleIntro.wanted():
		var intro := TitleIntro.new()
		intro.waiting = func() -> bool: return world != null and not world.shown
		v.modulate.a = 0.0
		intro.done.connect(func(): create_tween().tween_property(v, "modulate:a", 1.0, 0.6))
		add_child(intro)

## The city needs a graphics card to be worth its loading time.
static func wants_world() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus" \
		and int(UWSettings.values["quality"]) > 0

func _on_world_ready(painted: Control) -> void:
	var shade := TextureRect.new()                    # keeps the words readable in front of any shot
	var ramp := GradientTexture2D.new()
	ramp.gradient = Gradient.new()
	ramp.gradient.offsets = PackedFloat32Array([0.0, 0.32, 0.62])
	ramp.gradient.colors = PackedColorArray([Color(0.03, 0.02, 0.05, 0.82), Color(0.03, 0.02, 0.05, 0.62), Color(0.03, 0.02, 0.05, 0.0)])
	shade.texture = ramp
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	move_child(shade, painted.get_index())
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fade := create_tween()
	fade.tween_property(painted, "modulate:a", 0.0, 1.2)
	fade.tween_callback(painted.hide)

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
		return UWSettings.text("slot_unreadable")
	if info.state == "empty":
		return UWSettings.text("slot_new_story")
	var location := UWSettings.text("city_new_york") if info.city == CampaignSlots.NY else UWSettings.text("city_los_angeles")
	if info.checkpoint:
		location = UWSettings.text("slot_dead_drop")
	elif String(info.get("mission", "")) != "":
		location += "  ·  " + info.mission                # T-MIS-10: what he is in the middle of
	return UWSettings.text("slot_continue") % [location, info.cash]

func _on_locale_changed() -> void:
	if not is_inside_tree() or items_box == null:
		return
	for item in items_box.get_children():
		if not item is Button:
			continue
		match String(item.name):
			"Story": item.text = UWSettings.text("menu_story")
			"DeadDrop": item.text = UWSettings.text("menu_dead_drop")
			"Settings": item.text = UWSettings.text("menu_settings")
			"Credits": item.text = UWSettings.text("menu_credits")
			"Quit": item.text = UWSettings.text("menu_quit")
	for item in slots_box.get_children():
		if not item is Button:
			continue
		if item.name == "Back":
			item.text = UWSettings.text("menu_back")
		elif String(item.name).begins_with("Slot"):
			var profile := int(String(item.name).trim_prefix("Slot"))
			item.text = "%02d    %s" % [profile, _summary(CampaignSlots.inspect(profile))]
	if credits_box != null:
		TitleCredits.refresh(credits_box)
	if _message != null and _message.has_meta("uw_save_error"):
		_message.text = UWSettings.text("open_save_error") % String(_message.get_meta("uw_save_error"))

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
	if (settings_box.visible or slots_box.visible or credits_box.visible) and e.is_action_pressed("ui_cancel"):
		back()
		get_viewport().set_input_as_handled()

func show_settings() -> void:
	items_box.visible = false
	settings_box.visible = true
	UWSettings.refresh(settings_box.get_node("Scroll/List"))     # H may have changed "hud" meanwhile
	(settings_box.get_node("Back") as Button).grab_focus()

func show_credits() -> void:
	items_box.visible = false
	credits_box.visible = true
	(credits_box.get_node("Scroll") as ScrollContainer).scroll_vertical = 0
	(credits_box.get_node("Back") as Button).grab_focus()

func back() -> void:
	UISounds.play("back")
	var previous := _story_btn if slots_box.visible else (_credits_btn if credits_box.visible else _settings_btn)
	credits_box.hide()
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
		_message.set_meta("uw_save_error", error_string(result))
		_message.text = UWSettings.text("open_save_error") % error_string(result)
		_leaving = false
