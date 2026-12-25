extends SceneTree
## T-OW-18 - street races and the three jobs around Tía Rosa's shop, in the real LA world.
##   * data: every route follows streets, every route sample lies on the carriageway, starts are on the map
##   * a whole race against three driving rivals: grid, countdown, checkpoints, place, prize, unlock, clean-up
##   * second place pays but does not count as won
##   * hold the shop (three crews), follow the van (too close = made, far = lost), the ledger choice and
##     what it changes in every Vega shop; all of it saved
## Negative controls: UW_RACE_SABOTAGE=norivals|cut|allwin, UW_ROSA_SABOTAGE=brick|blind.
const SLOT := "campaign3_world_la"
const HZ := 60.0

var failures: PackedStringArray = []
var w: WorldRoot
var jobs: SideJobManager
var data: Array

func check(cond: bool, msg: String) -> bool:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)
	return cond

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func until(cond: Callable, max_s: float) -> bool:
	for i in int(max_s * HZ):
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _initialize() -> void:
	_run.call_deferred()

func job(id: String) -> Dictionary:
	for j: Dictionary in data:
		if j.id == id:
			return j
	return {}

func _run() -> void:
	print("[GPTEST] == races and Rosa (T-OW-18)")
	if OS.get_environment("UW_SAVE_DIR").strip_edges().is_empty():
		push_error("needs UW_SAVE_DIR")
		quit(2)
		return
	data = JSON.parse_string(FileAccess.get_file_as_string(SideJobManager.NEIGHBORHOOD)).LA
	WorldLayout.set_city("LA")
	_routes()
	await _open(["M00_Arrival"])
	check(jobs.markers.has("race_01") and not jobs.markers.has("race_02") and not jobs.markers.has("rosa_01"), "after the arrival only the first race is on the map")
	await _race()
	await _open(["M00_Arrival", "M02_TheRoute"])
	check(jobs.markers.has("race_02") and jobs.markers["race_02"].visible, "a win opens the next race (also after loading)")
	await _shop()
	await _tail()
	await _ledger()
	w.queue_free()
	await frames(4)
	SaveGame.delete(SLOT)
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)

