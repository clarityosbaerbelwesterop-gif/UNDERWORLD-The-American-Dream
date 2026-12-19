# UNDERWORLD - player settings (T-OW-01 / M7 P0, T-UI-02 accessibility pass).
# Stored in settings.cfg next to the saves (user://, or UW_SAVE_DIR in tests), applied on boot and
# on every change, live:
#   audio      master / music / effects / ambience / voice (0-100 %, per mixer bus)
#   camera     mouse sensitivity, pad look sensitivity 1-10 (4 = 3 rad/s = 172 deg/s), invert Y, FOV
#   controls   hold or toggle for aim and sprint; every gameplay action rebindable for keyboard/mouse
#              and pad separately - a binding taken from another action SWAPS (never two on one key)
#   display    show HUD (off = nothing drawn, also no subtitles / notices; key H), minimap,
#              subtitles on/off, size, background; graphics quality and independent 3D resolution
# Negative control: UW_SETTINGS_SABOTAGE=1 (debug builds) -> nothing is applied.
# T-PERF-05: UW_RENDER_SCALE_SABOTAGE=native ignores reduced 3D resolution in debug builds.
class_name UWSettings
extends RefCounted

const FILE := "settings.cfg"
const GROUP := "uw_settings_listeners"      ## nodes with _on_settings_applied() re-read the values
const DEFAULTS := {
	"master": 100.0, "music": 80.0, "effects": 100.0, "ambience": 85.0, "voice": 100.0,
	"mouse_sens": 1.0, "pad_sens": 4.0, "invert_y": false, "fov": 70.0, "quality": 2, "render_scale": 100,
	"aim_toggle": false, "sprint_toggle": false,
	"hud": true, "minimap": true, "minimap_rotate": true, "subtitles": true, "subtitle_size": 1, "subtitle_bg": 60.0,
}
const SUBTITLE_PX := [22, 30, 40]
const RENDER_SCALES := {100: "Native (100%)", 85: "85%", 75: "75%", 67: "67%"}
const BUS_GROUPS := {"master": ["Master"], "music": ["Music"], "effects": ["SFX", "Weapons", "Vehicles", "Foley", "UI"],
	"ambience": ["Ambience"], "voice": ["VO"]}
## Rebindable actions: [action, label, context]. Conflicts (and swaps) only inside one context;
## "any" conflicts with everything. pause stays fixed (Esc / P / Start always pause).
const ACTIONS := [
	["move_forward", "Move forward", "foot"], ["move_back", "Move back", "foot"],
	["move_left", "Move left", "foot"], ["move_right", "Move right", "foot"],
	["sprint", "Sprint", "foot"], ["walk", "Walk", "foot"], ["crouch", "Crouch", "foot"],
	["jump", "Jump", "foot"], ["aim", "Aim", "foot"], ["fire", "Fire", "foot"], ["reload", "Reload", "foot"],
	["interact", "Interact", "foot"], ["enter_vehicle", "Enter / exit vehicle", "foot"],
	["shoulder_swap", "Swap shoulder", "foot"],
	["weapon_next", "Next weapon", "foot"], ["weapon_prev", "Previous weapon", "foot"],
	["weapon_slot_1", "Weapon slot 1 (melee)", "foot"], ["weapon_slot_2", "Weapon slot 2 (pistol)", "foot"],
	["weapon_slot_3", "Weapon slot 3 (SMG)", "foot"], ["weapon_slot_4", "Weapon slot 4 (shotgun)", "foot"],
	["weapon_slot_5", "Weapon slot 5 (rifle)", "foot"], ["weapon_slot_6", "Weapon slot 6 (sniper)", "foot"],
	["weapon_slot_7", "Weapon slot 7 (thrown)", "foot"],
	["vehicle_accelerate", "Accelerate", "vehicle"], ["vehicle_brake", "Brake / reverse", "vehicle"],
	["vehicle_handbrake", "Handbrake", "vehicle"], ["toggle_hud", "Show / hide HUD", "any"],
]
## Pairs that share one button on purpose (TD-010: pad Y = interact AND enter vehicle).
const SHARED := [["interact", "enter_vehicle"]]

