## T-LVL-04 - the city around a mission level. Dead Drop plays on its own block; beyond its last sidewalk there
## was bare ground and sky. Eight pieces of the open-world city stand around it now, with the same collision the
## player meets in the city, plus the land and the hills behind. Loaded in the background, one per frame at most.
## UW_SURROUND_SABOTAGE=empty places nothing.
class_name LevelSurroundings
extends Node3D

## [city cell, where its centre goes]. A cell is 168 m wide; its roads run along its west and north edge.
## The level's streets go on where they can: the west one into the south, the east one into the north, the
## alley into the west piece.
const RING := [
	[Vector2i(1, 1), Vector3(-24, 0, -172)], [Vector2i(0, 1), Vector3(-131, 0, -5)],
	[Vector2i(2, 2), Vector3(24, 0, 179)], [Vector2i(3, 1), Vector3(150, 0, -5)],
	[Vector2i(0, 2), Vector3(-192, 0, -172)], [Vector2i(3, 2), Vector3(144, 0, -172)],
	[Vector2i(1, 2), Vector3(-144, 0, 179)], [Vector2i(2, 1), Vector3(192, 0, 179)],
]
const HILLS := "res://Assets/Environment/LA/TR_LA_SanArdo/TR_LA_SanArdo.glb"
const LAND := "res://Scenes/World/LA/Shared/M_Outskirts.tres"

signal complete

var placed := 0
var done := false
var _next := 0
var _streets := preload("res://Scripts/game/street_surfaces.gd").new()
var _windows := preload("res://Scripts/game/city_windows.gd").new()

static func around(level: Node3D) -> LevelSurroundings:
	var s := LevelSurroundings.new()
	s.name = "Surroundings"
	level.add_child(s)
	WorldEdge.watch(level)
	return s

static func path_of(i: int) -> String:
	return WorldLayout.CELL_DIR + "Cell_%d_%d.tscn" % [RING[i][0].x, RING[i][0].y]

func _ready() -> void:
	_streets.set_quality(UWSettings._quality())
	_windows.set_quality(UWSettings._quality())
	_windows.set_night(0.25)
	_land()
	if OS.is_debug_build() and OS.get_environment("UW_SURROUND_SABOTAGE") == "empty":
		_next = RING.size()
	else:
		ResourceLoader.load_threaded_request(path_of(0))

func _exit_tree() -> void:
	if _next < RING.size():
		ResourceLoader.load_threaded_get(path_of(_next))      # a request has to be collected

func _process(_delta: float) -> void:
	if _next >= RING.size():
		done = true
		set_process(false)
		complete.emit()
		return
	var state := ResourceLoader.load_threaded_get_status(path_of(_next))
	if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	var scene := ResourceLoader.load_threaded_get(path_of(_next)) as PackedScene if state == ResourceLoader.THREAD_LOAD_LOADED else null
	if scene != null:
		_place(scene.instantiate() as Node3D, RING[_next][1])
	_next += 1
	if _next < RING.size():
		ResourceLoader.load_threaded_request(path_of(_next))

func _place(cell: Node3D, at: Vector3) -> void:
	_streets.prepare(cell)
	_windows.prepare(cell)
	if cell.has_method("prepare_for_stream"):
		cell.prepare_for_stream()
	# nobody of the mission walks out there, and two navigation maps side by side would be joined
	for nav in cell.find_children("*", "NavigationRegion3D", true, false):
		nav.free()
	_shutter_shops(cell)
	var c: Vector2i = RING[_next][0]
	cell.position = at - Vector3(WorldLayout.ORIGIN + (c.x + 0.5) * WorldLayout.CELL_SIZE, 0, WorldLayout.ORIGIN + (c.y + 0.5) * WorldLayout.CELL_SIZE)
	add_child(cell)
	placed += 1

## The city furnishes its walk-in shops when somebody comes near; here nobody does, so they are closed.
const DOORS := {"SM_LA_Bldg_LiquorStore": Vector3(1.8, 2.44, 5.51), "SM_LA_Bldg_ShopStucco": Vector3(1.5, 2.5, 4.55)}
func _shutter_shops(cell: Node3D) -> void:
	for shop in cell.get_node("Buildings").get_children():
		var door: Vector3 = DOORS.get(shop.scene_file_path.get_file().get_basename(), Vector3.ZERO)
		if door == Vector3.ZERO:
			continue
		var body := StaticBody3D.new()
		body.name = "Shutter"
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = Vector3(0, 0.16 + door.y * 0.5, door.z)
		var box := BoxMesh.new()
		box.size = Vector3(door.x, door.y, 0.1)
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color(0.30, 0.31, 0.32)
		steel.metallic = 0.7
		steel.roughness = 0.45
		box.material = steel
		var leaf := MeshInstance3D.new()
		leaf.mesh = box
		body.add_child(leaf)
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = box.size
		body.add_child(shape)
		shop.add_child(body)

## Black until the city stands, so nobody watches it being put down. Gives up after `patience` seconds.
func behind_curtain(patience := 25.0) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(black)
	add_child(layer)
	var began := Time.get_ticks_msec()
	while not done and Time.get_ticks_msec() - began < patience * 1000.0:
		await get_tree().process_frame
	var t := layer.create_tween()
	t.tween_property(black, "color:a", 0.0, 0.7)
	t.tween_callback(layer.queue_free)

func _land() -> void:
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2800, 2800)
	mesh.mesh = plane
	mesh.material_override = load(LAND)
	mesh.position.y = -0.06
	add_child(mesh)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	# T-QA-28: as large as the land one sees; it was 900 m, and he sank through the picture of the rest
	var solid := Vector2(900, 900) if WorldEdge.sabotage("land") else plane.size
	(shape.shape as BoxShape3D).size = Vector3(solid.x, 2, solid.y)
	shape.position.y = -1.06
	body.add_child(shape)
	add_child(body)
	if ResourceLoader.exists(HILLS):
		var hills := (load(HILLS) as PackedScene).instantiate() as Node3D
		hills.position = Vector3(0, -26, -640)
		add_child(hills)