func _open(story: Array) -> void:
	if is_instance_valid(w):
		w.queue_free()
		await frames(4)
	CampaignSlots.active = 3
	var state := {"kind": "world_la", "cash": 1000, "story": story, "jobs": []}
	if w != null or SaveGame.read(SLOT) is Dictionary and not (SaveGame.read(SLOT) as Dictionary).is_empty():
		state = SaveGame.read(SLOT)
		state.story = story
		state.job_cooldowns = {}
	check(SaveGame.write(SLOT, state) == OK, "profile written")
	w = (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.get_node("Traffic").max_cars = 0
	w.get_node("Pedestrians").max_peds = 0
	root.add_child(w)
	jobs = w.get_node("SideJobs")
	jobs.job_failed.connect(func(j: Dictionary, why: String): print("  failed %s: %s (t %d)" % [j.id, why, Engine.get_physics_frames() / 60]))
	await frames(30)

func _routes() -> void:
	for j: Dictionary in data:
		var nodes: Array = j.get("nodes", j.get("route", []))
		if nodes.is_empty():
			continue
		if j.type == "race":
			nodes = SideJobManager.RACE_JOB.nodes_of(j)
		var ok := true
		for i in nodes.size():
			ok = ok and WorldLayout.valid_node(int(nodes[i][0]), int(nodes[i][1]))
			if i > 0:
				ok = ok and (nodes[i][0] == nodes[i - 1][0]) != (nodes[i][1] == nodes[i - 1][1])
		var path := RoadDriver.route(nodes, 1.6)
		var worst := 0.0
		for p: Vector3 in path.points:
			var dx := absf(p.x - WorldLayout.road_coord(roundi((p.x - WorldLayout.ORIGIN) / WorldLayout.PITCH)))
			var dz := absf(p.z - WorldLayout.road_coord(roundi((p.z - WorldLayout.ORIGIN) / WorldLayout.PITCH)))
			worst = maxf(worst, minf(dx, dz) if maxf(dx, dz) > WorldLayout.INTERSECTION_HALF else 0.0)
		var rising := true
		for i in range(1, path.node_at.size()):
			rising = rising and path.node_at[i] > path.node_at[i - 1] + 40.0
		check(ok and rising and path.node_at.size() == nodes.size() and worst < 4.0, "%s: route stays on the streets (%.1f m from the middle, %d m long)" % [j.id, worst, path.points.size() * 3])

func _seat(at: Transform3D) -> Vehicle:
	var car := w.get_node_or_null("PlayerCar") as Vehicle
	if car == null:
		car = w.player.vehicle as Vehicle
	if w.player.vehicle == null:
		car.global_transform = at
		car.linear_velocity = Vector3.ZERO
		w.player.global_position = at * Vector3(1.7, 0.1, 0.4)
		await frames(20)
		await until(func(): return w.get_node("WorldStreamer").loaded.has(WorldLayout.cell_of(at.origin)), 10.0)
		car.enter(w.player)
		await until(func(): return car.state == Vehicle.State.DRIVING, 6.0)
	else:
		car.global_transform = at
		car.linear_velocity = Vector3.ZERO
		await frames(5)
	return car

func _race() -> void:
	var j := job("race_01")
	var nodes: Array = SideJobManager.RACE_JOB.nodes_of(j)
	var probe := RoadDriver.new()
	probe.setup(null, null, nodes, 0.0)
	var car := await _seat(probe.transform_at(6.0, 3.0))
	check(not jobs.is_active(), "no race before the marker")
	car.global_transform = probe.transform_at(24.0, 3.0)
	car.linear_velocity = probe.heading(24.0) * 12.0
	await frames(3)
	check(not jobs.is_active(), "driving through the marker does not start a race")
	car.linear_velocity = Vector3.ZERO
	car.global_transform = probe.transform_at(24.0, 3.0)
	if not check(await until(func(): return jobs.active.get("id") == "race_01", 2.0), "stopping on the marker starts it"):
		return
	await until(func(): return jobs.stage == "count", 2.0)
	var race = jobs._race
	await frames(20)
	check(race.rivals.size() == 3 and get_nodes_in_group(&"race_rivals").size() == 3, "three rivals on the grid")
	var held := car.global_position
	await until(func(): return jobs.stage == "race", 6.0)
	check(car.global_position.distance_to(held) < 0.6 and jobs.stage == "race", "nobody moves before GO")
	check(not car.control_override, "the player drives")
	var me := RoadDriver.new()
	me.setup(car, w.get_node("WorldStreamer"), nodes, 1.2)
	me.travelled = 24.0
	me.cruise = 33.0
	car.data = car.data.duplicate()
	car.data.engine_force *= 1.8
	var cash := w.cash
	var places := {}
	var rivals: Array = race.rivals.duplicate()
	var started := Time.get_ticks_msec()
	var gate_seen := 0
	for i in int(200 * HZ):
		if jobs._race == null:
			break
		me.tick(1.0 / HZ)
		places[race.place] = true
		gate_seen = maxi(gate_seen, race.next_gate)
		await physics_frame
	print("  race took %.1f s, player resets %d, wall clock %d ms" % [race.clock, me.resets, Time.get_ticks_msec() - started])
	var resets := 0
	var far := INF
	for r in rivals:
		resets += r.drive.resets
		far = minf(far, r.drive.travelled)
		print("  rival %s: %d m, resets %d, done %.1f" % [r.name, r.drive.travelled, r.drive.resets, r.done])
	check(gate_seen == race.gates.size() - 1, "every checkpoint in order (%d of %d)" % [gate_seen + 1, race.gates.size()])
	check(resets <= 2 and far > me.length * 0.55, "rivals keep racing (%d resets, slowest %d of %d m)" % [resets, far, me.length])
	check(places.size() > 1, "the places change during the race (%s)" % str(places.keys()))
	check(w.completed_jobs.has("race_01") and w.cash == cash + 800, "winning pays $800 and counts")
	await frames(4)
	check(get_nodes_in_group(&"race_rivals").is_empty() and not w.get_node("Traffic").suspended and not car.control_override, "rivals gone, traffic back, the car is his again")
	# second place: rivals home before him
	jobs.cooldown.clear()
	jobs._refresh_offers()
	car.global_transform = probe.transform_at(24.0, 3.0)
	car.linear_velocity = Vector3.ZERO
	await until(func(): return jobs.stage == "race", 9.0)
	check(car.condition() == VehicleDamage.Stage.SOUND and CarFire.of(car) == null, "everybody starts with a sound car")
	if not check(jobs.stage == "race", "the race can be driven again"):
		return
	cash = w.cash
	race = jobs._race
	race.next_gate = race.gates.size() - 1
	race.rivals[0].done = 1.0
	car.global_transform = probe.transform_at(race.gates[-1] - 4.0)
	await frames(4)
	check(not jobs.is_active() and w.cash == cash + 300, "second place pays $300 (cash %+d)" % (w.cash - cash))

func _walk_to(at: Array) -> void:
	if w.player.vehicle != null:
		var car := w.player.vehicle as Vehicle
		car.set_controls(0, 1, 0, 1)
		await until(func(): return car.linear_velocity.length() < 0.3, 6.0)
		car.request_exit()
		await until(func(): return w.player.vehicle == null and w.player.input_enabled, 6.0)
		car.control_override = false
	w.player.global_position = WorldLayout.v3(at) + Vector3.UP * 0.1
	w.player.velocity = Vector3.ZERO
	await until(func(): return w.get_node("WorldStreamer").loaded.has(WorldLayout.cell_of(w.player.global_position)), 10.0)
	await frames(30)

func _kill(crew: Array) -> void:
	for man in crew:
		if is_instance_valid(man) and not man.is_dead():
			man.health.apply_damage(_hit(man))

func _hit(man: Node3D) -> DamageInfo:
	var info := DamageInfo.new()
	info.amount = 900.0
	info.source = w.player
	info.position = man.global_position + Vector3.UP
	return info

func _shop() -> void:
	var j := job("rosa_01")
	await _walk_to(j.start)
	check(jobs.nearby_hint().get("text", "").contains("Rosa"), "Rosa asks for help at her door")
	check(jobs.try_interact(w.player) and jobs.active.get("id") == "rosa_01", "the job starts with a press")
	var rosa = jobs._rosa
	w.player.health.max_health = 90000.0
	w.player.health.reset()
	var cash := w.cash
	for n in 3:
		check(await until(func(): return jobs.stage == "fight", 40.0) and rosa.alive() == [2, 3, 3][n], "crew %d arrives by van: %d men (van %d m from the door)" % [n + 1, rosa.alive(), rosa._van.global_position.distance_to(WorldLayout.v3(j.shop))])
		if n == 0:
			await frames(120)
			check(rosa.shop < 100.0 and rosa.shop > 80.0, "the shop suffers while they stand there (%.0f %%)" % rosa.shop)
		_kill(rosa._crew)
		await frames(6)
	check(not jobs.is_active() and w.completed_jobs.has("rosa_01") and w.cash == cash + 900, "the shop stands: $900")
	# a crew nobody stops wrecks it
	jobs.active = j.duplicate()
	var alone = SideJobManager.ROSA_JOB.new()
	jobs._rosa = alone
	alone.begin(jobs)
	alone.shop = 3.0
	alone._pause = 0.0
	check(await until(func(): return not jobs.is_active(), 40.0), "a crew nobody stops takes the shop apart")

func _tail() -> void:
	var j := job("rosa_02")
	jobs.cooldown.clear()
	jobs._refresh_offers()
	await _walk_to(j.start)
	check(jobs.try_interact(w.player) and jobs.active.get("id") == "rosa_02", "part two follows part one")
	var probe := RoadDriver.new()
	probe.setup(null, null, j.nodes)
	# too close
	var car := await _seat(Transform3D(probe.transform_at(0).basis, WorldLayout.v3(j.van_at) + Vector3(0, 0.3, -9)))
	check(await until(func(): return jobs.stage == "follow", 5.0), "in a car near the van the pursuit begins")
	var me := RoadDriver.new()
	me.setup(car, w.get_node("WorldStreamer"), j.nodes)
	var rosa = jobs._rosa
	for i in int(25 * HZ):
		if not jobs.is_active():
			break
		me.cruise = 30.0 if car.global_position.distance_to(rosa._van.global_position) > 10.0 else 9.0
		me.tick(1.0 / HZ)
		await physics_frame
	check(not jobs.is_active() and rosa.suspicion >= 1.0, "hanging on his bumper gives him away (suspicion %.2f)" % rosa.suspicion)
	# with distance
	jobs.cooldown.clear()
	jobs._refresh_offers()
	await _walk_to(j.start)
	if not check(jobs.try_interact(w.player), "second try"):
		return
	rosa = jobs._rosa
	car = await _seat(Transform3D(probe.transform_at(0).basis, WorldLayout.v3(j.van_at) + Vector3(0, 0.3, -24)))
	me = RoadDriver.new()
	me.setup(car, w.get_node("WorldStreamer"), j.nodes)
	for i in int(170 * HZ):
		if not jobs.is_active() or jobs.stage == "drop":
			break
		me.cruise = clampf((car.global_position.distance_to(rosa._van.global_position) - 30.0) * 0.6, 0.0, 22.0)
		me.tick(1.0 / HZ)
		await physics_frame
	if not check(jobs.stage == "drop" and rosa.alive() == 3, "with distance he leads the way to the drop (%s, van resets %d, suspicion %.2f)" % [jobs.stage, rosa._drive.resets, rosa.suspicion]):
		return
	_kill(rosa._crew)
	await until(func(): return jobs.stage == "bag", 2.0)
	await _walk_to([rosa._bag.global_position.x + 1.0, 0.1, rosa._bag.global_position.z])
	var cash := w.cash
	check(jobs.try_interact(w.player) and w.completed_jobs.has("rosa_02") and w.cash == cash + 1000, "the ledger is his: $1000")

func _ledger() -> void:
	var j := job("rosa_03")
	jobs.cooldown.clear()
	jobs._refresh_offers()
	await _walk_to(j.start)
	var it := w.get_node("Interiors") as InteriorSystem
	var food := {"type": it.config.types["SM_LA_Bldg_LiquorStore"], "id": "x"}
	check(it._price(food) == 12, "food costs $12 before the choice")
	check(jobs.try_interact(w.player) and jobs.stage == "choose", "the choice is open")
	var cash := w.cash
	check(jobs.try_interact(w.player) and not jobs.is_active(), "burned with Rosa")
	check(w.completed_jobs.has("rosa_gift") and w.completed_jobs.has("rosa_03") and not w.completed_jobs.has("rosa_sold") and w.cash == cash, "no money, but a friend")
	check(it._price(food) == 0, "every Vega shop feeds him for free")
	var saved: Array = SaveGame.read(SLOT).jobs
	check("rosa_gift" in saved and "rosa_03" in saved, "the choice is saved")
	# the other way
	var left := w.completed_jobs
	left.remove_at(left.find("rosa_gift"))
	left.remove_at(left.find("rosa_03"))
	w.completed_jobs = left
	jobs.cooldown.clear()
	jobs._refresh_offers()
	jobs.start(jobs.jobs.filter(func(x): return x.id == "rosa_03")[0])
	await _walk_to(j.marco)
	cash = w.cash
	check(jobs.try_interact(w.player) and w.cash == cash + 3000 and w.completed_jobs.has("rosa_sold") and not w.completed_jobs.has("rosa_gift"), "Marco pays $3000")
	check(it._price(food) == 24, "and every Vega shop charges him double")
