## Demo controls. Read the live InputMap, including swaps and changes made in Pause.
## No separate action map; button names use the same SDL layout as Settings.
extends Label

var _pad := false
var _vehicle: Node3D
var _objective: ObjectiveData
var _boarding := false

func _ready() -> void:
	name = "ControlHints"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(44, 94)
	custom_minimum_size.x = 388
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_theme_font_size_override("font_size", 21)
	add_theme_color_override("font_color", Color("fff1da"))
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.04, 0.04, 0.06, 0.8)
	panel.set_content_margin_all(10)
	panel.border_width_left = 3
	panel.border_color = Color("ffb477")
	add_theme_stylebox_override("normal", panel)
	_pad = not Input.get_connected_joypads().is_empty()
	add_to_group(UWSettings.GROUP)
	add_to_group(UWSettings.LOCALE_GROUP)
	_refresh()

func _input(event: InputEvent) -> void:
	var pad: bool = event is InputEventJoypadButton and event.pressed or event is InputEventJoypadMotion and absf(event.axis_value) > 0.45
	if not pad and not ((event is InputEventKey or event is InputEventMouseButton) and event.pressed):
		return
	if pad != _pad:
		_pad = pad
		_refresh()

func _on_settings_applied() -> void:
	_refresh()

func _on_locale_changed() -> void:
	_refresh()

func bind_player(player: PlayerController) -> void:
	player.vehicle_changed.connect(_vehicle_changed)
	_vehicle_changed(player.vehicle)

func _vehicle_changed(current: Node3D) -> void:
	var before := _vehicle as Vehicle if is_instance_valid(_vehicle) else null
	if before != null and before.condition_changed.is_connected(_car_changed):
		before.condition_changed.disconnect(_car_changed)
		before.held_changed.disconnect(_car_changed)
	_vehicle = current
	if current is Vehicle:                    # T-VEH-09: a burning, dead or blocked car says so
		(current as Vehicle).condition_changed.connect(_car_changed)
		(current as Vehicle).held_changed.connect(_car_changed)
	_refresh()

func _car_changed(_what: Variant) -> void:
	_refresh()

func bind_mission(manager: MissionManager) -> void:
	manager.objective_started.connect(_started.bind(manager))
	manager.mission_completed.connect(func(_mission, _cash): _clear())
	manager.mission_failed.connect(func(_reason): _clear())
	_started(manager.current_index, manager.current_objective(), manager)

func _clear() -> void:
	_objective = null
	_boarding = false
	_refresh()

func _started(_index: int, obj: ObjectiveData, manager: MissionManager) -> void:
	_objective = obj
	_boarding = obj != null and obj.has_meta(&"uw_require_in")
	if obj != null and not obj.target_path.is_empty() and is_instance_valid(manager.level):
		var target := manager.level.get_node_or_null(obj.target_path)
		_boarding = _boarding or target is Vehicle or target is Aircraft
	_refresh()

func _key(action: String) -> String:
	var use_pad := _pad and not HudLayout.sabotage("keyboard")
	for event in InputMap.action_get_events(action):
		if UWSettings._is_pad(event) == use_pad:
			return UWSettings.label_of(UWSettings.to_dict(event))
	return "–"

func _row(action: String, en: String, de: String) -> String:
	return "[%s]  %s" % [_key(action), de if UWSettings.language() == "de" else en]

func _refresh() -> void:
	var rows: PackedStringArray = []
	var de := UWSettings.language() == "de"
	var car := _vehicle as Vehicle if is_instance_valid(_vehicle) else null
	var note := VehicleDamage.note(car, de)
	if note != "":
		rows.append(note)
	if note != "" and car.is_wrecked():       # no driving controls for a car that does not drive
		rows.append(_row("enter_vehicle", "Get out", "Aussteigen"))
	elif is_instance_valid(_vehicle):
		if _vehicle is Aircraft:
			rows.append(_row("sprint", "Full throttle", "Vollgas"))
			rows.append(_row("crouch", "Cut throttle", "Gas weg"))
			rows.append(_row("move_back", "Pull up", "Hochziehen"))
			rows.append(_row("move_forward", "Nose down", "Nase senken"))
		else:
			rows.append(_row("vehicle_accelerate", "Accelerate", "Gas geben"))
			rows.append(_row("vehicle_brake", "Brake / reverse", "Bremsen / rückwärts"))
			rows.append(_row("vehicle_handbrake", "Handbrake", "Handbremse"))
			rows.append(_row("enter_vehicle", "Exit when stopped", "Im Stand aussteigen"))
			rows.append(_row("radio_next", "Radio", "Radio"))
		var steer := ("Rollen" if de else "Roll") if _vehicle is Aircraft else ("Lenken" if de else "Steer")
		rows.append("[%s / %s]  %s" % [_key("move_left"), _key("move_right"), steer])
	elif _boarding or (_objective != null and _objective.kind == ObjectiveData.Kind.DELIVER and _objective.requires_package):
		rows.append(_row("enter_vehicle", "Get in", "Einsteigen"))
	elif _objective != null and _objective.kind == ObjectiveData.Kind.INTERACT:
		rows.append(_row("interact", "Interact", "Interagieren"))
	elif _objective != null and _objective.kind == ObjectiveData.Kind.SURVIVE:
		rows.append(_row("aim", "Aim", "Zielen"))
		rows.append(_row("fire", "Fire", "Feuern"))
		rows.append(_row("reload", "Reload", "Nachladen"))
		rows.append(_row("weapon_next", "Next weapon", "Nächste Waffe"))
	text = "\n".join(rows)
	visible = not rows.is_empty()
	reset_size()
