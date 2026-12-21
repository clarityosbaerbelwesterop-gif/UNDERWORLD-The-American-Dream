extends SceneTree
## T-MIS-05: Wings must exit before a fresh Godot boots Brooklyn on the same profile.
## The first session is the existing input-only flight from the post-Raid fixture.
## Rebuild NY with UW_WORLD_SABOTAGE=m06 to restore the original blocked sidewalk.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").strip_edges().is_empty():
		push_error("M06 requires an isolated save directory")
		quit(2)
		return
	var ok := _session("test_la_wings_resume", "Wings") and _session("tools/ny_m06_walk", "Brooklyn", ["--", "--straight"])
	print("[GPTEST] RESULT: ", "PASS" if ok else "FAIL (1)")
	quit(0 if ok else 1)

func _session(script: String, label: String, extra: Array[String] = []) -> bool:
	var args := PackedStringArray(["--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://Tests/%s.gd" % script])
	args.append_array(extra)
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var text := "\n".join(PackedStringArray(output))
	var ok := code == 0 and text.contains("[GPTEST] RESULT: PASS") and not text.contains("[GPTEST][FAIL]") and not text.contains("ERROR:")
	# Preserve diagnostics without counting the existing Wings checks twice in the gate.
	for line in text.split("\n", false):
		if not ok or label == "Brooklyn":
			print("[", label, "] ", line)
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", label, " process exited ", code)
	return ok
