extends SceneTree
## T-OW-23 - traffic keeps its distance. Live test 24.12.: on the way to the buyer of "The Route" the player's
## van stood in the lane, and the cars behind it crept up to it, pushed it, stood diagonally on the sidewalk and
## left no room to back out. Real worlds, real cars, the player really sits in the van.
##   S1  the van stands in the lane for 90 s, eight cars come from behind, four towards it
##   S2  the van stands across both lanes; then the player drives on
##   S3  the player backs out of a queue and pulls out (real input actions)
##   S4  soak: the ordinary dense traffic with the player parked at the kerb
##   S5  twelve cars at one crossing
##   S6  the ordinary traffic again, the van abandoned in the lane right behind a crossing (the buyer's door)
##   S7  a car nose to nose with the player's (live find F-3-3)
##   S8  a parked car in the lane behind a crossing (F-2-8)
##   S10 a passer-by who cannot get past a bonnet
##   S9  a crossing with its way out shut, or a dead car in the middle of it (F-3-8)
## Downtown Los Angeles is the street of Area_Downtown (the buyer); Brooklyn is the street of Jason's room.
##   UW_MANNERS=S1,S4   only these scenes      UW_MANNERS_CITY=LA|NY   this city (default: LA here, NY in test_traffic_manners_ny.gd)
##   UW_MANNERS_SOAK=600   seconds of S4 and S6 per city (default 75: the gate; the long run is in the handoff note)
##   UW_MANNERS_SEED=7     another draw of cars and turns
##   UW_MANNERS_LOG=/dir   positions over time as JSON (for the plots)
## The scenes S7, S8b and S9 run on the traffic system before T-OW-23 as well and are red there (handoff note).
## Negative controls: UW_TRAFFIC_SABOTAGE=tailgate | push | barge | box | jam (see traffic_system.gd).

const CAR_GAP := 4.0            # m bumper to bumper a waiting car leaves to the player: he needs it to pull out
const WHEELS := [&"Wheel_FL", &"Wheel_FR", &"Wheel_RL", &"Wheel_RR"]
var fails := 0
var w: WorldRoot
var tr: TrafficSystem
var streamer: WorldStreamer
var screen: SubViewport
var city := "LA"
var road := 7                   # the N-S road of the scene and the block along it
var row := 3
var van: Vehicle
var track := []                 # [t, [[id, x, z, yaw, kind], ...]] for the plots
var scene := ""
var now := 0.0

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", city, " ", scene, ": ", msg)
	if not cond:
		fails += 1

func note(msg: String) -> void:
	print("[GPTEST][INFO] ", city, " ", scene, ": ", msg)

func _initialize() -> void:
	_run.call_deferred()

# --- measuring ------------------------------------------------------------------------------------
static func box(c: Vehicle) -> AABB:
	if not c.has_meta(&"manners_box"):
		var pts: PackedVector3Array = (c.collision_shape.shape as ConvexPolygonShape3D).points
		var b := AABB(pts[0], Vector3.ZERO)
		for p in pts:
			b = b.expand(p)
		c.set_meta(&"manners_box", b)
	return c.get_meta(&"manners_box")

static func outline(c: Vehicle) -> PackedVector2Array:
	var b := box(c)
	var out := PackedVector2Array()
	for k in [Vector2(b.position.x, b.position.z), Vector2(b.end.x, b.position.z), Vector2(b.end.x, b.end.z), Vector2(b.position.x, b.end.z)]:
		var p := c.global_transform * Vector3(k.x, 0.6, k.y)
		out.append(Vector2(p.x, p.z))
	return out

## Metres between two car bodies seen from above, 0 when they overlap.
static func distance(a: Vehicle, b: Vehicle) -> float:
	var pa := outline(a)
	var pb := outline(b)
	if not Geometry2D.intersect_polygons(pa, pb).is_empty():
		return 0.0
	var best := INF
	for i in 4:
		for j in 4:
			var q := Geometry2D.get_closest_points_between_segments(pa[i], pa[(i + 1) % 4], pb[j], pb[(j + 1) % 4])
			best = minf(best, q[0].distance_to(q[1]))
	return best

static func off_line(v: float) -> float:
	return absf(v - (WorldLayout.ORIGIN + WorldLayout.PITCH * roundf((v - WorldLayout.ORIGIN) / WorldLayout.PITCH)))

## Wheels that stand on the sidewalk: more than half a road away from both road centres.
static func wheels_up(c: Vehicle) -> int:
	var n := 0
	for k in WHEELS:
		var p: Vector3 = c.global_transform * (c.wheel_design_pos[k] as Vector3)
		if off_line(p.x) > WorldLayout.ROAD_HALF + 0.05 and off_line(p.z) > WorldLayout.ROAD_HALF + 0.05:
			n += 1
	return n

static func yaw_off(c: Vehicle, dir: Vector2i) -> float:
	var f := Vector2(c.global_basis.z.x, c.global_basis.z.z)
	return rad_to_deg(absf(f.angle_to(Vector2(dir))))

func touching(c: Vehicle) -> Array:
	if c.max_contacts_reported < 8:
		c.contact_monitor = true
		c.max_contacts_reported = 8
	return c.get_colliding_bodies().filter(func(b): return b is Vehicle)

func ambient() -> Array:
	return tr.drivers.filter(func(d): return is_instance_valid(d["car"]) and not (d["car"] as Node).is_queued_for_deletion())

