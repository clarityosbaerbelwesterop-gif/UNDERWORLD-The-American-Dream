extends SceneTree
## T-MIS-08 / T-VEH-07 - the film moments of the missions and the lamps of the cars. Every film in the data points
## at people and places that exist and is short; the raid is filmed from the street while two cruisers drive in
## and stop; nobody can hurt Jason meanwhile; one press ends it and everything is back as it was; a second try at
## the fight does not show it again; a key held since before does not cut it. Headlamps, brake lamps, police bar.
## A conversation moves on line by line with a tap and ends when the key is held.
## Negative controls: UW_SHOTS_SABOTAGE=stuck|blind, UW_LIGHTS_SABOTAGE=off, UW_SKIP_SABOTAGE=deaf -> FAIL.
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	_run()

func _data() -> void:
	var missions := {}
	for file in ["CH1_World_LA", "CH2_World_NY", "CH2_Missions_M11_M13", "CH2_Missions_M14_M16"]:
		for m: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://Data/Missions/%s.json" % file)).missions:
			missions[m.id] = m
	var beats := StoryMissions.film_beats()
	var bad: PackedStringArray = []
	var longest := 0.0
	var count := 0
	for id: String in beats:
		if not missions.has(id):
			bad.append("%s is no mission" % id)
			continue
		var people := {"Jason": true}
		for e: Dictionary in missions[id].set:
			people[e.name] = true
		for key: String in beats[id]:
			var at := "%s/%s" % [id, key]
			if not key.is_valid_int() or int(key) >= missions[id].objectives.size():
				bad.append(at + " is no objective")
				continue
			var o: Dictionary = missions[id].objectives[int(key)]
			for e: Dictionary in o.get("spawn", []) + beats[id][key].get("spawn", []):
				people[e.name] = true
				if e.has("drive") and not (e.type == "car" and (e.drive as Array).size() >= 2 and e.drive[0] <= 60 and e.drive[1] <= 16):
					bad.append("%s %s cannot drive in" % [at, e.name])
			if o.has("cam_on") and beats[id][key].has("shots"):
				bad.append(at + " has a conversation and a film at once")
			if beats[id][key].has("near") and not people.has(beats[id][key].near[0]):
				bad.append("%s waits near %s" % [at, beats[id][key].near[0]])
			var sum := 0.0
			for s: Dictionary in beats[id][key].get("shots", []):
				count += 1
				sum += float(s.get("sec", 0.0))
				if float(s.get("sec", 0.0)) < 1.5 or float(s.get("fov", 0.0)) < 20.0 or float(s.get("fov", 0.0)) > 60.0:
					bad.append("%s: %.1f s, lens %.0f" % [at, float(s.get("sec", 0.0)), float(s.get("fov", 0.0))])
				for k in ["eye", "eye_to", "at", "at_to"]:
					if s.has(k) and not ((s[k] as Array).size() == 3 or (s[k] as Array).size() == 4 and people.has(s[k][0])):
						bad.append("%s %s looks for %s" % [at, k, s[k]])
			longest = maxf(longest, sum)
	check(bad.is_empty() and count >= 15, "%d shots in %d missions, all of them possible %s" % [count, beats.size(), bad])
	check(longest <= 8.0, "no film holds the player up for more than 8 s (longest %.1f s)" % longest)

func _run() -> void:
	print("[GPTEST] == Film moments and lamps (T-MIS-08, T-VEH-07)")
	_data()
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(40)
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	tod.day_minutes = 1.0e6
	for n in ["Pedestrians", "Traffic"]:
		(w.get_node(n) as Node).process_mode = Node.PROCESS_MODE_DISABLED
	var p := w.player
	var hud := w.get_node("WorldHUD") as WorldHUD
	var st := w.get_node("Story") as StoryMissions
	st.auto_chapter_switch = false
	st.set_physics_process(false)
	await _raid(w, p, hud, st)
	await _talk(w, p, hud, st)
	await _lamps(w, tod)
	w.queue_free()
	await frames(5)
	_end()