static var values := DEFAULTS.duplicate(true)
static var bind_kb := {}     ## action -> serialised event (keyboard / mouse), only overrides
static var bind_pad := {}    ## action -> serialised event (pad button / axis), only overrides
static var _defaults_kb := {}
static var _defaults_pad := {}

static func path() -> String:
	return SaveGame.save_dir().path_join(FILE)

static func sabotaged() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_SETTINGS_SABOTAGE") == "1"

# ------------------------------------------------------------------ load / save
static func load_and_apply(tree: SceneTree) -> void:
	_capture_defaults()
	values = DEFAULTS.duplicate(true)
	bind_kb = {}
	bind_pad = {}
	var cf := ConfigFile.new()
	if cf.load(path()) == OK:
		for k in values:
			values[k] = cf.get_value("settings", k, values[k])
		if not RENDER_SCALES.has(values["render_scale"]):
			values["render_scale"] = DEFAULTS["render_scale"]
		# pre-T-UI-02 files stored one master volume in dB
		if not cf.has_section_key("settings", "master") and cf.has_section_key("settings", "volume_db"):
			values["master"] = clampf(db_to_linear(float(cf.get_value("settings", "volume_db"))) * 100.0, 0.0, 100.0)
		bind_kb = cf.get_value("bindings", "kb", {})
		bind_pad = cf.get_value("bindings", "pad", {})
	apply(tree)
	if tree != null and tree.current_scene == null and not tree.process_frame.is_connected(_apply_late):
		tree.process_frame.connect(_apply_late.bind(tree), CONNECT_ONE_SHOT)   # boot: the scene comes after the autoload

static func _apply_late(tree: SceneTree) -> void:
	apply(tree)

static func save() -> void:
	var cf := ConfigFile.new()
	for k in values:
		cf.set_value("settings", k, values[k])
	cf.set_value("bindings", "kb", bind_kb)
	cf.set_value("bindings", "pad", bind_pad)
	DirAccess.make_dir_recursive_absolute(path().get_base_dir())
	cf.save(path())

static func reset_to_defaults(tree: SceneTree) -> void:
	values = DEFAULTS.duplicate(true)
	bind_kb = {}
	bind_pad = {}
	apply(tree)
	save()

# ------------------------------------------------------------------ apply (live)
static func apply(tree: SceneTree) -> void:
	if sabotaged():
		return
	apply_audio()
	apply_bindings()
	if tree == null:
		return
	for rig in tree.root.find_children("*", "CameraRig", true, false):
		apply_to_rig(rig as CameraRig)
	var q := _quality()
	tree.root.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	tree.root.use_taa = q >= 2
	_apply_render_scale(tree.root)
	for we in tree.root.find_children("*", "WorldEnvironment", true, false):
		apply_environment((we as WorldEnvironment).environment)
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192][q], true)
	tree.call_group(GROUP, "_on_settings_applied")

## Scale the 3D pass only. Spatial FSR keeps the preset's own AA and the HUD's full-size canvas.
static func _apply_render_scale(view: Viewport) -> void:
	var percent: int = values["render_scale"]
	if OS.is_debug_build() and OS.get_environment("UW_RENDER_SCALE_SABOTAGE") == "native":
		percent = 100
	var fsr := percent < 100 and RenderingServer.get_current_rendering_method() != "gl_compatibility"
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if fsr else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = percent / 100.0

static func _quality() -> int:
	# T-LOOK-05 negative control: ignore the menu and force the most expensive tier.
	if OS.is_debug_build() and OS.get_environment("UW_QUALITY_SABOTAGE") == "high":
		return 2
	return clampi(int(values["quality"]), 0, 2)    # Low, Medium, High