func record(every := 15) -> void:
	now += 1.0 / 60.0
	if OS.get_environment("UW_MANNERS_LOG") == "" or Engine.get_physics_frames() % every != 0:
		return
	var row_now := []
	for c in get_nodes_in_group(&"vehicles"):
		if c is Vehicle and (van == null or not is_instance_valid(van) or c.global_position.distance_to(van.global_position) < 130.0):
			var b := box(c)
			var kind := "player" if c == van else ("traffic" if c.is_in_group(&"traffic") else "parked")
			row_now.append([c.get_instance_id() % 100000, snappedf(c.global_position.x, 0.01), snappedf(c.global_position.z, 0.01),
				snappedf(c.global_rotation.y, 0.001), kind, snappedf(b.size.x, 0.01), snappedf(b.size.z, 0.01)])
	track.append([snappedf(now, 0.01), row_now])

func save_track() -> void:
	var dir := OS.get_environment("UW_MANNERS_LOG")
	if dir != "" and not track.is_empty():
		DirAccess.make_dir_recursive_absolute(dir)
		var f := FileAccess.open(dir.path_join("%s_%s.json" % [city, scene]), FileAccess.WRITE)
		f.store_string(JSON.stringify(track))
	track = []
	now = 0.0

# --- staging --------------------------------------------------------------------------------------
func frames(n: int) -> void:
	for i in n:
		await physics_frame

## Parked cars only stand there: spare the machine their engines. They stay solid.
func rest_parked() -> void:
	for c in get_nodes_in_group(&"parked_cars"):
		if c is Vehicle and c.is_physics_processing() and c.linear_velocity.length() < 0.05:
			c.freeze = true
			c.set_physics_process(false)

func clear_street() -> void:
	tr.suspended = true
	tr.max_cars = 0
	await frames(3)
	for c in get_nodes_in_group(&"manners"):
		if is_instance_valid(c) and c != van:
			c.queue_free()
	await frames(3)
	tr.suspended = false

func arrive(a: Vector2i, b: Vector2i, next: Vector2i, t: float, speed := 8.0) -> Dictionary:
	var fwd := Vector3(b.x - a.x, 0, b.y - a.y)
	var at := WorldLayout.lane_point(a, b, t)
	for c in get_nodes_in_group(&"vehicles"):
		if c is Vehicle and not c.is_in_group(&"parked_cars"):
			var off: Vector3 = c.global_position - at
			if absf(off.dot(fwd)) < 9.0 and absf(off.cross(fwd).y) < 2.5:
				return {}                      # this lane is taken there
	tr._spawn_car(a, b, at, fwd)
	var d: Dictionary = tr.drivers[-1]
	d["next"] = next
	(d["car"] as Vehicle).linear_velocity = fwd * speed
	return d

func prop_car(id: String, at: Vector3, yaw: float) -> Vehicle:
	var c := streamer.make_car(id, Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * 0.1))
	w.vehicles_root.add_child(c)
	c.add_to_group(&"manners")
	return c

## The player sits in a delivery van at `at`; he got in the ordinary way.
func seat_player(at: Vector3, yaw: float) -> void:
	if van != null and is_instance_valid(van):
		van.global_transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * 0.1)
		van.linear_velocity = Vector3.ZERO
		van.angular_velocity = Vector3.ZERO
		await frames(60)
		return
	van = streamer.make_car("VH_Van_01", Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * 0.1))
	van.add_to_group(&"player_owned")
	w.vehicles_root.add_child(van)
	await frames(30)
	w.player.global_position = van.global_position + van.global_basis.x * 2.2 + Vector3.UP * 0.2
	await frames(5)
	van.enter(w.player)
	for i in 400:
		await physics_frame
		if van.state == Vehicle.State.DRIVING:
			break
	if van.state != Vehicle.State.DRIVING:
		check(false, "the player sits in the van")
	van.max_contacts_reported = 8
	van.contact_monitor = true

func hands_off() -> void:
	for a in ["vehicle_accelerate", "vehicle_brake", "vehicle_handbrake", "move_left", "move_right"]:
		Input.action_release(a)

## One frame of a person at the wheel: real input actions only. `gear` 1 drives, -1 backs up, 0 brakes.
func steer_player(goal: Vector3, speed: float, gear := 1) -> void:
	var l := van.global_transform.affine_inverse() * goal
	var want := clampf(atan2(l.x, absf(l.z)) * 1.6, -1.0, 1.0)
	hands_off()
	if absf(want) > 0.02:
		Input.action_press("move_left" if want > 0.0 else "move_right", absf(want))
	var v := van.forward_speed * gear
	if gear == 0:
		Input.action_press("vehicle_handbrake")
	elif v < speed:
		Input.action_press("vehicle_accelerate" if gear > 0 else "vehicle_brake", clampf((speed - v) * 0.6, 0.2, 0.9))
	elif v > speed + 1.0:
		Input.action_press("vehicle_brake" if gear > 0 else "vehicle_accelerate", 0.4)

func node(dj: int, di := 0) -> Vector2i:
	return Vector2i(road + di, row + dj)

func lane(t: float, north := false) -> Vector3:
	return WorldLayout.lane_point(node(1), node(0), 1.0 - t) if north else WorldLayout.lane_point(node(0), node(1), t)

