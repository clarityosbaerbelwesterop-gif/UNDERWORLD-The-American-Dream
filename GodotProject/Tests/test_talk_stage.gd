extends "res://Tests/test_mission_checkpoints.gd"
## T-CINE-01 - a filmed talk has a clear stage. Every talk and film moment of the story stations of both cities, with
## passers-by and a traffic car put where the live test of 2026-12-24 saw them:
##   talks  both are at the mark, a ray from the lens reaches the face of whoever speaks, nobody stands or walks on the
##          stage while a line is spoken, a line of Jason shows his face, the car he sits in stands
##   films  nobody walks through the picture in front of a low lens; the car he sits in stands and is given back
##   curtain no talk and no film behind the black after Retry        parking  where the story leaves its cars
##   foot   Arrival cannot be finished without the car; the old objective text goes
## Negative controls (debug builds): UW_STAGE_SABOTAGE = open | back | loose | curtain | mark | foot
## Shorter runs: UW_STAGE_ONLY=talks,films,curtain,parking,foot  UW_STAGE_AT=M00_Arrival,...
const PAD := preload("res://Tests/tools/demo_pad.gd")
const NEAR_PED := 1.0             # m from the line lens - face or between the two
const NEAR_CAR := 2.2             # m, middle of a car
const BRAKES := 5.0             # as in test_car_held: how a held car brakes, and the room for it
const SLACK := 1.5
const SEEN := 1 | 4 | 8           # World | Characters | Vehicles
const PARTS := "talks,films,curtain,parking,foot"

func _run() -> void:
	var parts := OS.get_environment("UW_STAGE_ONLY")
	only = parts if parts != "" else PARTS
	if wants("parking"):
		await _parking()
	if wants("foot"):
		await _foot()
	if wants("curtain"):
		await _curtain()
	if wants("talks") or wants("films"):
		await _table()
	await close()
	print("[GPTEST] RESULT: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(0 if failures == 0 else 1)

func _stations() -> Array:
	var out := []
	var at := OS.get_environment("UW_STAGE_AT")
	for city in ["LA", "NY"]:
		var done := []
		for m: Dictionary in StoryMissions.load_chain(city):
			if String(m.get("type", "")) != "level" and (at == "" or m.id in at.split(",")):
				out.append([city, done.duplicate(), m])
			done.append(m.id)
	return out

# --- the table -----------------------------------------------------------------------------------
func _table() -> void:
	print("[GPTEST] == every talk and film moment")
	var beats := StoryMissions.film_beats()
	for s: Array in _stations():
		var m: Dictionary = s[2]
		var steps := []
		for i in m.objectives.size():
			if m.objectives[i].has("cam_on") and wants("talks"):
				steps.append([i, "talk"])
			elif beats.get(m.id, {}).get(str(i), {}).has("shots") and wants("films"):
				steps.append([i, "film"])
		if steps.is_empty():
			continue
		await begin(s[0], s[1])
		await frames(180)                                     # he has been in this street for a while
		var first_film: bool = steps[0][0] == 0 and steps[0][1] == "film"
		if first_film:
			var car := await _seat_at(WorldLayout.v3(m.start))
			_plant_film(beats[m.id]["0"].shots[0])
			await until(func(): return is_instance_valid(st.marker), 8.0)
			var start := WorldLayout.v3(m.start)
			var to := start + Vector3(4, 0, 0)               # short of the marker, away from where the first step ends
			for e: Dictionary in m.set:
				if e.name == m.objectives[0].get("target", ""):
					to = WorldLayout.v3(e.pos)
			PAD.axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)             # his foot is on the gas and stays there
			await frames(2)
			var back := ((start - to) * Vector3(1, 0, 1)).normalized()
			car.global_transform = Transform3D(Basis(Vector3.UP, atan2(back.x, back.z)), start + back * 3.5 + Vector3.UP * 0.4)
		if not await _start(m, first_film):
			check(false, "%s does not start" % m.id)
			continue
		for step: Array in steps:
			if step[1] == "talk":
				await _talk_row(m, step[0])
			else:
				await _film_row(m, step[0], first_film and step[0] == 0, beats[m.id][str(step[0])])

func _start(m: Dictionary, in_car: bool) -> bool:
	if not in_car:
		return await to_marker()
	return await until(func(): return st.manager != null and st.manager.state == STATE.RUNNING, 6.0)

