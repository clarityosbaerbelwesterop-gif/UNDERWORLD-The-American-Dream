## T-UI-06 - the living picture behind the title: a real corner of Los Angeles at dusk, Jason at his
## car, traffic, and a camera that moves slowly from shot to shot. The city cells load in the background
## while the intro runs; until then (and where nothing is drawn) the painted skyline stays.
## Lives only as long as the title screen.
class_name TitleWorld
extends Node3D

signal ready_to_show

const SHOTS := [
	# from, to: [camera position, look at], fov, seconds. The menu covers the left half.
	{"name": "sweep", "from": [Vector3(150, 19, -62), Vector3(236, 25, -150)], "to": [Vector3(158, 10, -76), Vector3(240, 20, -150)], "fov": 46.0, "time": 15.0},
	{"name": "jason", "from": [Vector3(167.6, 1.15, -117.5), Vector3(169.6, 1.55, -127.5)], "to": [Vector3(168.3, 1.35, -119.4), Vector3(170.2, 1.5, -127.5)], "fov": 36.0, "time": 14.0},
	{"name": "street", "from": [Vector3(254.6, 0.8, -60), Vector3(248, 7, -190)], "to": [Vector3(254.6, 1.5, -70), Vector3(248, 9, -190)], "fov": 38.0, "time": 13.0},
]
const CELLS: Array[Vector2i] = [Vector2i(3, 1), Vector2i(2, 1), Vector2i(3, 0)]
const CAR := Transform3D(Basis(Vector3.UP, 0.12), Vector3(171.6, 0.05, -127.5))
const JASON := Transform3D(Basis(Vector3.UP, -0.55), Vector3(170.4, 0.0, -124.6))
const LAMPS := 10
const ENV_NIGHT := "night"

var shot := 0
var clock := 0.0
var shown := false
var _cam: Camera3D
var _wait: Array[Vector2i] = []
var _windows := preload("res://Scripts/game/city_windows.gd").new()
var _streets := preload("res://Scripts/game/street_surfaces.gd").new()
var _traffic: Array[RoadDriver] = []
var _lights: Array[Node3D] = []
var _veil: ColorRect             # black between two shots

func _ready() -> void:
	WorldLayout.set_city("LA")
	_light()
	_cam = Camera3D.new()
	_cam.far = 2500.0
	add_child(_cam)
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	_veil = ColorRect.new()
	_veil.color = Color(0.02, 0.02, 0.03, 1.0)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_veil)
	_wait = CELLS.duplicate()
	ResourceLoader.load_threaded_request(WorldLayout.cell_path(_wait[0]))
	_streets.set_quality(UWSettings._quality())
	_windows.set_quality(UWSettings._quality())
	_windows.set_night(0.85)

func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-7.0, 262.0, 0)
	sun.light_color = Color(1.0, 0.56, 0.34)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	add_child(sun)
	var world := WorldEnvironment.new()
	var env := SunPreset.graded_environment("golden_hour").duplicate() as Environment
	env.tonemap_exposure *= 0.8
	env.ambient_light_energy *= 0.75
	world.environment = env
	UWSettings.apply_environment(env)
	var lights := Node3D.new()
	add_child(lights)
	sun.reparent(lights)
	lights.add_child(world)
	CitySky.attach(world, "golden_hour")
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2800, 2800)
	ground.mesh = plane
	ground.material_override = load("res://Scenes/World/LA/Shared/M_Outskirts.tres")
	ground.position = Vector3(0, -0.03, -200)
	add_child(ground)

func _exit_tree() -> void:
	# a threaded request must be collected, also when the player is faster than the disk
	if not _wait.is_empty():
		ResourceLoader.load_threaded_get(WorldLayout.cell_path(_wait[0]))

func _process(delta: float) -> void:
	if not _wait.is_empty():
		_load_next()
		return
	if not shown:
		return
	clock += delta
	var s: Dictionary = SHOTS[shot]
	_frame(s, clock / float(s.time))
	var edge := minf(clock, float(s.time) - clock)
	_veil.color.a = 1.0 - clampf(edge / 0.9, 0.0, 1.0)
	if clock >= float(s.time):
		clock = 0.0
		shot = (shot + 1) % SHOTS.size()
		_frame(SHOTS[shot], 0.0)

func _physics_process(delta: float) -> void:
	for drive in _traffic:
		drive.tick(delta)
		if drive.finished():
			drive._place(8.0)

func _frame(s: Dictionary, t: float) -> void:
	var k := smoothstep(0.0, 1.0, t) * 0.5 + t * 0.5
	var eye: Vector3 = (s.from[0] as Vector3).lerp(s.to[0], k)
	_cam.fov = s.fov
	_cam.look_at_from_position(eye, (s.from[1] as Vector3).lerp(s.to[1], k))

func _load_next() -> void:
	var path := WorldLayout.cell_path(_wait[0])
	var state := ResourceLoader.load_threaded_get_status(path)
	if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	var scene := ResourceLoader.load_threaded_get(path) as PackedScene if state == ResourceLoader.THREAD_LOAD_LOADED else null
	_wait.remove_at(0)
	if scene != null:
		var cell := scene.instantiate() as Node3D
		_streets.prepare(cell)
		_windows.prepare(cell)
		if cell.has_method("prepare_for_stream"):
			cell.prepare_for_stream()
		add_child(cell)
		for prop in cell.get_node("Props").get_children():
			if prop is Node3D and prop.scene_file_path.contains("Streetlight"):
				_lights.append(prop)
	if not _wait.is_empty():
		ResourceLoader.load_threaded_request(WorldLayout.cell_path(_wait[0]))
		return
	_cast()
	shown = true
	_frame(SHOTS[0], 0.0)
	_cam.make_current()
	ready_to_show.emit()

func _cast() -> void:
	_lights.sort_custom(func(a: Node3D, b: Node3D): return a.global_position.distance_squared_to(CAR.origin) < b.global_position.distance_squared_to(CAR.origin))
	for n in _lights.slice(0, LAMPS):
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.78, 0.48)
		lamp.omni_range = 17.0
		lamp.light_energy = 2.2
		add_child(lamp)
		lamp.global_position = n.global_position + n.global_basis.z * 1.9 + Vector3(0, 6.7, 0)
	var fleet := WorldStreamer.new()          # only its car factory, it never enters the tree
	var own := fleet.make_car("VH_Muscle_01", CAR)
	if own != null:
		add_child(own)
		own.set_controls(0, 1, 0, 1)
	var lanes := [[[7, 0], [7, 4]], [[7, 4], [7, 0]], [[8, 2], [5, 2]], [[7, 1], [7, 4]]]
	var looks := PedLooks.new()
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var bodies := ["VH_Sedan_01", "VH_Van_01", "VH_Pickup_01", "VH_Sedan_01"]
	for i in lanes.size():
		var car := fleet.make_car(bodies[i], Transform3D.IDENTITY)
		if car == null:
			continue
		add_child(car)
		CarCrew.seat(car, looks.pick(dice), looks)
		var drive := RoadDriver.new()
		drive.setup(car, null, lanes[i])
		drive.cruise = 11.0 + i
		drive._place(30.0 + 55.0 * i)
		_traffic.append(drive)
	fleet.free()
	var jason := (load("res://Assets/Characters/SK_Jason/SK_Jason.glb") as PackedScene).instantiate() as Node3D
	jason.transform = JASON
	add_child(jason)
	var anim := jason.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim != null and anim.has_animation("A_Jason_Idle"):
		anim.play("A_Jason_Idle")
