## T-PERF-01 - frame-rate benchmark of the shipping game, for a machine with a real GPU.
##
## Start the game (export or editor) with the user argument `--uw-bench`:
##   Linux build:   ./Underworld.x86_64 -- --uw-bench
##   editor binary: godot --path GodotProject -- --uw-bench
##   options:       --uw-bench-secs=60 (seconds per segment)  --uw-bench-out=/some/dir
##                  --uw-bench-profile (optional per-frame trace in the JSON; time separately)
##   window:        engine args before `--`, e.g. `--resolution 2560x1440` or `--fullscreen`
## GameBoot hands over to this node instead of starting M01. It loads the LA open world and flies a
## fixed loop of streets (chase-camera height, ~58 km/h, the player moved along so streaming, traffic
## and pedestrians follow), first at midday, then at night in heavy rain. VSync is switched off.
## Writes bench_<date>.json (next to the game executable when that folder is writable, else
## user://bench/) with average FPS, 1 % low, frame-time percentiles and the hardware it ran on, and
## prints one [UW_BENCH] summary line. Frame times on lavapipe/CPU rendering mean nothing; the JSON
## says which adapter it ran on.
class_name PerfBench
extends Node

const VERSION := 2
const FrameTrace := preload("res://Scripts/tools/bench_trace.gd")
const WORLD_SCENE := "res://Scenes/World/LA_World.tscn"
## Road-grid nodes of the loop (WorldLayout, LA): north through East Hollow, east into Downtown,
## south, and back west along the harbour edge. 16 blocks of 84 m = 1344 m.
const ROUTE: Array[Vector2i] = [Vector2i(3, 6), Vector2i(3, 2), Vector2i(7, 2), Vector2i(7, 6), Vector2i(3, 6)]
const SPEED := 16.0            # m/s along the route
const CAM_HEIGHT := 3.2        # m above the road (chase camera of a car)
const LOOK_AHEAD := 24.0       # m along the route the camera looks at
const WARMUP := 3.0            # s discarded at the start of every segment (streaming settles)
const HITCH_MS := 50.0
## Segments: name, hour, rain 0..1.
const SEGMENTS := [["la_day_drive", 12.0, 0.0], ["la_night_rain_drive", 21.5, 1.0]]
const DEFINITION := "avg_fps = frames / measured seconds; low1_fps = 1000 / mean of the slowest 1 % frame times; low01_fps likewise for 0.1 %; pNN_ms = frame-time percentile; warm-up seconds per segment are not measured but their hitches are counted in warmup_hitches. Route distances are cumulative metres from the start of the loop, excluding warm-up from distance_m. The camera uses engine time, frame statistics use wall time."

signal finished(path: String, report: Dictionary)

## Seconds measured per segment (after the warm-up).
var segment_secs := 60.0
## Output folder; "" = next to the executable if writable, else user://bench.
var out_dir := ""
## Quit the game when done (false in tests).
var quit_when_done := true
var profile := false

var world: WorldRoot
var cam: Camera3D
var report := {}
var out_path := ""
var _route_pts: Array[Vector3] = []
var _route_len := 0.0
var _dist := 0.0

## True when the game was started with the user argument `--uw-bench` (GameBoot asks this).
static func requested(args: PackedStringArray = OS.get_cmdline_user_args()) -> bool:
	return args.has("--uw-bench")

## Negative control (debug builds only): "low" takes the 1 % low from the FASTEST frames, "warmup"
## measures the warm-up seconds too, "route" loses distance on frames over 100 ms,
## "trace" discards frames with physics steps from the diagnostic sample.
static func sabotage() -> String:
	return OS.get_environment("UW_BENCH_SABOTAGE").strip_edges() if OS.is_debug_build() else ""

static func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return a.substr(name.length() + 1)
	return fallback

