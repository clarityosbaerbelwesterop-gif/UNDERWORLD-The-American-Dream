extends SceneTree
## T-UI-02 - options and accessibility, proven in play (each option on, off and after a reload):
## persistence incl. false / 0, legacy migration, per-bus volume, live FOV / invert Y / pad speed on
## the real camera rig, aim + sprint toggle, subtitle size / background / off, zero HUD counted as 0
## drawn elements in both HUDs (through a subtitle and a notice), the H key, pause on Esc / P / Start
## but never on pad B (B = crouch, and "back" inside the menu), every control in the main menu and
## the settings reachable with the D-pad alone, rebinding that swaps (and moves the shared Y pair
## together), a rebind made through the UI that the player then really uses, and reset to defaults.
## T-LOOK-05: UW_QUALITY_SABOTAGE=high forces High even on Low and Medium -> FAIL.
## T-PERF-05: UW_RENDER_SCALE_SABOTAGE=native keeps the active viewport at 100% -> FAIL.
## Negative control (manual): UW_SETTINGS_SABOTAGE=1 -> nothing is applied -> FAIL.
const HZ := 60.0
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	_run()

func _key(code: Key, pressed := true) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	return e

func _pad(button: JoyButton, pressed := true) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = pressed
	return e

## A real press + release through the viewport (GUI and _unhandled_input see it like a player's).
func _tap(e: InputEvent) -> void:
	root.push_input(e)
	var up := e.duplicate() as InputEvent
	up.set("pressed", false)
	root.push_input(up)

func _keys_of(action: String) -> Array:
	var out := []
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			out.append((e as InputEventKey).physical_keycode)
	return out

func _pads_of(action: String) -> Array:
	var out := []
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton:
			out.append((e as InputEventJoypadButton).button_index)
	return out

## Walks the focus graph with real D-pad presses (ui_up/down/left/right) from `start` and returns the
## set of controls reached. Compared against every visible focusable control under `scope`.
func _dpad_walk(start: Control, scope: Control) -> Array:
	var vp := start.get_viewport()
	var seen := {start: true}
	var todo: Array = [start]
	var dirs := [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]
	while not todo.is_empty():
		var c: Control = todo.pop_back()
		for d in dirs:
			c.grab_focus()
			_tap(_pad(d))
			var f := vp.gui_get_focus_owner()
			if f != null and scope.is_ancestor_of(f) and not seen.has(f):
				seen[f] = true
				todo.append(f)
	var missing := []
	for n in scope.find_children("*", "Control", true, false):
		var k := n as Control
		if k.focus_mode != Control.FOCUS_NONE and k.is_visible_in_tree() and not seen.has(k):
			missing.append(String(k.get_path()).get_file() + " (" + k.get_class() + ")")
	return missing

func _run() -> void:
	print("[GPTEST] == Settings / accessibility (T-UI-02)")
	await frames(2)     # autoloads (Audio: buses + boot settings) are ready
	var b := _pad(JOY_BUTTON_B)
	var a := _pad(JOY_BUTTON_A)
	check(b.is_action_pressed("ui_cancel") and a.is_action_pressed("ui_accept"),
		"pad A = accept and pad B = back in every menu (Godot's built-in ui_* are keyboard-only)")
	await _persistence()
	await _main_menu()
	await _in_world()
	await _rebinding()
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)

