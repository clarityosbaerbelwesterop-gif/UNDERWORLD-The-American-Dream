extends SceneTree
## UNDERWORLD - T-PERF-01 frame-rate benchmark (`-- --uw-bench`), for a machine with a real GPU.
## 1. PerfBench.stats() on hand-made frame times: average FPS, 1 % / 0.1 % low from the SLOWEST
##    frames, nearest-rank percentiles, hitch count.
## 2. A short real run in the LA open world (dummy renderer here, so the numbers mean nothing,
##    only the plumbing is checked): camera follows the road loop, the player is moved along
##    (streaming follows), warm-up is not measured, both segments and the hardware block land in
##    the JSON file.
## 3. The switch GameBoot asks: only the user argument `--uw-bench` starts the benchmark (the normal
##    boot into M01 stays covered by test_boot.gd).
##   $GODOT --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_perf_bench.gd
## Negative control: UW_BENCH_SABOTAGE=low (1 % low taken from the fastest frames) or =warmup (warm-up
## measured), =route (distance lost below 10 FPS), =trace (missing samples) -> FAIL rc=1 (debug only).

var failures: Array[String] = []
var _t0 := Time.get_ticks_msec()

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run_all()

func _process(_d: float) -> bool:
	if Time.get_ticks_msec() - _t0 > 240000:      # the benchmark runs on real time, so does the watchdog
		print("[GPTEST][FAIL] watchdog")
		quit(1)
	return false

func _run_all() -> void:
	await process_frame
	if PerfBench.sabotage() != "":
		print("[GPTEST] SABOTAGE MODE %s" % PerfBench.sabotage())
	_test_stats_on_known_frames()
	_test_stats_edge_cases()
	_test_route_clock()
	_test_switch()
	await _test_short_run_writes_report()
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)

func _test_stats_on_known_frames() -> void:
	# Arrange: 198 frames of 10 ms, one of 40 ms, one of 80 ms (200 frames, 2.10 s)
	var ms := PackedFloat32Array()
	for i in 198:
		ms.append(10.0)
	ms.insert(50, 80.0)
	ms.insert(120, 40.0)
	# Act
	var s := PerfBench.stats(ms)
	# Assert
	check(int(s["frames"]) == 200 and is_equal_approx(float(s["seconds"]), 2.1), "200 frames over 2.10 s (%s, %s)" % [s["frames"], s["seconds"]])
	check(absf(float(s["avg_fps"]) - 95.2) < 0.05, "avg FPS = frames / seconds = 95.2 (%s)" % s["avg_fps"])
	# slowest 1 % of 200 = 2 frames: (80 + 40) / 2 = 60 ms -> 16.7 FPS
	check(absf(float(s["low1_fps"]) - 16.7) < 0.05, "1 %% low = mean of the 2 slowest frames -> 16.7 FPS (%s)" % s["low1_fps"])
	# slowest 0.1 % of 200 -> at least 1 frame: 80 ms -> 12.5 FPS
	check(absf(float(s["low01_fps"]) - 12.5) < 0.05, "0.1 %% low = slowest frame -> 12.5 FPS (%s)" % s["low01_fps"])
	check(float(s["low1_fps"]) <= float(s["avg_fps"]), "1 % low is never above the average")
	# nearest rank: p99 of 200 frames is the 198th fastest = 10 ms; the two slow frames are ranks 199/200
	check(is_equal_approx(float(s["p50_ms"]), 10.0) and is_equal_approx(float(s["p99_ms"]), 10.0)
			and is_equal_approx(float(s["max_ms"]), 80.0), "p50 10 ms, p99 10 ms (198th of 200), max 80 ms (%s, %s, %s)" % [s["p50_ms"], s["p99_ms"], s["max_ms"]])
	var t2 := PackedFloat32Array([30.0, 10.0, 20.0, 50.0, 40.0])
	var s2 := PerfBench.stats(t2)
	check(is_equal_approx(float(s2["p50_ms"]), 30.0) and is_equal_approx(float(s2["p95_ms"]), 50.0),
			"percentiles sort first: p50 of 10..50 ms = 30 ms, p95 = 50 ms (%s, %s)" % [s2["p50_ms"], s2["p95_ms"]])
	check(int(s["hitches_over_50ms"]) == 1, "one hitch over 50 ms (%s)" % s["hitches_over_50ms"])
	var stalls := PerfBench.stats(PackedFloat32Array([50.0, 51.0, 100.0, 100.1, 222.0]))
	check(stalls.hitches_over_50ms == 4 and stalls.hitches_over_100ms == 2, "strict 50 / 100 ms thresholds count stalls independently")