func _seat_at(at: Vector3) -> Vehicle:
	var spot := CheckpointWorld.kerb(w, at, 0.0, w.player.vehicle)
	if w.player.vehicle != null:
		var mine := w.player.vehicle as Vehicle
		mine.global_transform = spot
		mine.linear_velocity = Vector3.ZERO
		mine.roll_on(Vector3.ZERO)
		await until(func(): return w.stands(), 10.0)
		return mine
	var far := spot
	if _flat(spot.origin).distance_to(_flat(WorldLayout.v3(st.next_mission().get("start", [0, 0, 0])))) < 8.0 and not st.is_active():
		far.origin += spot.basis.z * -14.0              # not in the marker yet
	place(far.origin + Vector3(3, 0, 3) if st.is_active() else far.origin - spot.basis.z * 6.0)
	await until(func(): return w.stands(), 10.0)
	var car := (w.get_node("WorldStreamer") as WorldStreamer).make_car("VH_Sedan_01", far)
	w.vehicles_root.add_child(car)
	car.global_transform = far
	await frames(20)
	check(await board(car), "he sits in a car")
	return car

func _ped(at: Vector3, way := 1) -> NPCController:
	var peds := w.get_node("Pedestrians") as PedestrianSystem
	var near := INF
	var block := Vector2i.ZERO
	var index := 0
	for bx in WorldLayout.ROADS - 1:
		for bz in WorldLayout.ROADS - 1:
			var loop := WorldLayout.sidewalk_loop(bx, bz)
			for i in loop.size():
				if loop[i].distance_squared_to(at) < near:
					near = loop[i].distance_squared_to(at)
					block = Vector2i(bx, bz)
					index = i
	return peds.spawn_at(block, index, at + Vector3(0, 0.15, 0), Vector3.ZERO, way)

func _plant_film(shot: Dictionary) -> void:
	if shot.eye.size() == 3 and shot.at.size() == 3 and shot.eye[1] < 4.0 and WorldLayout.in_district(WorldLayout.v3(shot.eye)):
		var eye := WorldLayout.v3(shot.eye)
		var p := eye + (WorldLayout.v3(shot.at) - eye).normalized() * 2.5
		_ped(Vector3(p.x, 0.2, p.z))

## A traffic car on the lane nearest to `at`, 20 m before it.
func _traffic_to(at: Vector3) -> void:
	var t := w.get_node("Traffic") as TrafficSystem
	if t.suspended or not WorldLayout.in_district(at):
		return
	var best := []
	var near := 12.0
	for i in WorldLayout.ROADS:
		for j in WorldLayout.ROADS:
			for d in WorldLayout.DIRS:
				var a := Vector2i(i, j)
				if not WorldLayout.valid_node(i + d.x, j + d.y):
					continue
				var from := WorldLayout.lane_point(a, a + d, 0.0)
				var dir := Vector3(d.x, 0, d.y)
				var s := (at - from).dot(dir)
				var off := (at - from - dir * s) * Vector3(1, 0, 1)
				if s > 26.0 and s < WorldLayout.PITCH - 8.0 and off.length() < near:
					near = off.length()
					best = [a, a + d, from + dir * (s - 20.0), dir]
	if not best.is_empty():
		t._spawn_car(best[0], best[1], best[2], best[3])

static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

static func _off_line(p: Vector3, a: Vector3, b: Vector3) -> float:
	return _flat(p).distance_to(Geometry2D.get_closest_point_to_segment(_flat(p), _flat(a), _flat(b)))

func _in_the_way(lines: Array) -> Array:
	var out := [0, 0, null]
	for n in get_nodes_in_group(&"pedestrians"):
		if lines.any(func(l): return _off_line(n.global_position, l[0], l[1]) < NEAR_PED):
			out[0] += 1
	for c: Vehicle in (w.get_node("Traffic") as TrafficSystem).active_cars():
		if c != w.player.vehicle and lines.any(func(l): return _off_line(c.global_position, l[0], l[1]) < NEAR_CAR):
			out[1] += 1
			out[2] = [c.global_position, c.global_basis.z, c.linear_velocity.length()]
	return out

