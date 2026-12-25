extends "res://Tests/test_mission_checkpoints.gd"
## T-MIS-11 - side jobs and the story do not get in each other's way.
##   1  M06 ends at the cab garage, on the marker of the taxi shift: standing still or walking on starts no job, M07 is
##      on the street and on the map; the interact press or leaving and coming back starts the shift
##   2  while a job runs the next station stays visible and can be started: its marker and an interact press
##   3  table: every job that starts by itself, in both cities: a mission that ends beside it does not start it
##   4  table: every station of both cities is on offer while a job runs, and walking through it costs him no job
## Negative controls (debug builds): UW_JOBS_SABOTAGE = self_start | blocks_story | 1
const TAXI := "SJ_Taxi_01"
var jobs: SideJobManager
var hud: WorldHUD

func gate_part() -> String:
	return "jobs"

func _run() -> void:
	print("[GPTEST] == the end of M06 at the cab garage")
	await _after_m06()
	print("[GPTEST] == every station and every job of both cities")
	for city: String in ["LA", "NY"]:
		await _tables(city)
	await close()
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)

func _enter(city: String, done: Array) -> void:
	await begin(city, done)
	jobs = w.get_node("SideJobs")
	hud = w.get_node("WorldHUD")
	(w.get_node("Traffic") as TrafficSystem).max_cars = 0          # nobody runs him over while he stands there
	(w.get_node("Pedestrians") as PedestrianSystem).max_peds = 0

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## On foot with the stick, the way he walks in play.
func _walk_to(goal: Vector3, near := 0.4) -> bool:
	var there := false
	for i in 15 * PACE:
		var to := (goal - w.player.global_position).slide(Vector3.UP)
		there = to.length() <= near
		if there:
			break
		var stick := w.player.camera_rig.get_planar_basis().inverse() * to.normalized()
		Input.action_press("move_right" if stick.x > 0.0 else "move_left", absf(stick.x))
		Input.action_press("move_back" if stick.z > 0.0 else "move_forward", absf(stick.z))
		await physics_frame
		for a: String in ["move_left", "move_right", "move_back", "move_forward"]:
			Input.action_release(a)
	if not there:
		print("[GPTEST] he got to %s, hands free: %s, step %s" % [w.player.global_position, w.player.input_enabled, st.manager.current_index if st.manager != null else -1])
	return there

## After a jump across the city: the street under him is loaded before anything is measured.
func _ground_there() -> void:
	await frames(20)
	await until(func(): return (w.get_node("WorldStreamer") as WorldStreamer).settled(), 30.0)

func _drop(wait := 0.05) -> void:
	if jobs.is_active():
		jobs._end(jobs.active, wait)

func _use() -> void:
	await preload("res://Tests/tools/side_job_pad.gd").tap_y(self)
	await frames(6)

func _on_map(kind: String, at: Vector3) -> bool:
	var city_map := w.get_node("CityMap") as CityMap
	city_map.read_signs()
	return city_map.signs.any(func(s): return s.kind == kind and _flat(s.at, at) < 0.5)

func _story_open(id: String) -> bool:
	return is_instance_valid(st.marker) and st.next_mission().id == id and _flat(st.marker.global_position, WorldLayout.v3(st.next_mission().start)) < 0.1 and st.marker.is_visible_in_tree() \
		and _on_map("story", st.marker.global_position)

func _to_garage(stop_at: float) -> Vector3:
	await _enter("NY", ["M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid", "M05_Wings"])
	place(st.marker.global_position)
	await until(func(): return st.manager != null and st.manager.state == STATE.RUNNING, 5.0)
	st.end_shots()
	await until(func(): return w.player.input_enabled, 20.0)
	st.manager.debug_set_objective(2)                 # the talk before it is played in test_ny_m06_restart
	var spot := (jobs.markers[TAXI] as Node3D).global_position
	place(spot + Vector3(0.0, 0.0, -12.0))
	await _ground_there()
	place(spot + Vector3(0.0, 0.0, -12.0))
	await frames(30)
	await until(func(): return w.player.input_enabled, 20.0)
	await _walk_to(spot, stop_at)
	return spot