# --- S1 -------------------------------------------------------------------------------------------
func s1() -> void:
	scene = "S1"
	await clear_street()
	await seat_player(lane(0.55), 0.0)
	var home := van.global_position
	var cars := []
	var early := []
	var flung := {}                   # no driver turns at 3 rad/s
	var passed := {}
	var touch := 0
	var moved := 0.0
	var gap := INF                    # smallest gap of a standing car behind the van, in its lane
	var first_gap := -1.0
	var up := {}
	var worst_up := 0
	var together := 0                 # most cars beside the van at the same moment
	for f in 135 * 60:
		# a passer-by in the road may hold the street up for a while: the last ones get 45 s more, no longer
		if f > 90 * 60 and early.all(func(c): return passed.has(c)):
			break
		if f % 360 == 0 and cars.size() < 8:
			var from_far := cars.size() % 2 == 1
			var d := arrive(node(-1), node(0), node(1), 0.5) if from_far else arrive(node(0), node(1), node(2), 0.12, 5.0)
			if not d.is_empty():
				cars.append(d["car"])
				if f < 40 * 60:
					early.append(d["car"])
		if f in [1, 60, 520, 900]:
			arrive(node(2), node(1), node(0), 0.5)
		await physics_frame
		record()
		touch += touching(van).size()
		moved = maxf(moved, Vector2(van.global_position.x - home.x, van.global_position.z - home.z).length())
		var beside := 0
		for d in ambient():
			var c: Vehicle = d["car"]
			if c.angular_velocity.length() > 3.0 and not flung.has(c):
				flung[c] = true
				note("a car is flung about at %.1f s, %s (vehicle physics, see T-OW-23, open)" % [now, c.global_position.snapped(Vector3.ONE * 0.1)])
			if flung.has(c):
				continue
			var n := wheels_up(c)
			up[c] = (float(up.get(c, 0.0)) + 1.0 / 60.0) if n > 0 else 0.0
			worst_up = maxi(worst_up, n)
			var l := van.global_transform.affine_inverse() * c.global_position
			if absf(l.z) < 4.0:
				beside += 1
			if cars.has(c) and l.z > 5.0:
				passed[c] = now
			if cars.has(c) and l.z < 0.0 and absf(l.x) < 1.3 and absf(c.forward_speed) < 0.3:
				var g := distance(c, van)
				if first_gap < 0.0:
					first_gap = g
				gap = minf(gap, g)
		together = maxi(together, beside)
	var s1_secs := now
	# in about one run of twelve the physics flings a car about at the crosswalk (open, T-VEH-09). That is not the
	# queue: at most one, and it is reported above
	var lost := early.filter(func(c): return flung.has(c) and not passed.has(c))
	check(touch == 0, "nobody touches the player's van in %.0f s (%d contact frames)" % [s1_secs, touch])
	check(moved < 0.05, "it is not moved (%.1f cm)" % (moved * 100.0))
	check(gap >= CAR_GAP and gap < 12.0, "the car behind it leaves room to pull out: first stop %.1f m, never less than %.1f m (>= %.0f)" % [first_gap, gap, CAR_GAP])
	check(early.size() >= 3 and lost.size() <= 1 and early.all(func(c): return passed.has(c) or lost.has(c)),
		"the queue goes round it on the free lane: %d of %d cars after %.0f s, and all %d that came in the first 40 s" % [passed.size(), cars.size(), s1_secs, early.size()])
	check(together <= 2, "one after the other (at most %d cars beside it, one may come the other way)" % together)
	check(worst_up == 0, "no wheel on the sidewalk (at most %d)" % worst_up)

# --- S2 -------------------------------------------------------------------------------------------
func s2() -> void:
	scene = "S2"
	await clear_street()
	var mid := (lane(0.5) + lane(0.5, true)) * 0.5
	await seat_player(mid, deg_to_rad(-62.0))
	var home := van.global_position
	var cars := []
	for k in [[node(0), node(1), node(2), 0.12], [node(-1), node(0), node(1), 0.7], [node(1), node(0), node(-1), 0.12],
			[node(2), node(1), node(0), 0.7], [node(-1), node(0), node(1), 0.45], [node(2), node(1), node(0), 0.45]]:
		var d := arrive(k[0], k[1], k[2], k[3], 6.0)
		if not d.is_empty():
			cars.append(d["car"])
	var touch := 0
	var moved := 0.0
	var near := INF
	var worst_up := 0
	for f in 45 * 60:
		await physics_frame
		record()
		touch += touching(van).size()
		moved = maxf(moved, Vector2(van.global_position.x - home.x, van.global_position.z - home.z).length())
		for d in ambient():
			near = minf(near, distance(d["car"], van))
			worst_up = maxi(worst_up, wheels_up(d["car"]))
	check(touch == 0 and moved < 0.05, "nobody pushes the van across the road (%d contact frames, moved %.1f cm)" % [touch, moved * 100.0])
	check(near >= CAR_GAP - 0.5, "everybody stops with distance (nearest %.1f m)" % near)
	check(worst_up == 0, "nobody squeezes past over the sidewalk (at most %d wheels)" % worst_up)
	var waiting := cars.filter(func(c): return is_instance_valid(c) and c.global_position.distance_to(van.global_position) < 80.0)
	check(waiting.size() >= 2, "there is somebody to let go (%d cars)" % waiting.size())
	# the player drives on: into his lane and off to the south
	var places := {}
	for c in waiting:
		places[c] = c.global_position
	var last := places.duplicate()
	var free := -1.0
	var away := false
	var parked := false
	for f in 60 * 75:
		if not away:
			steer_player(lane(clampf((van.global_position.z - lane(0.0).z + 9.0) / WorldLayout.PITCH, 0.0, 1.5)), 5.0)
			away = van.global_position.z > lane(1.0).z - 14.0 or f > 60 * 14
		elif not parked:
			parked = true                  # at the kerb: only the street is judged from here on
			hands_off()
			van.global_transform = Transform3D(Basis.IDENTITY, lane(0.86) + Vector3(-2.0, 0.1, 0))
			van.linear_velocity = Vector3.ZERO
		await physics_frame
		record()
		if not away:
			touch += touching(van).size()
		for c in places:
			if is_instance_valid(c):
				last[c] = c.global_position
		if away and places.keys().all(func(c): return not is_instance_valid(c) or c.global_position.distance_to(places[c]) > 35.0):
			free = f / 60.0
			break
	hands_off()
	save_track()
	check(touch == 0, "and nobody touched it on the way out")
	# whoever has left the picture is recycled as always; one that never got away was wedged
	var gone := places.keys().filter(func(c): return not is_instance_valid(c) and last[c].distance_to(places[c]) < 20.0).size()
	check(free >= 0.0 and free < 60.0 and gone == 0, "the street flows again: every waiting car is on its way after %.0f s (< 60), %d of %d given up as wedged" % [free, gone, places.size()])