func _talk_row(m: Dictionary, step: int) -> void:
	var o: Dictionary = m.objectives[step]
	var who := String(o.cam_on)
	var before: Dictionary = m.objectives[step - 1] if step > 0 else {}
	var follows: bool = before.has("cam_on")                  # the talk goes on, nothing new to set up
	var area := {}
	for e: Dictionary in m.set:
		if e.name == before.get("target", ""):
			area = e
	var post := Vector3.INF
	for e: Dictionary in m.set:
		if e.name == who:
			post = WorldLayout.v3(e.pos)
	var by_car: bool = not area.is_empty() and float(area.radius) >= 6.0 and before.kind in ["DELIVER", "ENTER_AREA"]
	if not follows and not by_car and w.player.vehicle != null:
		var old := w.player.vehicle as Vehicle
		old.eject_driver()
		await frames(5)
		old.queue_free()
	if not follows and st.manager.current_index != step:
		if o.has("teleport"):
			post = post
		elif by_car:
			var car := await _seat_at(WorldLayout.v3(area.pos))
			car.linear_velocity = car.global_basis.z * 7.0
		else:
			var way := WorldLayout.v3(area.pos) - post if not area.is_empty() else Vector3.ZERO
			var taken := func(n): return n is NPCController and n.name != who and (n as Node3D).global_position.distance_to(post + way.normalized() * 3.0) < 1.2
			if way.length() < 0.8 or st.set_root.get_children().any(taken):
				way = WorldLayout.v3(m.start) - post
			way.y = 0.0
			place(post + way.normalized() * maxf(6.0, float(area.get("radius", 3.0)) + 5.0))         # not in the area yet
			await until(func(): return w.stands(), 10.0)
			await frames(12)
			_ped(post + way.normalized() * 1.5 + Vector3(0.1, 0, 0.1))
			_ped(post - way.normalized() * 1.1, -1)
			_ped(post + way.normalized() * 8.0)
			_traffic_to(post)
			place(post + way.normalized() * minf(float(area.get("radius", 3.0)) - 0.3, 3.0))     # he is there at once
		if by_car:
			_traffic_to(post)
	if st.manager.current_index != step:
		st.manager.debug_set_objective(step)
	var waited := 0
	while waited < 900 and not (is_instance_valid(st.dialogue_cam) and st._line[1] != ""):
		waited += 1
		await physics_frame
		if st.manager == null or st.manager.state != STATE.RUNNING:
			break
	if not check(is_instance_valid(st.dialogue_cam), "%s %d: the talk with %s begins (%.1f s)" % [m.id, step, who, waited / 60.0]):
		return
	var npc := st.set_root.get_node_or_null(who) as Node3D
	var n := 0
	var blocked := 0
	var what := {}
	var peds := 0
	var cars := 0
	var ped_ticks := 0
	var face := [0, 0]
	var other_face := [0, 0]
	var rolling := 0.0
	var apart := 0.0
	var spoken := ""
	var since := 0
	while n < 60 * 60 and is_instance_valid(st.dialogue_cam) and st.manager != null and st.manager.current_index == step and st._dialogue_return == null:
		n += 1
		await process_frame
		await physics_frame
		if not is_instance_valid(st.dialogue_cam) or not is_instance_valid(npc) or st.manager == null:
			break
		var p := w.player
		if st._line[1] != spoken:
			spoken = st._line[1]
			since = 0
		since += 1
		if spoken != "" and since > 150:
			st.manager.skip_lines()
			continue
		if spoken == "" or st.manager.current_index != step:
			continue
		var lens := st.dialogue_cam.global_position
		var mine := DialogueDirector.head_of(p)
		var his := DialogueDirector.head_of(npc)
		apart = maxf(apart, _flat(mine).distance_to(_flat(his)))
		var hero: bool = st._line[0] == "Jason"
		var two: bool = not is_instance_valid(st.director) or st.director.shot == DialogueDirector.Shot.BOTH
		var on: Array = [[p, mine], [npc, his]] if two else ([[p, mine]] if st.director.on_hero else [[npc, his]])
		var skip: Array[RID] = p.get_self_rids()
		skip.append_array((npc as NPCController).get_self_rids())
		if p.vehicle != null:
			skip.append((p.vehicle as Vehicle).get_rid())
			rolling = maxf(rolling, (p.vehicle as Vehicle).linear_velocity.length() if n > 90 else 0.0)
		var free := true
		for f: Array in on:
			var hit := w.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(lens, f[1], SEEN, skip))
			if not hit.is_empty() and (hit.position as Vector3).distance_to(f[1]) > 0.2:
				free = false
				what["%s in shot %s of %s" % [(hit.collider as Node).name, st.director.shot if is_instance_valid(st.director) else -1, "Jason" if f[0] == p else who]] = [snapped(lens, Vector3.ONE * 0.01), snapped(f[1], Vector3.ONE * 0.01), snapped(hit.position, Vector3.ONE * 0.01)]
		blocked += 0 if free else 1
		var lines := on.map(func(f): return [lens, f[1]])
		lines.append([mine, his])
		var inside := _in_the_way(lines)
		peds = maxi(peds, inside[0])
		cars = maxi(cars, inside[1])
		if inside[1] > 0:
			what["car"] = [inside[2], lens, mine, his]
		ped_ticks += 1 if inside[0] > 0 else 0
		if p.vehicle == null and since > 100:                         # the opening shows both, then it cuts
			var body: Node3D = p.visual if hero else npc
			var seen := (body.global_basis.z * Vector3(1, 0, 1)).normalized().angle_to((lens - (mine if hero else his)) * Vector3(1, 0, 1)) < deg_to_rad(80.0)
			var shown: bool = is_instance_valid(st.director) and st.director.on_hero == hero and not two and seen
			var count: Array = face if hero else other_face
			count[0] += 1 if shown else 0
			count[1] += 1
	var at := npc.global_position.distance_to(post) if is_instance_valid(npc) and post != Vector3.INF else INF
	print("[GPTEST] %-15s %d talk with %-10s %s | waited %.1f s, %.1f m from his mark, %.1f m apart | view blocked %d of %d ticks %s | peds inside %d (%d ticks), cars %d | Jason's face %s, %s's face %s | his car %.1f m/s"
		% [m.id, step, who, "car" if w.player.vehicle != null else "on foot", waited / 60.0, at, apart, blocked, n, str(what), peds, ped_ticks, cars, str(face), who, str(other_face), rolling])
	check(is_instance_valid(npc) and apart < (13.0 if w.player.vehicle != null else 5.0), "%s %d: both are at the mark (%.1f m apart)" % [m.id, step, apart])
	check(blocked == 0, "%s %d: nothing between lens and face (%d of %d ticks %s)" % [m.id, step, blocked, n, str(what.keys())])
	check(peds == 0 and cars == 0, "%s %d: the stage is clear (%d people, %d cars)" % [m.id, step, peds, cars])
	check(face[0] == face[1] and other_face[0] == other_face[1], "%s %d: who speaks shows his face (Jason %s, %s %s)" % [m.id, step, str(face), who, str(other_face)])
	check(rolling < 0.5, "%s %d: the car he sits in stands (%.1f m/s)" % [m.id, step, rolling])

