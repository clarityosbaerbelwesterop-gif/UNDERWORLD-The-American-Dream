# UNDERWORLD - open-world cell streaming (T-OW-01, M4 P0). Keeps the cells around the player
# loaded (Chebyshev radius `load_radius`), loads new ones with ResourceLoader's threaded requests
# and instantiates at most one per frame, unloads cells beyond `unload_radius`. Parked cars of a
# cell are spawned as real Vehicles when the cell comes in and removed with it (unless the player
# uses or stands near one).
class_name WorldStreamer
extends Node3D

signal cell_loaded(cell: Vector2i, node: Node3D)
signal cell_unloaded(cell: Vector2i)

@export var load_radius := 1
@export var unload_radius := 2
@export var cars_per_cell := 6

var loaded: Dictionary = {}     # Vector2i -> Node3D
var pending: Dictionary = {}    # Vector2i -> path
var parked: Dictionary = {}     # Vector2i -> Array[Vehicle]
var last_attach_us := 0         # synchronous main-thread cost, published with cell_loaded
var _models: Dictionary = {}
const CAR_SCENE := "res://Scenes/Vehicles/VH_Sedan_01.tscn"
var _car_scene: PackedScene
var _world: WorldRoot
var windows := preload("res://Scripts/game/city_windows.gd").new()
var street_surfaces := preload("res://Scripts/game/street_surfaces.gd").new()
var occlusion := preload("res://Scripts/world/city_occlusion.gd").new()
var _previous_culling := false

static func sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_WORLD_SABOTAGE").strip_edges() == "stream"

## Every kit / prop scene a cell instances, held for the world's lifetime. Two cells loading the
## same .glb on loader threads at once failed with "Parse Error: Failed" (test_world_ny); with
## the dependencies already cached and one cell in flight at a time the threads never race.
var _keep: Array = []

func _warm_cache() -> void:
	for dir in ["res://Assets/Environment/LA/", "res://Assets/Environment/NY/", "res://Assets/Environment/Vegetation/", "res://Assets/Props/"]:
		for n in DirAccess.get_directories_at(dir):
			var p: String = dir + n + "/" + n + ".glb"
			if ResourceLoader.exists(p) and not n.begins_with("TR_"):
				_keep.append(load(p))
	_keep.append(load("res://Scripts/world/building_variant.gd"))
	_keep.append(load("res://Scripts/world/street_batch.gd"))

func _on_settings_applied() -> void:
	street_surfaces.set_quality(UWSettings._quality())
	windows.set_quality(UWSettings._quality())

func _ready() -> void:
	_previous_culling = get_viewport().use_occlusion_culling
	get_viewport().use_occlusion_culling = true
	add_to_group(UWSettings.GROUP)
	_on_settings_applied()
	_world = WorldRoot.of(self)
	_warm_cache()
	# the spawn cell (and its ring) synchronously, so nobody falls through the first frame
	var c := WorldLayout.cell_of(_focus())
	for dz in range(-load_radius, load_radius + 1):
		for dx in range(-load_radius, load_radius + 1):
			var cc := c + Vector2i(dx, dz)
			if _valid(cc):
				_attach(cc, load(WorldLayout.cell_path(cc)) as PackedScene)

func _exit_tree() -> void:
	get_viewport().use_occlusion_culling = _previous_culling

func _focus() -> Vector3:
	if _world != null:
		return _world.focus_position()
	var p := get_tree().get_first_node_in_group(&"player") as Node3D
	return p.global_position if p != null else Vector3.ZERO

