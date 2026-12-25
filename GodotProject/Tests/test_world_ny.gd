extends SceneTree
## T-OW-04 - chapter 2 opening: fictional Brooklyn on the shared grid (NY kit, overcast look),
## the taxi shift side job (canon: Jason drives a cab) and M06 "New York".
## Negative control (manual): UW_JOBS_SABOTAGE=1 -> the taxi shift never starts -> FAIL.
## Street life (T-BUILD-02, 2026-12-14): UW_TRAFFIC_SABOTAGE=spawn or UW_PEDS_SABOTAGE=1 -> FAIL.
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
	for i in int(max_s * HZ):
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _initialize() -> void:
	_run()

func _put(w: WorldRoot, p: Vector3) -> void:
	if w.player.vehicle != null:
		var car := w.player.vehicle as Vehicle
		car.global_transform = Transform3D(car.global_basis, p + Vector3(0, 0.6, 0))
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
	else:
		w.player.global_position = p + Vector3(0, 0.3, 0)
		w.player.velocity = Vector3.ZERO

func _kill_group(w: WorldRoot, g: StringName) -> int:
	var n := 0
	for f in get_nodes_in_group(g):
		var hp := f.get_node_or_null("Health") as DamageReceiver
		if hp != null and not hp.is_dead:
			var info := DamageInfo.new()
			info.amount = 999.0
			info.base_damage = 999.0
			info.source = w.player
			hp.apply_damage(info)
			n += 1
	return n

func _start(w: WorldRoot, story: StoryMissions, id: String) -> bool:
	await _wait_until(func(): return String(story.next_mission().get("id", "")) == id and story.marker != null, 8.0)
	if story.marker == null:
		return false
	_put(w, story.marker.global_position)
	return await _wait_until(func(): return story.is_active() and story.manager != null and story.manager.state == MissionManager.State.RUNNING, 4.0)

func _obj(story: StoryMissions) -> String:
	return story.manager.objective_text() if story.manager != null else ""

## Puts the car on the nearest N-S road lane next to the player (never inside a block).
func _car_beside(w: WorldRoot, car: Vehicle) -> void:
	var p := w.player.global_position
	var rx := WorldLayout.ORIGIN + roundf((p.x - WorldLayout.ORIGIN) / WorldLayout.PITCH) * WorldLayout.PITCH
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(rx + (3.6 if p.x > rx else -3.6), 0.6, p.z))   # kerb side: exit socket within reach
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO

func _exit_car(w: WorldRoot) -> void:
	var v := w.player.vehicle as Vehicle
	if v == null:
		return
	# park in the middle of an open intersection: a blocked exit socket refuses the exit
	v.global_transform = Transform3D(Basis.IDENTITY, WorldLayout.node_pos(4, 4) + Vector3(0, 0.6, 0))
	v.linear_velocity = Vector3.ZERO
	v.angular_velocity = Vector3.ZERO
	await seconds(1.5)
	v.request_exit()
	var out := await _wait_until(func(): return w.player.vehicle == null, 6.0)
	check(out, "Jason gets out of the car")
	await seconds(0.6)

