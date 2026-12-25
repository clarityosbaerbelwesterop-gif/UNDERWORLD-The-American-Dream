# UNDERWORLD - open-world cell streaming (T-OW-01, M4 P0). Keeps the cells around the player
# loaded (Chebyshev radius `load_radius`), loads new ones with ResourceLoader's threaded requests
# and stages construction off-tree, unloads cells beyond `unload_radius`. Parked cars of a
# cell are spawned as real Vehicles when the cell comes in and removed with it (unless the player
# uses or stands near one).
class_name WorldStreamer
extends Node3D

signal cell_loaded(cell: Vector2i, node: Node3D)
signal cell_unloaded(cell: Vector2i)
signal parked_car_spawned(cell: Vector2i, car: Vehicle)

@export var load_radius := 1
@export var unload_radius := 2
@export var cars_per_cell := 6

var loaded: Dictionary = {}     # Vector2i -> Node3D
var pending: Dictionary = {}    # Vector2i -> path
var parked: Dictionary = {}     # Vector2i -> Array[Vehicle]
var _park_queue: Array[Dictionary] = []
var last_attach_us := 0         # synchronous main-thread cost, published with cell_loaded
var last_prepare_us := 0        # one off-tree step in this frame (instantiate or prepare)
var last_parked_spawn_us := 0   # one parked vehicle built during this process frame
var last_parked_spawn_count := 0
var _staged: Node3D
var _prepared := false
var _settled := false
var _center := Vector2i(-1, -1)
var _radii_at_center := Vector2i(-1, -1)
var _wanted: Array[Vector2i] = []
var _burst := false
var _wet_cells := {}
var _wetness := 0.0
var streetlights := {}          # Vector2i -> Array[Node3D], same order as Props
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

static func _burst_parking_sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_STREAM_SABOTAGE").strip_edges() == "park_burst"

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
	_burst = OS.is_debug_build() and OS.get_environment("UW_STREAM_SABOTAGE") == "burst"
	_previous_culling = get_viewport().use_occlusion_culling
	get_viewport().use_occlusion_culling = true
	add_to_group(UWSettings.GROUP)
	_on_settings_applied()
	_world = WorldRoot.of(self)
	_warm_cache()
	# Keep the spawn ring synchronous so nobody falls through the first frame. Parked cars
	# are queued and added after publication, one per process frame.
	var c := WorldLayout.cell_of(_focus())
	for cc in _ring(c):
		_attach(cc, load(WorldLayout.cell_path(cc)) as PackedScene)

func _exit_tree() -> void:
	if _staged != null:
		_staged.free()
	else:
		# Balance each outstanding threaded request even on an early return to the menu.
		for path in pending.values():
			ResourceLoader.load_threaded_get(path)
	pending.clear()
	_park_queue.clear()
	_settled = false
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
	return _ring(WorldLayout.cell_of(_focus()))

