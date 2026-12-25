## T-UI-06 - the way into a world. Changing the scene used to freeze the last picture for seconds and then show the
## first frames as they are: people with their arms spread, streets still arriving, the story already talking.
## Now: the old picture fades, a still of the city with its name, a line that helps and a real bar, and the curtain
## only rises when the place stands. Until then nothing of the story starts (covers()).
##
##   LoadingScreen.travel(tree, "res://Scenes/World/NY_World.tscn")
##   if LoadingScreen.cover(tree, "LA"): await LoadingScreen.current.dark      # same scene, new content
##
## Tests without a picture change the scene directly, as before, unless they set `forced`.
## Negative control (debug builds): UW_LOADING_SABOTAGE=early (up at once) | open (the story does not wait) | bare (no picture).
class_name LoadingScreen
extends CanvasLayer

const PATIENCE := 45.0                  # s; whatever happens, the player is never left in the dark
const CALM := 14                        # pictures drawn behind the curtain: poses, shaders, shadows
const SHORTEST := 2.4                   # s; long enough to read the name
const FADE := 0.35
const RISE := 0.9
const STILLS := "res://Assets/UI/Loading/%s_%d.jpg"
const NAMES := {"LA": "LOS ANGELES", "NY": "NEW YORK", "": "UNDERWORLD"}
const TIPS := [
	["city_map", "[%s] opens the city map. Set a mark and the route appears on the minimap.", "[%s] öffnet den Stadtplan. Setz eine Markierung, und die Route erscheint auf der Minikarte."],
	["enter_vehicle", "[%s] gets you into a car. Not every driver gives it up quietly.", "[%s] bringt dich in ein Auto. Nicht jeder Fahrer gibt es freiwillig her."],
	["crouch", "[%s] to duck. Low walls and cars stop bullets, fences do not.", "[%s] zum Ducken. Mauern und Autos halten Kugeln auf, Zäune nicht."],
	["radio_next", "[%s] changes the station while you drive.", "[%s] wechselt beim Fahren den Sender."],
	["interact", "[%s] moves a conversation on. Hold it to leave the scene.", "[%s] bringt ein Gespräch weiter. Gedrückt halten beendet die Szene."],
	["", "Shops and garages with an open door can be entered. Some hide more than goods.", "Läden und Garagen mit offener Tür kannst du betreten. Manche verbergen mehr als Ware."],
	["", "Stars fade when nobody in uniform sees you. Leave the main road.", "Sterne verblassen, wenn dich niemand in Uniform sieht. Runter von der Hauptstraße."],
]

signal dark                             # nothing of the old picture is left

static var forced := false
static var current: LoadingScreen
static var _turn := 0                   # another still and another line every time

var path := ""
var city := ""
var lifted := false
var progress := 0.0
var _curtain: Control
var _still: TextureRect
var _bar: ColorRect
var _bar_back: ColorRect
var _born := 0

static func sabotage() -> String:
	return OS.get_environment("UW_LOADING_SABOTAGE").strip_edges() if OS.is_debug_build() else ""

static func city_of(scene: String) -> String:
	return "NY" if scene.get_file().begins_with("NY_") else ("LA" if scene.get_file().begins_with("LA_") or "M01" in scene else "")

## True while the player cannot see the world yet.
static func covers() -> bool:
	return is_instance_valid(current) and not current.lifted and sabotage() != "open"

## The old scene has nothing more to say, spoken or written (T-AUD-04).
static func _hush() -> void:
	if VoiceOver.instance != null:
		VoiceOver.instance.hush()

static func travel(tree: SceneTree, to: String, town := "?") -> Error:
	if DisplayServer.get_name() == "headless" and not forced:
		_hush()
		return tree.change_scene_to_file(to)
	if not ResourceLoader.exists(to):
		return ERR_FILE_NOT_FOUND
	if is_instance_valid(current):
		return ERR_BUSY
	_raise(tree, to, city_of(to) if town == "?" else town)
	return OK

## The scene stays and fills itself (GameBoot); it says through `stands` when it is done.
static func cover(tree: SceneTree, town: String) -> bool:
	if (DisplayServer.get_name() == "headless" and not forced) or is_instance_valid(current):
		return false
	_raise(tree, "", town)
	return true

static func _raise(tree: SceneTree, to: String, town: String) -> void:
	_hush()
	var s := LoadingScreen.new()
	s.path = to
	s.city = town
	s.name = "LoadingScreen"
	s.layer = 120
	s.process_mode = Node.PROCESS_MODE_ALWAYS
	current = s
	tree.root.add_child(s)

static func tip(i: int) -> String:
	var row: Array = TIPS[posmod(i, TIPS.size())]
	var line: String = row[2] if UWSettings.language() == "de" else row[1]
	if row[0] == "":
		return line
	var pad := not Input.get_connected_joypads().is_empty()
	return line % UWSettings.label_of(UWSettings.current(row[0], pad))

func _ready() -> void:
	_born = Time.get_ticks_msec()
	_turn += 1
	_build()
	_run()