# --- 1. file round trip --------------------------------------------------------------------------
func _persistence() -> void:
	UWSettings.load_and_apply(self)
	check(UWSettings.values["hud"] == true and is_equal_approx(float(UWSettings.values["fov"]), 70.0),
		"a fresh profile starts on the defaults (HUD on, FOV 70)")
	check(_native(), "a fresh profile renders the world at native resolution")
	var want := {"hud": false, "master": 0.0, "effects": 50.0, "invert_y": true, "subtitle_size": 2,
		"fov": 90.0, "aim_toggle": true, "subtitles": false, "pad_sens": 7.0, "render_scale": 75}
	for k in want:
		UWSettings.values[k] = want[k]
	UWSettings.save()
	UWSettings.values = UWSettings.DEFAULTS.duplicate(true)
	UWSettings.load_and_apply(self)
	var same := true
	for k in want:
		if UWSettings.values[k] != want[k]:
			same = false
			print("   mismatch ", k, ": ", UWSettings.values[k], " != ", want[k])
	check(same, "every value survives save + reload, including false and 0 (%d keys)" % want.size())
	check(is_equal_approx(root.scaling_3d_scale, 0.75), "reloading 75% changes the 3D viewport")
	var sfx := AudioServer.get_bus_index("SFX")
	var master := AudioServer.get_bus_index("Master")
	check(sfx != -1 and absf(AudioServer.get_bus_volume_db(sfx) - linear_to_db(0.5)) < 0.05,
		"Effects 50 %% -> SFX bus at %.2f dB (-6.02 expected)" % (AudioServer.get_bus_volume_db(sfx) if sfx != -1 else 99.0))
	check(AudioServer.is_bus_mute(master), "Master 0 %% mutes the master bus")
	# legacy file: one master volume in dB (pre T-UI-02)
	var cf := ConfigFile.new()
	cf.set_value("settings", "volume_db", linear_to_db(0.5))
	cf.save(UWSettings.path())
	UWSettings.load_and_apply(self)
	check(absf(float(UWSettings.values["master"]) - 50.0) < 0.5 and UWSettings.values["hud"] == true,
		"an old settings file (volume_db) migrates to master %.1f %%, the rest defaults" % float(UWSettings.values["master"]))
	check(_native(), "a legacy file without render_scale restores native rendering after 75%")
	cf.set_value("settings", "quality", 1)
	cf.set_value("settings", "render_scale", 150)
	cf.save(UWSettings.path())
	UWSettings.load_and_apply(self)
	check(_native() and UWSettings.values["quality"] == 1, "unsupported render_scale falls back to native and retains Medium")
	UWSettings.reset_to_defaults(self)
	check(not AudioServer.is_bus_mute(master) and absf(AudioServer.get_bus_volume_db(sfx)) < 0.05,
		"restore defaults: master unmuted, SFX back to 0 dB")

# --- 2. main menu: D-pad reaches everything, B goes back -----------------------------------------
func _main_menu() -> void:
	var mm := (load("res://Scenes/UI/MainMenu.tscn") as PackedScene).instantiate() as MainMenu
	root.add_child(mm)
	await frames(3)
	var vp := mm.get_viewport()
	var first := mm.items_box.get_child(0) as Control
	check(vp.gui_get_focus_owner() == first, "the main menu opens with focus on its first item (%s)" % first.name)
	var miss := _dpad_walk(first, mm.items_box)
	check(miss.is_empty(), "D-pad reaches every main-menu item %s" % str(miss))
	mm.show_settings()
	await frames(2)
	var back := mm.settings_box.get_node("Back") as Control
	check(vp.gui_get_focus_owner() == back, "Settings opens with focus on Back")
	miss = _dpad_walk(back, mm.settings_box)
	check(miss.is_empty(), "D-pad reaches every control in Settings (rebind buttons, sliders, checks) %s" % str(miss))
	var language := _option(mm.settings_box, "language")
	await _choose_next(language, _key(KEY_ENTER), _key(KEY_DOWN))
	var timings := _check_button(mm.settings_box, "frame_times")
	check(mm._settings_btn.text == "Einstellungen" and mm.slots_box.get_node("Slot1").text.contains("Neue Geschichte")
		and back.text == "Zurück" and language.text == "Deutsch" and timings.text.contains("Bildzeiten"),
		"keyboard switches main, slot and display text to German in place")
	timings.grab_focus()
	_tap(_pad(JOY_BUTTON_A))
	await frames(1)
	var prefs := ConfigFile.new()
	check(prefs.load(UWSettings.path()) == OK and prefs.get_value("settings", "frame_times", false)
		and prefs.get_value("settings", "language") == "de", "controller enables the optional frame label; both choices persist")
	var resolution := _option(mm.settings_box, "render_scale")
	check(resolution != null and resolution.get_selected_id() == 100, "main menu offers native 3D resolution by default")
	if resolution != null:
		await _choose_next(resolution, _key(KEY_ENTER), _key(KEY_DOWN))
		var cfg := ConfigFile.new()
		check(resolution.get_selected_id() == 85 and is_equal_approx(root.scaling_3d_scale, 0.85)
			and cfg.load(UWSettings.path()) == OK and cfg.get_value("settings", "render_scale", -1) == 85,
			"keyboard picks 85% in the main menu and saves the percentage")
	back.grab_focus()
	_tap(_pad(JOY_BUTTON_B))
	await frames(1)
	check(not mm.settings_box.visible and mm.items_box.visible and vp.gui_get_focus_owner() == mm._settings_btn,
		"pad B leaves Settings and puts focus back on the Settings item")
	mm.queue_free()
	await frames(2)