func _raid(w: WorldRoot, p: PlayerController, hud: WorldHUD, st: StoryMissions) -> void:
	var m := {}
	for x: Dictionary in st.missions:
		if x.id == "M04_TheRaid":
			m = x
	p.global_position = WorldLayout.v3(m.start) + Vector3.UP * 0.2
	await frames(20)
	Input.action_press("jump")                       # still on the key from the street
	st.start(m)
	for i in 300:
		await physics_frame
		if is_instance_valid(st.film):
			break
	var film := st.film
	check(is_instance_valid(film) and film.cam.current, "the raid begins with a film")
	if not is_instance_valid(film):
		return
	check(not p.input_enabled and p.health.invulnerable and hud.letterbox_on(), "bars closed, hands off the keys, nobody can hurt Jason")
	var hp := p.health.health
	var info := DamageInfo.new()
	info.amount = 50.0
	info.base_damage = 50.0
	p.health.apply_damage(info)
	check(is_equal_approx(p.health.health, hp), "the first volley of the FBI hits nobody who cannot move")
	var car := st.set_root.get_node_or_null("Film_Cruiser_1") as Vehicle
	check(car != null and CarCrew.of(car) != null, "a cruiser belongs to the picture, with somebody at the wheel")
	var stop := Vector3(-311, 0, 171)
	var fastest := 0.0
	var far := car.global_position.distance_to(stop)
	await frames(60)
	Input.action_release("jump")
	check(is_instance_valid(film) and film.index == 0, "a key held since before does not cut the film")
	for i in 190:
		await physics_frame
		fastest = maxf(fastest, car.linear_velocity.length())
	var off := Vector2(car.global_position.x - stop.x, car.global_position.z - stop.z).length()
	check(far > 15.0 and fastest > 8.0, "it comes down the street (%.0f m away, %.0f km/h)" % [far, fastest * 3.6])
	check(car.linear_velocity.length() < 0.5 and off < 2.5, "brakes and stands where the story wants it (%.1f m off)" % off)
	check(not is_instance_valid(film) or film.index == 1, "the second picture follows by itself")
	if is_instance_valid(film):
		film.finish()
	await frames(3)
	check(p.input_enabled and not p.health.invulnerable and not hud.letterbox_on() and not WorldMarker.quiet and p.camera_rig.camera.current,
		"afterwards the player has everything back")
	check(car.health == car.data.max_health, "the cruiser hit nothing on its way")
	st._open_shots(st.manager.current_objective())
	await frames(2)
	check(not is_instance_valid(st.film) or st.film.is_queued_for_deletion(), "a second try at the fight does not show it again")
	st._filmed.clear()
	st._open_shots(st.manager.current_objective())
	await frames(40)
	film = st.film
	Input.action_press("ui_accept")
	await frames(2)
	Input.action_release("ui_accept")
	check(not is_instance_valid(film) or film.is_queued_for_deletion(), "one press and it is over")
	await frames(2)
	check(p.input_enabled and p.camera_rig.camera.current, "and Jason runs")
	# a wall between the camera and what it looks at
	st._filmed.clear()
	st._open_shots(st.manager.current_objective())
	await frames(2)
	film = st.film
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	(box.shape as BoxShape3D).size = Vector3(0.3, 6, 6)
	wall.add_child(box)
	w.add_child(wall)
	var spot := p.global_position + Vector3(0, 60, 0)
	wall.global_position = spot + Vector3(3, 0, 0)
	await frames(2)
	var eye := film._free(spot + Vector3(6, 0, 0), spot)
	check(eye.x < spot.x + 2.9 and eye.x > spot.x + 1.5, "a camera never stands behind a wall (%.1f m instead of 6)" % (eye.x - spot.x))
	film.finish()
	wall.queue_free()
	await frames(3)
	st.manager.fail("test")
	await frames(3)
	check(not is_instance_valid(st.film), "a failed mission has no film running")
	FailScreen.current.queue_free()                # T-MIS-10: nobody answers here, the set is taken down by hand
	st.manager = null
	st.set_root.queue_free()
	st.set_root = null
	st.current = {}

func _press(key: String, n: int) -> void:
	Input.action_press(key)
	await frames(n)
	Input.action_release(key)
	await frames(2)

