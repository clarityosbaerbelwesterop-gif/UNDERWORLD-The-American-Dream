# UNDERWORLD - main menu (T-OW-01 / M7 P0): Story (M01 Dead Drop), Free Roam Los Angeles,
# Continue (world save), Settings, Quit. Golden-hour backdrop drawn as a gradient (no 3D load).
# T-UI-02: Settings swaps the item list for the full options panel (pad/keyboard focus, B/Esc back).
class_name MainMenu
extends Control

const STORY := "res://Scenes/Game_M01.tscn"
const WORLD := "res://Scenes/World/LA_World.tscn"
var items_box: VBoxContainer
var settings_box: VBoxContainer
var _settings_btn: Button

func _ready() -> void:
	UWSettings.load_and_apply(get_tree())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# T-UI-03: the menu is laid out on the 1920x1080 reference canvas (HudLayout), scaled onto the
	# window, so it keeps its share of the screen at any resolution.
	HudLayout.fit(self)
	get_viewport().size_changed.connect(_on_view_resized)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.09, 0.07, 0.06)
	add_child(bg)
	var grad := TextureRect.new()
	grad.set_anchors_preset(Control.PRESET_FULL_RECT)
	var g := Gradient.new()
	g.set_color(0, Color(0.95, 0.55, 0.25, 0.85))
	g.set_color(1, Color(0.08, 0.05, 0.10, 1.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0.5, 1.0)
	gt.fill_to = Vector2(0.5, 0.0)
	grad.texture = gt
	grad.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(grad)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	v.offset_left = 120
	v.offset_top = -220
	v.add_theme_constant_override("separation", 14)
	add_child(v)
	var t := Label.new()
	t.text = "UNDERWORLD"
	t.add_theme_font_size_override("font_size", 86)
	v.add_child(t)
	var st := Label.new()
	st.text = "THE AMERICAN DREAM"
	st.add_theme_font_size_override("font_size", 30)
	st.add_theme_color_override("font_color", Color(0.98, 0.78, 0.45))
	v.add_child(st)
	var has_save := SaveGame.exists(WorldRoot.SAVE_SLOT)
	var items := [["Story - Dead Drop", func(): get_tree().change_scene_to_file(STORY)],
		["Free Roam - Los Angeles", func(): _world(true)]]
	if has_save:
		items.insert(0, ["Continue", func(): _world(false)])
	items += [["Settings", show_settings], ["Quit", func(): get_tree().quit()]]
	items_box = VBoxContainer.new()
	items_box.name = "Items"
	items_box.add_theme_constant_override("separation", 14)
	v.add_child(items_box)
	for it in items:
		var b := Button.new()
		b.name = String(it[0]).get_slice(" ", 0)
		b.text = it[0]
		b.custom_minimum_size = Vector2(380, 48)
		b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(it[1])
		items_box.add_child(b)
		if it[0] == "Settings":
			_settings_btn = b
	settings_box = UWSettings.build_panel(back)
	settings_box.visible = false
	settings_box.custom_minimum_size = Vector2(560, 0)
	v.add_child(settings_box)
	(items_box.get_child(0) as Button).grab_focus()
	UISounds.wire(self)                               # after the first focus: no hover tick at boot
	if AudioDirector.instance != null:
		AudioDirector.instance.set_music("menu")

func _on_view_resized() -> void:
	HudLayout.fit(self)

func _exit_tree() -> void:
	if AudioDirector.instance != null and AudioDirector.instance.music_state == "menu":
		AudioDirector.instance.set_music("")      # the theme never runs on into the game

func _unhandled_input(e: InputEvent) -> void:
	if settings_box.visible and e.is_action_pressed("ui_cancel"):
		back()
		get_viewport().set_input_as_handled()

func show_settings() -> void:
	items_box.visible = false
	settings_box.visible = true
	UWSettings.refresh(settings_box.get_node("Scroll/List"))     # H may have changed "hud" meanwhile
	(settings_box.get_node("Back") as Button).grab_focus()

func back() -> void:
	UISounds.play("back")
	settings_box.visible = false
	items_box.visible = true
	_settings_btn.grab_focus()

func _world(fresh: bool) -> void:
	if fresh:
		SaveGame.delete(WorldRoot.SAVE_SLOT)
		SaveGame.delete(GameBoot.CAMPAIGN_SLOT)
	get_tree().change_scene_to_file(WORLD)