# --- S3 -------------------------------------------------------------------------------------------
## `wall`: a dead car stands right behind the one that waits, so it cannot give way.
func s3(wall: bool) -> void:
	scene = "S3b" if wall else "S3"
	await clear_street()
	await seat_player(lane(0.62), 0.0)
	var front := prop_car("VH_Sedan_01", lane(0.62) + Vector3(0, 0, 6.6), 0.0)
	var first := arrive(node(0), node(1), node(2), 0.30, 4.0)
	var second := {}
	if wall:
		prop_car("VH_Pickup_01", lane(0.62) + Vector3(0, 0, -17.6), 0.0)
		first["car"].global_position = lane(0.62) + Vector3(0, 0.1, -10.6)
		first["car"].linear_velocity = Vector3.ZERO
	else:
		second = arrive(node(0), node(1), node(2), 0.12, 4.0)
	# patience for this scene: they would go round the standing van before the player moves
	var calm := func() -> void:
		for d in [first, second]:
			if not d.is_empty():
				d["held"] = -1000.0
	var c1: Vehicle = first["car"]
	var touch := 0
	var tight := INF
	for f in 60 * 7:
		calm.call()
		await physics_frame
		record()
	var gap0 := distance(c1, van)
	var z0 := c1.global_position.z
	var forward := 0.0                # how far the car behind drove into the opening gap
	var turned := false
	var goal := lane(0.62) + Vector3(0, 0, 40.0)
	var reached := false
	var back_until := z0
	for f in 60 * 22:
		var t := f / 60.0
		calm.call()
		if not turned:
			# back up 3.5 m, straight, as one does with a car close in front
			steer_player(van.global_position - Vector3(0, 0, 8.0), 1.3, -1)
			if van.global_position.z < lane(0.62).z - 3.2 or t > 8.0:
				turned = true
				back_until = c1.global_position.z
		elif van.global_position.z < front.global_position.z + 7.0:
			var left := lane(0.62) + Vector3(4.0, 0, 0)
			steer_player(Vector3(left.x, 0, van.global_position.z + 5.5), 3.0)
		else:
			steer_player(Vector3(goal.x, 0, van.global_position.z + 8.0), 6.0)
			reached = reached or van.global_position.z > front.global_position.z + 14.0
		await physics_frame
		record()
		touch += touching(van).size()
		if is_instance_valid(c1):
			tight = minf(tight, distance(c1, van))
			if not reached and van.global_position.z < front.global_position.z - 2.5:
				forward = maxf(forward, c1.global_position.z - (back_until if turned else z0))
		if reached:
			break
	hands_off()
	save_track()
	check(gap0 >= CAR_GAP - 0.2, "the car behind waits %.1f m back" % gap0)
	check(touch == 0, "the player backs out and pulls out without touching anybody (%d contact frames, tightest %.1f m)" % [touch, tight])
	check(reached, "and is out on the road")
	if wall:
		check(absf(back_until - z0) < 0.6, "with no room behind it the other car stands still (%.2f m)" % absf(back_until - z0))
	else:
		check(z0 - back_until > 1.0, "the car behind gives room: it backed up %.1f m" % (z0 - back_until))
	check(forward < 0.5, "it does not drive into the gap he opens (%.2f m)" % forward)

# --- S4 -------------------------------------------------------------------------------------------
var _reason := {}
## Why does this car stand? "red", "person", "foreign" (a car that is not traffic), "queue" (resolved further
## ahead) or "" - nothing at all, or a ring of cars that wait for each other.
func reason(d: Dictionary, chain := []) -> String:
	var c: Vehicle = d["car"]
	if chain.has(c):
		return ""
	var a: Vector2i = d["a"]
	var b: Vector2i = d["b"]
	var to_node := WorldLayout.node_pos(b.x, b.y).distance_to(c.global_position)
	if to_node < 18.0 and to_node > 6.5 and not WorldLayout.signal_green(tr.clock, absi(b.y - a.y) > 0):
		return "red"
	var space := w.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.4, 1.0, 9.0)
	q.shape = shape
	q.transform = c.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 1.0, 2.0 + 4.5))
	q.collision_mask = 0b1110
	q.exclude = [c.get_rid()]
	var next := {}
	for hit in space.intersect_shape(q, 16):
		var o: Object = hit["collider"]
		if o is CharacterBody3D:
			return "person"
		if o is Vehicle:
			var e := tr.drivers.filter(func(x): return is_instance_valid(x["car"]) and x["car"] == o)
			if not e.is_empty():
				next = e[0]
			elif absf((c.global_transform.affine_inverse() * (o as Vehicle).global_position).x) < 1.6:
				return "foreign"
	if not next.is_empty():
		if absf((next["car"] as Vehicle).forward_speed) > 0.5:
			return "queue"
		return reason(next, chain + [c])
	# at the line of a green light with the street behind the crossing full is a reason of its own
	if to_node < 18.0 and to_node > 6.5:
		var n: Vector2i = d["next"]
		var beyond := WorldLayout.lane_point(b, n, 14.0 / WorldLayout.PITCH)
		for e in tr.drivers:
			if e != d and is_instance_valid(e["car"]) and (e["car"] as Vehicle).global_position.distance_to(beyond) < 8.0:
				return "exit full" if absf((e["car"] as Vehicle).forward_speed) > 0.5 else reason(e, chain + [c])
	return ""

