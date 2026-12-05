# UNDERWORLD - player settings (T-OW-01 / M7 P0): master volume, mouse sensitivity, field of
# view, graphics quality. Stored in user://settings.cfg, applied on boot and on change.
class_name UWSettings
extends RefCounted

const PATH := "user://settings.cfg"
static var values := {"volume_db": 0.0, "mouse_sens": 1.0, "fov": 70.0, "quality": 2}

static func load_and_apply(tree: SceneTree) -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		for k in values:
			values[k] = cf.get_value("settings", k, values[k])
	apply(tree)

static func save() -> void:
	var cf := ConfigFile.new()
	for k in values:
		cf.set_value("settings", k, values[k])
	cf.save(PATH)

static func apply(tree: SceneTree) -> void:
	AudioServer.set_bus_volume_db(0, float(values["volume_db"]))
	if tree == null:
		return
	for cam in tree.root.find_children("*", "Camera3D", true, false):
		(cam as Camera3D).fov = float(values["fov"])
	for rig in tree.root.find_children("*", "Node3D", true, false):
		if rig.get_script() != null and "mouse_sensitivity" in rig:
			rig.set("mouse_sensitivity", 0.0025 * float(values["mouse_sens"]))
	var q := int(values["quality"])     # 0 low, 1 medium, 2 high
	for we in tree.root.find_children("*", "WorldEnvironment", true, false):
		var env := (we as WorldEnvironment).environment
		if env == null:
			continue
		env.ssao_enabled = q >= 1
		env.ssil_enabled = q >= 2
		env.sdfgi_enabled = env.sdfgi_enabled and q >= 2
		env.glow_enabled = q >= 1
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192][clampi(q, 0, 2)], true)

static func build_panel() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = "Settings"
	for s in [["Volume (dB)", "volume_db", -40.0, 6.0, 1.0], ["Mouse sensitivity", "mouse_sens", 0.2, 3.0, 0.05],
			["Field of view", "fov", 55.0, 95.0, 1.0], ["Graphics (0 low - 2 high)", "quality", 0.0, 2.0, 1.0]]:
		var l := Label.new()
		l.text = s[0]
		v.add_child(l)
		var sl := HSlider.new()
		sl.min_value = s[2]
		sl.max_value = s[3]
		sl.step = s[4]
		sl.value = float(values[s[1]])
		sl.custom_minimum_size = Vector2(320, 24)
		var key: String = s[1]
		sl.value_changed.connect(func(x: float):
			values[key] = x
			apply(v.get_tree())
			save())
		v.add_child(sl)
	return v
