extends SceneTree
## T-ANIM-01. Validate both the shared GLB and Jason's actual AnimationPlayer.
## UW_ANIM_SABOTAGE=library removes the right exit from the library lookup.

var failures := 0

func check(ok: bool, message: String) -> void:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", message)
	if not ok:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var player := (load("res://Scenes/Player/Player.tscn") as PackedScene).instantiate() as PlayerController
	root.add_child(player)
	await physics_frame
	var pipeline := AnimPipeline.new()
	var vis := player.get_node("Visual") as CharacterVisual
	var result := pipeline.run(vis)
	var report: Dictionary = result[1]
	var clips: Dictionary = report.library.get("clips", {})
	var slots: Dictionary = report.visual.get("slots", {})
	check(result[0] and report.ok, "shared library and player pass together")
	check(clips.size() == AnimPipeline.REQUIRED_CLIPS.size() and clips.size() >= 25, "library report keeps all %d clips" % clips.size())
	for name in AnimPipeline.REQUIRED_CLIPS:
		check(clips.get(name, false), "library contains " + name)
	check(slots.size() == CharacterVisual.CLIP_NAMES.size(), "visual report covers every runtime slot")
	for slot in CharacterVisual.CLIP_NAMES:
		var entry: Dictionary = slots.get(slot, {})
		check(entry.get("has", false) and vis.animation_player.has_animation(entry.name), "Jason resolves " + slot)
	# Reject an invalid instance without contaminating the independent library report.
	vis.clip_names["walk"] = "A_Jason_Missing"
	result = pipeline.run(vis)
	check(not result[0] and result[1].visual.missing.has("walk"), "missing walk is identified")
	check(result[1].library.get("clips", {}) == clips, "invalid player does not overwrite library results")
	pipeline.free()
	player.queue_free()
	await process_frame
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