func _story_run(w: WorldRoot, story: StoryMissions, cab: Vehicle) -> void:
	# M07
	await _exit_car(w)
	check(await _start(w, story, "M07_Brooklyn"), "M07 Brooklyn starts on the Flatbush corner")
	_put(w, Vector3(-76.0, 0.0, -73.5))
	await _wait_until(func(): return _obj(story).begins_with("Hit the stash"), 14.0)
	check(_obj(story).begins_with("Hit the stash"), "Dre points at the rival stash: '%s'" % _obj(story))
	var guards := get_nodes_in_group(&"stash")
	check(guards.size() == 3 and guards.all(func(g): return (g as Node3D).visible and (not (g is MissionEnemy) or (g as MissionEnemy).active)),
		"three awake stash guards (%d)" % guards.size())
	_kill_group(w, &"stash")
	await _wait_until(func(): return _obj(story).begins_with("Grab the product"), 5.0)
	var brick := story.set_root.get_node("Pickup_Brick") as CarriedItem
	_put(w, brick.global_position + Vector3(0, 0, -1.0))
	await seconds(0.8)
	w.player.try_interact()
	await _wait_until(func(): return brick.is_carried(), 3.0)
	cab.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), w.player.global_position + Vector3(0, 0.6, -3.5))
	cab.linear_velocity = Vector3.ZERO
	await seconds(1.0)
	cab.enter(w.player)
	await _wait_until(func(): return brick.is_loaded(), 6.0)
	_put(w, Vector3(245.0, 0.0, 20.0))
	await seconds(3.0)
	var ok := await _wait_until(func(): return w.story_done.has("M07_Brooklyn"), 16.0)
	check(ok, "M07 passed: stash hit and sold (cash %d)" % w.cash)
	# M08
	await seconds(5.0)
	await _exit_car(w)
	check(await _start(w, story, "M08_Production"), "M08 Production starts at the room")
	var sup := story.set_root.get_node("Pickup_Supplies") as CarriedItem
	_put(w, sup.global_position + Vector3(0, 0, -1.0))
	await seconds(0.8)
	w.player.try_interact()
	await _wait_until(func(): return sup.is_carried(), 3.0)
	check(sup.is_carried(), "Jason carries the supplies (obj '%s', in car %s)" % [_obj(story), str(w.player.vehicle)])
	_car_beside(w, cab)
	await seconds(1.0)
	cab.enter(w.player)
	await _wait_until(func(): return sup.is_loaded(), 6.0)
	check(sup.is_loaded(), "the supplies ride in the cab")
	_put(w, Vector3(-293.0, 0.0, 170.0))
	ok = await _wait_until(func(): return w.story_done.has("M08_Production"), 18.0)
	check(ok, "M08 passed: the Kings cook for Jason, 80/20")
	# M09
	await seconds(5.0)
	await _exit_car(w)
	check(await _start(w, story, "M09_BankJob"), "M09 The Bank Job starts on Fulton")
	_put(w, Vector3(197.0, 0.0, -90.5))
	await _wait_until(func(): return _obj(story).begins_with("Grab the cash"), 14.0)
	var cash := story.set_root.get_node("Pickup_Cash") as CarriedItem
	_put(w, cash.global_position + Vector3(0, 0, -1.0))
	await seconds(0.8)
	w.player.try_interact()
	await _wait_until(func(): return _obj(story).begins_with("Police"), 4.0)
	var cops := get_nodes_in_group(&"heist_cops")
	check(cops.size() == 5, "five officers respond (%d)" % cops.size())
	var crew_b := story.set_root.get_node_or_null("Crew_B")
	var crew_c := story.set_root.get_node_or_null("Crew_C")
	var crew_a := story.set_root.get_node_or_null("Crew_A")
	check(crew_b != null and (crew_b.get_node("Health") as DamageReceiver).is_dead and (crew_c.get_node("Health") as DamageReceiver).is_dead
		and not (crew_a.get_node("Health") as DamageReceiver).is_dead, "two of the crew die, one survives (canon)")
	_kill_group(w, &"heist_cops")
	await _wait_until(func(): return _obj(story).begins_with("Get to the getaway"), 6.0)
	var gc := story.set_root.get_node("Car_Getaway") as Vehicle
	_put(w, gc.global_position + Vector3(0, 0, 2.6))
	await seconds(0.6)
	gc.enter(w.player)
	var wanted := w.get_node("Wanted") as WantedSystem
	await _wait_until(func(): return wanted.stars >= 4, 6.0)
	check(wanted.stars == 4, "Jason is a wanted man: %d stars" % wanted.stars)
	_put(w, WorldLayout.node_pos(0, 0) + Vector3(12, 0, 12))
	ok = await _wait_until(func(): return w.story_done.has("M09_BankJob"), wanted.evade_time() + 45.0)
	check(ok, "M09 passed: escaped with the money (cash %d)" % w.cash)