## Frame-time statistics. `ms` = frame times in milliseconds, in order.
static func stats(ms: PackedFloat32Array) -> Dictionary:
	var n := ms.size()
	if n == 0:
		return {"frames": 0}
	var total := 0.0
	var worst := 0.0
	var hitches := 0
	var stalls := 0
	for v in ms:
		total += v
		worst = maxf(worst, v)
		if v > HITCH_MS:
			hitches += 1
		if v > 100.0:
			stalls += 1
	var sorted := ms.duplicate()
	sorted.sort()                                   # ascending: fastest first
	var low_from_fast := sabotage() == "low"
	return {
		"frames": n,
		"seconds": snappedf(total / 1000.0, 0.01),
		"avg_fps": snappedf(1000.0 * n / total, 0.1),
		"low1_fps": snappedf(1000.0 / _tail_mean(sorted, 0.01, low_from_fast), 0.1),
		"low01_fps": snappedf(1000.0 / _tail_mean(sorted, 0.001, low_from_fast), 0.1),
		"p50_ms": snappedf(_pct(sorted, 0.50), 0.01),
		"p95_ms": snappedf(_pct(sorted, 0.95), 0.01),
		"p99_ms": snappedf(_pct(sorted, 0.99), 0.01),
		"max_ms": snappedf(worst, 0.01),
		"hitches_over_50ms": hitches,
		"hitches_over_100ms": stalls,
	}

## Mean of the slowest `share` of the frames (at least one frame).
static func _tail_mean(sorted: PackedFloat32Array, share: float, from_fast := false) -> float:
	var k := maxi(1, int(ceil(sorted.size() * share)))
	var s := 0.0
	for i in k:
		s += sorted[i] if from_fast else sorted[sorted.size() - 1 - i]
	return s / k

## Nearest-rank percentile of an ascending array.
static func _pct(sorted: PackedFloat32Array, p: float) -> float:
	var idx := clampi(int(ceil(p * sorted.size())) - 1, 0, sorted.size() - 1)
	return sorted[idx]

## What the run ran on. Adapter names come from the driver; the CPU line from the OS.
static func hardware() -> Dictionary:
	var mem := OS.get_memory_info()
	return {
		"gpu": RenderingServer.get_video_adapter_name(),
		"gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"gpu_api": RenderingServer.get_video_adapter_api_version(),
		"gpu_type": ["other", "integrated", "discrete", "virtual", "cpu"][clampi(int(RenderingServer.get_video_adapter_type()), 0, 4)],
		"rendering_driver": RenderingServer.get_current_rendering_driver_name(),
		"rendering_method": RenderingServer.get_current_rendering_method(),
		"cpu": OS.get_processor_name(),
		"cpu_threads": OS.get_processor_count(),
		"ram_mb": int(int(mem.get("physical", 0)) / 1048576),
		"os": "%s %s" % [OS.get_name(), OS.get_version()],
		"engine": Engine.get_version_info().get("string", ""),
		"debug_build": OS.is_debug_build(),
		"display_server": DisplayServer.get_name(),
	}

func _ready() -> void:
	segment_secs = float(_arg("--uw-bench-secs", str(segment_secs)))
	profile = profile or OS.get_cmdline_user_args().has("--uw-bench-profile")
	out_dir = _arg("--uw-bench-out", out_dir)
	_run()

func _route() -> void:
	_route_pts.clear()
	for i in ROUTE.size() - 1:
		var a := ROUTE[i]
		var b := ROUTE[i + 1]
		var steps := maxi(absi(b.x - a.x), absi(b.y - a.y))
		var dir := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
		for s in steps:
			_route_pts.append(WorldLayout.node_pos(a.x + dir.x * s, a.y + dir.y * s))
	_route_pts.append(_route_pts[0])
	_route_len = 0.0
	for i in _route_pts.size() - 1:
		_route_len += _route_pts[i].distance_to(_route_pts[i + 1])

## Point on the closed route `d` metres from its start, on the right-hand lane.
func _route_at(d: float) -> Vector3:
	d = fposmod(d, _route_len)
	for i in _route_pts.size() - 1:
		var seg := _route_pts[i].distance_to(_route_pts[i + 1])
		if d <= seg:
			var p := _route_pts[i].lerp(_route_pts[i + 1], d / seg)
			var fwd := (_route_pts[i + 1] - _route_pts[i]).normalized()
			return p + fwd.cross(Vector3.UP) * WorldLayout.LANE_OFFSET
		d -= seg
	return _route_pts[0]

