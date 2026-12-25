# UNDERWORLD - wanted level + police response (T-OW-01, M3 P0 "Wanted-Level und Polizei").
# Crimes raise the level (0-5 stars):
#   shots fired near people (civilians or cops within 40 m) -> >= 1
#   a civilian killed -> +1 (>= 2) · a cop killed -> +1 (>= 3) · stealing a car with a driver -> >= 1
# Response: police cruisers (VH_Police_01 on the real vehicle physics) chase the player's position;
# within 22 m (or when the player is on foot and they stop) two officers dismount and engage with
# the gunman brain. Evading: no officer / cruiser within the search radius for `evade_time()`
# seconds clears the level; units far away are recalled.
# T-OW-25: the ladder. One and two stars: officers get out, order him to stop and arrest him (RespawnSystem); they fire
# only at a threat. From three stars on they fire. Hurting an officer or driving off in front of them makes it two.
# Patrol cars: PatrolDriver on a call, ordinary traffic without one; officers walk back to their car before it moves.
# Cruiser spawn (T-OW-11 follow-up, 14.12.): a cruiser used to appear at the first random lane spot
# 90-190 m out, turned straight at the player across the block. Measured: one spawned 91 m away,
# drove 42 m sideways to its first corner and gained only 20 m in 8 s (test_world_systems red once
# T-OW-11 moved the pedestrians the test stands next to). Now every lane 90-190 m out is scored by
# how far the cruiser drives on the streets until it is within 22 m of the player (where it stops
# and the officers get out); it starts on its lane, heading for its first corner, at one of the
# quickest spots. Sabotage UW_WANTED_SABOTAGE=spawn brings the old spawn back (debug builds only).
class_name WantedSystem
extends Node

signal level_changed(stars: int, reason: String)
signal evaded
signal cop_hurt

@export var max_stars := 5
@export var search_radius := 70.0
const COP_SCENE := "res://Scenes/NPC/PT_NPC_Gunman.tscn"

var stars := 0
var unseen_time := 0.0
## Where a unit last saw the player: cruisers search there, not at the live position (evading
## must be possible - test_story_world found the omniscient chase could never be shaken off).
var last_known := Vector3.ZERO
var cruisers: Array = []      # Array[Dictionary] {car, dismounted}
var cops: Array = []          # Array[NPCController]
var rng := RandomNumberGenerator.new()
var _world: WorldRoot
var _streamer: WorldStreamer
var _spawn_cool := 0.0
var _sent := 0                 ## how many have come on foot so far: decides who the next one is

static func sabotage() -> bool:
	return sabotage_mode() == "1"

## UW_WANTED_SABOTAGE (debug builds only): "1" = crimes are not reported, "spawn" = the old
## cruiser spawn (first random spot, turned at the player). T-OW-25 (test_police_ladder): "shoot", "no_story",
## "passive", "no_car", "push", "wedge", "box", "grab".
static func sabotage_mode() -> String:
	return OS.get_environment("UW_WANTED_SABOTAGE").strip_edges() if OS.is_debug_build() else ""

func _ready() -> void:
	rng.seed = 911
	_world = WorldRoot.of(self)
	if _world == null:
		return
	_streamer = _world.get_node_or_null("WorldStreamer") as WorldStreamer
	ArmorFit.warm(["lapd", "fbi"])
	await get_tree().process_frame
	var p := _world.player
	if p != null:
		var wc := p.get_node_or_null("WeaponController")
		if wc != null and wc.has_signal("shot_fired"):
			wc.shot_fired.connect(_on_player_shot)
	var peds := _world.get_node_or_null("Pedestrians") as PedestrianSystem
	if peds != null:
		peds.npc_died.connect(_on_civilian_died)

func _on_civilian_died(_n: NPCController) -> void:
	report("civilian_killed")

func evade_time() -> float:
	return 8.0 + 4.0 * stars

func report(crime: String) -> void:
	if sabotage():
		return
	var before := stars
	match crime:
		"shots_fired":
			stars = maxi(stars, 1)
		"car_jacked":
			stars = maxi(stars, 1)
		"robbery":
			stars = maxi(stars, 2)
		"civilian_killed":
			stars = maxi(stars + 1, 2)
		"cop_killed":
			stars = maxi(stars + 1, 3)
		"cop_assaulted", "fled_by_car":
			stars = maxi(stars, 2)
	stars = mini(stars, max_stars)
	unseen_time = 0.0
	if _world != null:
		last_known = _world.focus_position()
	if stars != before:
		level_changed.emit(stars, crime)