func s4(secs: float, in_lane := false) -> void:
	scene = "S6" if in_lane else "S4"
	await clear_street()
	# at the kerb, or in the lane at the buyer's door, 13 m behind the crossing: the spot where the tester got stuck
	await seat_player(lane(0.24) if in_lane else lane(0.5) + Vector3(-2.0, 0, 0), 0.0)
	var home := van.global_position
	tr.max_cars = 10
	var cars_env := OS.get_environment("UW_MANNERS_CARS")
	if cars_env.is_valid_int():
		tr.max_cars = int(cars_env)
	var s := {"contacts": 0, "player": 0, "up": 0, "skew": 0, "stand": 0, "popped": 0, "seen": 0, "most": 0}
	var pairs := {}
	var up := {}
	var skew := {}
	var stand := {}
	var why := {}
	var longest := 0.0
	var known := {}
	var km := 0.0
	for f in int(secs * 60.0):
		await physics_frame
		record(30)
		if f % 60 == 0:
			rest_parked()
		var alive := ambient()
		s["most"] = maxi(s["most"], alive.size())
		for d in alive:
			var c: Vehicle = d["car"]
			km += absf(c.forward_speed) / 60.0 / 1000.0
			for o in touching(c):
				var key := [mini(c.get_instance_id(), o.get_instance_id()), maxi(c.get_instance_id(), o.get_instance_id())]
				if now - float(pairs.get(key, -99.0)) > 1.0:
					s["contacts"] += 1
					if o == van:
						s["player"] += 1
					if s["contacts"] <= 12:
						note("contact at %.0f s, %s: %s (%.1f m/s) and %s %s" % [now, c.global_position.snapped(Vector3.ONE * 0.1), c.data.id, c.forward_speed, o.data.id, "traffic" if o.is_in_group(&"traffic") else "not traffic"])
				pairs[key] = now
		if f % 6 != 0:
			continue
		var cam := StreetView.camera_of(tr)
		for id in known.keys():
			if not is_instance_valid(known[id][0]):
				if known[id][1]:
					s["popped"] += 1
					note("a car vanished in view at %.0f s, %s" % [now, known[id][2]])
				known.erase(id)
		for d in alive:
			var c: Vehicle = d["car"]
			var id := c.get_instance_id()
			known[id] = [c, StreetView.sees(cam, c.global_position + Vector3.UP, 110.0), c.global_position.snapped(Vector3.ONE * 0.1)]
			up[id] = float(up.get(id, 0.0)) + 0.1 if wheels_up(c) > 0 else 0.0
			if up[id] >= 2.0 and up[id] < 2.1:
				s["up"] += 1
				note("wheels on the sidewalk for 2 s at %.0f s, %s" % [now, c.global_position.snapped(Vector3.ONE * 0.1)])
			var a: Vector2i = d["a"]
			var b: Vector2i = d["b"]
			var mid_block := minf(WorldLayout.node_pos(a.x, a.y).distance_to(c.global_position), WorldLayout.node_pos(b.x, b.y).distance_to(c.global_position)) > 12.0
			skew[id] = float(skew.get(id, 0.0)) + 0.1 if mid_block and yaw_off(c, b - a) > 25.0 else 0.0
			if skew[id] >= 5.0 and skew[id] < 5.1:
				s["skew"] += 1
				note("across its lane for 5 s at %.0f s, %s" % [now, c.global_position.snapped(Vector3.ONE * 0.1)])
			if absf(c.forward_speed) < 0.3:
				var r := reason(d)
				var g: Array = stand.get(id, [0.0, 0.0])
				g[0] += 0.1
				if r == "":
					g[1] += 0.1
				else:
					g[1] = maxf(0.0, g[1] - 0.1) if r == "queue" else 0.0
				why[r] = float(why.get(r, 0.0)) + 0.1
				longest = maxf(longest, g[1])
				if g[1] >= 30.0 and g[1] < 30.1:
					s["stand"] += 1
					note("30 s without a reason at %.0f s, %s, to %s then %s" % [now, c.global_position.snapped(Vector3.ONE * 0.1), b, d["next"]])
				stand[id] = g
			elif c.forward_speed > 1.5:
				stand[id] = [0.0, 0.0]
	save_track()
	for k in why:
		why[k] = snappedf(why[k], 0.1)
	note("%.0f s, up to %d cars, %.1f km driven; standing time by reason %s; longest without one %.1f s; %s" % [secs, s["most"], km, why, longest, s])
	check(s["most"] >= 5, "the street is alive (up to %d cars, %.1f km)" % [s["most"], km])
	check(s["contacts"] == 0, "no car touches another (%d, %d of them the player's)" % [s["contacts"], s["player"]])
	check(s["up"] == 0, "no car stands or drives on the sidewalk for 2 s (%d)" % s["up"])
	check(s["skew"] == 0, "no car stays across its lane for 5 s (%d)" % s["skew"])
	check(s["stand"] == 0, "nobody stands for 30 s without a red light or a real reason (%d, longest %.0f s)" % [s["stand"], longest])
	check(s["popped"] == 0, "no car vanishes in view (%d)" % s["popped"])
	if in_lane:
		check(van.global_position.distance_to(home) < 0.1, "the van still stands where he left it")