func _place(d: float) -> void:
	var p := _route_at(d)
	var ahead := _route_at(d + LOOK_AHEAD)
	cam.global_position = p + Vector3(0, CAM_HEIGHT, 0)
	cam.look_at(ahead + Vector3(0, 1.2, 0), Vector3.UP)
	if world.player != null:
		world.player.global_position = p + Vector3(0, 0.5, 0)
		world.player.velocity = Vector3.ZERO

func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	WorldLayout.set_city("LA")
	world = (load(WORLD_SCENE) as PackedScene).instantiate() as WorldRoot
	world.save_slot = ""
	add_child(world)
	for i in 3:
		await get_tree().process_frame
	if world.player != null:
		world.player.input_enabled = false
		world.player.visible = false
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.far = 1500.0
	add_child(cam)
	cam.make_current()
	_route()
	var tod := world.get_node_or_null("TimeOfDay") as TimeOfDay
	var wx := world.get_node_or_null("Weather") as Weather
	if tod != null:
		tod.day_minutes = 1.0e6                    # hold the clock per segment
	report = {"version": VERSION, "date": Time.get_datetime_string_from_system(), "definition": DEFINITION,
		"hardware": hardware(), "settings": {
			"resolution": "%dx%d" % [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y],
			"window_mode": DisplayServer.window_get_mode(), "vsync": DisplayServer.window_get_vsync_mode(),
			"render_scale": roundi(get_viewport().scaling_3d_scale * 100.0), "scaling_3d_mode": get_viewport().scaling_3d_mode,
			"msaa_3d": get_viewport().msaa_3d, "taa": get_viewport().use_taa, "profile": profile,
			"physics_hz": Engine.physics_ticks_per_second, "max_physics_steps": Engine.max_physics_steps_per_frame,
			"segment_secs": segment_secs, "warmup_secs": WARMUP, "route_m": snappedf(_route_len, 1.0), "speed_mps": SPEED,
			"quality": UWSettings._quality(), "worker_limit": ProjectSettings.get_setting("threading/worker_pool/max_threads", -1)},
		"segments": {}}
	if profile:
		report["trace"] = {"definition": FrameTrace.DEFINITION, "columns": FrameTrace.COLUMNS}
	var all := PackedFloat32Array()
	for seg in SEGMENTS:
		if tod != null:
			tod.set_hour(seg[1])
			tod._place_lamps()
		if wx != null:
			wx.ramp_seconds = 0.5
			wx.set_rain(seg[2])
			wx.intensity = seg[2]
			wx.apply_wetness()
		var ms := await _measure(seg[0])
		all.append_array(ms)
	report["overall"] = stats(all)
	_write()
	var o: Dictionary = report["overall"]
	print("[UW_BENCH] gpu=\"%s\" res=%s avg_fps=%.1f low1_fps=%.1f p99_ms=%.2f frames=%d -> %s" % [
		report["hardware"]["gpu"], report["settings"]["resolution"], o.get("avg_fps", 0.0), o.get("low1_fps", 0.0),
		o.get("p99_ms", 0.0), o.get("frames", 0), out_path])
	finished.emit(out_path, report)
	if quit_when_done:
		await AudioDirector.quit_game(get_tree())

## Cover the same road on slow and fast machines. Clip only at a phase boundary,
## so the first measured frame starts at exactly the same position in every run.
static func step_distance(delta: float, remaining: float) -> float:
	if sabotage() == "route":
		delta = minf(delta, 0.1)
	return SPEED * minf(delta, remaining)