func _ring(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	# On a teleport, give the ground under the player priority over a distant corner.
	if _valid(c):
		out.append(c)
	for dz in range(-load_radius, load_radius + 1):
		for dx in range(-load_radius, load_radius + 1):
			var cc := c + Vector2i(dx, dz)
			if cc != c and _valid(cc):
				out.append(cc)
	return out

func _process(_delta: float) -> void:
	last_prepare_us = 0
	last_parked_spawn_us = 0
	last_parked_spawn_count = 0
	if sabotage():
		return
	var c := WorldLayout.cell_of(_focus())
	var radii := Vector2i(load_radius, unload_radius)
	if _center != c or _radii_at_center != radii:
		_center = c
		_radii_at_center = radii
		_wanted = _ring(c)
		_settled = false
	elif _settled and _park_queue.is_empty():
		return # avoid probing nine scene files on every frame of the same street
	var complete := true
	if pending.is_empty():
		for cc in _wanted:
			if loaded.has(cc):
				continue
			complete = false
			var path := WorldLayout.cell_path(cc)
			if ResourceLoader.load_threaded_request(path) == OK:
				pending[cc] = path
				break # single request, including while its cell is staged
	if not pending.is_empty():
		complete = false
		if _advance(pending.keys()[0]) and not _burst:
			return # never pay for destruction in a construction frame
	for cc: Vector2i in loaded.keys():
		if maxi(absi(cc.x - c.x), absi(cc.y - c.y)) > maxi(load_radius, unload_radius):
			_detach(cc)
			if not _burst:
				return
	if not _park_queue.is_empty() and not _burst:
		if not loaded.has(c):
			return # a parked neighbour must not delay the player's new centre cell
		_spawn_next_parked(c)
		return # one vehicle instantiation per frame, outside cell attachment
	_settled = complete

## One expensive operation per frame. Nothing is exposed to traffic, navigation or
## pedestrians until the cell is complete. A new centre cell bypasses the delay.
func _advance(c: Vector2i) -> bool:
	var start := Time.get_ticks_usec()
	var urgent := c == _center or _burst
	if _staged == null:
		var path: String = pending[c]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		var ps := ResourceLoader.load_threaded_get(path) as PackedScene if status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE else null
		if ps == null or not _wanted.has(c) or loaded.has(c):
			if ps == null:
				push_warning("WorldStreamer: cell %s failed to load" % str(c))
			pending.erase(c)
			return false
		_staged = ps.instantiate() as Node3D
		_prepared = false
		if not urgent:
			last_prepare_us = Time.get_ticks_usec() - start
			return true
	elif not _wanted.has(c) or loaded.has(c):
		_staged.free()
		pending.erase(c)
		last_prepare_us = Time.get_ticks_usec() - start
		return true
	if not _prepared:
		_prepare(_staged)
		_prepared = true
		if not urgent:
			last_prepare_us = Time.get_ticks_usec() - start
			return true
	var cell := _staged
	_staged = null
	pending.erase(c)
	_publish(c, cell, start)
	return true

func _attach(c: Vector2i, ps: PackedScene) -> void:
	if ps == null or loaded.has(c):
		return
	var started := Time.get_ticks_usec()
	var n := ps.instantiate() as Node3D
	_prepare(n)
	_publish(c, n, started)

func _prepare(n: Node3D) -> void:
	street_surfaces.prepare(n)
	windows.prepare(n)
	occlusion.prepare(n)
	if n.has_method("prepare_for_stream"):
		n.prepare_for_stream()

func _publish(c: Vector2i, n: Node3D, started: int) -> void:
	add_child(n)
	# BuildingVariant has now applied its overrides. Bind new cells to an ongoing
	# shower immediately, even when the weather value has already stabilised.
	var materials := MaterialPass.wet_materials(n)
	_wet_cells[c] = materials
	if not (OS.is_debug_build() and OS.get_environment("UW_STREAM_SABOTAGE") == "dry"):
		for mat in materials:
			MaterialPass.wet(mat, _wetness)
	var lamps: Array[Node3D] = []
	for prop in n.get_node("Props").get_children():
		if prop is Node3D and prop.scene_file_path.contains("Streetlight"):
			lamps.append(prop)
	streetlights[c] = lamps
	loaded[c] = n
	_enqueue_parked(c, n)
	last_attach_us = Time.get_ticks_usec() - started
	cell_loaded.emit(c, n)

func set_wetness(amount: float) -> void:
	_wetness = amount
	street_surfaces.set_wetness(amount)
	var seen := {}
	for materials in _wet_cells.values():
		for mat: StandardMaterial3D in materials:
			if not seen.has(mat):
				seen[mat] = true
				MaterialPass.wet(mat, amount)

func _detach(c: Vector2i) -> void:
	_settled = false
	var n: Node3D = loaded[c]
	loaded.erase(c)
	_wet_cells.erase(c)
	streetlights.erase(c)
	for v in parked.get(c, []):
		if not is_instance_valid(v):
			continue
		if _in_use(v):
			# The player took it: it leaves the cell's lifetime.
			v.remove_meta(&"uw_cell")
		else:
			v.queue_free()
	parked.erase(c)
	_park_queue = _park_queue.filter(func(item): return item.cell != c)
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

func _enqueue_parked(c: Vector2i, cell: Node3D) -> void:
	parked[c] = []
	var spots := cell.get_node_or_null("Parked")
	if spots == null or _world == null:
		return
	var n := 0
	for s in spots.get_children():
		if n >= cars_per_cell:
			break
		_park_queue.append({"cell": c, "id": String(s.get_meta(&"uw_car", "VH_Sedan_01")),
			"transform": (s as Node3D).global_transform})
		n += 1
	if _burst or _burst_parking_sabotage():
		while _park_queue.any(func(item): return item.cell == c):
			_spawn_next_parked(c, true)

func _spawn_next_parked(preferred_cell := Vector2i(-1, -1), strict := false) -> void:
	var index := 0
	if preferred_cell != Vector2i(-1, -1):
		index = _park_queue.find_custom(func(item): return item.cell == preferred_cell)
		if index < 0 and strict:
			return
	if index < 0:
		index = _park_queue.find_custom(func(item): return _wanted.has(item.cell))
	if index < 0 and not _park_queue.is_empty():
		index = 0
	var item: Dictionary = _park_queue.pop_at(index)
	var c: Vector2i = item.cell
	if not loaded.has(c) or _world == null:
		return
	var started := Time.get_ticks_usec()
	var car := make_car(item.id, item.transform)
	if car == null:
		return
	car.set_meta(&"uw_cell", c)
	car.add_to_group(&"parked_cars")
	_world.vehicles_root.add_child(car)
	(parked[c] as Array).append(car)
	last_parked_spawn_us = Time.get_ticks_usec() - started
	last_parked_spawn_count = 1
	parked_car_spawned.emit(c, car)