# --- 3. in the world ------------------------------------------------------------------------------
func _in_world() -> void:
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(int(2.5 * HZ))
	var rig := w.player.camera_rig
	var cam := rig.get_node("Pitch/SpringArm3D/Camera3D") as Camera3D
	var hud := w.get_node("WorldHUD") as WorldHUD
	var combat := w.get_node("HUD") as HUD
	var menu := w.get_node("PauseMenu") as PauseMenu
	check(combat.frame_label.is_visible_in_tree() and menu.main_box.get_node("Resume").text == "Fortsetzen",
		"language and optional HUD readout reach the game and its pause menu")
	if DisplayServer.get_name() == "headless":
		check(combat.frame_label.text == "Bildzeiten nicht verfügbar", "headless never advertises rendered frame times")
		# Pure sample arithmetic, independent of the engine clock or measured drive.
		combat._sample_frame(1000)
		combat._sample_frame(101000)
		combat._sample_frame(501000)
		check(combat.frame_label.text == "Bild: 250.0 ms   ·   Spitze: 400.0 ms", "two known wall intervals show their mean and peak")
		combat._reset_sample()
	# FOV: live on the camera the player sees through (the rig owns it, the slider used to be overwritten)
	UWSettings.values["fov"] = 90.0
	UWSettings.apply(self)
	await frames(30)
	check(absf(cam.fov - 90.0) < 0.5, "FOV 90 reaches the gameplay camera live (%.1f)" % cam.fov)
	UWSettings.values["fov"] = 70.0
	UWSettings.apply(self)
	await frames(30)
	check(absf(cam.fov - 70.0) < 0.5, "and back to 70 (%.1f)" % cam.fov)
	# invert Y: same mouse motion, opposite pitch
	rig.require_mouse_capture = false
	var dp := []
	for inv in [false, true]:
		UWSettings.values["invert_y"] = inv
		UWSettings.apply(self)
		var p0: float = rig.pitch
		var mm := InputEventMouseMotion.new()
		mm.relative = Vector2(0, 40)
		root.push_input(mm)
		await frames(2)
		dp.append(rig.pitch - p0)
	check(absf(dp[0]) > 0.01 and signf(dp[0]) == -signf(dp[1]),
		"invert Y flips the pitch for the same mouse motion (%.3f vs %.3f rad)" % [dp[0], dp[1]])
	UWSettings.values["invert_y"] = false
	UWSettings.values["pad_sens"] = 8.0
	UWSettings.apply(self)
	check(is_equal_approx(rig.stick_look_speed, 6.0), "pad look sensitivity 8 -> 6.0 rad/s on the rig (%.2f)" % rig.stick_look_speed)
	UWSettings.values["pad_sens"] = 4.0
	UWSettings.apply(self)
	check(is_equal_approx(rig.stick_look_speed, 3.0), "pad sensitivity 4 = 3.0 rad/s = 172 deg/s (the tuned default)")
	# aim: toggle vs hold
	UWSettings.values["aim_toggle"] = true
	Input.action_press("aim")
	await frames(2)
	Input.action_release("aim")
	await frames(4)
	var latched := w.player.is_aiming
	Input.action_press("aim")
	await frames(2)
	Input.action_release("aim")
	await frames(4)
	check(latched and not w.player.is_aiming, "aim toggle: one tap aims and stays, the next tap stops")
	UWSettings.values["aim_toggle"] = false
	Input.action_press("aim")
	await frames(3)
	var held := w.player.is_aiming
	Input.action_release("aim")
	await frames(3)
	check(held and not w.player.is_aiming, "aim hold: aims only while held")
	# sliders say their value (capture: a bare FOV bar told the player nothing)
	var pnl := UWSettings.build_panel()
	root.add_child(pnl)
	var fsl: HSlider = null
	for n in pnl.find_children("*", "HSlider", true, false):
		if String(n.get_meta("uw_key", "")) == "fov":
			fsl = n
	fsl.value = 85.0
	var fl := fsl.get_meta("uw_label") as Label
	check(fl.text.ends_with(" 85"), "a slider shows its value as it moves (%s)" % fl.text)
	UWSettings.values["fov"] = 70.0
	UWSettings.refresh(pnl.get_node("Scroll/List"))
	check(fl.text.ends_with(" 70"), "refresh rewrites the readout too (%s)" % fl.text)
	UWSettings.apply(self)
	pnl.queue_free()
	# subtitles
	UWSettings.values["subtitle_size"] = 2
	UWSettings.values["subtitle_bg"] = 80.0
	UWSettings.apply(self)
	hud.show_subtitle("Sam", "You hear me? Package is in the garage.")
	var sb := hud.subtitle_label.get_theme_stylebox("normal") as StyleBoxFlat
	check(hud.subtitle_label.text.begins_with("Sam: ") and hud.subtitle_label.get_theme_font_size("font_size") == 40
		and sb != null and absf(sb.bg_color.a - 0.8) < 0.01,
		"subtitles: speaker name, Large = 40 px, background 80 %% (%d px)" % hud.subtitle_label.get_theme_font_size("font_size"))
	check(UWSettings.subtitle_seconds("a".repeat(84)) >= 7.0 and UWSettings.subtitle_seconds("Hi") == 2.5,
		"a subtitle stays as long as it takes to read (84 chars %.1f s, short 2.5 s)" % UWSettings.subtitle_seconds("a".repeat(84)))
	UWSettings.values["subtitles"] = false
	UWSettings.apply(self)
	hud.show_subtitle("Sam", "Still there?")
	combat._on_subtitle("Sam", "Still there?")
	check(hud.subtitle_label.text == "" and combat.subtitle_label.text == "", "subtitles off: neither HUD writes a line")
	check(not hud.subtitle_label.visible and not combat.subtitle_label.visible,
		"an empty subtitle hides its label, so no empty dark band is drawn (capture showed two)")
	UWSettings.values["subtitles"] = true
	UWSettings.values["subtitle_size"] = 1
	UWSettings.apply(self)
	# zero HUD - counted, not eyeballed
	hud.show_notice("Test notice", 3.0)
	await frames(3)
	var on_count := hud.drawn_elements() + combat.drawn_elements()
	check(on_count >= 6, "with the HUD on, %d HUD elements are drawn" % on_count)
	UWSettings.values["hud"] = false
	UWSettings.apply(self)
	hud.show_subtitle("Sam", "Nobody sees this.")
	hud.show_notice("Nor this.", 3.0)
	combat._on_subtitle("Sam", "Nor this.")
	w.cash += 50     # a cash toast
	await frames(10)
	check(hud.drawn_elements() == 0 and combat.drawn_elements() == 0,
		"No HUD: 0 elements drawn in both HUDs through a subtitle, notices and a cash change (%d + %d)" % [hud.drawn_elements(), combat.drawn_elements()])
	hud.fade_to(0.5, 0.01)
	await frames(3)
	check(hud.fade_alpha() > 0.4 and hud.drawn_elements() == 0, "the screen fade still works with the HUD off (it is not HUD)")
	hud.fade_to(0.0, 0.01)
	_tap(_key(KEY_H))
	await frames(2)
	check(UWSettings.values["hud"] == true and hud.drawn_elements() > 0, "H brings the HUD back in play")
	_tap(_key(KEY_H))
	await frames(2)
	var cf := ConfigFile.new()
	check(UWSettings.values["hud"] == false and cf.load(UWSettings.path()) == OK and cf.get_value("settings", "hud") == false,
		"H again hides it, and the choice is saved")
	_tap(_key(KEY_H))
	await frames(2)
	# pause: never pad B
	_tap(_pad(JOY_BUTTON_B))
	await frames(2)
	check(not menu.open and not paused, "pad B (crouch) does not open the pause menu")
	_tap(_pad(JOY_BUTTON_START))
	await frames(1)
	check(menu.open and paused, "pad Start pauses")
	check(menu.get_viewport().gui_get_focus_owner() == menu.main_box.get_child(0), "focus sits on Resume")
	var miss := _dpad_walk(menu.main_box.get_child(0) as Control, menu.main_box)
	check(miss.is_empty(), "D-pad reaches every pause-menu item %s" % str(miss))
	(menu.main_box.get_node("Settings") as Control).grab_focus()
	_tap(_pad(JOY_BUTTON_A))
	await frames(1)
	check(menu.settings_box.visible and menu.get_viewport().gui_get_focus_owner() == menu.settings_box.get_node("Back"),
		"pad A presses the focused item (Settings opens, focus on Back)")
	var list := menu.settings_box.get_node("Scroll/List")
	var bind := list.get_node("Bind_jump/Pad") as Button
	bind.grab_focus()
	await frames(1)
	_tap(_pad(JOY_BUTTON_A))
	await frames(1)
	check(bind.text == "Taste drücken (Start bricht ab)", "German rebinding prompt names the pad cancel button: %s" % bind.text)
	_tap(_pad(JOY_BUTTON_START))
	check(menu.open and bind.text == "A", "Start cancels capture without closing pause")
	var language := _option(menu.settings_box, "language")
	await _choose_next(language, _pad(JOY_BUTTON_A), _pad(JOY_BUTTON_DPAD_UP))
	check(language.text == "English" and menu.main_box.get_node("Resume").text == "Resume"
		and menu.main_box.get_parent().get_node("PauseTitle").text == "PAUSED"
		and menu.settings_box.get_node("Back").text == "Back" and _check_button(menu.settings_box, "frame_times").text.contains("peak"),
		"D-pad updates pause title, buttons and display labels without rebuilding the menu")
	_quality(w, menu.settings_box)
	await _render_scale(w, menu.settings_box)
	_tap(_pad(JOY_BUTTON_B))
	await frames(1)
	check(menu.open and menu.main_box.visible and not menu.settings_box.visible, "B in Settings goes back to the pause list")
	_tap(_pad(JOY_BUTTON_B))
	await frames(1)
	check(not menu.open and not paused, "B on the pause list resumes")
	_tap(_key(KEY_P))
	await frames(1)
	check(menu.open and paused, "P is a second pause key")
	_tap(_key(KEY_ESCAPE))
	await frames(1)
	check(not menu.open and not paused, "Esc closes it again")
	paused = false
	w.queue_free()
	await frames(3)

