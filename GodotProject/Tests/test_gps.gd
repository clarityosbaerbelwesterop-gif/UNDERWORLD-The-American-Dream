extends SceneTree
## T-UI-05. UW_GPS_SABOTAGE=shortcut (debug) removes actual turns, cutting across blocks.
## Exercise both world scenes. Move the player/car to triggers; this is not a driving autopilot.

const M := WorldHUD.Minimap
var failures := 0
var frames := 0

func check(ok: bool, message: String) -> void:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", message)
	if not ok:
		failures += 1

func _process(_delta: float) -> bool:
	frames += 1
	if frames > 3600:
		check(false, "GPS watchdog")
		quit(1)
	return false

func _initialize() -> void:
	await process_frame
	UWSettings.values = UWSettings.DEFAULTS.duplicate(true)
	_geometry()
	for city in ["LA", "NY"]:
		var w := (load("res://Scenes/World/%s_World.tscn" % city) as PackedScene).instantiate() as WorldRoot
		w.save_slot = ""
		root.add_child(w)
		await _redraw()
		var hud := w.get_node("WorldHUD") as WorldHUD
		var mm := hud.map as M
		check(w.city == city and mm.clip_contents and mm.gps.revisions == 0 and hud.target_blip() == null,
			"%s: offered jobs and the next story marker do not start a route" % city)
		if city == "LA":
			await _la(w, hud, mm)
		else:
			await _brooklyn(w, hud, mm)
		w.queue_free()
		await _redraw()
	WorldLayout.set_city("LA")
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)

func _redraw() -> void:
	await process_frame
	await process_frame

func _until(condition: Callable, limit := 240) -> bool:
	for i in limit:
		if condition.call():
			return true
		await physics_frame
	return condition.call()

func _on_grid(points: PackedVector2Array) -> bool:
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var legal := false
		for j in WorldLayout.ROADS:
			var r := WorldLayout.road_coord(j)
			if (a.x == r and b.x == r) or (a.y == r and b.y == r):
				legal = true
		if a == b or not legal:
			return false
	return points.size() >= 2 and points.size() <= 4

func _geometry() -> void:
	var gps := GPSRoute.new()
	gps.update(Vector2(5, 20), Vector2(7, 64))
	check(gps.road == PackedVector2Array([Vector2(0, 20), Vector2(0, 64)]), "same block: no detour to an intersection")
	gps.update(Vector2(-82, 15), Vector2(171, 29))
	check(gps.road == PackedVector2Array([Vector2(-84, 15), Vector2(-84, 0), Vector2(168, 0), Vector2(168, 29)]),
		"parallel streets: use the nearer cross street even if it is behind the player")
	gps.update(Vector2(30, 2), Vector2(-167, -202))
	check(gps.road == PackedVector2Array([Vector2(30, 0), Vector2(-168, 0), Vector2(-168, -202)]),
		"perpendicular roads meet at their common intersection")
	var legal := true
	for i in WorldLayout.ROADS:
		for j in WorldLayout.ROADS:
			var a := Vector2(WorldLayout.road_coord(i), -220)
			var b := Vector2(WorldLayout.road_coord(j), 188)
			for axis in 2:
				gps.update(a, b)
				legal = legal and _on_grid(gps.road) and gps.road[0] == a and gps.road[-1] == b
				a = Vector2(a.y, a.x)
				b = Vector2(b.y, b.x)
	check(legal, "all pairs of parallel streets in both directions: no solid leg through a block")
	gps.update(Vector2(-79, -120), Vector2(-578, -100))
	check(_on_grid(gps.road) and gps.road[-1] == Vector2(-336, -100), "M10: stop the road line at the western edge")
	gps.update(Vector2(-500, -100), Vector2(-578, -100))
	check(gps.road.is_empty(), "on the farm approach there is no detour back into Brooklyn")
	var goal := Vector2(260, 232)
	gps.update(Vector2.ZERO, goal)
	var rev := gps.revisions
	for i in 120:
		gps.update(Vector2(i * 0.04, 0), goal + Vector2(0.2, 0))
	check(gps.revisions == rev, "120 sub-threshold moves and vehicle jitter reuse one route")
	gps.update(Vector2(50, -86), goal)
	check(gps.revisions == rev + 1 and gps.road[0] == Vector2(50, -84), "leaving the route replans from the new street")
	WorldLayout.set_city("NY")
	gps.update(Vector2(50, -86), goal)
	check(gps.revisions == rev + 2, "same coordinates in a different city invalidate the route")
	WorldLayout.set_city("LA")
	var s := Vector2(230, 230)
	var c := s * 0.5
	check(M.target_pin(c, s) == c and M.target_pin(c + Vector2(10, 24), s) == c + Vector2(10, 24), "near targets stay in place")
	var rim := true
	for i in 32:
		var dir := Vector2.RIGHT.rotated(TAU * i / 32.0)
		var offset := M.target_pin(c + dir * 600, s) - c
		rim = rim and offset.normalized().distance_to(dir) < 0.001 and absf(maxf(absf(offset.x), absf(offset.y)) - 104.0) < 0.01
	check(rim, "32 far bearings: arrow stays on the rim with space for the tip")