func _film_row(m: Dictionary, step: int, in_car: bool, beat: Dictionary) -> void:
	if not in_car:
		if beat.has("near"):
			var there := st.set_root.get_node(String(beat.near[0])) as Node3D
			place(there.global_position + Vector3(4, 0, -float(beat.near[1]) + 6.0))
			await until(func(): return w.stands(), 10.0)
		elif beat.shots[0].eye.size() == 3 and st.manager.current_index != step:
			var eye := WorldLayout.v3(beat.shots[0].eye)
			place(Vector3(eye.x, 0.2, eye.z) + Vector3(3, 0, 6))
			await until(func(): return w.stands(), 10.0)
			_plant_film(beat.shots[0])
		if st.manager.current_index != step:
			st.manager.debug_set_objective(step)
	var car := w.player.vehicle as Vehicle
	if car != null:
		car.linear_velocity = car.global_basis.z * 8.0
	if not check(await until(func(): return is_instance_valid(st.film), 8.0), "%s %d: the film begins" % [m.id, step]):
		return
	var n := 0
	var peds := 0
	var cars := 0
	var rolling := 0.0
	var film: StoryShots = st.film
	var from := car.global_position if car != null else Vector3.ZERO
	var way := 0.0
	var most := 0.0
	while n < 60 * 30 and is_instance_valid(film) and not film.is_queued_for_deletion():
		n += 1
		await physics_frame
		if not is_instance_valid(film) or film.is_queued_for_deletion() or not is_instance_valid(film.cam):
			break
		if car != null:
			rolling = maxf(rolling, car.linear_velocity.length() if n > 120 else 0.0)
			most = maxf(most, car.linear_velocity.length())
			way = maxf(way, car.global_position.distance_to(from))
		var lens := film.cam.global_position
		if lens.y < 4.0:
			var inside := _in_the_way([[lens, lens - film.cam.global_basis.z * 6.0]])
			peds = maxi(peds, inside[0])
			cars = maxi(cars, inside[1])
	if car != null:
		PAD.axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		car.linear_velocity = Vector3.ZERO
	await frames(2)
	print("[GPTEST] %-15s %d film %.1f s | peds in front of the lens %d, cars %d | his car %s" % [m.id, step, n / 60.0, peds, cars, "%.1f m/s, rolled %.1f m from at most %.1f m/s" % [rolling, way, most] if car != null else "-"])
	check(peds == 0 and cars == 0, "%s %d: nobody walks or drives in front of the lens (%d, %d)" % [m.id, step, peds, cars])
	if car != null:
		check(rolling < 0.5 and way < most * most / (2.0 * BRAKES) + SLACK and most < 8.6 and not car.taken_away(), "%s %d: his car stops for the film and is his again (%.1f m/s, %.1f m)" % [m.id, step, rolling, way])