func _after_m06() -> void:
	# he stops where the mission ends
	var spot := await _to_garage(4.6)
	check(w.story_done.has("M06_NewYork") and not st.is_active(), "M06 ends when he reaches the garage (%.1f m from the job marker)" % _flat(w.player.global_position, spot))
	await until(func(): return jobs.is_active(), 8.0)
	check(not jobs.is_active(), "he stands still for 8 s: no job starts (%s)" % jobs.active.get("id", "none"))
	check(_story_open("M07_Brooklyn"), "the marker of M07 is on the street and on the map")
	# he walks on into the ring
	spot = await _to_garage(0.4)
	check(_flat(w.player.global_position, spot) < 1.0, "he walks on into the ring of the garage")
	await until(func(): return jobs.is_active(), 8.0)
	check(not jobs.is_active(), "walking on into the ring starts no job (%s)" % jobs.active.get("id", "none"))
	var hint := jobs.nearby_hint()
	check(String(hint.get("text", "")).contains("Night Shift"), "the shift is offered with a press ('%s')" % String(hint.get("text", "")).replace("\n", " / "))
	await frames(4)
	check(hud.interaction_label.text.contains(jobs.interact_hint()), "the prompt on the screen names the key ('%s')" % hud.interaction_label.text.replace("\n", " / "))
	if jobs.is_active():
		_drop()
	# he leaves and comes back
	await _walk_to(spot + Vector3(0.0, 0.0, -12.0))
	check(not jobs.is_active() and jobs.nearby_hint().is_empty(), "he left: no prompt, no job")
	await _walk_to(spot)
	check(await until(func(): return jobs.active.get("id") == TAXI, 2.0), "he comes back: the shift starts, as at every other time")
	# a finished or dropped shift does not start the next one under his feet
	_drop(1.0)
	await until(func(): return jobs.is_active(), 4.0)
	check(not jobs.is_active(), "the shift is over and on offer again where he stands: it waits for him")
	await _use()
	check(jobs.active.get("id") == TAXI and jobs.stage == "get_in", "the interact press starts the shift (%s)" % jobs.stage)
	# the shift runs: M07 stays open
	check(_story_open("M07_Brooklyn"), "during the shift the marker of M07 is on the street and on the map")
	place(st.marker.global_position)
	await until(func(): return st.is_active(), 1.5)
	check(jobs.is_active() and not st.is_active(), "walking through the marker of M07 does not throw the shift away")
	check(String(jobs.nearby_hint().get("text", "")).contains(String(st.next_mission().title)), "the prompt offers M07 ('%s')" % String(jobs.nearby_hint().get("text", "")).replace("\n", " / "))
	var cab := jobs.active.get("_car") as Vehicle      # the same in his cab: he is told to get out
	_put_car(cab, st.marker.global_position + Vector3(-2.6, 0.0, 0.0))
	await frames(5)
	place(cab.global_position + Vector3(2.6, 0.0, 0.0))
	check(cab.enter(w.player), "he gets into the cab beside the marker")
	await until(func(): return cab.state == Vehicle.State.DRIVING, 5.0)
	await frames(10)
	check(w.player.vehicle == cab and jobs.active.get("id") == TAXI and not st.is_active() and jobs.nearby_hint().get("text", "").contains(UWSettings.text("story_get_out")) \
			and not hud.interaction_label.text.contains(jobs.interact_hint()), "driving up in the cab keeps the shift; he is told to get out ('%s')" % hud.interaction_label.text.replace("\n", " / "))
	cab.eject_driver()
	place(st.marker.global_position)
	await frames(10)
	await _use()
	check(await until(func(): return st.current.get("id") == "M07_Brooklyn" and st.manager != null and st.manager.state == STATE.RUNNING, 5.0)
			and not jobs.is_active(), "the press starts M07 and ends the shift (story: '%s', job: '%s')" % [st.current.get("id", ""), jobs.active.get("id", "")])
	await frames(5)
	check(get_nodes_in_group(&"taxi_cab").is_empty() and hud.target_blip() == st.manager.guide_target().global_position, "the cab of the shift is gone, the objective is M07's")

