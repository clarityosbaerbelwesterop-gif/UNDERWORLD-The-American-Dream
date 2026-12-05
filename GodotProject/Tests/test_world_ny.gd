extends SceneTree
## T-OW-04 - chapter 2 opening: fictional Brooklyn on the shared grid (NY kit, overcast look),
## the taxi shift side job (canon: Jason drives a cab) and M06 "New York".
## Negative control (manual): UW_JOBS_SABOTAGE=1 -> the taxi shift never starts -> FAIL.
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
	# --- M06 ------------------------------------------------------------------------------------
	var story := w.get_node("Story") as StoryMissions
	check(String(story.next_mission().get("id", "")) == "M06_NewYork" and story.marker != null, "chapter 2 opens with M06 New York")
	_put(w, story.marker.global_position)
	await _wait_until(func(): return story.is_active() and story.manager != null and story.manager.state == MissionManager.State.RUNNING, 4.0)
	_put(w, Vector3(-77.0, 0.0, 18.0))
	await _wait_until(func(): return story.manager != null and story.manager.objective_text().begins_with("Find work"), 12.0)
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
	check(jobs.is_active() and jobs.stage == "get_in", "the shift starts: get in your cab")
	var cab: Vehicle = jobs.active.get("_car")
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
	w.queue_free()
	await seconds(0.5)
	WorldLayout.set_city("LA")
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)