func _build() -> void:
	_curtain = Control.new()
	_curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_curtain)
	_fill(_curtain)
	var black := ColorRect.new()
	black.color = Color.BLACK
	_curtain.add_child(black)
	_fill(black)
	_still = TextureRect.new()
	_still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_still.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_still.texture = _picture()
	_curtain.add_child(_still)
	_fill(_still)
	var shade := TextureRect.new()                # dark foot: the words are readable in front of any picture
	var ramp := GradientTexture2D.new()
	ramp.fill_from = Vector2(0, 0.45)
	ramp.fill_to = Vector2(0, 1)
	ramp.gradient = Gradient.new()
	ramp.gradient.colors = PackedColorArray([Color(0.02, 0.015, 0.03, 0.0), Color(0.02, 0.015, 0.03, 0.92)])
	shade.texture = ramp
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_curtain.add_child(shade)
	_fill(shade)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain.add_child(root)
	HudLayout.fit(root)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 4)
	root.add_child(words)
	words.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	words.grow_vertical = Control.GROW_DIRECTION_BEGIN
	words.offset_left = 96.0
	words.offset_bottom = -92.0
	words.offset_top = -92.0
	for row: Array in [[NAMES[city], 76, Color.WHITE, 5], [tip(_turn), 26, Color(0.96, 0.86, 0.72), 0]]:
		var l := Label.new()
		var face := FontVariation.new()
		face.base_font = ThemeDB.fallback_font
		face.variation_embolden = 0.9 if row[1] > 40 else 0.1
		face.spacing_glyph = row[3]
		l.text = row[0]
		l.add_theme_font_override("font", face)
		l.add_theme_font_size_override("font_size", row[1])
		l.add_theme_color_override("font_color", row[2])
		words.add_child(l)
	_bar_back = ColorRect.new()
	_bar_back.color = Color(1, 1, 1, 0.16)
	root.add_child(_bar_back)
	_bar_back.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bar_back.offset_left = 96.0
	_bar_back.offset_right = -96.0
	_bar_back.offset_top = -62.0
	_bar_back.offset_bottom = -58.0
	_bar = ColorRect.new()
	_bar.color = Color("ffb477")
	_bar_back.add_child(_bar)
	_fill(_bar)
	_grow(0.0)
	_curtain.modulate.a = 0.0

## Anchors alone keep the size a control has, and a new one has none: picture, black and bar were never drawn.
static func _fill(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if sabotage() == "bare":
		c.size = Vector2.ZERO

func _grow(to: float) -> void:
	_bar.set_anchor(SIDE_RIGHT, to, sabotage() != "bare")

func _picture() -> Texture2D:
	var there: Array[String] = []
	for i in range(1, 9):
		var p: String = STILLS % [city if city != "" else "LA", i]
		if ResourceLoader.exists(p):
			there.append(p)
	return load(there[_turn % there.size()]) as Texture2D if not there.is_empty() else null

func _process(delta: float) -> void:
	_grow(move_toward(_bar.anchor_right, progress, delta * 0.8))
	_still.pivot_offset = _still.size * 0.5
	_still.scale = Vector2.ONE * (1.0 + 0.0045 * float(Time.get_ticks_msec() - _born) / 1000.0)

func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()          # nobody shoots, pauses or skips behind the curtain

func _run() -> void:
	var tree := get_tree()
	await create_tween().tween_property(_curtain, "modulate:a", 1.0, FADE).finished
	await tree.process_frame
	tree.paused = false
	dark.emit()
	if path != "":
		await _open(tree)
	progress = 0.8
	var still := 0
	while _waited() < PATIENCE and sabotage() != "early":
		await tree.process_frame
		still = still + 1 if stands(tree.current_scene) else 0
		progress = maxf(progress, 0.8 + 0.2 * minf(float(still) / CALM, 1.0))   # a fast machine waits for SHORTEST with a full bar
		if still >= CALM and _waited() >= SHORTEST:
			break
	progress = 1.0
	lifted = true
	await create_tween().tween_property(_curtain, "modulate:a", 0.0, RISE).finished
	queue_free()

func _open(tree: SceneTree) -> void:
	tree.unload_current_scene()                    # two cities at once do not fit into every machine
	await tree.process_frame
	ResourceLoader.load_threaded_request(path)
	var part := []
	while ResourceLoader.load_threaded_get_status(path, part) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		progress = 0.7 * float(part[0])
		await tree.process_frame
	var scene := ResourceLoader.load_threaded_get(path) as PackedScene
	if scene == null or tree.change_scene_to_packed(scene) != OK:
		push_error("LoadingScreen: %s cannot be opened" % path)
		tree.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))

func _waited() -> float:
	return float(Time.get_ticks_msec() - _born) / 1000.0

## Every place says for itself when it can be looked at (`stands`); a scene that does not is ready at once.
static func stands(scene: Node) -> bool:
	return scene != null and scene.is_node_ready() and (not scene.has_method("stands") or bool(scene.call("stands")))