func _talk(w: WorldRoot, p: PlayerController, hud: WorldHUD, st: StoryMissions) -> void:
	var m := {}
	for x: Dictionary in st.missions:
		if x.id == "M00_Arrival":
			m = x
	var n := 0
	while not m.objectives[n].has("cam_on"):
		n += 1
	p.global_position = WorldLayout.v3(m.start) + Vector3.UP * 0.2
	await frames(20)
	await st.start(m)
	p.global_position = (st.set_root.get_node(String(m.objectives[n].cam_on)) as Node3D).global_position + Vector3(1.6, 0.2, 0)
	await frames(5)
	Input.action_press("interact")                   # still on the key that brought him here
	st.manager.debug_set_objective(n)
	await frames(60)
	Input.action_release("interact")
	await frames(3)
	var lines: Array = m.objectives[n].subtitles
	check(st.dialogue_cam != null and st._line[1] == lines[0][2], "a key held since before does not cut the first line")
	check(hud.skip_hint != null and hud.skip_hint.modulate.a > 0.1, "the bar says how to go on")
	await _press("interact", 4)
	check(lines.size() > 2 and st._line[1] == lines[1][2] and st.dialogue_cam != null, "a tap goes on to the next line")
	await _press("jump", 4)
	check(st._line[1] == lines[2][2] and st.manager._auto_left >= float(lines[2][0]) - 0.2, "another one to the third, and there is time left to read it")
	var y := p.global_position.y
	Input.action_press("jump")
	await frames(60)
	check(st.manager.current_index == n + 1 and st.dialogue_cam == null and p.input_enabled, "holding the key leaves the scene")
	check(absf(p.global_position.y - y) < 0.2, "and Jason does not jump because of it")
	Input.action_release("jump")
	await frames(3)
	check(hud.subtitle_label.text == "", "no line of it is left on the screen")
	st.end_dialogue_cam()
	st.manager = null
	st.set_root.queue_free()
	st.set_root = null
	st.current = {}

func _glow(car: Vehicle, kind: String) -> float:
	for node in car.model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count() if mi.mesh != null else 0:
			var mat := mi.get_active_material(i) as BaseMaterial3D
			if mat != null and mat.resource_name.ends_with(kind):
				return mat.emission_energy_multiplier if mat.emission_enabled else 0.0
	return -1.0

func _lamps(w: WorldRoot, tod: TimeOfDay) -> void:
	var ws := w.get_node("WorldStreamer") as WorldStreamer
	var at := w.player.global_position + Vector3(0, 0.5, 0)
	var car := ws.make_car("VH_Sedan_01", Transform3D(Basis(), at + Vector3(0, 0, 10)))
	var cop := ws.make_car("VH_Police_01", Transform3D(Basis(), at + Vector3(6, 0, 10)))
	w.add_child(car)
	w.add_child(cop)
	tod.hour = 13.0
	await frames(30)
	car.set_controls(0.0, 0.0, 0.0, 1.0)
	await create_timer(0.5).timeout
	var lamps := car.get_node_or_null("Lights") as CarLights
	check(lamps != null and not lamps.lit, "no headlamps at noon")
	var day := _glow(car, "Headlight")
	tod.hour = 23.0
	await create_timer(0.6).timeout
	check(lamps != null and lamps.lit and _glow(car, "Headlight") > day * 5.0, "at night a car that is driven has its headlamps on (%.2f -> %.2f)" % [day, _glow(car, "Headlight")])
	var beam := lamps.beam if lamps != null else null
	check(beam != null and beam.visible and (-beam.global_basis.z).dot(car.global_basis.z) > 0.95, "their light falls on the road ahead")
	var tail := _glow(car, "Taillight")
	car.roll_on(car.global_basis.z * 9.0)
	car.set_controls(0.0, 0.6, 0.0)
	for i in 30:                                     # until the lamps have noticed; standing still the pedal means reverse
		await physics_frame
		if lamps != null and lamps.braking:
			break
	check(_glow(car, "Taillight") > tail * 3.0 and tail > 0.5, "the tail lamps flare up under the brake (%.1f -> %.1f)" % [tail, _glow(car, "Taillight")])
	car.control_override = false
	await create_timer(0.4).timeout
	check(lamps != null and not lamps.lit and (beam == null or not beam.visible), "a parked car is dark")
	check(_glow(cop, "LightBlue") < 1.0, "a police car on patrol drives without its bar")
	var bar := cop.get_node_or_null("Lights") as CarLights
	if bar != null:
		bar.emergency = true
	var turns := 0
	var both := 0
	var was := &""
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2000:
		await process_frame
		if bar == null:
			break
		if bar.bar != was:
			was = bar.bar
			turns += 1
		if _glow(cop, "LightRed") > 3.0 and _glow(cop, "LightBlue") > 3.0:
			both += 1
	check(turns >= 4 and both == 0, "on a call red and blue take turns (%d changes, never both)" % turns)
	check(CarLights.TURN * 2.0 >= 1.0 / 3.0, "each colour flashes at most three times a second")
	if bar != null:
		bar.emergency = false
	await create_timer(0.5).timeout
	check(_glow(cop, "LightRed") < 1.0 and _glow(cop, "LightBlue") < 1.0, "and the bar goes out when the call is over")

func _end() -> void:
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)