# --- S5 -------------------------------------------------------------------------------------------
func s5() -> void:
	scene = "S5"
	await clear_street()
	await seat_player(lane(0.5) + Vector3(-2.0, 0, 0), 0.0)
	var mid := node(0)
	var cars := []
	var dirs := WorldLayout.DIRS
	var lefts := 0
	for ring in 3:
		for i in 4:
			var from: Vector2i = mid + dirs[i]
			if not WorldLayout.valid_node(from.x, from.y):
				continue
			var into := mid - from
			var turns := [Vector2i(into.y, -into.x), into, Vector2i(-into.y, into.x)]       # left, straight, right
			var to: Vector2i = mid + turns[(ring + i) % 3]
			if not WorldLayout.valid_node(to.x, to.y):
				to = mid + into
			if to == mid + turns[0]:
				lefts += 1
			var d := arrive(from, mid, to, 0.72 - ring * 0.13, 5.0)
			if not d.is_empty():
				cars.append(d["car"])
	var at := WorldLayout.node_pos(mid.x, mid.y)
	var through := {}
	var still := {}
	var longest := 0.0
	var touch := 0
	var done := -1.0
	for f in 100 * 60:
		await physics_frame
		record()
		for d in ambient():
			var c: Vehicle = d["car"]
			if not cars.has(c):
				continue
			touch += touching(c).size()
			if d["a"] == mid and c.global_position.distance_to(at) > 14.0:
				through[c] = true
			var red: bool = d["b"] == mid and not WorldLayout.signal_green(tr.clock, d["a"].x == mid.x)
			if absf(c.forward_speed) < 0.3 and not red and not through.has(c):
				still[c] = float(still.get(c, 0.0)) + 1.0 / 60.0
				longest = maxf(longest, still[c])
			elif c.forward_speed > 1.5:
				still[c] = 0.0
		if cars.all(func(c): return not is_instance_valid(c) or through.has(c)):
			done = f / 60.0
			break
	save_track()
	check(cars.size() >= 9, "%d cars arrive from all sides, %d turn left" % [cars.size(), lefts])
	check(done >= 0.0, "the crossing clears: all through after %.0f s (%d of %d)" % [done, through.size(), cars.size()])
	check(longest < 20.0, "nobody stands at green for more than 20 s (longest %.0f s)" % longest)
	check(touch == 0, "nobody is touched (%d contact frames)" % touch)

# --- S7 -------------------------------------------------------------------------------------------
## Live find F-3-3: the player stands in the oncoming lane and a car pushes him back, bonnet against bonnet, while
## he holds full gas. First the car comes the ordinary way, then it is put right against his bumper.
func s7() -> void:
	scene = "S7"
	await clear_street()
	await seat_player(lane(0.5, true), 0.0)
	var home := van.global_position
	# a sedan, as in the live find: its bumper is 2.46 m from the middle, the old rays started at 2.6 m
	var d := {}
	while d.is_empty() or (d["car"] as Vehicle).data.id != "VH_Sedan_01":
		if not d.is_empty():
			tr.drivers.erase(d)
			(d["car"] as Node).queue_free()
			await frames(2)
		d = arrive(node(1), node(0), node(-1), 0.2, 6.0)
	var c: Vehicle = d["car"]
	var touch := 0
	for f in 8 * 60:
		d["held"] = -1000.0                    # he would go round
		await physics_frame
		record()
		touch += touching(van).size()
	var gap := distance(c, van)
	check(touch == 0 and gap >= CAR_GAP, "an oncoming car stops %.1f m in front of the player's bonnet (%d contact frames)" % [gap, touch])
	d["held"] = 0.0
	var close := func() -> void:
		c.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(van.global_position.x, van.global_position.y, van.global_position.z + box(van).end.z + box(c).end.z + 0.08))
		c.linear_velocity = Vector3.ZERO
		c.angular_velocity = Vector3.ZERO
	close.call()
	var pushed := 0.0
	for f in 8 * 60:
		await physics_frame
		record()
		pushed = maxf(pushed, Vector2(van.global_position.x - home.x, van.global_position.z - home.z).length())
	check(pushed < 0.05, "a car 8 cm from his bumper does not push him (%.1f cm in 8 s)" % (pushed * 100.0))
	# the other lane taken: nothing for him to do but to give way
	var dead := prop_car("VH_Pickup_01", van.global_position + Vector3(-2.0 * WorldLayout.LANE_OFFSET, 0, 5.0), 0.0)
	close.call()
	var z := van.global_position.z
	var back := 0.0
	hands_off()
	Input.action_press("vehicle_accelerate", 1.0)
	for f in 5 * 60:
		await physics_frame
		record()
		back = maxf(back, z - van.global_position.z)
	hands_off()
	save_track()
	check(back < 0.1, "on full gas he is never pushed back (%.2f m)" % back)
	check(van.global_position.z - z > 2.0, "the other one gives way instead (he gets on %.1f m in 5 s)" % (van.global_position.z - z))
	dead.queue_free()