func _option(panel: Control, key: String) -> OptionButton:
	for option in panel.find_children("*", "OptionButton", true, false):
		if option.get_meta("uw_key", "") == key:
			return option as OptionButton
	return null

func _check_button(panel: Control, key: String) -> CheckButton:
	for button in panel.find_children("*", "CheckButton", true, false):
		if button.get_meta("uw_key", "") == key:
			return button as CheckButton
	return null

func _native() -> bool:
	return UWSettings.values["render_scale"] == 100 and is_equal_approx(root.scaling_3d_scale, 1.0) \
		and root.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR

## PopupMenu checks Input's just-pressed state for D-pad repeat. Viewport.push_input alone
## dispatches the event without updating that state.
func _menu_tap(event: InputEvent) -> void:
	for pressed: bool in [true, false]:
		var e := event.duplicate() as InputEvent
		e.set("pressed", pressed)
		Input.parse_input_event(e)
		Input.flush_buffered_events()

func _choose_next(option: OptionButton, accept: InputEvent, down: InputEvent) -> void:
	option.grab_focus()
	_menu_tap(accept)
	await process_frame
	var popup := option.get_popup()
	check(popup.visible, "accept opens the %s list at %s" % [option.get_meta("uw_key"), option.text])
	if popup.visible:
		_menu_tap(down)
		_menu_tap(accept)
		await process_frame

