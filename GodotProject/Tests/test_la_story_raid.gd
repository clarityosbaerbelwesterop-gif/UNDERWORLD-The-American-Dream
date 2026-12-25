extends SceneTree
## T-MIS-05: expose Jason to the opening volley, then observe the real retry.
## Only the prior missions and approach position are fixtures. UW_STORY_SABOTAGE=1 blocks entry.
## UW_CAMPAIGN_SABOTAGE=refill revives a wounded Jason at full health.

const ANSWER := preload("res://Tests/tools/fail_answer.gd")
func _initialize() -> void:
	_run()

func _run() -> void:
	if OS.get_environment("UW_RNG_SEED").is_empty():
		OS.set_environment("UW_RNG_SEED", "2")
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	w.story_done = PackedStringArray(["M00_Arrival", "M02_TheRoute", "M01_DeadDrop"])
	root.add_child(w)
	var st := w.get_node("Story") as StoryMissions
	for i in 120:
		await physics_frame
	if not is_instance_valid(st.marker) or st.next_mission().get("id") != "M04_TheRaid":
		print("[GPTEST][FAIL] expected the Raid marker after Dead Drop")
		await _finish(w, false)
		return
	w.player.global_position = st.marker.global_position + Vector3(0, 0.3, 5)
	Input.action_press("move_forward")
	for i in 180:
		await physics_frame
		if st.manager != null and st.manager.state == MissionManager.State.RUNNING:
			break
	Input.action_release("move_forward")
	var hp := w.player.get_node("Health") as DamageReceiver
	# T-MIS-08: the raid opens with a film, and nobody can hurt Jason in it. The fight starts when it ends.
	for i in 1800:
		await physics_frame
		if st.film == null and not hp.invulnerable:
			break
	var initial := hp.health
	var mm := st.manager
	var ok: bool = mm != null and st.current.get("id") == "M04_TheRaid" and not hp.invulnerable \
		and is_equal_approx(initial, hp.max_health * 0.65) and get_nodes_in_group(&"raid").size() == 5
	print("[GPTEST][%s] Raid opening, HP %.0f at %s" % ["PASS" if ok else "FAIL", initial, w.player.global_position])
	if ok:
		for i in 900:
			await physics_frame
			if mm.state == MissionManager.State.FAILED:
				break
		ok = hp.is_dead and mm.state == MissionManager.State.FAILED and mm.fail_reason == "Jason died"
		print("[GPTEST][%s] exposed to FBI fire: %s, HP %.0f" % ["PASS" if ok else "FAIL", mm.fail_reason, hp.health])
	if ok:
		var updates: Array[float] = []
		hp.health_changed.connect(func(value: float, _max: float): updates.append(value))
		await ANSWER.give(self)                    # T-MIS-10: the screen asks, nothing restarts by itself
		for i in 300:
			await physics_frame
			if mm.state == MissionManager.State.RUNNING:
				break
		ok = mm.state == MissionManager.State.RUNNING and mm.current_index == 0 and w.player.input_enabled \
			and not hp.is_dead and not w.story_done.has("M04_TheRaid") and not w.story_done.has("M05_Wings")
		print("[GPTEST][%s] retry at first fight without completing Raid or Wings" % ["PASS" if ok else "FAIL"])
		if ok:
			ok = is_equal_approx(hp.health, initial) and updates.size() == 1 and is_equal_approx(updates[0], initial)
			print("[GPTEST][%s] Raid HP: opening %.0f, retry %.0f, HUD %s" % ["PASS" if ok else "FAIL", initial, hp.health, updates])
	await _finish(w, ok)

func _finish(w: WorldRoot, ok: bool) -> void:
	w.queue_free()
	for i in 20:
		await physics_frame
	print("[GPTEST] RESULT: ", "PASS" if ok else "FAIL (1)")
	quit(0 if ok else 1)