## Story beats set an exact level (T-OW-02, The Raid = 3 stars).
func set_level(n: int, reason: String) -> void:
	if sabotage():
		return
	var before := stars
	stars = clampi(n, 0, max_stars)
	unseen_time = 0.0
	if _world != null:
		last_known = _world.focus_position()
	if stars != before:
		level_changed.emit(stars, reason)

func clear() -> void:
	if stars == 0:
		return
	stars = 0
	level_changed.emit(0, "evaded")
	evaded.emit()

func _on_player_shot(_shot: Dictionary) -> void:
	var p := _world.player
	if p == null:
		return
	for g in [&"pedestrians", &"police"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D and (n as Node3D).global_position.distance_to(p.global_position) < 40.0:
				report("shots_fired")
				return

func units_wanted() -> int:
	return [0, 1, 2, 3, 4, 4][clampi(stars, 0, 5)]

func _physics_process(delta: float) -> void:
	if _world == null or _world.player == null:
		return
	var focus := _world.focus_position()
	cruisers = cruisers.filter(func(d): return is_instance_valid(d["car"]))
	cops = cops.filter(func(c): return is_instance_valid(c))
	_abandoned = _abandoned.filter(func(c): return is_instance_valid(c))
	_order()
	if stars > 0:
		# evasion: anybody of ours close to the player?
		var seen := false
		for d in cruisers:
			if not d["dismounted"] and (d["car"] as Node3D).global_position.distance_to(focus) < search_radius:
				seen = true
		for c in cops:
			if not (c as NPCController).is_dead() and (c as Node3D).global_position.distance_to(focus) < search_radius:
				seen = true
		if seen:
			last_known = focus
		unseen_time = 0.0 if seen else unseen_time + delta
		if unseen_time > evade_time():
			clear()
		_watch_flight(delta)
		_spawn_cool -= delta
		if cruisers.size() < units_wanted() and _spawn_cool <= 0.0:
			_spawn_cool = 3.0
			_spawn_cruiser(focus)
	for d in cruisers.duplicate():
		_drive_cruiser(d, last_known if stars > 0 else focus, delta)
	for c in _abandoned:
		if (c as Node3D).global_position.distance_to(focus) > 120.0:
			(c as Node).queue_free()
	if stars == 0:
		for d in cruisers.duplicate():
			var car: Node3D = d["car"]
			if car.global_position.distance_to(focus) > 90.0:
				car.queue_free()
		for c in cops.duplicate():
			if (c as Node3D).global_position.distance_to(focus) > 90.0:
				(c as Node).queue_free()

const ARRIVE_REACH := 22.0     # the cruiser stops this close to a player on foot (_drive_cruiser)

func _spawn_cruiser(focus: Vector3) -> void:
	if _streamer == null:
		return
	var spot := _old_spawn_spot(focus) if sabotage_mode() == "spawn" else _quick_spawn_spot(focus)
	if spot.is_empty():
		return
	var fwd: Vector3 = spot["fwd"]
	var car := _streamer.make_car("VH_Police_01", Transform3D(Basis.looking_at(-fwd, Vector3.UP), (spot["pos"] as Vector3) + Vector3(0, 0.25, 0)))
	if car == null:
		return
	car.add_to_group(&"police")
	car.add_to_group(&"police_cars")
	_world.vehicles_root.add_child(car)
	for place: StringName in CarCrew.SEATS:                  # T-OW-20: two officers on patrol
		CarCrew.seat(car, {"body": CarCrew.COP, "tints": {}, "key": CarCrew.COP}, null, place)
	cruisers.append({"car": car, "dismounted": false})

func _spawn_ok(pos: Vector3, focus: Vector3) -> bool:
	var dist := pos.distance_to(focus)
	return dist >= 90.0 and dist <= 190.0 and pos.distance_to(last_known) <= 260.0 \
		and _streamer.loaded.has(WorldLayout.cell_of(pos))

## Every lane 90-190 m out, heading for its route's first corner, scored by the street distance
## until the cruiser is within reach of the player; one of the quickest (within 15 %) at random.
func _quick_spawn_spot(focus: Vector3) -> Dictionary:
	var spots: Array = []
	var best := INF
	for i in WorldLayout.ROADS:
		for j in WorldLayout.ROADS:
			var a := Vector2i(i, j)
			for dir in WorldLayout.DIRS:
				var b: Vector2i = a + dir
				if not WorldLayout.valid_node(b.x, b.y):
					continue
				var pos := WorldLayout.lane_point(a, b, 0.5)
				if not _spawn_ok(pos, focus):
					continue
				var fwd := (WorldLayout.node_pos(b.x, b.y) - WorldLayout.node_pos(a.x, a.y)).normalized()
				var wps := route_to(pos, last_known)
				if ((wps[0] as Vector3) - pos).dot(fwd) < 0.0:
					continue           # would have to turn round first: the other lane is the one
				var arrive := arrival_length(pos, wps, last_known, ARRIVE_REACH)
				spots.append({"pos": pos, "fwd": fwd, "arrive": arrive})
				best = minf(best, arrive)
	var quick := spots.filter(func(sp): return float(sp["arrive"]) <= best * 1.15 + 5.0)
	return {} if quick.is_empty() else quick[rng.randi() % quick.size()]

## The pre-T-OW-11 spawn (sabotage only): first random lane spot, turned straight at the player.
func _old_spawn_spot(focus: Vector3) -> Dictionary:
	for attempt in 12:
		var a := Vector2i(rng.randi_range(0, WorldLayout.ROADS - 1), rng.randi_range(0, WorldLayout.ROADS - 1))
		var b := a + WorldLayout.DIRS[rng.randi() % 4]
		if not WorldLayout.valid_node(b.x, b.y):
			continue
		var pos := WorldLayout.lane_point(a, b, 0.5)
		if not _spawn_ok(pos, focus):
			continue
		var fwd := last_known - pos
		fwd.y = 0
		return {"pos": pos, "fwd": fwd.normalized()}
	return {}

const STAND_REACH := 9.5       # m between the middles: he stops this close to a standing car, a car length free
const BACK_OFF := 7.0          # m: closer than this he backs away again
const FLED_AFTER := 1.5        # s of driving off in front of them: two stars
const FLED_REACH := 40.0       # m
const REBOARD := 9.0           # s they have to walk back to their car
var _abandoned: Array = []     # cars whose officers are dead
var _fled := 0.0
var _ordered := false
var _faced := false            # officers have got out for him in this chase
var _slow_for := 0.0           # s his car has been standing

func officers() -> Array:
	return cops.filter(func(c): return is_instance_valid(c) and not c.is_queued_for_deletion() and not (c as NPCController).is_dead())

## Everybody goes home at once (behind the black, after an arrest in a mission).
func recall() -> void:
	for c in cops:
		if is_instance_valid(c):
			(c as Node).queue_free()
	for d in cruisers:
		if is_instance_valid(d["car"]):
			(d["car"] as Node).queue_free()
	cops.clear()
	cruisers.clear()

## The first officer near him says what he wants, and the screen says it too: once per chase.
func _order() -> void:
	if stars == 0:
		_ordered = false
		_faced = false
	if _ordered or stars == 0 or WorldMarker.quiet:
		return
	for c: NPCController in officers():
		if c.arrest_mode and c.global_position.distance_to(_world.focus_position()) < 20.0:
			_ordered = true
			var barks := _world.get_node_or_null("Barks") as BarkSystem
			if barks != null:
				barks.say(c, "cop_order")
			_world.show_notice(UWSettings.text("police_order"), 4.0)
			return

## m/s of whatever he drives (a plane is no rigid body), -1 without one.
static func speed_of(v: Node3D) -> float:
	if v is RigidBody3D:
		return (v as RigidBody3D).linear_velocity.length()
	return -1.0 if v == null else (v as CharacterBody3D).velocity.length() if v is CharacterBody3D else 0.0

func _watch_flight(delta: float) -> void:
	var p := _world.player
	var v := speed_of(p.vehicle)
	_slow_for = _slow_for + delta if v >= 0.0 and v < 1.5 else 0.0
	var near := func(n: Node3D) -> bool: return n.global_position.distance_to(p.vehicle.global_position) < FLED_REACH
	if v > 5.0 and stars == 1 and _faced and (officers().any(near) or cruisers.any(func(d): return near.call(d["car"]))):
		_fled += delta
		if _fled > FLED_AFTER:
			report("fled_by_car")
	else:
		_fled = 0.0

func _officers_out(d: Dictionary) -> void:
	var car: Vehicle = d["car"]
	d["dismounted"] = true
	_faced = true
	d["crew"] = []
	CarCrew.clear(car)
	for side in [-1.0, 1.0]:
		d["crew"].append(_spawn_cop(car.global_transform * Vector3(side * 1.9, 0.3, 0.4)))
	d["away"] = 0.0

## Their car does not move without them. True as soon as somebody sits in it again.
func _officers_back(d: Dictionary, delta: float) -> bool:
	var car: Vehicle = d["car"]
	d["away"] = float(d.get("away", 0.0)) + delta
	var outside := 0
	for c in d.get("crew", []).duplicate():
		if not is_instance_valid(c) or (c as NPCController).is_dead():
			d["crew"].erase(c)
			continue
		var cop := c as NPCController
		cop.arrest_mode = false
		cop.stand_down = true
		var door: Vector3 = car.global_transform * Vector3(1.5 * (1.0 if car.to_local(cop.global_position).x > 0.0 else -1.0), 0.0, 0.3)
		cop.post = door
		var gap := cop.global_position.distance_to(door)
		if gap < 1.3 or float(d["away"]) > REBOARD and gap < 6.0:
			d["crew"].erase(c)
			cop.queue_free()
			d["in"] = int(d.get("in", 0)) + 1
		else:
			outside += 1
	if int(d.get("in", 0)) == 0 or outside > 0 and float(d["away"]) < REBOARD:
		return false
	for c in d["crew"]:
		(c as NPCController).stand_down = false           # too far away: he goes on on foot
	var places := CarCrew.SEATS.keys()
	for k in mini(int(d["in"]), places.size()):
		CarCrew.seat(car, {"body": CarCrew.COP, "tints": {}, "key": CarCrew.COP}, null, places[k])
	d["dismounted"] = false
	d["in"] = 0
	d["crew"] = []
	return true

func _drive_cruiser(d: Dictionary, focus: Vector3, delta: float) -> void:
	var car: Vehicle = d["car"]
	if car.is_wrecked():
		return
	var p := _world.player
	var traffic := _world.get_node_or_null("Traffic") as TrafficSystem
	if p != null and p.vehicle == car:
		cruisers.erase(d)        # the player stole the cruiser
		if traffic != null:
			traffic.release(car)
		CarCrew.clear(car)
		report("cop_assaulted")
		return
	if not d.has("wheel"):
		d["wheel"] = PatrolDriver.new(car)
	var wheel: PatrolDriver = d["wheel"]
	var mode := sabotage_mode()
	var dist := Vector2(focus.x - car.global_position.x, focus.z - car.global_position.z).length()
	var chased := p.vehicle as Vehicle if p != null else null
	var on_foot := p != null and p.vehicle == null
	# --- the officers are out ----------------------------------------------------------------------
	if d["dismounted"]:
		if d.get("crew", []).all(func(c): return not is_instance_valid(c) or (c as NPCController).is_dead()) and int(d.get("in", 0)) == 0:
			car.hold_still(true)
			cruisers.erase(d)
			_abandoned.append(car)
			_spawn_cool = maxf(_spawn_cool, 15.0)
			return
		var leaves := stars == 0 or dist > (45.0 if on_foot else 18.0) and (on_foot or chased == null or chased.linear_velocity.length() > 4.0)
		if leaves != bool(d.get("back", false)):
			d["back"] = leaves
			d["away"] = 0.0
			for c in d["crew"]:
				if is_instance_valid(c):
					(c as NPCController).stand_down = leaves
		if not leaves and int(d.get("in", 0)) == 0 or not _officers_back(d, delta):
			car.hold_still(true)
			return
		d["back"] = false
	# --- no call: he patrols -------------------------------------------------------------------------
	if stars == 0:
		if mode == "box":
			car.hold_still(true)
		elif not d.get("patrol", false):
			d["patrol"] = traffic != null and traffic.adopt(car)
			if not d["patrol"] and not wheel.leave_box(INF, delta):
				car.hold_still(true)
		return
	if d.get("patrol", false):
		d["patrol"] = false
		traffic.release(car)
	# --- there: he stops, they get out ------------------------------------------------------------------
	var stands := chased != null and _slow_for > 0.7 and mode != "push"
	if on_foot and (dist < ARRIVE_REACH or wheel.arrived and dist < 60.0) or stands and (dist < STAND_REACH + 1.0 or wheel.arrived and dist < 30.0):
		if stands and dist < BACK_OFF and float(d.get("backed", 0.0)) < 2.0:
			d["backed"] = float(d.get("backed", 0.0)) + delta
			wheel.back_off()
			return
		if wheel.leave_box(dist, delta):
			return
		car.hold_still(true)
		if car.forward_speed < 2.0:
			d["backed"] = 0.0
			_officers_out(d)
		return
	var top := clampf(dist * 0.6, 6.0, 20.0)
	if stands:
		top = minf(top, sqrt(8.0 * maxf(dist - STAND_REACH, 0.2)))
	wheel.drive(func() -> Array: return route_to(car.global_position, PatrolDriver.on_street(focus)), null if stands else chased, top, delta)

func _node_near(p: Vector3) -> Vector2i:
	return Vector2i(clampi(roundi((p.x - WorldLayout.ORIGIN) / WorldLayout.PITCH), 0, WorldLayout.ROADS - 1),
		clampi(roundi((p.z - WorldLayout.ORIGIN) / WorldLayout.PITCH), 0, WorldLayout.ROADS - 1))

## Street route for a cruiser: nearest intersection, along x to the target's column, along z, then
## straight at the target (cruisers never cut through blocks).
func route_to(from: Vector3, to: Vector3) -> Array:
	var a := _node_near(from)
	var b := _node_near(to)
	var out: Array = []
	out.append(WorldLayout.node_pos(a.x, a.y))
	if a.x != b.x and a.y != b.y:
		out.append(WorldLayout.node_pos(b.x, a.y))
	if a != b:                                    # twice the same crossing sent him back to it first
		out.append(WorldLayout.node_pos(b.x, b.y))
	out.append(to)
	# drop the first node if we are already past it towards the second
	if out.size() > 1:
		var v0: Vector3 = out[0] - from
		var v1: Vector3 = out[1] - from
		if v0.length() < 9.0 or (v0.dot(v1) < 0.0 and v1.length() < (out[1] - out[0]).length()):
			out.pop_front()
	# he is on the street before the last crossing: not past him and back
	if out.size() > 1:
		var last: Vector3 = out[-2]
		var prev: Vector3 = out[-3] if out.size() > 2 else from
		var leg := (last - prev).slide(Vector3.UP)
		var way := (to - prev).slide(Vector3.UP)
		if leg.length() > 9.0:
			var along := way.dot(leg.normalized())
			if along > 0.0 and along < leg.length() and (way - leg.normalized() * along).length() < WorldLayout.ROAD_HALF:
				out.remove_at(out.size() - 2)
	return out

## Ground distance along a route from `from` until it first comes within `reach` of `target`
## (the whole route if it never does).
static func arrival_length(from: Vector3, wps: Array, target: Vector3, reach: float) -> float:
	var t := Vector2(target.x, target.z)
	var p := Vector2(from.x, from.z)
	if p.distance_to(t) <= reach:
		return 0.0
	var l := 0.0
	for w in wps:
		var q := Vector2((w as Vector3).x, (w as Vector3).z)
		var seg_len := p.distance_to(q)
		if seg_len > 0.001:
			var d := (q - p) / seg_len
			var m := (t - p).dot(d)                       # closest approach along this leg
			var h2 := (t - p).length_squared() - m * m
			if h2 <= reach * reach:
				var s := m - sqrt(reach * reach - h2)     # first point within reach
				if s <= seg_len:
					return l + maxf(s, 0.0)
		l += seg_len
		p = q
	return l

## T-CHAR-03: patrolmen with a vest and a pistol; from four stars on every second one is from the FBI, with plates and a rifle.
static func who_comes(level: int, nth: int) -> String:
	return "SK_NPC_FBI_Tactical" if level >= 4 and nth % 2 == 1 else "SK_NPC_Cop_LA"

func _spawn_cop(pos: Vector3) -> NPCController:
	var cop := (load(COP_SCENE) as PackedScene).instantiate() as NPCController
	CombatDB.cast(cop, who_comes(stars, _sent), _sent)
	if cop.profile != null:
		cop.profile.aim_error_deg *= 1.4               # they shoot on the run, in the open street
	_sent += 1
	cop.position = pos
	cop.add_to_group(&"police")
	_world.add_child(cop)
	cops.append(cop)
	cop.died.connect(report.bind("cop_killed"))
	cop.health.damaged.connect(_on_cop_hurt)
	var focus := _world.focus_position()                 # he was called to this man, he does not look for a noise
	cop.last_noise_pos = focus
	cop.last_known_pos = focus
	cop.has_last_known = true
	cop.awareness = 1.0
	cop.rotation.y = atan2(focus.x - pos.x, focus.z - pos.z)
	cop.send_event("heard_gunshot")
	return cop

func _on_cop_hurt(info: DamageInfo) -> void:
	var by := info.source as Node
	if by != null and _world.player != null and (by == _world.player or by == _world.player.vehicle):
		cop_hurt.emit()
		report("cop_assaulted")