## Also called when a level loads or TimeOfDay switches to a new or cached preset.
static func apply_environment(env: Environment) -> void:
	if env == null or sabotaged():
		return
	var q := _quality()
	env.ssao_enabled = q >= 1
	env.ssil_enabled = q >= 2
	env.ssr_enabled = q >= 2
	if not env.has_meta(&"uw_sdfgi"):
		env.set_meta(&"uw_sdfgi", env.sdfgi_enabled)     # the scene's choice, so High brings it back
	env.sdfgi_enabled = bool(env.get_meta(&"uw_sdfgi")) and q >= 2
	env.glow_enabled = q >= 1

static func apply_audio() -> void:
	if sabotaged():
		return
	for k in BUS_GROUPS:
		var db := linear_to_db(maxf(float(values[k]) / 100.0, 0.0001))
		for b in BUS_GROUPS[k]:
			var i := AudioServer.get_bus_index(b)
			if i != -1:
				AudioServer.set_bus_volume_db(i, db)
				AudioServer.set_bus_mute(i, float(values[k]) <= 0.0)

## The rig owns its camera's FOV (it blends explore <-> aim every frame), so the setting goes to the
## rig, never straight to Camera3D.fov - that was overwritten on the next frame (the slider did nothing).
static func apply_to_rig(rig: CameraRig) -> void:
	if rig == null or sabotaged():
		return
	rig.mouse_sensitivity = 0.0025 * float(values["mouse_sens"])
	rig.stick_look_speed = 0.75 * float(values["pad_sens"])
	rig.invert_y = bool(values["invert_y"])
	rig.fov = float(values["fov"])
	rig.aim_fov = maxf(float(values["fov"]) - 15.0, 35.0)

## Vehicle chase cameras keep their tuned FOV curve and shift it by the player's FOV choice.
static func fov_offset() -> float:
	return 0.0 if sabotaged() else float(values.get("fov", 70.0)) - 70.0

# ------------------------------------------------------------------ subtitles (both HUDs)
static func subtitles_on() -> bool:
	return bool(values.get("hud", true)) and bool(values.get("subtitles", true))

## Reading time: 1.2 s + 14 characters a second, at least 2.5 s, at most 8 s.
static func subtitle_seconds(text: String) -> float:
	return clampf(1.2 + text.length() / 14.0, 2.5, 8.0)

## Writes a subtitle line; an empty line hides the label so its dark band is not drawn on its own.
static func set_subtitle(l: Label, text: String) -> void:
	if l == null:
		return
	l.text = text
	l.visible = text != ""
	fit_subtitle(l)

## T-UI-03: the dark band hugs its line (text + margins + outline), at most HudLayout.SUB_MAX_W
## wide; a longer line wraps inside that width. The label sits in a container with
## SIZE_SHRINK_CENTER, so its minimum width is its width.
static func fit_subtitle(l: Label) -> void:
	if l == null or l.text == "":
		return
	if HudLayout.sabotage("scale"):
		l.custom_minimum_size.x = HudLayout.SUB_MAX_W
		return
	var font := l.get_theme_font("font")
	var fs := l.get_theme_font_size("font_size")
	var w := font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if font != null else HudLayout.SUB_MAX_W
	var sb := l.get_theme_stylebox("normal")
	if sb != null:
		w += sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)
	w += 2.0 * l.get_theme_constant("outline_size") + 4.0       # outline both sides + rounding slack
	l.custom_minimum_size.x = minf(ceilf(w), HudLayout.SUB_MAX_W)

## Size (Small / Medium / Large) and a dark band behind the line (0-100 % opacity).
static func style_subtitle(l: Label) -> void:
	if l == null:
		return
	l.add_theme_font_size_override("font_size", SUBTITLE_PX[clampi(int(values.get("subtitle_size", 1)), 0, 2)])
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, clampf(float(values.get("subtitle_bg", 60.0)) / 100.0, 0.0, 1.0))
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	l.add_theme_stylebox_override("normal", sb)
	fit_subtitle(l)          # a new size changes the band's width

# ------------------------------------------------------------------ bindings
static func _is_pad(e: InputEvent) -> bool:
	return e is InputEventJoypadButton or e is InputEventJoypadMotion

