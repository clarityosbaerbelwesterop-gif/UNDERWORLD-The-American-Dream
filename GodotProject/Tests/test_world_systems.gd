extends SceneTree
## T-OW-01 - open-world LA, part 2: wanted level + police, side jobs (courier, bounty, repo),
## cash + world HUD, ambient dialogue.
## Negative controls (manual, see Docs/Reports/BERICHT_T-OW-01.md):
##   UW_WANTED_SABOTAGE=1 -> crimes are not reported -> FAIL (wanted level)
##   UW_JOBS_SABOTAGE=1   -> side jobs never start    -> FAIL (jobs)
##   UW_WANTED_SABOTAGE=spawn -> old cruiser spawn (random spot, turned at the player across the
##                           block) -> FAIL (cruiser start, closing in) - T-OW-11 follow-up
const HZ := 60.0
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func seconds(s: float) -> void:
	for i in int(s * HZ):
		await physics_frame

func _initialize() -> void:
	_run()

func _teleport(w: WorldRoot, p: Vector3) -> void:
	w.player.global_position = p + Vector3(0, 0.3, 0)
	w.player.velocity = Vector3.ZERO

func _wait_until(cond: Callable, max_s: float) -> bool:
	for i in int(max_s * HZ):
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _run() -> void:
	print("[GPTEST] == open world LA (T-OW-01) part 2")
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await seconds(3.0)
	var hp := w.player.get_node("Health") as DamageReceiver
	hp.invulnerable = true             # the bounty crew shoots back; this test is about the job logic
	var wanted := w.get_node("Wanted") as WantedSystem
	var jobs := w.get_node("SideJobs") as SideJobManager
	var barks := w.get_node("Barks") as BarkSystem
	var hud := w.get_node("WorldHUD") as WorldHUD
	var peds := w.get_node("Pedestrians") as PedestrianSystem
	# --- wanted level ---------------------------------------------------------------------------
	await _wait_until(func(): return peds.alive().size() >= 4, 10.0)
	var near: NPCController = peds.alive()[0] if not peds.alive().is_empty() else null
	if near != null:
		_teleport(w, near.global_position + Vector3(4, 0, 0))
		await seconds(0.3)
	var wc := w.player.get_node("WeaponController")
	wc.shot_fired.emit({})             # the player's real "shot fired" signal path
	await seconds(0.2)
	check(wanted.stars >= 1, "shots fired next to people -> wanted level %d" % wanted.stars)
	check(hud.stars_label.text.contains("★"), "HUD shows the wanted stars (%s)" % hud.stars_label.text)
	var got_unit := await _wait_until(func(): return not wanted.cruisers.is_empty(), 12.0)
	check(got_unit, "a police cruiser is dispatched (%d units)" % wanted.cruisers.size())
	var closing := false
	if got_unit:
		var car: Node3D = wanted.cruisers[0]["car"]
		# the cruiser starts on its lane towards its first corner, on a short street route
		var wps: Array = wanted.route_to(car.global_position, wanted.last_known)
		var to0: Vector3 = (wps[0] as Vector3) - car.global_position
		to0.y = 0.0
		var head := car.global_basis.z.normalized().dot(to0.normalized())
		# streets driven until it is within reach of the player, against the straight line to that circle
		var straight := maxf(car.global_position.distance_to(wanted.last_known) - WantedSystem.ARRIVE_REACH, 1.0)
		var detour := WantedSystem.arrival_length(car.global_position, wps, wanted.last_known, WantedSystem.ARRIVE_REACH) / straight
		check(head > 0.9 and detour <= 1.3, "the cruiser starts on its lane towards its first corner (heading %.2f, streets %.2fx the straight line)" % [head, detour])
		var d0 := car.global_position.distance_to(w.focus_position())
		await seconds(8.0)
		closing = is_instance_valid(car) and car.global_position.distance_to(w.focus_position()) < d0 - 40.0
		check(closing, "the cruiser closes in on the player (%.0f m -> %.0f m)" % [d0, car.global_position.distance_to(w.focus_position()) if is_instance_valid(car) else -1.0])
	# evade: far corner of the district, out of every unit's search radius
	_teleport(w, WorldLayout.node_pos(8, 0) + Vector3(-12, 0, 12))
	var evaded := await _wait_until(func(): return wanted.stars == 0, wanted.evade_time() + 25.0)
	check(evaded, "losing the police clears the wanted level (stars %d)" % wanted.stars)
	# --- side jobs ----------------------------------------------------------------------------------
	var cash0 := w.cash
	var jd := {}
	for j in jobs.jobs:
		jd[String(j["id"])] = j
	# courier
	var cj: Dictionary = jd["SJ_Courier_01"]
	_teleport(w, WorldLayout.v3(cj["start"]))
	await _wait_until(func(): return jobs.is_active(), 3.0)
	check(jobs.is_active() and String(jobs.active["id"]) == "SJ_Courier_01", "walking into the marker starts 'Hot Parcel'")
	check(hud.objective_label.text != "", "HUD shows the job objective (%s)" % hud.objective_label.text)
	_teleport(w, WorldLayout.v3(cj["pickup"]))
	await _wait_until(func(): return jobs.stage == "deliver", 3.0)
	_teleport(w, WorldLayout.v3(cj["dropoff"]))
	await _wait_until(func(): return not jobs.is_active(), 6.0)
	check(w.cash == cash0 + int(cj["reward"]) and w.completed_jobs.has("SJ_Courier_01"),
		"courier job pays $%d (cash %d)" % [int(cj["reward"]), w.cash])
	# bounty
	var bj: Dictionary = jd["SJ_Bounty_01"]
	_teleport(w, WorldLayout.v3(bj["start"]))
	await _wait_until(func(): return jobs.is_active(), 4.0)
	var crew := jobs._spawned.filter(func(n): return n is NPCController)
	check(crew.size() == int(bj["count"]), "bounty spawns %d Los Cuervos lookouts" % crew.size())
	await seconds(1.0)
	for g in crew:
		var info := DamageInfo.new()
		info.amount = 999.0
		info.base_damage = 999.0
		info.source = w.player
		(g.get_node("Health") as DamageReceiver).apply_damage(info)
	await _wait_until(func(): return not jobs.is_active(), 4.0)
	check(w.completed_jobs.has("SJ_Bounty_01"), "bounty completes when the crew is down (cash %d)" % w.cash)
	wanted.clear()
	# repo
	var rj: Dictionary = jd["SJ_Repo_01"]
	_teleport(w, WorldLayout.v3(rj["start"]))
	await _wait_until(func(): return jobs.is_active(), 4.0)
	var car: Vehicle = jobs.active.get("_car")
	check(car != null and car.is_in_group(&"repo_target"), "repo job places the target car")
	if car != null:
		_teleport(w, car.global_position + Vector3(-2.5, 0, 0))
		await seconds(1.5)
		var entered := car.enter(w.player)
		await _wait_until(func(): return jobs.stage == "deliver", 6.0)
		check(entered and jobs.stage == "deliver", "getting into the car switches to 'bring it to the yard'")
		var drop := WorldLayout.v3(rj["dropoff"])
		car.global_transform = Transform3D(Basis.IDENTITY, drop + Vector3(0, 0.6, 0))
		car.linear_velocity = Vector3.ZERO
		await _wait_until(func(): return not jobs.is_active(), 6.0)
		check(w.completed_jobs.has("SJ_Repo_01"), "repo job completes at the yard (cash %d)" % w.cash)
	var total := int(cj["reward"]) + int(bj["reward"]) + int(rj["reward"])
	check(w.cash == cash0 + total, "cash adds up: $%d (+%d)" % [w.cash, total])
	check(hud.cash_label.text == "$" + WorldHUD._thousands(w.cash), "HUD cash label follows (%s)" % hud.cash_label.text)
	# --- dialogue -----------------------------------------------------------------------------------
	check(barks.spoken >= 3, "Jason and the street spoke %d lines (wanted / jobs / reactions)" % barks.spoken)
	await seconds(3.0)                 # earlier speech labels expire (max 3 talking at once)
	var any_ped: NPCController = peds.alive()[0] if not peds.alive().is_empty() else null
	var said := barks.say(any_ped, "chatter") if any_ped != null else ""
	check(said != "", "a pedestrian can strike up small talk (\"%s\", %d pedestrians)" % [said, peds.alive().size()])
	if any_ped != null:
		any_ped.global_position = w.focus_position() + Vector3(2.0, 0.0, 0.0)       # he still sits in the car he brought back
		hud._sub_t = 0.0
		barks._talking = 0
		said = barks.say(any_ped, "chatter")
		check(hud.subtitle_label.text == said and any_ped.find_children("*", "Label3D", true, false).is_empty(), "it is a subtitle, no letters float over the street (\"%s\")" % hud.subtitle_label.text)
		hud.show_subtitle("Sam", "Listen to me.")
		barks._talking = 0
		barks.say(any_ped, "chatter")
		check(hud.subtitle_label.text == "Sam: Listen to me.", "nobody on the street talks over the story")
		WorldMarker.quiet = true
		check(barks.say(any_ped, "chatter") == "", "and nobody talks while a scene is filmed")
		WorldMarker.quiet = false
	w.queue_free()
	await seconds(0.5)
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)