func _run() -> void:
	print("[GPTEST] == Brooklyn + taxi + M06 (T-OW-04)")
	var w := (load("res://Scenes/World/NY_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await seconds(3.0)
	(w.player.get_node("Health") as DamageReceiver).invulnerable = true
	check(WorldLayout.city == "NY" and w.city == "NY", "the world root switches the layout to New York")
	var zones := {}
	var kits := {}
	for b in WorldLayout.data().get("buildings", []):
		zones[b["zone"]] = true
		kits[b["kit"]] = int(kits.get(b["kit"], 0)) + 1
	check(zones.has("park_slope") and zones.has("flatbush") and zones.has("bk_downtown") and zones.has("waterfront"),
		"four Brooklyn districts: %s" % str(zones.keys()))
	check(int(kits.get("SM_NY_Bldg_Brownstone", 0)) > 100 and int(kits.get("SM_NY_Bldg_Tenement", 0)) > 50,
		"brownstone rows (%d) and tenements (%d)" % [int(kits.get("SM_NY_Bldg_Brownstone", 0)), int(kits.get("SM_NY_Bldg_Tenement", 0))])
	var st := w.get_node("WorldStreamer") as WorldStreamer
	check(st.loaded.size() >= 9 and w.player.is_on_floor(), "Brooklyn streams in around the room (%d cells)" % st.loaded.size())
	var env_ok := false
	for we in w.find_children("*", "WorldEnvironment", true, false):
		env_ok = env_ok or String((we as Node).get("preset")) == "ny_overcast"
	check(env_ok, "New York look: ny_overcast preset (cool steel grade)")
	# T-BUILD-02: a GPU-report capture showed empty Brooklyn streets; the capture had come < 1 s after a
	# teleport. The game runs the same ambient traffic and pedestrians as LA - proven here.
	var tr := w.get_node("Traffic") as TrafficSystem
	var pd := w.get_node("Pedestrians") as PedestrianSystem
	var cars_near := func() -> int:
		return tr.active_cars().filter(func(c): return (c as Node3D).global_position.distance_to(w.focus_position()) < tr.despawn_distance).size()
	await _wait_until(func(): return cars_near.call() >= 8 and pd.alive().size() >= 12, 12.0)
	check(cars_near.call() >= 8 and pd.alive().size() >= 12,
		"Brooklyn streets are alive: %d cars and %d pedestrians around Jason" % [cars_near.call(), pd.alive().size()])
	# --- M06 ------------------------------------------------------------------------------------
	var story := w.get_node("Story") as StoryMissions
	check(String(story.next_mission().get("id", "")) == "M06_NewYork" and story.marker != null, "chapter 2 opens with M06 New York")
	_put(w, story.marker.global_position)
	await _wait_until(func(): return story.is_active() and story.manager != null and story.manager.state == MissionManager.State.RUNNING, 4.0)
	await _wait_until(func(): return w.get_node_or_null("MissionCard") != null, 2.0)
	var card := w.get_node_or_null("MissionCard")
	var words := card.find_children("*", "Label", true, false).map(func(l): return (l as Label).text) if card != null else []
	check(words.has("NEW YORK") and not words.has("LOS ANGELES"), "the card of the mission names the right city %s" % [words])
	_put(w, Vector3(-77.0, 0.0, 18.0))
	# T-AUD-04: with voices the three lines of the room take 14.3 s, 10.5 s in the data
	await _wait_until(func(): return story.manager != null and story.manager.objective_text().begins_with("Find work"), 18.0)
	check(story.manager != null and story.manager.objective_text().begins_with("Find work"), "room paid, next: find work at the cab garage")
	_put(w, Vector3(76.0, 0.0, 188.0))
	var ok := await _wait_until(func(): return w.story_done.has("M06_NewYork"), 8.0)
	check(ok, "M06 passed at Ozzie's garage")
	await seconds(5.0)
	# --- taxi shift -------------------------------------------------------------------------------
	var jobs := w.get_node("SideJobs") as SideJobManager
	var tj: Dictionary = {}
	for j in jobs.jobs:
		if String(j["type"]) == "taxi":
			tj = j
	check(not tj.is_empty(), "a taxi shift is offered")
	_put(w, WorldLayout.v3(tj["start"]))
	await _wait_until(func(): return jobs.is_active(), 4.0)
	check(not jobs.is_active(), "he still stands where M06 ended: no shift by itself (T-MIS-11)")
	w.player.try_interact()
	await _wait_until(func(): return jobs.is_active(), 4.0)
	check(jobs.is_active() and jobs.stage == "get_in", "the shift starts: get in your cab")
	var cab: Vehicle = jobs.active.get("_car")
	check(is_instance_valid(cab), "taxi shift supplies a drivable cab")
	if not is_instance_valid(cab):
		w.queue_free()
		await process_frame
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)
		return
	_put(w, cab.global_position + Vector3(2.6, 0, 0))
	await seconds(0.6)
	check(cab.enter(w.player), "Jason takes the yellow cab")
	var cash0 := w.cash
	for k in int(tj["fares"]):
		await _wait_until(func(): return jobs.stage == "pickup" and jobs.fare != null, 4.0)
		var f: NPCController = jobs.fare
		check(f != null, "fare %d waits on a sidewalk" % (k + 1))
		if f == null:
			break
		_put(w, f.global_position + Vector3(0, 0, 0) + (Vector3(-3.0, 0, 0)))
		await _wait_until(func(): return jobs.stage == "drive", 4.0)
		check(jobs.stage == "drive", "fare %d gets in" % (k + 1))
		_put(w, jobs.fare_dest)
		await _wait_until(func(): return jobs.fares_done == k + 1, 4.0)
		check(jobs.fares_done == k + 1, "fare %d delivered, paid (cash %d)" % [k + 1, w.cash])
	await _wait_until(func(): return not jobs.is_active(), 3.0)
	check(w.completed_jobs.has(String(tj["id"])) and w.cash >= cash0 + int(tj["fares"]) * int(tj["fare_reward"]),
		"the shift is complete: $%d earned" % (w.cash - cash0))
	# --- M07 Brooklyn, M08 Production, M09 The Bank Job ----------------------------------------------
	var cab2 := cab
	await _story_run(w, story, cab2)
	w.queue_free()
	await seconds(0.5)
	WorldLayout.set_city("LA")
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)
