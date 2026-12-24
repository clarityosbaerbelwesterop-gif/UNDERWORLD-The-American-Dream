extends SceneTree
## Focused M15 confrontation failure/retry and M16 handoff. Combat outcome is staged.
## Requires an isolated empty UW_SAVE_DIR; no changes to shipping difficulty, timing or narrative.

const ANSWER := preload("res://Tests/tools/fail_answer.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	print("[GPTEST]", "[PASS] " if ok else "[FAIL] ", message)
	failures += 0 if ok else 1

func finish() -> void:
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)

func wait_for(pred: Callable, cap: int) -> bool:
	for i in cap:
		if pred.call():
			return true
		await physics_frame
	return pred.call()

func arrive_at(world: WorldRoot, point: Node3D) -> void:
	world.player.global_position = point.global_position + Vector3.UP * 0.1
	world.player.velocity = Vector3.ZERO

func playable(world: WorldRoot, story: StoryMissions, hud: WorldHUD) -> bool:
	return story.dialogue_cam == null and world.player.input_enabled and world.player.camera_rig.camera.current \
		and not hud._bars.any(func(bar: ColorRect): return bar.visible)

func run() -> void:
	if OS.get_environment("UW_SAVE_DIR").strip_edges().is_empty() or SaveGame.exists("world_ny"):
		check(false, "requires an isolated empty UW_SAVE_DIR")
		finish()
		return
	var saved := SaveGame.write("world_ny", {"kind": "world_ny", "cash": 4500, "story": [
		"M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid", "M05_Wings",
		"M06_NewYork", "M07_Brooklyn", "M08_Production", "M09_BankJob", "M10_TheFarm",
		"M11_Revenge", "M12_Taken", "M13_GoldDepot", "M14_Revelation"]})
	check(saved == OK, "prepared pre-M15 story fixture")
	if saved != OK:
		finish()
		return
	var world := (load("res://Scenes/World/NY_World.tscn") as PackedScene).instantiate() as WorldRoot
	root.add_child(world)
	current_scene = world
	var story := world.get_node("Story") as StoryMissions
	var hud := world.get_node("WorldHUD") as WorldHUD
	var marker_ok := await wait_for(func(): return story.marker != null and story.next_mission().get("id") == "M15_Finale", 120)
	check(marker_ok, "real final mission marker is linked")
	if not marker_ok:
		finish()
		return
	(world.player.get_node("Health") as DamageReceiver).invulnerable = true
	arrive_at(world, story.marker)
	var started := await wait_for(func(): return story.manager != null and story.manager.state == MissionManager.State.RUNNING, 90)
	check(started, "M15 starts in gameplay")
	if not started:
		finish()
		return
	var manager := story.manager
	manager.debug_complete_current() # stage resolved faction fight; not a combat clear
	check(manager.checkpoint_index == 0 and manager.current_index == 1, "production fight completion saves checkpoint before Find Sam")
	arrive_at(world, story.set_root.get_node("Area_Sam"))
	var cue := await wait_for(func(): return story.dialogue_cam != null and manager.current_index == 2, 100)
	check(cue and not world.player.input_enabled and story.dialogue_cam.current, "authored Sam confrontation owns the camera and locks input")
	if not cue:
		finish()
		return
	manager.fail("QA: interrupt confrontation")
	# T-MIS-10: the camera and the bars are gone at once; his hands get the controls back after the answer
	var released := story.dialogue_cam == null and world.player.camera_rig.camera.current and not hud._bars.any(func(bar: ColorRect): return bar.visible)
	check(released and manager.state == MissionManager.State.FAILED, "failure releases the cinematic camera and the bars immediately")
	if not released:
		finish()
		return
	await ANSWER.give(self)
	var retried := manager.state == MissionManager.State.RUNNING and manager.current_index == 2 and manager.checkpoint_index == 1
	check(retried, "retry goes on with the confrontation, without the fight and without looking for Sam again")
	if not retried:
		finish()
		return
	var second_cue := await wait_for(func(): return story.dialogue_cam != null and manager.current_index == 2, 110)
	check(second_cue, "authored confrontation can play again after retry")
	if not second_cue:
		finish()
		return
	var transitioned := await wait_for(func(): return story.marker != null and story.next_mission().get("id") == "M16_Epilogue", 1300)
	check(transitioned and playable(world, story, hud) and world.story_done.count("M15_Finale") == 1
		and SaveGame.read("world_ny").get("story", []).has("M15_Finale"),
		"natural confrontation completion restores gameplay, persists M15 once and exposes M16")
	if not transitioned:
		finish()
		return
	arrive_at(world, story.marker)
	var ep := await wait_for(func(): return story.manager != null and story.manager.objective_text() == "Go home.", 430)
	check(ep and playable(world, story, hud), "M16 time jump hands back the playable walk home")
	finish()
