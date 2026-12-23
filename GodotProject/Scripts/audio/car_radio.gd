## T-OW-22: the car radio. Every car has its own station; `radio_next` / `radio_prev` turn the dial,
## "off" is one of the stops and stays off until he turns it on again. The stations run on whether
## anybody listens or not: get back in and the song has moved on. While it plays, the score rests.
## Child of the AudioDirector, so it also works in missions without the open world.
## Data: Data/Content/radio.json. Bus "Radio" sends to "Music": the music slider and the ducking
## under gunfire count for it too.
## Negative control (debug builds only): UW_RADIO_SABOTAGE=restart (songs start from the top every
## time), =score (the score plays on underneath), =city (every station everywhere).
class_name CarRadio
extends Node

const DATA := "res://Data/Content/radio.json"
const OFF := ""
const CARD_S := 4.0
const DIM_DB := -60.0

static var switched_off := false         ## he turned it off himself: the next car stays quiet as well

var station := OFF
var song: Array = []                     ## [event id, title, artist]
var car: Node3D
var clock := 0.0                         ## seconds since the stations went on air
var card: Label
var _all: Array = []
var _silent: Array = []
var _gap := 1.2
var _player: AudioStreamPlayer
var _director: AudioDirector
var _card_t := 0.0
var _until := 0.0                        ## clock at which the running song ends
var _root: Control
var _lengths := {}

static func sabotage(mode: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_RADIO_SABOTAGE").strip_edges() == mode

func setup(director: AudioDirector) -> void:
	_director = director
	name = "CarRadio"
	if AudioServer.get_bus_index("Radio") == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Radio")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, &"Music")
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else null
	if d is Dictionary:
		_all = d.get("stations", [])
		_silent = d.get("silent", [])
		_gap = float(d.get("gap_s", 1.2))
	clock = 37.0
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_player = AudioStreamPlayer.new()
	_player.name = "Speaker"
	_player.bus = &"Radio"
	add_child(_player)
	var layer := CanvasLayer.new()
	layer.name = "Card"
	layer.layer = 6
	add_child(layer)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_root)
	card = Label.new()
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.position.y = 118
	card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_theme_font_size_override("font_size", 26)
	card.add_theme_constant_override("outline_size", 7)
	card.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	card.add_theme_color_override("font_color", Color(1.0, 0.93, 0.82))
	card.modulate.a = 0.0
	_root.add_child(card)
	HudLayout.fit(_root)
	get_viewport().size_changed.connect(func(): HudLayout.fit(_root))

func bind(p: PlayerController) -> void:
	p.vehicle_changed.connect(_on_vehicle_changed)
	_on_vehicle_changed(p.vehicle)

func has_radio(v: Node3D) -> bool:
	return v is Vehicle and (v as Vehicle).data != null and not _silent.has(String((v as Vehicle).data.id))

## What can be received here.
func stations() -> Array:
	var city := WorldLayout.city
	return _all.filter(func(s: Dictionary) -> bool: return sabotage("city") or (s.city as Array).has(city))

func by_id(id: String) -> Dictionary:
	for s: Dictionary in _all:
		if s.id == id:
			return s
	return {}

func is_on() -> bool:
	return station != OFF and car != null

func _on_vehicle_changed(v: Node3D) -> void:
	car = v if has_radio(v) else null
	if car == null:
		station = OFF
		_card_t = 0.0
		return
	var here := stations()
	if switched_off or here.is_empty():
		station = OFF
		return
	# the driver before him chose the station
	if not car.has_meta(&"radio"):
		car.set_meta(&"radio", String(here[absi(hash(car.name) + int(car.global_position.x)) % here.size()].id))
	tune(String(car.get_meta(&"radio")), false)

func _unhandled_input(e: InputEvent) -> void:
	if car == null:
		return
	if e.is_action_pressed("radio_next"):
		turn(1)
	elif e.is_action_pressed("radio_prev"):
		turn(-1)

func turn(by: int) -> void:
	var ids: Array = [OFF]
	for s: Dictionary in stations():
		ids.append(s.id)
	tune(ids[posmod(maxi(ids.find(station), 0) + by, ids.size())])

func tune(id: String, by_hand := true) -> void:
	station = id
	song = []
	if by_hand:
		switched_off = id == OFF
		_director.play_2d("UI_Radio_Tune")
	if car != null and id != OFF:
		car.set_meta(&"radio", id)
	if id == OFF:
		_player.stop()
		_show(UWSettings.text("radio_off"))
		return
	_play_now()

func _length(id: String) -> float:
	if not _lengths.has(id):
		var s := _director.pick_stream(id)
		_lengths[id] = maxf(s.get_length(), 1.0) if s != null else 60.0
	return _lengths[id]

## What a station plays at this moment: {"song", "at"}.
func on_air(id: String) -> Dictionary:
	var s := by_id(id)
	var total := 0.0
	for x: Array in s.songs:
		total += _length(x[0]) + _gap
	var t := fposmod(clock + absi(hash(id)) % 97, total)
	for x: Array in s.songs:
		var l := _length(x[0]) + _gap
		if t < l:
			return {"song": x, "at": t}
		t -= l
	return {"song": s.songs[0], "at": 0.0}

func _play_now() -> void:
	var now := on_air(station)
	song = now.song
	var at: float = 0.0 if sabotage("restart") else now.at
	_until = clock + _length(song[0]) + _gap - at
	_player.stream = _director.pick_stream(song[0])
	_player.volume_db = -18.0
	_director._record(song[0])
	if _director.output and _director.enabled and _player.stream != null and at < _length(song[0]):
		_player.play(at)
	var s := by_id(station)
	_show("%s  %s\n%s  •  %s" % [s.name, s.freq, song[1], song[2]])

func position_s() -> float:
	return _length(song[0]) + _gap - (_until - clock) if not song.is_empty() else 0.0

func _show(text: String) -> void:
	card.text = text
	_card_t = CARD_S

func _process(delta: float) -> void:
	clock += delta
	if is_on():
		if clock >= _until:
			_play_now()
		_player.volume_db = move_toward(_player.volume_db, -3.0, 40.0 * delta)
	elif _player.playing:                    # the door closes on the song
		_player.volume_db = move_toward(_player.volume_db, DIM_DB, 90.0 * delta)
		if _player.volume_db <= DIM_DB + 1.0:
			_player.stop()
	_card_t = maxf(0.0, _card_t - delta)
	card.modulate.a = clampf(_card_t, 0.0, 1.0) if bool(UWSettings.values.get("hud", true)) else 0.0
