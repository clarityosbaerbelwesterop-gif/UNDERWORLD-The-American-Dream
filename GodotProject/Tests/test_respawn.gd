extends SceneTree
## T-OW-09 - Wasted / Busted in the open world: death on foot and in a car -> hospital, arrest by an
## officer at 1-2 stars -> police station; bill / bail, wanted cleared, a side job fails; a story
## mission keeps its own checkpoint retry (the respawn system stays out of it).
## Negative control (manual): UW_RESPAWN_SABOTAGE=1 -> Jason stays dead -> FAIL.
## UW_RESPAWN_SABOTAGE=scaled stretches the title by the slow-motion factor.
const ANSWER := preload("res://Tests/tools/fail_answer.gd")
const HZ := 60.0
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func seconds(s: float) -> void:
	for i in int(s * HZ):
		await physics_frame

func _wait_until(cond: Callable, max_s: float) -> bool:
	# The suite runs at fixed 60 Hz. Use the same unscaled clock as the title and fade.
	for i in int(max_s * HZ):
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _initialize() -> void:
	_run()

func _kill(w: WorldRoot) -> void:
	var info := DamageInfo.new()
	info.amount = 999.0
	info.base_damage = 999.0
	(w.player.get_node("Health") as DamageReceiver).apply_damage(info)

func _run() -> void:
	print("[GPTEST] == Wasted / Busted (T-OW-09)")
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await seconds(3.0)
	var rs := w.get_node_or_null("Respawn") as RespawnSystem
	var hud := w.get_node("WorldHUD") as WorldHUD
	var wanted := w.get_node("Wanted") as WantedSystem
	var hp := w.player.get_node("Health") as DamageReceiver
	check(rs != null, "the world has a respawn system")
	var fees: Array[int] = []
	rs.respawned.connect(func(_kind: String, _at: Vector3, fee: int): fees.append(fee))
	w.cash = 1000
	# --- WASTED on foot --------------------------------------------------------------------------
	wanted.set_level(1, "test")
	_kill(w)
	var titled := await _wait_until(func(): return hud.title_text() == "WASTED", 2.0)
	check(titled and Engine.time_scale < 0.5, "Jason dies: WASTED, slow motion (time scale %.2f)" % Engine.time_scale)
	var start := Engine.get_physics_frames()
	var back := await _wait_until(func(): return rs != null and not rs.busy and rs.last_kind == "wasted", 10.0)
	var duration := (Engine.get_physics_frames() - start) / HZ
	check(back and absf(duration - rs.slowmo_seconds - rs.fade_seconds) < 0.15,
		"unscaled title and fade through hospital exit (%.2f s)" % duration)
	await seconds(0.3)
	var d := w.player.global_position.distance_to(RespawnSystem.hospital_pos())
	check(back and not w.player.is_dead() and hp.health >= hp.max_health and w.player.input_enabled,
		"he walks out of the hospital healed (hp %.0f, input %s)" % [hp.health, str(w.player.input_enabled)])
	check(d < 3.0, "at the hospital (%.1f m)" % d)
	check(w.cash == 900 and wanted.stars == 0 and is_equal_approx(Engine.time_scale, 1.0),
		"hospital bill paid (cash %d), wanted cleared (%d), normal time" % [w.cash, wanted.stars])
	await _wait_until(func(): return hud.fade_alpha() < 0.05, 3.0)
	check(hud.fade_alpha() < 0.05 and hud.title_text() == "", "the picture fades back in, the title is gone")
	# --- WASTED in a car --------------------------------------------------------------------------
	var car := w.get_node("PlayerCar") as Vehicle
	car.global_transform = Transform3D(car.global_basis, w.player.global_position + Vector3(-3.0, 0.6, 0))
	car.linear_velocity = Vector3.ZERO
	await seconds(1.0)
	w.player.global_position = car.get_socket(&"SOCKET_Exit_Left").global_position
	await seconds(0.5)
	check(car.enter(w.player), "Jason gets into a car")
	var driving := await _wait_until(func(): return w.player.vehicle == car and car.state == Vehicle.State.DRIVING, car.enter_duration() + 0.5)
	check(driving and w.player.visual.is_seated(), "the entry clip finished and Jason is seated before the fatal hit")
	wanted.set_level(2, "test")
	_kill(w)
	var out_ok := func() -> bool: return not rs.busy and rs.last_kind == "wasted" and w.player.vehicle == null and not w.player.is_dead()
	back = await _wait_until(out_ok, 12.0)
	check(back and w.player.global_position.distance_to(RespawnSystem.hospital_pos()) < 3.0 and w.cash == 800 and fees == [100, 100],
		"killed at the wheel: out of the car, back at the hospital (cash %d)" % w.cash)
	# --- BUSTED: an officer walks up to Jason (1 star, on foot, hands empty) ------------------------
	await seconds(1.0)
	var jobs := w.get_node("SideJobs") as SideJobManager
	var job: Dictionary = jobs.jobs[0]
	jobs.start(job)
	await seconds(0.5)
	check(jobs.is_active(), "a side job runs ('%s')" % String(job.get("title", "")))
	wanted.set_level(1, "test")
	wanted._spawn_cop(w.player.global_position + Vector3(0, 0.2, 9.0))
	var cop := wanted.cops.back() as NPCController
	await seconds(1.0)
	check(cop != null and cop.arrest_mode, "at one star the officer comes to arrest, not to shoot")
	var hp0 := hp.health
	titled = await _wait_until(func(): return hud.title_text() == "BUSTED", 15.0)
	check(titled, "the officer reaches Jason: BUSTED (cop %.1f m away)" % (cop.global_position.distance_to(w.player.global_position) if is_instance_valid(cop) else -1.0))
	check(hp.health >= hp0, "no shots at a man walking up to an arrest (hp %.0f -> %.0f)" % [hp0, hp.health])
	back = await _wait_until(func(): return not rs.busy and rs.last_kind == "busted", 10.0)
	await seconds(0.3)
	check(back and w.player.global_position.distance_to(RespawnSystem.police_pos()) < 3.0 and w.cash == 550 and wanted.stars == 0 and fees == [100, 100, 250],
		"out on bail at the police station (cash %d, stars %d)" % [w.cash, wanted.stars])
	check(not jobs.is_active(), "the side job failed with the arrest")
	# --- story missions keep their own retry --------------------------------------------------------
	var st := w.get_node("Story") as StoryMissions
	w.player.global_position = st.marker.global_position + Vector3(0, 0.3, 0)
	await _wait_until(func(): return st.is_active() and st.manager != null and st.manager.state == MissionManager.State.RUNNING, 6.0)
	check(st.is_active(), "Arrival runs")
	_kill(w)
	await _wait_until(func(): return FailScreen.up(), 1.0)
	check(FailScreen.up(), "a death in a story mission asks: retry or quit (T-MIS-10)")
	await ANSWER.give(self)
	var retried := await _wait_until(func(): return st.manager != null and st.manager.state == MissionManager.State.RUNNING and not w.player.is_dead(), 6.0)
	check(retried and rs.last_kind == "busted" and not rs.busy and hud.title_text() == "",
		"a death in a story mission restarts its checkpoint - no WASTED, no hospital")
	w.queue_free()
	Engine.time_scale = 1.0
	await seconds(0.5)
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)