func _render_scale(w: WorldRoot, panel: Control) -> void:
	var resolution := _option(panel, "render_scale")
	check(resolution != null and resolution.get_selected_id() == 85 and is_equal_approx(root.scaling_3d_scale, 0.85),
		"85% carries into LA and survives Low, Medium, reload and High")
	if resolution == null:
		return
	var traffic := w.get_node("Traffic") as TrafficSystem
	var pedestrians := w.get_node("Pedestrians") as PedestrianSystem
	var budgets := Vector2i(traffic.max_cars, pedestrians.max_peds)
	var hud := w.get_node("WorldHUD") as WorldHUD
	var combat := w.get_node("HUD") as HUD
	var output := root.get_visible_rect()
	var minimap := HudLayout.screen_rect(hud.map)
	var health := HudLayout.screen_rect(combat.health_label)
	await _choose_next(resolution, _pad(JOY_BUTTON_A), _pad(JOY_BUTTON_DPAD_DOWN))
	var camera := root.get_camera_3d()
	check(camera != null and w.is_ancestor_of(camera) and resolution.get_selected_id() == 75
		and is_equal_approx(camera.get_viewport().scaling_3d_scale, 0.75)
		and camera.get_viewport().scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR,
		"pad picks spatial FSR at 75%% on the active LA camera while paused (selected %s, scale %.2f)" % [resolution.text, root.scaling_3d_scale])
	await _choose_next(resolution, _key(KEY_ENTER), _key(KEY_DOWN))
	check(is_equal_approx(root.scaling_3d_scale, 0.67) and root.msaa_3d == Viewport.MSAA_4X and root.use_taa
		and budgets == Vector2i(traffic.max_cars, pedestrians.max_peds),
		"67%% keeps High AA and both street-life budgets (selected %s, scale %.2f)" % [resolution.text, root.scaling_3d_scale])
	(panel.get_node("Scroll/List/ResetDefaults") as Button).pressed.emit()
	await process_frame
	check(_native() and resolution.get_selected_id() == 100, "Restore defaults returns viewport and selector to native")
	check(not combat.frame_label.visible and not _check_button(panel, "frame_times").button_pressed, "Restore defaults hides the HUD timer and resets its checkbox")
	check(root.get_visible_rect() == output and HudLayout.screen_rect(hud.map) == minimap
		and HudLayout.screen_rect(combat.health_label) == health, "native and reduced 3D use identical output and HUD pixel rectangles")

