## Demo controls. Read the live InputMap, including swaps and changes made in Pause.
## No separate action map; button names use the same SDL layout as Settings.
## A hint is a promise (T-MIS-09): "Get in" needs a door he can open now, "Interact" the thing within reach,
## "Get out" a car that stands. Asked with the very tests the actions use, some ten times a second.
## Negative control (debug builds only): UW_HINT_SABOTAGE=always  shown for the whole objective, near or not (as shipped).
extends Label

var _pad := false
var _vehicle: Node3D
var _objective: ObjectiveData
var _boarding := false
var _manager: MissionManager
var _player: PlayerController
var _poll := 0

static func _always() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_HINT_SABOTAGE") == "always"

func _process(_delta: float) -> void:
	_poll -= 1
	if _poll <= 0:
		_poll = 6
		_refresh()

## The vehicle he can get into for this objective, by the same test as the button.
func _can_board() -> bool:
	if _objective == null or not (_boarding or _objective.requires_package):
		return false
	if _always():
		return _boarding or _objective.kind == ObjectiveData.Kind.DELIVER
	var door := _player.enterable_vehicle() if is_instance_valid(_player) else null
	if door == null or not is_instance_valid(_manager):
		return false
	if _objective.has_meta(&"uw_require_in"):
		return String(door.name) == String(_objective.get_meta(&"uw_require_in"))
	if _boarding:
		return door == _manager.level.get_node_or_null(_objective.target_path)
	var cargo := _manager.package
	return is_instance_valid(cargo) and (cargo.is_carried() or cargo.is_loaded() and cargo.vehicle == door)

func _can_use() -> bool:
	return _objective != null and _objective.kind == ObjectiveData.Kind.INTERACT \
		and (_always() or is_instance_valid(_manager) and _manager.interactable_in_reach() != null)

func _can_leave() -> bool:
	if _always():
		return _vehicle is Vehicle
	if _vehicle is Aircraft:
		return (_vehicle as Aircraft).on_ground and (_vehicle as Aircraft).speed <= 3.0
	var car := _vehicle as Vehicle
	return car != null and car.state == Vehicle.State.DRIVING and absf(car.forward_speed) <= car.data.exit_max_speed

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
	_player = player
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
	_manager = manager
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
			rows.append(_row("radio_next", "Radio", "Radio"))
		var steer := ("Rollen" if de else "Roll") if _vehicle is Aircraft else ("Lenken" if de else "Steer")
		rows.append("[%s / %s]  %s" % [_key("move_left"), _key("move_right"), steer])
		if _can_leave():
			rows.append(_row("enter_vehicle", "Get out", "Aussteigen"))
	elif _can_board():
		rows.append(_row("enter_vehicle", "Get in", "Einsteigen"))
	elif _can_use():
		rows.append(_row("interact", "Interact", "Interagieren"))
	elif _objective != null and _objective.kind == ObjectiveData.Kind.SURVIVE and not (is_instance_valid(_player) and _player.visual != null and _player.visual.hands_full()):
		rows.append(_row("aim", "Aim", "Zielen"))
		rows.append(_row("fire", "Fire", "Feuern"))
		rows.append(_row("reload", "Reload", "Nachladen"))
		rows.append(_row("weapon_next", "Next weapon", "Nächste Waffe"))
	var now := "\n".join(rows)
	if now == text and visible != rows.is_empty():
		return
	text = now
	visible = not rows.is_empty()
	reset_size()
