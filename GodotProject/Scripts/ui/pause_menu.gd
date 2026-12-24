# UNDERWORLD - pause menu (T-OW-01 / M7, T-UI-02): Resume, Save, Settings, Main Menu, Quit.
# Opens on `pause` only (Esc, P, pad Start). Pad B is crouch in play, so B never opens the menu;
# inside the menu B / Esc (`ui_cancel`) go back one level. Focus always sits on a control, so the
# whole menu - settings and rebinding included - works with the pad alone. Unplugging a pad pauses.
# `toggle_hud` (H) switches the HUD off/on from anywhere. Settings: UWSettings (settings.cfg).
class_name PauseMenu
extends CanvasLayer

const MAIN_MENU := CampaignSlots.M01_SCENE # GameBoot hosts the title menu.
var panel: PanelContainer
var main_box: VBoxContainer
var settings_box: VBoxContainer
var open := false
var _settings_btn: Button
var _root: Control
var _save_result: Label
var _retry_save: Callable

func _ready() -> void:
	add_to_group(UWSettings.LOCALE_GROUP)
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH     # centred: without this the top-left corner
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH       # sat at the screen centre (T-UI-02 capture)
	panel.custom_minimum_size = Vector2(420, 0)
	var bg := StyleBoxFlat.new()                            # text over the street must stay readable
	bg.bg_color = Color(0.05, 0.05, 0.07, 0.92)
	bg.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", bg)
	panel.visible = false
	# T-UI-03: the menu sits on the 1920x1080 reference canvas (HudLayout), scaled onto the window.
	_root = Control.new()
	_root.name = "Root"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	HudLayout.fit(_root)
	get_viewport().size_changed.connect(_on_view_resized)
	_root.add_child(panel)
	var pad := MarginContainer.new()              # the list must not touch the panel edge
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(pad)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pad.add_child(v)
	var title := Label.new()
	title.name = "PauseTitle"
	title.text = UWSettings.text("pause_title")
	title.set_meta("uw_locale_key", "pause_title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	v.add_child(title)
	main_box = VBoxContainer.new()
	main_box.name = "Main"
	main_box.add_theme_constant_override("separation", 10)
	v.add_child(main_box)
	for b in [["Resume", "pause_resume", toggle], ["Save", "pause_save", _save], ["Settings", "pause_settings", show_settings],
		["MainMenu", "pause_main_menu", _main_menu], ["Quit", "pause_quit", AudioDirector.quit_game.bind(get_tree())]]:
		var btn := Button.new()
		btn.name = String(b[0])
		btn.text = UWSettings.text(String(b[1]))
		btn.set_meta("uw_locale_key", String(b[1]))
		btn.custom_minimum_size = Vector2(0, 44)
		btn.pressed.connect(b[2])
		main_box.add_child(btn)
		if b[0] == "Settings":
			_settings_btn = btn
	_save_result = Label.new()
	_save_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_save_result.visible = false
	main_box.add_child(_save_result)
	settings_box = UWSettings.build_panel(back)
	settings_box.visible = false
	v.add_child(settings_box)
	UISounds.wire(self)
	Input.joy_connection_changed.connect(_on_joy_changed)
	_on_locale_changed()

func _on_locale_changed() -> void:
	if _save_result == null:
		return
	var title := main_box.get_parent().get_node("PauseTitle") as Label
	title.text = UWSettings.text("pause_title")
	for item in main_box.get_children():
		if item is Button and item.has_meta("uw_locale_key"):
			item.text = UWSettings.text(item.get_meta("uw_locale_key"))
	if _retry_save.is_valid():
		(main_box.get_node("Resume") as Button).text = UWSettings.text("retry_save")
		_save_result.text = UWSettings.text("reward_pending")
	elif _save_result.has_meta("uw_save_ok"):
		_save_result.text = UWSettings.text("save_ok" if bool(_save_result.get_meta("uw_save_ok")) else "save_failed")

func _on_view_resized() -> void:
	HudLayout.fit(_root)

## Handling an event in the viewport still leaves its press in Input until the
## next physics tick. Remember the press, even when Resume fires on release.
func _input(event: InputEvent) -> void:
	if not open or not event.is_pressed() or event.is_echo():
		return
	if OS.is_debug_build() and OS.get_environment("UW_PAD_SABOTAGE") == "resume":
		return
	for player in get_tree().get_nodes_in_group(&"player"):
		if player is PlayerController:
			player.consume_menu_press(event)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("toggle_hud"):
		UWSettings.values["hud"] = not bool(UWSettings.values["hud"])
		UWSettings.apply(get_tree())
		UWSettings.save()
		get_viewport().set_input_as_handled()
	elif open and e.is_action_pressed("ui_cancel"):
		back()          # Esc / pad B: one level back (settings -> list -> resume)
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("pause"):
		toggle()        # Esc / P / pad Start
		get_viewport().set_input_as_handled()

## Keep a failed campaign handoff paused. Settings and exit remain accessible.
func show_save_retry(action: Callable) -> void:
	if not open:
		toggle()
	_retry_save = action
	_on_locale_changed()
	_save_result.show()
	_show_main()

func toggle() -> void:
	if FailScreen.up():
		return                   # T-MIS-10: a failed mission asks its own question first
	if open and _retry_save.is_valid():
		if not _retry_save.call():
			return
		_retry_save = Callable()
		_on_locale_changed()
	open = not open
	panel.visible = open
	get_tree().paused = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	if open:
		_save_result.hide()
		_show_main()
	else:
		var f := panel.get_viewport().gui_get_focus_owner()
		if f != null:
			f.release_focus()

## One level back: settings -> main list -> resume.
func back() -> void:
	UISounds.play("back")
	if settings_box.visible:
		_show_main()
		_settings_btn.grab_focus()
	elif open:
		toggle()

func show_settings() -> void:
	main_box.visible = false
	settings_box.visible = true
	UWSettings.refresh(settings_box.get_node("Scroll/List"))     # H may have changed "hud" meanwhile
	(settings_box.get_node("Back") as Button).grab_focus()

func _show_main() -> void:
	settings_box.visible = false
	main_box.visible = true
	(main_box.get_child(0) as Button).grab_focus()

func _on_joy_changed(_device: int, connected: bool) -> void:
	if not connected and not open and is_inside_tree():
		toggle()

func _save() -> bool:
	var w := WorldRoot.of(self)
	if w == null:
		return true
	var result := w.save()
	_save_result.show()
	_save_result.set_meta("uw_save_ok", result == OK)
	_save_result.text = UWSettings.text("save_ok" if result == OK else "save_failed")
	return result == OK

func _main_menu() -> void:
	if not _save():
		return
	get_tree().paused = false
	LoadingScreen.travel(get_tree(), MAIN_MENU, "")