func _valid(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < WorldLayout.CELLS and c.y < WorldLayout.CELLS \
		and ResourceLoader.exists(WorldLayout.cell_path(c))

func wanted_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var c := WorldLayout.cell_of(_focus())
	for dz in range(-load_radius, load_radius + 1):
		for dx in range(-load_radius, load_radius + 1):
			var cc := c + Vector2i(dx, dz)
			if _valid(cc):
				out.append(cc)
	return out

func _process(_delta: float) -> void:
	if sabotage():
		return
	var c := WorldLayout.cell_of(_focus())
	for cc in wanted_cells():
		if pending.size() >= 1:
			break                    # one cell in flight at a time
		if not loaded.has(cc) and not pending.has(cc):
			var p := WorldLayout.cell_path(cc)
			if ResourceLoader.load_threaded_request(p) == OK:
				pending[cc] = p
	var attached := false
	for cc in pending.keys():
		var st := ResourceLoader.load_threaded_get_status(pending[cc])
		if st == ResourceLoader.THREAD_LOAD_LOADED and not attached:
			var ps := ResourceLoader.load_threaded_get(pending[cc]) as PackedScene
			pending.erase(cc)
			_attach(cc, ps)
			attached = true          # one instantiate per frame (hitch budget)
		elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_warning("WorldStreamer: cell %s failed to load" % str(cc))
			pending.erase(cc)
	for cc in loaded.keys():
		if maxi(absi(cc.x - c.x), absi(cc.y - c.y)) > unload_radius:
			_detach(cc)

func _attach(c: Vector2i, ps: PackedScene) -> void:
	if ps == null or loaded.has(c):
		return
	var started := Time.get_ticks_usec()
	var n := ps.instantiate() as Node3D
	street_surfaces.prepare(n)
	windows.prepare(n)
	occlusion.prepare(n)
	add_child(n)
	loaded[c] = n
	_spawn_parked(c, n)
	last_attach_us = Time.get_ticks_usec() - started
	cell_loaded.emit(c, n)

func _detach(c: Vector2i) -> void:
	var n: Node3D = loaded[c]
	loaded.erase(c)
	var keep: Array = []
	for v in parked.get(c, []):
		if not is_instance_valid(v):
			continue
		if _in_use(v):
			keep.append(v)           # the player took it: it leaves the cell's lifetime
			v.remove_meta(&"uw_cell")
		else:
			v.queue_free()
	parked.erase(c)
	n.queue_free()
	cell_unloaded.emit(c)

func _in_use(v: Node3D) -> bool:
	if v.is_in_group(&"player_owned"):
		return true
	var p := _world.player if _world != null else null
	if p != null and (p.vehicle == v or p.global_position.distance_to(v.global_position) < 25.0):
		return true
	return false

func _model(id: String) -> PackedScene:
	if not _models.has(id):
		var p := "res://Assets/Vehicles/%s/%s.glb" % [id, id]
		_models[id] = load(p) if ResourceLoader.exists(p) else null
	return _models[id]

var _radii: Dictionary = {}

func _wheel_radius(id: String, model: PackedScene) -> float:
	if _radii.has(id):
		return _radii[id]
	var inst := model.instantiate()
	var r := 0.0
	var stack: Array = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.has_meta("extras") and (n.get_meta("extras") as Dictionary).has("uw_wheel_radius_m"):
			r = float(n.get_meta("extras")["uw_wheel_radius_m"])
			break
		stack.append_array(n.get_children())
	inst.free()
	_radii[id] = r
	return r

## A real, enterable Vehicle with the sedan's tuning and another catalogue body (as in the fleet
## test). Returns null if the model is missing.
func make_car(id: String, xf: Transform3D) -> Vehicle:
	var model := _model(id)
	if model == null:
		return null
	# Instances keep their subresources alive, but release the packed scene itself.
	if _car_scene == null:
		_car_scene = load(CAR_SCENE) as PackedScene
	var car := _car_scene.instantiate() as Vehicle
	if OS.is_debug_build() and OS.get_environment("UW_WORLD_SABOTAGE") == "fleet":
		_car_scene = null
	if id != "VH_Sedan_01":
		var d := car.data.duplicate() as VehicleData
		d.id = id
		d.model_scene = model
		var wr := _wheel_radius(id, model)
		if wr > 0.0:
			d.wheel_radius = wr      # the body's own wheels (as the fleet test does)
		car.data = d
	car.transform = xf
	var cam := car.get_node_or_null("ChaseCamera") as Camera3D
	if cam != null:
		cam.current = false
	return car

func _spawn_parked(c: Vector2i, cell: Node3D) -> void:
	var list: Array = []
	var spots := cell.get_node_or_null("Parked")
	if spots == null or _world == null:
		parked[c] = list
		return
	var n := 0
	for s in spots.get_children():
		if n >= cars_per_cell:
			break
		var car := make_car(String(s.get_meta(&"uw_car", "VH_Sedan_01")), (s as Node3D).global_transform)
		if car == null:
			continue
		car.set_meta(&"uw_cell", c)
		car.add_to_group(&"parked_cars")
		_world.vehicles_root.add_child(car)
		list.append(car)
		n += 1
	parked[c] = list