func _matches(hud: WorldHUD, mm: M, p: Vector3) -> bool:
	return hud.target_blip() == p and _on_grid(mm.gps.road) and mm.gps.road[-1] == GPSRoute.snap(Vector2(p.x, p.z)) \
		and mm.road_pixels.size() == mm.gps.road.size()

func _empty(hud: WorldHUD, mm: M) -> bool:
	return hud.target_blip() == null and mm.road_pixels.is_empty() and mm.gps.road.is_empty()

func _la(w: WorldRoot, hud: WorldHUD, mm: M) -> void:
	var jobs := w.get_node("SideJobs") as SideJobManager
	var job: Dictionary = jobs.jobs.filter(func(j): return j.id == "SJ_Courier_01").front()
	jobs.start(job)
	await _redraw()
	check(_matches(hud, mm, WorldLayout.v3(job.pickup)), "LA: live courier route to pickup")
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.look_at_from_position(Vector3(0, 3, 0), Vector3(10, 3, 0))
	cam.make_current()
	var rev := mm.gps.revisions
	for rotate in [true, false]:
		UWSettings.values.minimap_rotate = rotate
		await _redraw()
		var c := mm.size * 0.5
		var pos := w.focus_position()
		var delta := Vector2(-pos.x, 22.0 - pos.z)
		var expected := c + (Vector2(delta.y, -delta.x) if rotate else delta) * c.x / mm.range_m
		check(not mm.road_pixels.is_empty() and mm.road_pixels[-1].distance_to(expected) < 0.1 and mm.gps.revisions == rev,
			"camera east, rotate=%s: route follows the blip projection without replanning" % rotate)
	UWSettings.values.minimap_rotate = true
	UWSettings.values.hud = false
	UWSettings.apply(self)
	w.player.global_position = jobs.target + Vector3.UP * 0.3
	await _until(func(): return jobs.stage == "deliver")
	await _redraw()
	check(jobs.stage == "deliver" and hud.drawn_elements() == 0 and mm.road_pixels.is_empty() and mm.gps.revisions == rev,
		"HUD off: job advances without drawing or planning")
	UWSettings.values.hud = true
	UWSettings.apply(self)
	await _redraw()
	check(_matches(hud, mm, WorldLayout.v3(job.dropoff)), "HUD on: route now leads to the drop-off")
	UWSettings.values.minimap = false
	UWSettings.apply(self)
	await _redraw()
	check(not mm.is_visible_in_tree() and mm.gps.road.is_empty() and hud.timer_label.text != "", "minimap off keeps the active job timer")
	UWSettings.values.minimap = true
	UWSettings.apply(self)
	await _redraw()
	check(_matches(hud, mm, jobs.target), "minimap on restores the current route")
	jobs.fail("GPS test")
	await _redraw()
	check(_empty(hud, mm), "job failure removes blip and road")
	var story := w.get_node("Story") as StoryMissions
	var started := await story.start(story.next_mission())
	await _redraw()
	check(started and _matches(hud, mm, story.set_root.get_node("Area_Sam").global_position), "LA: Arrival resolves its area in the mission set")
	if not started:
		return
	story.manager.fail("GPS test")
	await _redraw()
	check(_empty(hud, mm), "mission failure clears the route immediately")
	FailScreen.current.queue_free()                # T-MIS-10: this world is not played on