static func _capture_defaults() -> void:
	if not _defaults_kb.is_empty() or not _defaults_pad.is_empty():
		return
	for a in ACTIONS:
		var act: String = a[0]
		if not InputMap.has_action(act):
			continue
		for e in InputMap.action_get_events(act):
			if _is_pad(e):
				if not _defaults_pad.has(act):
					_defaults_pad[act] = to_dict(e)
			elif not _defaults_kb.has(act):
				_defaults_kb[act] = to_dict(e)

static func current(action: String, pad: bool) -> Dictionary:
	_capture_defaults()
	var over := bind_pad if pad else bind_kb
	var defs := _defaults_pad if pad else _defaults_kb
	return over.get(action, defs.get(action, {}))

static func apply_bindings() -> void:
	_capture_defaults()
	for a in ACTIONS:
		var act: String = a[0]
		if not InputMap.has_action(act):
			continue
		for pad in [false, true]:
			var want := current(act, pad)
			for e in InputMap.action_get_events(act):
				if _is_pad(e) == pad:
					InputMap.action_erase_event(act, e)
			if not want.is_empty():
				InputMap.action_add_event(act, from_dict(want))

static func _context(action: String) -> String:
	for a in ACTIONS:
		if a[0] == action:
			return a[2]
	return ""

static func _shares(a: String, b: String) -> bool:
	for p in SHARED:
		if (p[0] == a and p[1] == b) or (p[0] == b and p[1] == a):
			return true
	return false

## Binds `action` to `ev` (keyboard/mouse or pad by the event's type). Every other action of the same
## context that held `ev` gets `action`'s previous binding - a swap, never an unbound action.
## Returns the actions that were swapped.
static func rebind(action: String, ev: InputEvent, tree: SceneTree = null) -> Array:
	var pad := _is_pad(ev)
	var want := to_dict(ev)
	var old := current(action, pad)
	var over := bind_pad if pad else bind_kb
	var swapped: Array = []
	var ctx := _context(action)
	for a in ACTIONS:
		var other: String = a[0]
		if other == action or _shares(other, action):
			continue
		if ctx != "any" and a[2] != "any" and a[2] != ctx:
			continue
		if same(current(other, pad), want):
			over[other] = old
			swapped.append(other)
	over[action] = want
	for p in SHARED:                         # the shared pair moves together
		if p.has(action):
			over[p[1] if p[0] == action else p[0]] = want
	if not sabotaged():
		apply_bindings()
	save()
	if tree != null:
		tree.call_group(GROUP, "_on_settings_applied")
	return swapped

