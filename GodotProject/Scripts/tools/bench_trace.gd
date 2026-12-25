## Optional --uw-bench-profile. Keep samples in memory; no file I/O on the measured route.
extends RefCounted

const DEFINITION := "One row per measured process_frame interval. Distance is the camera position at its start. Wall windows: process_frame to frame_pre_draw, frame_pre_draw to frame_post_draw, first physics_frame to next process_frame (includes any additional physics steps). -1 = unavailable. Windows omit gaps and are not pure CPU times. Viewport CPU/GPU times may lag and overlap; never add them to wall times. attach_us excludes queued parked cars; parked_spawn_us measures their construction in this frame; parked_queue counts remaining spots including deferred cells. Navigation: revision at the first physics tick, distinct pedestrians reporting path_changed in the interval."
const COLUMNS := ["m", "wall_us", "physics_steps", "process_to_draw_us", "draw_wall_us", "physics_window_us",
	"viewport_cpu_ms", "viewport_gpu_ms", "visible_calls", "shadow_calls", "canvas_calls", "visible_primitives", "shadow_primitives",
	"traffic", "pedestrians", "loaded_cells", "attached", "detached", "attach_us", "parked_spawn_count", "parked_spawn_us", "parked_queue", "pipeline_draw_compiles", "prepare_us",
	"nav_iteration_at_tick_start", "ped_paths_changed"]

var _rows: Array = []
var _view: Viewport
var _stream: WorldStreamer
var _draw := false
var _pre := 0
var _post := 0
var _physics := 0
var _attached := 0
var _detached := 0
var _attach_us := 0
var _compiles := 0
var _peds: PedestrianSystem
var _nav_iteration := -1
var _repathed := {}

func start(view: Viewport, stream: WorldStreamer) -> void:
	_view = view
	_stream = stream
	_peds = stream.get_parent().get_node("Pedestrians") as PedestrianSystem
	_peds.npc_spawned.connect(_watch_agent)
	for npc in _peds.alive():
		_watch_agent(npc)
	_draw = RenderingServer.get_rendering_device() != null
	if _draw:
		RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
		RenderingServer.frame_pre_draw.connect(_pre_draw)
		RenderingServer.frame_post_draw.connect(_post_draw)
	view.get_tree().physics_frame.connect(_physics_start)
	stream.cell_loaded.connect(_load_cell)
	stream.cell_unloaded.connect(_unload_cell)
	reset_frame()

func _pre_draw() -> void:
	_pre = Time.get_ticks_usec()

func _post_draw() -> void:
	_post = Time.get_ticks_usec()

func _physics_start() -> void:
	if _physics == 0:
		_physics = Time.get_ticks_usec()
		_nav_iteration = NavigationServer3D.map_get_iteration_id(_stream.get_world_3d().navigation_map)

func _watch_agent(npc: NPCController) -> void:
	npc.agent.path_changed.connect(_path_changed.bind(npc.get_instance_id()))

func _path_changed(id: int) -> void:
	# An agent can signal repeatedly in one tick when a new region is still pending.
	_repathed[id] = true

func _load_cell(_cell: Vector2i, _node: Node3D) -> void:
	_attached += 1
	_attach_us += _stream.last_attach_us

func _unload_cell(_cell: Vector2i) -> void:
	_detached += 1

func reset_frame() -> void:
	_pre = 0
	_post = 0
	_physics = 0
	_nav_iteration = -1
	_repathed.clear()
	_attached = 0
	_detached = 0
	_attach_us = 0
	_compiles = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)

func record(prev: int, now: int, distance: float, steps: int, passes: Vector3i, cars: int, peds: int) -> void:
	var rid := _view.get_viewport_rid()
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid) if _draw else -1.0
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid) if _draw else -1.0
	_rows.append([snappedf(distance, 0.001), now - prev, steps, _pre - prev if _pre else -1,
		_post - _pre if _post and _pre else -1, now - _physics if _physics else -1,
		cpu if cpu > 0 else -1, gpu if gpu > 0 else -1, passes.x, passes.y, passes.z,
		_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		_view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		cars, peds, _stream.loaded.size(), _attached, _detached, _attach_us,
		_stream.last_parked_spawn_count, _stream.last_parked_spawn_us, _stream.parking_backlog(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW) - _compiles,
		_stream.last_prepare_us, _nav_iteration, _repathed.size()])
	reset_frame()

func finish() -> Array:
	if _draw:
		RenderingServer.viewport_set_measure_render_time(_view.get_viewport_rid(), false)
		RenderingServer.frame_pre_draw.disconnect(_pre_draw)
		RenderingServer.frame_post_draw.disconnect(_post_draw)
	_view.get_tree().physics_frame.disconnect(_physics_start)
	_stream.cell_loaded.disconnect(_load_cell)
	_stream.cell_unloaded.disconnect(_unload_cell)
	_peds.npc_spawned.disconnect(_watch_agent)
	for npc in _peds.peds:
		if is_instance_valid(npc) and npc.agent.path_changed.is_connected(_path_changed):
			npc.agent.path_changed.disconnect(_path_changed)
	return _rows