func _brooklyn(w: WorldRoot, hud: WorldHUD, mm: M) -> void:
	var story := w.get_node("Story") as StoryMissions
	var jobs := w.get_node("SideJobs") as SideJobManager
	jobs._rng.seed = 7401
	w.player.global_position = story.marker.global_position + Vector3.UP * 0.3
	var started := await _until(func(): return story.manager != null and story.manager.state == MissionManager.State.RUNNING)
	check(started, "Brooklyn: M06 starts at the story marker")
	if not started:
		return
	w.player.global_position = story.set_root.get_node("Area_Room").global_position
	await _until(func(): return story.dialogue_cam != null and hud.letterbox_on(), 900)     # the talk, not the opening film (T-MIS-08)
	await _redraw()
	check(hud.letterbox_on() and not mm.is_visible_in_tree() and _empty(hud, mm), "dialogue camera hides the map and clears the old target")
	var garage: Vector3 = story.set_root.get_node("Area_Garage").global_position
	# The talk lasts as long as its spoken lines since T-AUD-04 (about 14 s here), so wait for its end, not 8 s.
	await _until(func(): return hud.target_blip() == garage, 1500)
	await _redraw()
	check(mm.is_visible_in_tree() and _matches(hud, mm, garage), "M06: after dialogue the route leads to the cab garage")
	w.player.global_position = garage
	# T-MIS-11: the end of M06 no longer starts the shift by itself; he takes it with the interact press.
	await _until(func(): return not story.is_active())
	var alone := await _until(func(): return jobs.is_active(), 120)
	check(not alone, "M06 ends on the shift marker: no shift by itself")
	w.player.try_interact()
	var shift := await _until(func(): return jobs.stage == "get_in")
	check(shift and not story.is_active() and hud.target_blip() == jobs.target, "M06 hands the same HUD to the taxi shift")
	if not shift:
		return
	var cab := jobs.active.get("_car") as Vehicle
	w.player.global_position = cab.global_position + Vector3(2.6, 0.3, 0)
	var seated := cab.enter(w.player)
	check(seated, "driver takes the real cab")
	if not seated:
		return
	await _until(func(): return jobs.stage == "pickup" and jobs.fare != null)
	await _redraw()
	var pickup := jobs.target
	check(jobs.stage == "pickup" and _matches(hud, mm, pickup), "cab: pickup replaces the garage target")
	cab.global_position = pickup + Vector3(-3.0, 0.6, 0)
	cab.linear_velocity = Vector3.ZERO
	cab.angular_velocity = Vector3.ZERO
	await _until(func(): return jobs.stage == "drive")
	await _redraw()
	check(jobs.stage == "drive" and jobs.fare_dest != pickup and _matches(hud, mm, jobs.fare_dest), "cab: passenger destination replaces pickup")
	jobs.complete()
	await _redraw()
	check(_empty(hud, mm), "completion removes the taxi route")
	# M06 still owns its mission set until the transition back to exploration.
	var restored := await _until(func(): return is_instance_valid(story.marker), 360)
	check(restored and _empty(hud, mm), "the next story offer leaves the finished taxi route clear")