func _test_stats_edge_cases() -> void:
	check(int(PerfBench.stats(PackedFloat32Array())["frames"]) == 0, "no frames -> frames 0, no division by zero")
	var one := PerfBench.stats(PackedFloat32Array([16.0]))
	check(absf(float(one["avg_fps"]) - 62.5) < 0.05 and absf(float(one["low1_fps"]) - 62.5) < 0.05, "a single 16 ms frame -> 62.5 FPS avg and low")

func _test_route_clock() -> void:
	for delta in [0.016, 0.125, 0.250, 0.370]:
		var remaining := 60.0
		var distance := 0.0
		while remaining > 0.000001:
			distance += PerfBench.step_distance(delta, remaining)
			remaining -= delta
		check(absf(distance - 960.0) < 0.001, "%.0f ms frames cover 960 m, including a partial last step (%.3f m)" % [delta * 1000.0, distance])

func _test_switch() -> void:
	check(PerfBench.requested(PackedStringArray(["--uw-bench"])), "`-- --uw-bench` starts the benchmark")
	check(not PerfBench.requested(PackedStringArray([])) and not PerfBench.requested(PackedStringArray(["--new-game"])),
			"a normal start (or --new-game) does not")

func _test_short_run_writes_report() -> void:
	# Arrange
	var dir := OS.get_environment("UW_SAVE_DIR").strip_edges()
	if dir == "":
		dir = OS.get_user_data_dir().path_join("test_bench")
	dir = dir.path_join("bench_%d" % Time.get_ticks_usec())
	var b := PerfBench.new()
	check(not b.profile, "frame trace is opt-in; the timed run does not turn on GPU timestamps")
	b.profile = true
	b.segment_secs = 1.5
	b.out_dir = dir
	b.quit_when_done = false
	var done := [false]
	b.finished.connect(func(_p: String, _r: Dictionary) -> void: done[0] = true)
	# Act
	root.add_child(b)
	var start_pos := Vector3.INF
	var moved := 0.0
	var cam_ok := true
	var t_start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_start < 200000:
		await process_frame
		if b.world != null and b.world.player != null and b.cam != null and b.cam.is_inside_tree():
			if start_pos == Vector3.INF:
				start_pos = b.world.player.global_position
			moved = maxf(moved, b.world.player.global_position.distance_to(start_pos))
			if b.cam.is_current() == false:
				cam_ok = false
		if done[0]:
			break
	# Assert
	check(done[0], "short benchmark run finishes")
	check(cam_ok, "the benchmark camera stays the current camera")
	check(moved > 10.0, "the player is moved along the route so streaming follows (%.1f m)" % moved)
	check(b.out_path != "" and FileAccess.file_exists(b.out_path), "report written to the requested folder (%s)" % b.out_path)
	var rep: Variant = JSON.parse_string(FileAccess.get_file_as_string(b.out_path)) if FileAccess.file_exists(b.out_path) else null
	check(rep is Dictionary, "report is valid JSON")
	if not (rep is Dictionary):
		return
	var r: Dictionary = rep
	var hw: Dictionary = r.get("hardware", {})
	for k in ["gpu", "gpu_vendor", "rendering_method", "cpu", "cpu_threads", "ram_mb", "os", "engine"]:
		check(hw.has(k), "hardware block names %s" % k)
	var segs: Dictionary = r.get("segments", {})
	check(int(r.get("version", 0)) == 2 and r.settings.has("quality") and r.settings.has("worker_limit"),
		"report distinguishes version 2 routes and records the quality and worker settings")
	check(r.settings.profile and int(r.settings.render_scale) == roundi(root.scaling_3d_scale * 100.0)
		and int(r.settings.msaa_3d) == root.msaa_3d and r.settings.taa == root.use_taa
		and hw.display_server == DisplayServer.get_name(),
		"report records active viewport and display server for this headless run")
	check(segs.has("la_day_drive") and segs.has("la_night_rain_drive"), "both segments measured (day, night rain)")
	for sn in segs:
		var s: Dictionary = segs[sn]
		var start_m := 48.0 if sn == "la_day_drive" else 120.0
		check(is_equal_approx(float(s.get("start_m", -1)), start_m) and is_equal_approx(float(s.get("end_m", -1)), start_m + 24.0)
			and is_equal_approx(float(s.get("distance_m", -1)), 24.0), "%s covers exactly 24 m after its own 48 m warm-up" % sn)
		# --fixed-fps 60: the segment clock advances 1/60 s per frame, so exactly the frames after the
		# warm-up are measured: 1.5 s -> 90 (+1) frames; with the warm-up it would be 270
		var nf := int(s.get("frames", 0))
		check(nf >= int(b.segment_secs * 60.0) - 1 and nf <= int(b.segment_secs * 60.0) + 2,
				"%s measures only the %.1f s after the %.0f s warm-up (%d frames)" % [sn, b.segment_secs, PerfBench.WARMUP, nf])
		check(s.has("low1_fps") and s.has("p99_ms") and s.has("draw_calls_avg"), "%s has avg/1 %% low/p99/draw calls" % sn)
		var trace: Array = r.trace.get(sn, [])
		var columns: Array = r.trace.columns
		var sample_ms := PackedFloat32Array()
		var valid := trace.size() == nf and nf > 0
		var nav_samples := columns.has("nav_iteration_at_tick_start") and columns.has("ped_paths_changed")
		var ticks := 0
		for i in trace.size():
			var row: Array = trace[i]
			sample_ms.append(float(row[columns.find("wall_us")]) * 0.001)
			ticks += int(row[columns.find("physics_steps")])
			nav_samples = nav_samples and row[columns.find("nav_iteration_at_tick_start")] >= 0 \
				and row[columns.find("ped_paths_changed")] >= 0 and row[columns.find("ped_paths_changed")] <= 18
			valid = valid and row.size() == columns.size() and row[columns.find("loaded_cells")] > 0 \
				and row[columns.find("physics_window_us")] >= 0 and row[columns.find("physics_window_us")] <= row[columns.find("wall_us")] \
				and absf(float(row[columns.find("m")]) - start_m - i * PerfBench.SPEED / 60.0) < 0.001
			if DisplayServer.get_name() == "headless":
				valid = valid and row[columns.find("viewport_gpu_ms")] == -1
		check(valid and ticks == int(s.physics_steps) and ticks == nf, "%s measures every wall interval at the displayed position and flags unavailable GPU data" % sn)
		check(nav_samples and not trace.is_empty(), "%s records navigation revisions and distinct pedestrian replans per frame" % sn)
		var measured := PerfBench.stats(sample_ms)
		check(is_equal_approx(measured.get("p99_ms", -1), s.p99_ms) and measured.get("hitches_over_100ms", -1) == s.hitches_over_100ms
			and is_equal_approx(s.engine_seconds, nf / 60.0)
			and s.warmup_wall_ms > 0 and s.draw_calls_by_pass_avg.has("shadow") and s.pedestrians_avg > 0 and s.traffic_cars_avg > 0,
			"%s reconstructs the measured tail from trace; warmup, shadows and population are reported" % sn)
	var o: Dictionary = r.get("overall", {})
	check(o.has("avg_fps") and o.has("low1_fps") and float(o.get("low1_fps", 0.0)) <= float(o.get("avg_fps", 0.0)) + 0.01,
			"overall avg and 1 % low present, 1 % low <= avg")
	check(String(r.get("definition", "")).contains("slowest 1 %"), "the report states how 1 % low is computed")
	b.queue_free()
	await process_frame
