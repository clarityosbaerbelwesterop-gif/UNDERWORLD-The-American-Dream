extends SceneTree
## Cached runtime regression; enter real M09 from its world marker using staged coordinates.
## Start with a new UW_SAVE_DIR, not the player's normal save location.

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", message)
	failures += 0 if ok else 1

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func wait_for(pred: Callable, cap: int) -> bool:
	for i in cap:
		if pred.call():
			return true
		await physics_frame
	return pred.call()

func run() -> void:
	if OS.get_environment("UW_SAVE_DIR").strip_edges().is_empty() or SaveGame.exists("world_ny"):
		push_error("Bank camera test requires an isolated, empty UW_SAVE_DIR.")
		quit(2)
		return
	var save := SaveGame.write("world_ny", {"kind": "world_ny", "cash": 4500, "story": [
		"M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid", "M05_Wings",
		"M06_NewYork", "M07_Brooklyn", "M08_Production"]})
	if save != OK:
		quit(3)
		return
	var world := (load("res://Scenes/World/NY_World.tscn") as PackedScene).instantiate() as WorldRoot
	root.add_child(world)
	current_scene = world
	await frames(24)
	var story := world.get_node("Story") as StoryMissions
	if story.marker == null or story.next_mission().get("id") != "M09_BankJob":
		quit(4)
		return
	world.player.global_position = story.marker.global_position + Vector3.UP * 0.3
	if not await wait_for(func(): return story.manager != null and story.manager.state == MissionManager.State.RUNNING, 90):
		quit(5)
		return
	var player := world.player
	var live_cam := player.camera_rig.camera
	story.manager.mission_failed.connect(func(reason): print("TRACE mission failure: ", reason))
	player.global_position = story.set_root.get_node("Area_Crew").global_position - Vector3(3.9, 0.2, 0.0)
	var shot_started := await wait_for(func(): return is_instance_valid(story.dialogue_cam), 90)
	check(shot_started and story.manager.current_index == 1, "production M09 cue opens existing two-shot")
	if not shot_started:
		quit(6)
		return
	check(story.dialogue_cam.current and not player.input_enabled, "cue owns camera and locks gameplay input")
	var shot := story.dialogue_cam
	var start := shot.global_transform
	var fov := shot.fov
	var blending := await wait_for(func(): return story._dialogue_return != null, 850)
	print("TRACE index=", story.manager.current_index, " state=", story.manager.state, " elapsed=", story.manager.elapsed, " auto_left=", story.manager._auto_left, " dialogue=", story.dialogue_cam, " tween=", story._dialogue_return)
	check(blending and story.manager.current_index == 2, "real timed beat advances once and starts a blend")
	if not blending:
		quit(7)
		return
	start = shot.global_transform     # T-MIS-07: the scene has been cutting; the way back starts here
	fov = shot.fov
	await frames(8)
	var dist := start.origin.distance_to(live_cam.global_position)
	var moved := start.origin.distance_to(shot.global_position)
	check(shot.current and not player.input_enabled and dist > 0.2 and moved > 0.05 and moved < dist - 0.05,
		"an intermediate frame moves the same camera while input stays locked")
	check(absf(shot.fov - fov) > 0.05 and absf(shot.fov - live_cam.fov) > 0.05, "lens eases with transform")
	var ended := await wait_for(func(): return not is_instance_valid(story.dialogue_cam), 40)
	check(ended and live_cam.current and player.input_enabled and story.manager.current_index == 2,
		"gameplay camera and input restored without advancing another objective")
	story.start_dialogue_cam("NoSuchSpeaker")
	check(not is_instance_valid(story.dialogue_cam) and live_cam.current and player.input_enabled,
		"missing speaker fallback leaves gameplay in control")
	story.start_dialogue_cam("Crew_A")
	story._blend_dialogue_return()
	await frames(2)
	story.end_dialogue_cam()
	await frames(24)
	check(not is_instance_valid(story.dialogue_cam) and story._dialogue_return == null and live_cam.current and player.input_enabled,
		"interruption cancels blend without delayed camera takeover")
	print("[GPTEST] RESULT: PASS" if failures == 0 else "[GPTEST] RESULT: FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