# --- S10 ------------------------------------------------------------------------------------------
## Two of eight runs of S1 ended with a passer-by and a driver waiting for each other, and the whole street behind
## them. Somebody stands right at the bonnet, another car waits behind.
func s10(beside: bool) -> void:
	scene = "S10b" if beside else "S10"
	await clear_street()
	await seat_player(lane(0.85) + Vector3(-2.0, 0, 0), 0.0)
	var d := arrive(node(0), node(1), node(2), 0.45, 0.0)
	var e := arrive(node(0), node(1), node(2), 0.2, 0.0)
	var c: Vehicle = d["car"]
	e["car"].global_position = c.global_position - Vector3(0, 0, 8.0)
	var man := CharacterBody3D.new()
	man.collision_layer = 4
	man.collision_mask = 0
	var body := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	body.shape = capsule
	body.position.y = 0.9
	man.add_child(body)
	w.add_child(man)
	# in the middle, or at the right headlight with the wheels turned towards him (not on his line)
	man.global_position = c.global_position + Vector3(-1.45 if beside else 0.0, 0, box(c).end.z + (0.45 if beside else 0.8))
	if beside:
		c.global_transform = Transform3D(Basis(Vector3.UP, -0.12), c.global_position)
	var touch := 0
	for f in 12 * 60:
		await physics_frame
		record()
		touch += touching(c).size() + (1 if c.get_colliding_bodies().has(man) else 0)
	var gap := man.global_position.z - 0.3 - c.global_position.z - box(c).end.z
	if beside:
		check(gap > 1.0 or c.global_position.z > man.global_position.z, "a passer-by at his headlight does not hold him for ever (%.1f m)" % gap)
	else:
		check(gap > 1.5 and gap < 6.0, "the driver goes back a little from somebody at his bonnet: %.1f m" % gap)
	check(touch == 0 and is_instance_valid(e["car"]), "and touches neither him nor the car behind (%d contact frames)" % touch)
	var z := c.global_position.z
	man.queue_free()
	await frames(6 * 60)
	check(not is_instance_valid(c) or c.global_position.z > z + 10.0 or z > lane(0.8).z, "when the way is free he drives on")
	save_track()

# --- S8 -------------------------------------------------------------------------------------------
## Live find F-2-8: a car nobody sits in stands in the lane just behind a crossing (Sam's car), and traffic drives
## into its tail and shoves it onto the sidewalk. Once in the middle of the lane, once askew and half out of it.
func s8(askew: bool) -> void:
	scene = "S8b" if askew else "S8"
	await clear_street()
	await seat_player(lane(0.85) + Vector3(-2.0, 0, 0), 0.0)
	var parked := prop_car("VH_Sedan_01", lane(0.22) + Vector3(-1.4 if askew else 0.0, 0, 0), deg_to_rad(-14.0 if askew else 0.0))
	parked.add_to_group(&"parked_cars")
	var recycle := tr.recycle_distance
	tr.recycle_distance = 400.0
	await frames(60)
	var home := parked.global_transform
	var cars := []
	var touch := 0
	var moved := 0.0
	var up := 0
	var passed := {}
	var on := {}                      # past it, or down another street because somebody was waiting there already
	for f in 75 * 60:
		if f % 480 == 1 and cars.size() < 5:
			var n := cars.size()
			var from: Vector2i = [node(-1), node(0, 1), node(0, -1), node(-1), node(0, 1)][n]
			var d := arrive(from, node(0), node(1), 0.55, 9.0)
			if not d.is_empty():
				cars.append(d["car"])
				if askew and n == 0:
					# already rolling, on the nearest spot behind it that the spawner accepts
					var spot := parked.global_position * Vector3(0, 0, 1) + Vector3(lane(0.0).x, 0.1, -5.0)
					while spot.z > parked.global_position.z - 40.0 and (tr._occupied(spot, 12.0) if not tr.has_method("_spot_free") else not tr.call("_spot_free", spot, Vector3(0, 0, 1))):
						spot.z -= 0.1
					note("the nearest place a car can appear is %.1f m behind it" % (parked.global_position.z - spot.z))
					d["car"].global_position = spot
					d["a"] = node(0)
					d["b"] = node(1)
					d["next"] = node(2)
					d["car"].linear_velocity = Vector3(0, 0, tr.cruise_speed * 0.8)
		await physics_frame
		record()
		touch += touching(parked).size()
		moved = maxf(moved, Vector2(parked.global_position.x - home.origin.x, parked.global_position.z - home.origin.z).length())
		for d in ambient():
			up = maxi(up, wheels_up(d["car"]))
			if d["a"] == node(0) and d["b"] == node(1) and d["car"].global_position.z > parked.global_position.z + 6.0:
				passed[d["car"]] = true
			if d["a"] == node(0) and d["car"].global_position.distance_to(WorldLayout.node_pos(road, row)) > 27.0:
				on[d["car"]] = true
	tr.recycle_distance = recycle
	save_track()
	check(touch == 0 and moved < 0.05, "nobody drives into a parked car (%d contact frames, moved %.1f cm)" % [touch, moved * 100.0])
	check(cars.size() >= 4 and on.size() == cars.size() and passed.size() >= 2,
		"they get on: %d of %d in 75 s, %d of them round it, the others by another street" % [on.size(), cars.size(), passed.size()])
	check(up == 0, "on the road (at most %d wheels on the sidewalk)" % up)

