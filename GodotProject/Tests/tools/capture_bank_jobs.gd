## T-OW-14: prepare an isolated post-M06 fixture at the bank, then walk the
## pavement by input. Capture before and after each decision in the live HUD.
extends SceneTree

var w: WorldRoot
var jobs: SideJobManager
var out: String
var failed := false

func _initialize() -> void:
	_run.call_deferred()

func _snap(label: String, expected: String) -> void:
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	var code := root.get_texture().get_image().save_png(out.path_join(label + ".png"))
	var hud := w.get_node("WorldHUD") as WorldHUD
	print("[GPU_ACC] ", label, " feet=", w.player.global_position, " phase=", jobs.stage,
		" target=", jobs.target, " cash=", w.cash, " stars=", w.get_node("Wanted").stars, " png=", code,
		" timer=", hud.timer_label.text, " prompt=", hud.interaction_label.text.replace("\n", " / "))
	failed = failed or code != OK or jobs.stage != expected
	if expected in ["", "collect"] or jobs.bonus_seconds() > 0:
		failed = failed or hud.interaction_label.text.is_empty() or not root.get_visible_rect().encloses(HudLayout.screen_rect(hud.interaction_label))
	if jobs.bonus_seconds() > 0:
		failed = failed or not hud.timer_label.text.begins_with("Bonus ")

func _tap() -> void:
	Input.action_press("interact")
	await physics_frame
	Input.action_release("interact")
	await physics_frame

func _walk(pos: Vector3) -> void:
	for i in 180:
		var offset := pos - w.player.global_position
		offset.y = 0.0
		if offset.length() < 0.7:
			return
		var stick := w.player.camera_rig.get_planar_basis().inverse() * offset.normalized()
		Input.action_press("move_right" if stick.x > 0 else "move_left", absf(stick.x))
		Input.action_press("move_back" if stick.z > 0 else "move_forward", absf(stick.z))
		Input.action_press("sprint")
		await physics_frame
		for action in ["move_left", "move_right", "move_forward", "move_back", "sprint"]:
			Input.action_release(action)
	failed = true

func _run() -> void:
	out = OS.get_environment("UW_CAPTURE_DIR")
	if not OS.is_debug_build() or out.is_empty() or OS.get_environment("UW_SAVE_DIR").is_empty():
		quit(2)
		return
	var south := OS.get_environment("UW_BANK_BRANCH") == "south"
	var id := "bank_south" if south else "bank_north"
	w = (load(CampaignSlots.NY_SCENE) as PackedScene).instantiate()
	w.save_slot = ""
	w.story_done = PackedStringArray(["M06_NewYork"])
	w.cash = 4500
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SideJobManager.NEIGHBORHOOD))
	var job: Dictionary = data.NY.filter(func(j): return j.id == id).front()
	var pos := WorldLayout.v3(job.start)
	w.get_node("Player").position = pos + Vector3(0, 0.2, -4 if south else 4)
	root.add_child(w)
	jobs = w.get_node("SideJobs")
	w.player.camera_rig.set_yaw(PI if south else 0.0)
	for i in 36:
		await physics_frame
	await _snap("01_offer", "")
	await _walk(pos)
	await _snap("01_ready", "")
	await _tap()
	await _snap("02_confirm", "start_bank")
	await _tap()
	await _snap("03_alarm", "collect")
	var rig := w.player.camera_rig
	rig.apply_look(Vector2(PI / 2, deg_to_rad(-10)))
	await _snap("03_bag", "collect")
	await _walk(WorldLayout.v3(job.pickup))
	await _tap()
	await _snap("04_escape", "escape")
	rig.apply_look(Vector2(PI, 0))
	await _snap("04_extra", "escape")
	await _walk(WorldLayout.v3(job.extra))
	await _tap()
	await _snap("05_bonus", "escape")
	failed = failed or jobs.active.get("reward", 0) != job.reward + job.bonus
	print("[GPU_ACC] ", id, " input=", "FAIL" if failed else "PASS")
	await AudioDirector.quit_game(self, 1 if failed else 0)