## Use the pause menu's real selection callback and the active environment, including
## presets that were off screen when the player changed the graphics setting.
func _quality(w: WorldRoot, panel: Control) -> void:
	var graphics := _option(panel, "quality")
	check(graphics != null, "Graphics selector exists in pause settings")
	if graphics == null:
		return
	var we := w.get_node("Lighting/WorldEnvironment") as WorldEnvironment
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	tod.set_hour(18.6)
	var golden := we.environment
	graphics.item_selected.emit(0)
	check(root.msaa_3d == Viewport.MSAA_DISABLED and not root.use_taa and not golden.ssr_enabled,
		"Low immediately disables MSAA, TAA and SSR")
	tod.set_hour(12.0)
	check(we.environment != golden and not we.environment.ssr_enabled and not we.environment.ssao_enabled,
		"Low survives the switch to a new midday preset")
	graphics.item_selected.emit(1)
	check(root.msaa_3d == Viewport.MSAA_2X and not root.use_taa and not we.environment.ssr_enabled
		and we.environment.ssao_enabled, "Medium uses 2x MSAA and SSAO without TAA or SSR")
	UWSettings.values["quality"] = 2
	UWSettings.apply(self)
	UWSettings.load_and_apply(self)
	check(UWSettings.values["quality"] == 1 and root.msaa_3d == Viewport.MSAA_2X
		and not root.use_taa and not we.environment.ssr_enabled, "Medium survives settings reload")
	graphics.item_selected.emit(2)
	check(root.msaa_3d == Viewport.MSAA_4X and root.use_taa and we.environment.ssr_enabled,
		"High uses 4x MSAA, TAA and SSR")
	tod.set_hour(18.6)
	check(we.environment == golden and golden.ssr_enabled and golden.ssil_enabled,
		"High restores reflections and indirect lighting on the cached golden-hour preset")

