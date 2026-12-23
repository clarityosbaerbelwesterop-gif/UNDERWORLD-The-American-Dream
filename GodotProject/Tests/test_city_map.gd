extends SceneTree
## T-OW-22 - the city map, driven through real input events.
##   1. M opens it, the world stands still, M closes it; not during a cutscene, not over the pause menu
##   2. signs: every shop one can enter, jobs and story on offer, hospital, police - at their real places
##   3. a click sets the route to that place, next to a sign to the sign itself; the GPS leads there
##   4. the objective stays marked; click on the pin or right click takes the route away
##   5. zoom keeps the point under the cursor; arriving ends the route
## Negative controls: UW_CITYMAP_SABOTAGE=mirror (3 fails), =open (1 fails).
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		root.push_input(e)
	await frames(2)

func click(m: CityMap, at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.position = m._root.get_global_transform_with_canvas() * at
		e.pressed = down
		root.push_input(e, true)
	await frames(2)

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _run() -> void:
	print("[GPTEST] == city map (T-OW-22)")
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	root.add_child(w)
	current_scene = w
	await frames(20)
	var m := w.get_node("CityMap") as CityMap
	var h := w.get_node("WorldHUD") as WorldHUD
	w.player.input_enabled = true
	h.set_letterbox(false)
	await frames(40)
	await key(KEY_M)
	check(m.open and m.visible and paused, "M opens the map and the world stands still")
	await key(KEY_M)
	check(not m.open and not paused, "M closes it")
	w.player.input_enabled = false
	await key(KEY_M)
	check(not m.open, "not in the middle of a cutscene")
	w.player.input_enabled = true
	m.close()
	var pause := w.get_node("PauseMenu") as PauseMenu
	await key(KEY_ESCAPE)
	await key(KEY_M)
	check(pause.open and not m.open, "not over the pause menu")
	await key(KEY_ESCAPE)
	await key(KEY_M)
	await key(KEY_ESCAPE)
	check(not m.open and not pause.open and not paused, "Esc closes the map and does not open the pause menu")

	await key(KEY_M)
	var shops := 0
	for id: String in (w.get_node("Interiors") as InteriorSystem).index:
		shops += int((w.get_node("Interiors") as InteriorSystem).index[id].kit != "")
	var count := {}
	for s: Dictionary in m.signs:
		count[s.kind] = int(count.get(s.kind, 0)) + 1
	check(shops > 20 and count.get("shop", 0) == shops and count.get("hospital", 0) == 1 and count.get("police", 0) == 1, "signs for all %d shops, hospital and police %s" % [shops, count])
	var story := w.get_node("Story") as StoryMissions
	var jobs := w.get_node("SideJobs") as SideJobManager
	var offers := 0
	for id: String in jobs.markers:
		offers += int((jobs.markers[id] as Node3D).visible)
	check(count.get("job", 0) == offers and count.get("story", 0) == int(story.marker != null), "and for what is on offer: %d jobs, %d story" % [offers, count.get("story", 0)])
	var you := m.to_px(w.focus_position())
	check(you.distance_to(m.area() * 0.5) < 1.0, "it opens with him in the middle")

	var place := w.focus_position() + Vector3(-60, 0, 131)
	while not m.sign_at(m.to_px(place)).is_empty():
		place += Vector3(9, 0, 4)
	await click(m, m.to_px(place))
	check(h.waypoint != null and flat(h.waypoint, place) < 1.5, "a click sets the route to that place (%.1f m off)" % (flat(h.waypoint, place) if h.waypoint != null else -1.0))
	var hospital := RespawnSystem.hospital_pos()
	m.middle = Vector2(hospital.x, hospital.z) + Vector2(40, 0)
	await click(m, m.to_px(hospital) + Vector2(6, -5))
	check(h.waypoint != null and flat(h.waypoint, hospital) < 0.1, "a click next to a sign means the sign")
	check(flat(h.target_blip(), hospital) < 0.1, "the GPS leads there")
	h._target = Vector3(50, 0, 50)
	h._has_target = true
	check(flat(h.objective_blip(), Vector3(50, 0, 50)) < 0.1 and flat(h.target_blip(), hospital) < 0.1, "an objective stays marked, his route comes first")
	await click(m, m.to_px(hospital))
	check(h.waypoint == null and flat(h.target_blip(), Vector3(50, 0, 50)) < 0.1, "a click on the pin: back to the objective")
	h._has_target = false
	await click(m, m.to_px(place))
	await click(m, Vector2(300, 300), MOUSE_BUTTON_RIGHT)
	check(h.waypoint == null, "right click takes the route away")

	m.middle = Vector2(40, 60)
	var under := Vector2(500, 420)
	var spot := m.to_world(under)
	for i in 6:
		m.zoom_at(under, 1.15)
	check(flat(m.to_world(under), spot) < 0.5 and m.zoom > 2.0, "zooming keeps the place under the cursor (%.2f m)" % flat(m.to_world(under), spot))
	for i in 60:
		m.zoom_at(under, 0.8)
	check(m.zoom >= CityMap.ZOOM_MIN and absf(m.middle.x) <= 620.0, "and has an end")
	m.close()
	h.set_waypoint(w.focus_position() + Vector3(5, 0, 5))
	await frames(3)
	check(h.waypoint == null and h.notice_label.text == UWSettings.text("map_arrived"), "he is there: the route ends")
	w.queue_free()
	await frames(5)
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)