# --- behind the black ----------------------------------------------------------------------------
func _curtain() -> void:
	print("[GPTEST] == a talk after Retry waits for the picture")
	await begin("LA", [])
	await to_marker()
	var sam := st.set_root.get_node("Sam") as Node3D
	place(sam.global_position + Vector3(2.0, 0, -0.4))
	await until(func(): return is_instance_valid(st.dialogue_cam), 6.0)
	await frames(60)
	for i in 2:
		hit(sam.get_node("Health"))
		await until(func(): return FailScreen.up() and FailScreen.current.armed, 8.0)
		pad(JOY_BUTTON_A)
		var seen := [0, 0]                                # ticks of black, and with a talk in them
		await until(func():
			if FailScreen.up() and FailScreen.current.answered:
				seen[0] += 1
				seen[1] += 1 if st.manager.state == STATE.RUNNING and (is_instance_valid(st.dialogue_cam) or st._line[1] != "") else 0
			return not FailScreen.up(), 25.0)
		check(seen[0] > 5 and seen[1] == 0, "try %d: no talk behind the black (%d of %d ticks)" % [i + 1, seen[1], seen[0]])
		check(await until(func(): return is_instance_valid(st.dialogue_cam) and String(st._line[1]).begins_with("Jason. Welcome"), 6.0), "try %d: and then it begins with its first line" % [i + 1])
		sam = st.set_root.get_node_or_null("Sam")
		check(sam != null and _flat(sam.global_position).distance_to(Vector2(-227.0, 175.6)) < 1.0 and _flat(sam.global_position).distance_to(_flat(w.player.global_position)) < 5.0,
			"try %d: Sam is at the mark and Jason in front of him" % [i + 1])
		await frames(30)
	print("[GPTEST] == a speaker who is off his mark is there when the camera starts")
	await begin("LA", [])
	await to_marker()
	sam = st.set_root.get_node("Sam")
	place(sam.global_position + Vector3(2.4, 0, 0))
	sam.global_position += Vector3(-6.5, 0, 0.8)
	await until(func(): return is_instance_valid(st.dialogue_cam), 6.0)
	await frames(3)
	check(is_instance_valid(st.dialogue_cam) and _flat(sam.global_position).distance_to(Vector2(-227.0, 175.6)) < 1.0, "Sam, 6.5 m away, is back at the mark (%.1f m)" % _flat(sam.global_position).distance_to(Vector2(-227.0, 175.6)))