# --- S9 -------------------------------------------------------------------------------------------
## Live find F-3-8: five cars locked in a crossing for 49 s. Here the street behind it is shut (S9), or a dead car
## stands in the middle of it for half a minute (S9b).
func s9(dead_in_it: bool) -> void:
	scene = "S9b" if dead_in_it else "S9"
	await clear_street()
	var dead: Vehicle = null
	if dead_in_it:
		await seat_player(lane(0.85) + Vector3(-2.0, 0, 0), 0.0)
		dead = prop_car("VH_Taxi_NY_01", WorldLayout.node_pos(road, row), deg_to_rad(35.0))
	else:
		await seat_player((lane(0.2) + lane(0.2, true)) * 0.5, deg_to_rad(-62.0))
	var recycle := tr.recycle_distance
	tr.recycle_distance = 400.0                # the cars of the scene stay, also where he does not look
	var mid := WorldLayout.node_pos(road, row)
	var cars := []
	var cross := []
	for k in [[node(-1), node(1), 0.6], [node(-1), node(1), 0.44], [node(-1), node(1), 0.28],
			[node(0, -1), node(0, 1), 0.6], [node(0, -1), node(0, 1), 0.44], [node(0, 1), node(0, -1), 0.6],
			[node(0, 1), node(1), 0.44], [node(0, 1), node(0, -1), 0.28], [node(0, -1), node(1), 0.28]]:
		var d := arrive(k[0], node(0), k[1], k[2], 5.0)
		if d.is_empty():
			continue
		cars.append(d["car"])
		if k[1] != node(1):
			cross.append(d["car"])
	var touch := 0
	var inside := {}
	var longest := 0.0
	var through := {}
	var clear_at := 30 * 60 if dead_in_it else 0
	var cross_done := -1.0
	var done := -1.0
	for f in 110 * 60:
		if f == clear_at and dead != null:
			dead.queue_free()
			dead = null
		await physics_frame
		record()
		touch += touching(van).size()
		for d in ambient():
			var c: Vehicle = d["car"]
			if not cars.has(c):
				continue
			touch += touching(c).size()
			var rel := c.global_position - mid
			if maxf(absf(rel.x), absf(rel.z)) < WorldLayout.ROAD_HALF and absf(c.forward_speed) < 0.3:
				inside[c] = float(inside.get(c, 0.0)) + 1.0 / 60.0
				if dead == null:
					longest = maxf(longest, inside[c])
			elif c.forward_speed > 1.5:
				inside[c] = 0.0
			if d["a"] == node(0) and rel.length() > 13.0:
				through[c] = true
		if f < clear_at:
			continue
		if cross_done < 0.0 and cross.all(func(c): return not is_instance_valid(c) or through.has(c)):
			cross_done = (f - clear_at) / 60.0
		if cars.all(func(c): return not is_instance_valid(c) or through.has(c)):
			done = (f - clear_at) / 60.0
			break
	tr.recycle_distance = recycle
	save_track()
	check(cars.size() >= 8, "%d cars come to the crossing" % cars.size())
	check(touch == 0, "nobody is touched (%d contact frames)" % touch)
	check(longest < 6.0, "nobody stops in the crossing and shuts it for the others (longest %.1f s)" % longest)
	check(cross_done >= 0.0 and cross_done < 60.0, "the cross traffic keeps flowing: all %d through after %.0f s (< 60)" % [cross.size(), cross_done])
	check(done >= 0.0 and done < 80.0, "and everybody else gets away as well after %.0f s (< 80; %d of %d)" % [done, through.size(), cars.size()])

# --------------------------------------------------------------------------------------------------
func _city(id: String) -> void:
	city = id
	road = 7 if id == "LA" else 3
	row = 3
	van = null
	w = (load("res://Scenes/World/%s_World.tscn" % id) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	screen.add_child(w)
	tr = w.get_node("Traffic") as TrafficSystem
	streamer = w.get_node("WorldStreamer") as WorldStreamer
	tr.max_cars = 0
	var reseed := OS.get_environment("UW_MANNERS_SEED")
	if reseed.is_valid_int():
		tr.rng.seed = int(reseed)
		(w.get_node("Pedestrians") as PedestrianSystem).rng.seed = int(reseed) + 1
	await frames(3)
	(w.get_node("Weather") as Weather).set_rain(0.0)
	(w.get_node("TimeOfDay") as TimeOfDay).day_minutes = 1.0e6
	(w.player.get_node("Health") as DamageReceiver).invulnerable = true
	(w.get_node("Pedestrians") as PedestrianSystem).max_peds = 8
	# only the street is on trial: spare the machine the screens and the sound
	for n in ["HUD", "WorldHUD", "WorldAudio", "CityMap", "StreetEncounters"]:
		if w.get_node_or_null(n) != null:
			w.get_node(n).process_mode = Node.PROCESS_MODE_DISABLED
	w.player.global_position = lane(0.5) + Vector3(-6.0, 0.4, 0)
	for i in 1800:
		await physics_frame
		if i > 30 and streamer.settled():
			break
	for i in 60:
		await physics_frame
	rest_parked()
	var only := OS.get_environment("UW_MANNERS")
	var on := func(s: String) -> bool: return only == "" or only.split(",").has(s)
	print("[GPTEST] == %s, road %d" % [id, road])
	if on.call("S1"):
		await s1()
	if on.call("S2"):
		await s2()
	if on.call("S3"):
		await s3(false)
		await s3(true)
	if on.call("S5"):
		await s5()
	if on.call("S7"):
		await s7()
	if on.call("S8"):
		await s8(false)
		await s8(true)
	if on.call("S10"):
		await s10(false)
		await s10(true)
	if on.call("S9"):
		await s9(false)
		await s9(true)
	if on.call("S4"):
		var t := OS.get_environment("UW_MANNERS_SOAK")
		await s4(float(t) if t.is_valid_float() else 75.0)
	if on.call("S6"):
		var t := OS.get_environment("UW_MANNERS_SOAK")
		await s4(float(t) if t.is_valid_float() else 75.0, true)
	hands_off()
	w.queue_free()
	await frames(10)

## The city of this file when none is chosen by hand; test_traffic_manners_ny.gd plays Brooklyn. One city per file:
## both together come too close to the ten minutes the gate gives a suite.
func home_city() -> String:
	return "LA"

func _run() -> void:
	screen = SubViewport.new()
	screen.size = Vector2i(1920, 1080)
	root.add_child(screen)
	await process_frame
	var only := OS.get_environment("UW_MANNERS_CITY")
	await _city(only if only in ["LA", "NY"] else home_city())
	WorldLayout.set_city("LA")
	print("[GPTEST] RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
