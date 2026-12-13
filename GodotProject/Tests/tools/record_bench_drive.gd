extends SceneTree
## T-PERF-01 / C1 - video of the benchmark route (LA open world, day drive then night in heavy rain)
## for review. Same PerfBench node the `-- --uw-bench` start uses, short segments; Movie Maker fixes
## the frame time, so the drive plays at true speed (the frame-time numbers of such a run are void).
##   Tools/godot_phase8_capture.sh --renderer fwdplus --res 960x540 --movie /abs/drive.avi --fps 30 \
##       --frames 600 --script res://Tests/tools/record_bench_drive.gd

func _initialize() -> void:
	var b := PerfBench.new()
	b.segment_secs = float(OS.get_environment("UW_BENCH_SECS")) if OS.get_environment("UW_BENCH_SECS") != "" else 7.0
	b.out_dir = OS.get_environment("UW_CAPTURE_DIR") if OS.get_environment("UW_CAPTURE_DIR") != "" else "/tmp/uw_bench_drive"
	root.add_child(b)