# --- where the story leaves its cars ---------------------------------------------------------------
func _parking() -> void:
	print("[GPTEST] == the cars of the missions stand at legal places")
	var last := ""
	for s: Array in _stations():
		for e: Dictionary in s[2].set:
			if e.type != "car":
				continue
			var at := WorldLayout.v3(e.pos)
			if last != s[0]:
				await begin(s[0], s[1])
				last = s[0]
			place(at + Vector3(0, 0, 9))
			await until(func(): return w.stands(), 10.0)
			await frames(5)
			var car := (w.get_node("WorldStreamer") as WorldStreamer).make_car(String(e.car), Transform3D(Basis(Vector3.UP, float(e.get("rot", 0.0))), at))
			w.add_child(car)
			await physics_frame
			var why := _illegal(car, at)
			print("[GPTEST] %-15s %-13s %s rot %.2f -> %s" % [s[2].id, e.name, str(e.pos), float(e.get("rot", 0.0)), why if why != "" else "legal"])
			check(why == "", "%s %s %s" % [s[2].id, e.name, "stands well" if why == "" else why])
			car.queue_free()
			await frames(2)

func _illegal(car: Vehicle, at: Vector3) -> String:
	for v: Vehicle in get_nodes_in_group(&"parked_cars") + [w.get_node_or_null("PlayerCar")]:
		if v != null and v != car and _flat(v.global_position).distance_to(_flat(at)) < 5.2 and minf(absf(v.global_position.x - at.x), absf(v.global_position.z - at.z)) < 2.0:
			return "in the parked %s" % v.name
	if not WorldLayout.in_district(at):
		return ""
	var ox := TrafficPilot._off(at.x)
	var oz := TrafficPilot._off(at.z)
	var on_x := absf(oz) < WorldLayout.ROAD_HALF + 1.0                       # on a road that runs along x
	var on_z := absf(ox) < WorldLayout.ROAD_HALF + 1.0
	if not on_x and not on_z:
		return ""                                                            # a yard
	var to_x := TrafficSystem.reach(car, Vector2(1, 0))
	var to_z := TrafficSystem.reach(car, Vector2(0, 1))
	if absf(ox) - to_x < 8.0 and absf(oz) - to_z < 8.0:
		return "on a crossing or its crosswalk"
	var across := absf(oz) if on_x else absf(ox)
	var wide := to_z if on_x else to_x
	if across - wide < WorldLayout.LANE_OFFSET + 0.7:
		return "in the lane (%.1f m from the middle of the road)" % (across - wide)
	if across + wide > WorldLayout.ROAD_HALF + 0.35:
		return "on the sidewalk"
	var heading := car.global_basis.z
	var right := TrafficPilot.right_of(_flat(heading).normalized())
	if right.dot(Vector2(0, oz) if on_x else Vector2(ox, 0)) <= 0.0:
		return "against the traffic"
	return ""

# --- Arrival on foot -------------------------------------------------------------------------------
func _foot() -> void:
	print("[GPTEST] == Arrival needs the car")
	await begin("LA", [])
	await to_marker()
	await frames(5)
	st.manager.debug_set_objective(3)
	await frames(3)
	var hud := w.get_node("WorldHUD") as WorldHUD
	var car := st.set_root.get_node("Car_Sam") as Vehicle
	place(Vector3(-84.0, 0.2, 14.0))
	await until(func(): return w.stands(), 10.0)
	place(Vector3(-78.0, 0.2, 20.0))
	await frames(90)
	check(st.is_active() and not w.story_done.has("M00_Arrival"), "on foot at the house: Arrival is not over")
	check(hud.objective_label.text == "Take the car Sam left for you.", "the objective says what is missing: '%s'" % hud.objective_label.text)
	check(st.manager != null and st.manager.guide_target() == car, "and the marker is at the car")
	place(car.get_socket(&"SOCKET_Exit_Left").global_position)
	await until(func(): return w.stands(), 10.0)
	await frames(10)
	if st.manager != null:
		car.enter(w.player)
		await until(func(): return car.state == Vehicle.State.DRIVING, 5.0)
		await frames(5)
		check(hud.objective_label.text.begins_with("Drive to your new place"), "in the car: '%s'" % hud.objective_label.text)
		car.global_position = Vector3(-88.0, 0.4, 22.0)
		car.linear_velocity = Vector3.ZERO
		await until(func(): return w.story_done.has("M00_Arrival"), 10.0)
	check(w.story_done.has("M00_Arrival"), "with the car it is over")
	await frames(30)
	check(hud.objective_label.text == "", "and no old objective stays on the screen ('%s')" % hud.objective_label.text)