static func same(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty() or a.get("t") != b.get("t"):
		return false
	if str(a["t"]) == "axis":
		return int(a["axis"]) == int(b["axis"]) and signf(float(a["v"])) == signf(float(b["v"]))
	return int(a["c"]) == int(b["c"])

static func to_dict(e: InputEvent) -> Dictionary:
	if e is InputEventKey:
		var k := e as InputEventKey
		return {"t": "key", "c": int(k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode)}
	if e is InputEventMouseButton:
		return {"t": "mouse", "c": int((e as InputEventMouseButton).button_index)}
	if e is InputEventJoypadButton:
		return {"t": "btn", "c": int((e as InputEventJoypadButton).button_index)}
	if e is InputEventJoypadMotion:
		var m := e as InputEventJoypadMotion
		return {"t": "axis", "axis": int(m.axis), "v": 1.0 if m.axis_value > 0.0 else -1.0}
	return {}

static func from_dict(d: Dictionary) -> InputEvent:
	match str(d.get("t", "")):
		"key":
			var k := InputEventKey.new()
			k.device = -1
			k.physical_keycode = int(d["c"]) as Key
			return k
		"mouse":
			var m := InputEventMouseButton.new()
			m.device = -1
			m.button_index = int(d["c"]) as MouseButton
			return m
		"btn":
			var b := InputEventJoypadButton.new()
			b.device = -1
			b.button_index = int(d["c"]) as JoyButton
			return b
		"axis":
			var j := InputEventJoypadMotion.new()
			j.device = -1
			j.axis = int(d["axis"]) as JoyAxis
			j.axis_value = float(d["v"])
			return j
	return null

const PAD_NAMES := {0: "A", 1: "B", 2: "X", 3: "Y", 4: "Back", 6: "Start", 7: "L3", 8: "R3", 9: "LB", 10: "RB",
	11: "D-pad up", 12: "D-pad down", 13: "D-pad left", 14: "D-pad right"}
static func label_of(d: Dictionary) -> String:
	match str(d.get("t", "")):
		"key":
			return OS.get_keycode_string(int(d["c"]) as Key)
		"mouse":
			return {1: "Mouse left", 2: "Mouse right", 3: "Mouse middle", 4: "Wheel up", 5: "Wheel down"}.get(int(d["c"]), "Mouse %d" % int(d["c"]))
		"btn":
			return PAD_NAMES.get(int(d["c"]), "Button %d" % int(d["c"]))
		"axis":
			var pos := float(d["v"]) > 0.0
			return ["Left stick " + ("right" if pos else "left"), "Left stick " + ("down" if pos else "up"),
				"Right stick " + ("right" if pos else "left"), "Right stick " + ("down" if pos else "up"),
				"LT", "RT"][clampi(int(d["axis"]), 0, 5)]
	return "-"

# ------------------------------------------------------------------ UI
## Settings view for the pause and main menu: Back button + a scrolling list that a pad can walk
## completely (focus follows; sliders, checks, option buttons and rebind buttons are all focusable).
static func build_panel(on_back: Callable = Callable()) -> VBoxContainer:
	var outer := VBoxContainer.new()
	outer.name = "Settings"
	outer.add_theme_constant_override("separation", 8)
	var back := Button.new()
	back.name = "Back"
	back.text = "Back"
	back.custom_minimum_size = Vector2(0, 40)
	if on_back.is_valid():
		back.pressed.connect(on_back)
	outer.add_child(back)
	var sc := ScrollContainer.new()
	sc.name = "Scroll"
	sc.follow_focus = true
	sc.custom_minimum_size = Vector2(540, 520)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(sc)
	var v := VBoxContainer.new()
	v.name = "List"
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	sc.add_child(v)
	var apply_now := func():
		apply(outer.get_tree())
		save()
	_section(v, "Display")
	_check(v, "Show HUD (off = nothing on screen, key H)", "hud", apply_now)
	_check(v, "Minimap", "minimap", apply_now)
	_check(v, "Minimap turns with the camera (off = north up)", "minimap_rotate", apply_now)
	_check(v, "Subtitles", "subtitles", apply_now)
	_option(v, "Subtitle size", "subtitle_size", {0: "Small", 1: "Medium", 2: "Large"}, apply_now)
	_slider(v, "Subtitle background (%)", "subtitle_bg", 0.0, 100.0, 5.0, apply_now)
	_slider(v, "Field of view", "fov", 55.0, 100.0, 1.0, apply_now)
	_option(v, "Graphics", "quality", {0: "Low", 1: "Medium", 2: "High"}, apply_now)
	_option(v, "3D resolution", "render_scale", RENDER_SCALES, apply_now)
	_section(v, "Audio")
	for s in [["Master", "master"], ["Music", "music"], ["Effects", "effects"], ["Ambience", "ambience"], ["Voice", "voice"]]:
		_slider(v, s[0] + " (%)", s[1], 0.0, 100.0, 5.0, apply_now)
	_section(v, "Camera")
	_slider(v, "Mouse sensitivity", "mouse_sens", 0.2, 3.0, 0.05, apply_now)
	_slider(v, "Pad look sensitivity (1-10)", "pad_sens", 1.0, 10.0, 1.0, apply_now)
	_check(v, "Invert look Y", "invert_y", apply_now)
	_section(v, "Controls")
	_check(v, "Aim: toggle instead of hold", "aim_toggle", apply_now)
	_check(v, "Sprint: toggle instead of hold", "sprint_toggle", apply_now)
	var cap := RebindCapture.new()
	cap.name = "RebindCapture"
	cap.list = v
	outer.add_child(cap)
	var head := HBoxContainer.new()
	for t in [["Action", 190], ["Keyboard / mouse", 160], ["Pad", 160]]:
		var l := Label.new()
		l.text = t[0]
		l.custom_minimum_size = Vector2(t[1], 0)
		head.add_child(l)
	v.add_child(head)
	for a in ACTIONS:
		if not InputMap.has_action(a[0]):
			continue
		var row := HBoxContainer.new()
		row.name = "Bind_" + str(a[0])
		var l := Label.new()
		l.text = a[1]
		l.custom_minimum_size = Vector2(190, 0)
		row.add_child(l)
		for pad in [false, true]:
			var b := Button.new()
			b.name = "Pad" if pad else "Kb"
			b.custom_minimum_size = Vector2(160, 34)
			b.text = label_of(current(a[0], pad))
			var act: String = a[0]
			var is_pad: bool = pad
			b.pressed.connect(func(): cap.begin(act, is_pad, b))
			row.add_child(b)
		v.add_child(row)
	var reset := Button.new()
	reset.name = "ResetDefaults"
	reset.text = "Restore default settings and bindings"
	reset.custom_minimum_size = Vector2(0, 38)
	reset.pressed.connect(func():
		reset_to_defaults(outer.get_tree())
		refresh(v))
	v.add_child(reset)
	return outer

## Re-reads every widget from `values` / the bindings (after a reset or a swap).
static func refresh(list: Control) -> void:
	for n in list.find_children("*", "", true, false):
		if not n.has_meta("uw_key"):
			continue
		var k: String = n.get_meta("uw_key")
		if n is HSlider:
			(n as HSlider).set_value_no_signal(float(values[k]))
			var lab := n.get_meta("uw_label", null) as Label
			if lab:
				lab.text = _slider_text(String(lab.get_meta("uw_text", "")), float(values[k]))
		elif n is CheckButton:
			(n as CheckButton).set_pressed_no_signal(bool(values[k]))
		elif n is OptionButton:
			var option := n as OptionButton
			option.select(option.get_item_index(int(values[k])))
	for row in list.get_children():
		if String(row.name).begins_with("Bind_"):
			var act := String(row.name).trim_prefix("Bind_")
			(row.get_node("Kb") as Button).text = label_of(current(act, false))
			(row.get_node("Pad") as Button).text = label_of(current(act, true))

static func _section(v: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Color(0.98, 0.78, 0.45))
	v.add_child(l)

static func _check(v: VBoxContainer, text: String, key: String, done: Callable) -> void:
	var c := CheckButton.new()
	c.text = text
	c.set_meta("uw_key", key)
	c.button_pressed = bool(values[key])
	c.toggled.connect(func(on: bool):
		values[key] = on
		done.call())
	v.add_child(c)

static func _slider_text(text: String, x: float) -> String:
	return "%s   %d" % [text, roundi(x)]

static func _slider(v: VBoxContainer, text: String, key: String, lo: float, hi: float, step: float, done: Callable) -> void:
	var l := Label.new()
	l.text = _slider_text(text, float(values[key]))
	l.set_meta("uw_text", text)
	v.add_child(l)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.set_meta("uw_key", key)
	sl.value = float(values[key])
	sl.custom_minimum_size = Vector2(320, 24)
	sl.focus_mode = Control.FOCUS_ALL
	sl.set_meta("uw_label", l)
	sl.value_changed.connect(func(x: float):
		values[key] = x
		l.text = _slider_text(text, x)
		done.call())
	v.add_child(sl)

## Store the item's ID (e.g. 75 percent), independent of its position in the menu.
static func _option(v: VBoxContainer, text: String, key: String, items: Dictionary, done: Callable) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(190, 0)
	h.add_child(l)
	var o := OptionButton.new()
	for id in items:
		o.add_item(items[id], id)
	o.set_meta("uw_key", key)
	o.select(o.get_item_index(int(values[key])))
	o.item_selected.connect(func(i: int):
		values[key] = o.get_item_id(i)
		done.call())
	h.add_child(o)
	v.add_child(h)