# --- 4. rebinding ---------------------------------------------------------------------------------
func _rebinding() -> void:
	UWSettings.reset_to_defaults(self)
	var swapped := UWSettings.rebind("jump", _key(KEY_C, true), self)
	check(KEY_C in _keys_of("jump") and KEY_SPACE in _keys_of("crouch") and not (KEY_C in _keys_of("crouch")),
		"jump -> C takes C from crouch and gives crouch Space (a swap, never two on one key) %s" % str(swapped))
	check(not _keys_of("jump").is_empty() and not _keys_of("crouch").is_empty(), "no action is left unbound")
	UWSettings.rebind("interact", _pad(JOY_BUTTON_X), self)
	check(JOY_BUTTON_X in _pads_of("interact") and JOY_BUTTON_X in _pads_of("enter_vehicle") and JOY_BUTTON_Y in _pads_of("reload"),
		"pad: interact -> X moves its shared partner (enter vehicle) too, reload gets Y")
	check(_keys_of("vehicle_accelerate") == [KEY_W], "foot and vehicle contexts do not steal from each other (W still accelerates)")
	UWSettings.load_and_apply(self)
	check(KEY_C in _keys_of("jump") and JOY_BUTTON_X in _pads_of("interact"), "bindings survive a reload")
	# through the UI, then used in play
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(int(2.0 * HZ))
	var menu := w.get_node("PauseMenu") as PauseMenu
	menu.toggle()
	menu.show_settings()
	await frames(3)
	var pc := menu.panel.get_global_rect().get_center()
	var vc := root.get_visible_rect().get_center()
	check(pc.distance_to(vc) < 4.0, "the pause panel is centred on screen (off by %.0f px)" % pc.distance_to(vc))
	menu.toggle()
	await frames(1)
	var list := menu.settings_box.get_node("Scroll/List")
	var btn := list.get_node("Bind_jump/Kb") as Button
	check(btn.text == "C", "the settings list shows the saved binding (jump = %s)" % btn.text)
	btn.pressed.emit()
	root.push_input(_key(KEY_K))
	root.push_input(_key(KEY_K, false))
	await frames(1)
	check(KEY_K in _keys_of("jump") and btn.text == "K", "rebinding from the menu: press the button, press K -> jump = K")
	await frames(30)
	var y0 := w.player.global_position.y
	Input.parse_input_event(_key(KEY_K))
	await frames(8)
	Input.parse_input_event(_key(KEY_K, false))
	var rose := w.player.global_position.y - y0
	check(rose > 0.1, "the player jumps on the new key K (rose %.2f m)" % rose)
	UWSettings.reset_to_defaults(self)
	check(_keys_of("jump") == [KEY_SPACE] and _keys_of("crouch") == [KEY_C] and JOY_BUTTON_Y in _pads_of("interact"),
		"restore defaults puts every binding back")
	w.queue_free()
	await frames(2)