## Flies the route for WARMUP + segment_secs seconds; returns the measured frame times (ms).
func _measure(seg_name: String) -> PackedFloat32Array:
	var ms := PackedFloat32Array()
	var warm_hitches := 0
	var remaining := WARMUP
	var measuring := false
	var start_m := _dist
	var tr := world.get_node("Traffic") as TrafficSystem
	var pe := world.get_node("Pedestrians") as PedestrianSystem
	var stream := world.get_node("WorldStreamer") as WorldStreamer
	var view := get_viewport()
	var trace := FrameTrace.new() if profile else null
	if trace != null:
		trace.start(view, stream)
	_place(_dist)
	var last := Time.get_ticks_usec()
	var last_tick := Engine.get_physics_frames()
	var physics_steps := 0
	var engine_secs := 0.0
	var warm_ms := 0.0
	var dc := 0.0
	var prims := 0.0
	var calls := Vector3i.ZERO
	var cars := 0
	var peds := 0
	var samples := 0
	var measure_warmup := sabotage() == "warmup"
	var drop_samples := sabotage() == "trace"
	while remaining > 0.000001:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var f := (now - last) / 1000.0
		var tick := Engine.get_physics_frames()
		var steps := tick - last_tick
		last_tick = tick
		var frame_m := _dist  # position that was actually on screen for this interval
		var prev := last
		last = now
		# Route and segment clock run on the engine's frame delta: on a normal run that is the real frame
		# time; under --fixed-fps / Movie Maker it is fixed, so a recorded drive plays at true speed.
		var delta := get_process_delta_time()
		_dist += step_distance(delta, remaining)
		remaining -= delta
		_place(_dist)
		if not measuring:
			warm_ms += f
			if remaining <= 0.000001:
				measuring = true
				remaining = segment_secs
				start_m = _dist
			if not measure_warmup:
				if f > HITCH_MS:
					warm_hitches += 1
				if trace != null:
					trace.reset_frame()
				continue
		ms.append(f)
		engine_secs += delta
		physics_steps += steps
		cars += tr.drivers.size()
		peds += pe.peds.size()
		var passes := Vector3i(view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
			view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
			view.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		calls += passes
		if trace != null and not (drop_samples and steps > 0):
			trace.record(prev, now, frame_m, steps, passes, tr.drivers.size(), pe.peds.size())
		dc += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		samples += 1
	var s := stats(ms)
	if trace != null:
		report.trace[seg_name] = trace.finish()
	s["start_m"] = snappedf(start_m, 0.001)
	s["end_m"] = snappedf(_dist, 0.001)
	s["distance_m"] = snappedf(_dist - start_m, 0.001)
	s["warmup_hitches"] = warm_hitches
	s["warmup_wall_ms"] = snappedf(warm_ms, 0.01)
	s["physics_steps"] = physics_steps
	s["engine_seconds"] = snappedf(engine_secs, 0.0001) # full frame deltas, including overshoot on last step
	s["traffic_cars_avg"] = snappedf(float(cars) / maxi(samples, 1), 0.01)
	s["pedestrians_avg"] = snappedf(float(peds) / maxi(samples, 1), 0.01)
	s["draw_calls_by_pass_avg"] = {"visible": calls.x / maxi(samples, 1), "shadow": calls.y / maxi(samples, 1), "canvas": calls.z / maxi(samples, 1)}
	s["draw_calls_avg"] = int(dc / maxi(samples, 1))
	s["primitives_avg"] = int(prims / maxi(samples, 1))
	s["video_mem_mb"] = snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, 0.1)
	s["traffic_cars"] = tr.drivers.size()
	s["pedestrians"] = pe.peds.size()
	report["segments"][seg_name] = s
	print("[UW_BENCH] segment %s %s" % [seg_name, JSON.stringify(s)])
	return ms

func _write() -> void:
	var dir := out_dir
	if dir == "" and not OS.has_feature("editor"):
		var exe_dir := OS.get_executable_path().get_base_dir()
		var probe := FileAccess.open(exe_dir.path_join(".uw_bench_probe"), FileAccess.WRITE)
		if probe != null:
			probe.close()
			DirAccess.remove_absolute(exe_dir.path_join(".uw_bench_probe"))
			dir = exe_dir
	if dir == "":
		dir = "user://bench"
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	out_path = dir.path_join("bench_%s.json" % stamp)
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		push_error("PerfBench: cannot write %s" % out_path)
		return
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	if out_path.begins_with("user://"):
		out_path = ProjectSettings.globalize_path(out_path)