func _tables(city: String) -> void:
	await _enter(city, [])
	st.set_physics_process(false)                     # the table sets its states itself
	# 3 every job that starts by itself
	w.story_done = PackedStringArray(st.missions.map(func(m): return m.id))
	jobs._refresh_offers()
	var ends: Array = []
	for m: Dictionary in st.missions:
		for e: Dictionary in m.get("set", []):
			if e.type == "area":
				ends.append([m.id, e.name, WorldLayout.v3(e.pos), float(e.get("radius", 4))])
	for j: Dictionary in jobs.jobs:
		if j.get("manual", false):
			continue
		var at := WorldLayout.v3(j.start)
		var near := ends.filter(func(e): return _flat(e[2], at) < e[3] + 4.5).map(func(e): return "%s %s" % [e[0], e[1]])
		var started := []
		var watch := func(x: Dictionary) -> void: started.append(x.id)
		jobs.job_started.connect(watch)
		var car := await _on_race_grid(j, at) if j.type == "race" else null
		if car == null:
			place(at + Vector3(4.0, 0.0, 0.0))
		st.current = {"id": "table"}
		await _ground_there()
		if car == null:
			place(at + Vector3(4.0, 0.0, 0.0))
		await frames(10)
		if car == null:
			place(at)
		await frames(10)
		st.current = {}                                # the mission ends here
		await frames(90)
		var alone := started.duplicate()
		if jobs.is_active():
			_drop()
		if car != null:
			_put_car(car, at + Vector3(14.0, 0.0, 0.0))
		else:
			place(at + Vector3(14.0, 0.0, 0.0))
		await frames(20)
		started.clear()
		if car != null:
			_put_car(car, at)
		else:
			place(at)
		var back := await until(func(): return jobs.active.get("id") == j.id, 3.0)
		check(alone.is_empty() and back, "%s %s: silent when a mission ends on it, starts when he comes back (alone: %s, back: %s; story places on it: %s)" % [city, j.id, alone, back, near])
		if jobs.is_active():
			_drop(500.0)               # not again under his feet
		if car != null:
			car.eject_driver()
			car.queue_free()
		jobs.job_started.disconnect(watch)
		w.completed_jobs.append(j.id)                  # one race opens the next
		jobs._refresh_offers()
		await frames(5)
	# 4 every station
	st.set_physics_process(true)
	var job: Dictionary = jobs.jobs.filter(func(j): return j.type == "courier").front()
	var last := {}
	for i in st.missions.size():
		var m: Dictionary = st.missions[i]
		w.story_done = PackedStringArray(st.missions.slice(0, i).map(func(x): return x.id))
		jobs.cooldown.clear()
		if city == "NY":
			w.story_done.append("M05_Wings")
		place(WorldLayout.v3(m.start) + Vector3(0.0, 0.0, 30.0))
		await frames(3)
		if not jobs.is_active():
			jobs.start(job)
		st._refresh_marker()
		place(WorldLayout.v3(m.start))
		await frames(12)
		var hint := jobs.nearby_hint()
		var kept_job: bool = jobs.active.get("id") == job.id
		check(kept_job and not st.is_active() and _story_open(m.id) and String(hint.get("text", "")).contains(String(m.title))
				and _flat(hint.get("at", Vector3.INF), WorldLayout.v3(m.start)) < 0.5,
				"%s %s: open during a job, one press away (job kept: %s, prompt '%s')" % [city, m.id, kept_job, String(hint.get("text", "")).replace("\n", " / ")])
		last = m
	if city == "LA":
		return
	await _use()
	check(st.current.get("id") == last.id and not jobs.is_active(), "%s: the press starts %s" % [city, last.id])

func _put_car(car: Vehicle, at: Vector3) -> void:
	car.global_transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.25)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO

func _on_race_grid(_j: Dictionary, at: Vector3) -> Vehicle:
	place(at + Vector3(14.0, 0.0, 0.0))
	await frames(30)
	var car := (w.get_node("WorldStreamer") as WorldStreamer).make_car("VH_Sedan_01", Transform3D(Basis.IDENTITY, at + Vector3(14.0, 0.25, 0.0)))
	w.vehicles_root.add_child(car)
	await frames(3)
	car.enter(w.player)
	await until(func(): return car.state == Vehicle.State.DRIVING, 5.0)
	_put_car(car, at)
	return car
