# UNDERWORLD - ambient traffic (T-OW-01, M3 P0 "Verkehr"). Real Vehicles (vehicle.gd physics,
# the catalogue bodies) driven by a lane follower on the WorldLayout grid:
#   * right-hand lanes, random turn at every intersection (no U-turns, never off the grid)
#   * four-way signals (WorldLayout.signal_green) - stop at the line on red/amber
#   * T-OW-23: the man at the wheel is TrafficPilot (traffic_pilot.gd): he follows a line, looks along it, keeps a
#     car length off the player's car, gives room, and passes over a free lane. Crossings are handed out here.
#   * T-OW-11: street life where the camera looks (StreetView). 75 % of the spawns go to the lane that
#     lies best on the view axis (of 14 candidates, including the approaches along the street);
#     out of sight (round a corner, beside or behind the
#     lens) a car may appear from 35 m, in plain view only from 110 m; cars off the view axis (on a
#     parallel street, far behind) and out of sight (> 60 m) are recycled for the streets in view.
#     At a junction the lane that stays in (or turns into) the picture is preferred.
#     Up to 170 m out, loaded cells only, despawn > 230 m. Same car budget (max_cars) as before.
# A traffic car the player drives into / shoots is just a Vehicle: it can be entered and stolen.
class_name TrafficSystem
extends Node

signal car_spawned(car: Vehicle)

@export var max_cars := 10
@export var spawn_min := 70.0         # pre-T-OW-11 even spread: only for UW_TRAFFIC_SABOTAGE=uniform
@export var spawn_max := 170.0
@export var despawn_distance := 230.0
@export var hidden_spawn_min := 35.0  # T-OW-11: nobody sees the spot (corner, beside / behind the lens)
@export var seen_spawn_min := 110.0   # T-OW-11: the camera sees the spot - appear small, far down the street
@export var view_share := 0.75        # T-OW-11: share of spawns placed by StreetView.affinity
@export var recycle_distance := 60.0  # T-OW-11: farther, off the view axis and unseen - recycle the car
@export var recycle_grace := 10.0     # T-OW-11: a new car is never recycled in its first seconds (no churn)
const KEEP_AFFINITY := 0.1            # T-OW-11: below this (StreetView.affinity) a far, unseen car is recycled
@export var cruise_speed := 11.0      # m/s (~40 km/h city)
@export var turn_speed := 6.0
@export var seed_value := 4242

const BODIES := ["VH_Sedan_01", "VH_Taxi_NY_01", "VH_Pickup_01", "VH_Van_01", "VH_Muscle_01", "VH_Sedan_01"]
var drivers: Array = []               # Array[Dictionary]
var clock := 0.0
var looks := PedLooks.new()
var crew_rng := RandomNumberGenerator.new()   # its own dice: who sits inside never changes where cars appear
var rng := RandomNumberGenerator.new()
var _world: WorldRoot
var _streamer: WorldStreamer
var _spawn_cooldown := 0.0
var red_light_stops := 0              # stats for tests
var _all: Array = []                  # every Vehicle in the world, once per frame
var _all_at := -1
var _wheel := {}                      # instance id of the car -> TrafficPilot, every ambient car
var _pilots := {}                     # Vehicle -> TrafficPilot, those with somebody alive at the wheel
## Story beats that need empty streets (M05: the harbor road is the airstrip): no spawns, and the
## ambient cars are removed.
var suspended := false:
	set(v):
		suspended = v
		if v:
			for d in drivers:
				if is_instance_valid(d["car"]):
					(d["car"] as Node).queue_free()
			drivers.clear()

## Negative controls (debug builds only): UW_TRAFFIC_SABOTAGE=lights (cars ignore red lights),
## =spawn (no ambient car ever spawns; test_world_ny proves the streets are not empty),
## =uniform (the pre-T-OW-11 even spread around Jason; test_street_life sees too few cars in view),
## =approach (omit the approaching lanes from the shortlist),
## =jam (nobody gives way in a junction; test_traffic_jam sees the street fill up),
## T-OW-23 (test_traffic_manners): =tailgate (bumper to bumper behind everybody), =push (after 3 s the player's car
## does not count any more), =barge (no room for somebody who backs out, and into the gap he opens), =box (into the
## crossing whether or not it is free), =kerb (past a standing car on the right, over the sidewalk),
## =popin (cars may appear close in plain view; test_street_life catches the pop-in).
static func sabotage() -> String:
	return OS.get_environment("UW_TRAFFIC_SABOTAGE").strip_edges() if OS.is_debug_build() else ""

func _ready() -> void:
	rng.seed = seed_value
	crew_rng.seed = seed_value + 1
	CarCrew.prepare.call_deferred(self, looks.bodies.keys())
	_world = WorldRoot.of(self)
	if _world != null:
		_streamer = _world.get_node_or_null("WorldStreamer") as WorldStreamer

func active_cars() -> Array:
	return drivers.filter(func(d): return is_instance_valid(d["car"])).map(func(d): return d["car"])

func _physics_process(delta: float) -> void:
	clock += delta
	if _world == null or _streamer == null:
		return
	var focus := _world.focus_position()
	var cam := StreetView.camera_of(self) if sabotage() != "uniform" else null
	# T-OW-10: drop cars freed from outside (cell unload, a script) FIRST - assigning a freed object to
	# a typed `var car: Vehicle` aborts this function before any validity check, every frame, and the
	# whole traffic system stops driving and spawning
	drivers = drivers.filter(func(dd): return is_instance_valid(dd["car"]))
	_pilots.clear()
	var wheel := {}
	for d in drivers:
		var id: int = (d["car"] as Vehicle).get_instance_id()
		wheel[id] = _wheel[id] if _wheel.has(id) else TrafficPilot.new(self, d)
		if not CarCrew.is_dead(d["car"]):
			_pilots[d["car"]] = wheel[id]
	_wheel = wheel
	for d in drivers.duplicate():
		var car: Vehicle = d["car"]
		var p := _world.player
		var hijacked := p != null and p.vehicle == car
		if hijacked or car.is_wrecked():
			drivers.erase(d)          # the player took it / it is wrecked: no longer ambient
			if car.is_in_group(&"police_cars"):
				continue              # WantedSystem sees to the officers (T-OW-25)
			_everybody_out(car, hijacked)
			if not hijacked:
				car.set_controls(0, 1, 0)
			continue
		if CarCrew.is_dead(car):
			# nobody drives: it rolls out where it is (brake at a standstill would mean reverse)
			var rolling := car.forward_speed > 2.5
			car.set_controls(0, 0.4 if rolling else 0.0, 0, 0.0 if rolling else 1.0)
			continue
		var dist := car.global_position.distance_to(focus)
		var stale := cam != null and dist > recycle_distance and clock - float(d.get("born", 0.0)) > recycle_grace \
			and StreetView.affinity(cam, car.global_position, car.global_basis.z) < KEEP_AFFINITY \
			and not StreetView.sees(cam, car.global_position + Vector3(0, 1.0, 0))
		if dist > despawn_distance or stale or not _cell_loaded(car.global_position):
			drivers.erase(d)
			car.queue_free()
			continue
		_drive(d, delta)
	_spawn_cooldown -= delta
	if drivers.size() < max_cars and _spawn_cooldown <= 0.0 and not suspended:
		_spawn_cooldown = 0.35
		_try_spawn(focus)

func _cell_loaded(pos: Vector3) -> bool:
	return _streamer.loaded.has(WorldLayout.cell_of(pos)) and WorldLayout.in_district(pos)

## A random draw out of the 5x5 grid can miss both approaches entirely. Reserve
## two of the usual trials for the block ahead (oncoming) and behind (following).
## Keep the same occupancy, visibility, road bounds and cell checks for both.
static func approach_axis(view: Vector3) -> Vector2i:
	var flat := Vector2(view.x, view.z).normalized()
	if sabotage() == "approach" or maxf(absf(flat.x), absf(flat.y)) < 0.9:
		return Vector2i.ZERO  # no street axis when looking vertically or diagonally
	return Vector2i(roundi(flat.x), roundi(flat.y))

func _try_spawn(focus: Vector3) -> void:
	var mode := sabotage()
	if mode == "spawn":
		return
	if mode == "uniform":
		_try_spawn_uniform(focus)
		return
	var cam := StreetView.camera_of(self)
	var any_spot := rng.randf() >= view_share       # the rest keeps some life all round Jason
	var near := Vector2i(clampi(roundi((focus.x - WorldLayout.ORIGIN) / WorldLayout.PITCH), 0, WorldLayout.ROADS - 1),
		clampi(roundi((focus.z - WorldLayout.ORIGIN) / WorldLayout.PITCH), 0, WorldLayout.ROADS - 1))
	var axis := approach_axis(-cam.global_basis.z) if cam != null and not any_spot else Vector2i.ZERO
	var best := {}
	var best_w := -1.0
	for attempt in 14:
		var a: Vector2i
		var b: Vector2i
		if axis != Vector2i.ZERO and attempt < 2:
			a = near + axis * (2 if attempt == 0 else -1)
			b = near + axis if attempt == 0 else near
		else:
			a = near + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
			b = a + WorldLayout.DIRS[rng.randi() % 4]
		if not WorldLayout.valid_node(a.x, a.y) or not WorldLayout.valid_node(b.x, b.y):
			continue
		var pos := WorldLayout.lane_point(a, b, rng.randf_range(0.25, 0.75))
		var dist := pos.distance_to(focus)
		if dist > spawn_max or not _cell_loaded(pos) or not _spot_free(pos, WorldLayout.node_pos(b.x, b.y) - WorldLayout.node_pos(a.x, a.y)):
			continue
		var seen := StreetView.sees(cam, pos + Vector3(0, 1.0, 0))
		if dist < (seen_spawn_min if seen and mode != "popin" else hidden_spawn_min):
			continue
		var fwd := (WorldLayout.node_pos(b.x, b.y) - WorldLayout.node_pos(a.x, a.y)).normalized()
		var aff := StreetView.affinity(cam, pos, fwd)
		if dist > recycle_distance and aff < KEEP_AFFINITY:
			continue                                 # the recycler would take it straight back
		var w := rng.randf_range(0.8, 1.0) * (1.0 if any_spot else aff)
		if w > best_w:
			best_w = w
			best = {"a": a, "b": b, "pos": pos, "fwd": fwd}
		if any_spot:
			break
	if not best.is_empty():
		_spawn_car(best["a"], best["b"], best["pos"], best["fwd"])

## Pre-T-OW-11 spawn (UW_TRAFFIC_SABOTAGE=uniform): any lane on the whole grid, kept if 70-170 m away.
func _try_spawn_uniform(focus: Vector3) -> void:
	for attempt in 8:
		var a := Vector2i(rng.randi_range(0, WorldLayout.ROADS - 1), rng.randi_range(0, WorldLayout.ROADS - 1))
		var b := a + WorldLayout.DIRS[rng.randi() % 4]
		if not WorldLayout.valid_node(b.x, b.y):
			continue
		var pos := WorldLayout.lane_point(a, b, 0.5)
		var dist := pos.distance_to(focus)
		if dist < spawn_min or dist > spawn_max or not _cell_loaded(pos) or _occupied(pos, 12.0):
			continue
		_spawn_car(a, b, pos, (WorldLayout.node_pos(b.x, b.y) - WorldLayout.node_pos(a.x, a.y)).normalized())
		return

func _spawn_car(a: Vector2i, b: Vector2i, pos: Vector3, fwd: Vector3) -> void:
	var xf := Transform3D(Basis.looking_at(-fwd, Vector3.UP), pos + Vector3(0, 0.25, 0))
	var car := _streamer.make_car(BODIES[rng.randi() % BODIES.size()], xf)
	if car == null:
		return
	car.add_to_group(&"traffic")
	_world.vehicles_root.add_child(car)
	car.linear_velocity = fwd * cruise_speed * 0.8
	var d := {"car": car, "a": a, "b": b, "next": _choose_next(a, b), "held": 0.0, "stopped_red": false, "born": clock}
	drivers.append(d)
	_crew(car)
	car_spawned.emit(car)

## T-OW-20: somebody sits in it. A taxi often has a fare on the way, other cars a passenger now and then.
func _crew(car: Vehicle) -> void:
	CarCrew.seat(car, looks.pick(crew_rng), looks)
	if crew_rng.randf() < 0.3:
		CarCrew.seat(car, looks.pick(crew_rng), looks, CarCrew.PASSENGER)
	car.shot_at.connect(_on_car_shot.bind(car))

func _on_car_shot(zone: StringName, source: Node, car: Vehicle) -> void:
	if zone == &"driver_window" and CarCrew.kill(car):
		var wanted := _world.get_node_or_null("Wanted") as WantedSystem
		if wanted != null and source != null and source == _world.player:
			wanted.report("civilian_killed")

## Whoever is still alive stands in the street and runs; taking the car is a crime somebody saw.
func _everybody_out(car: Vehicle, jacked: bool) -> void:
	var people := CarCrew.clear(car)
	var peds := _world.get_node_or_null("Pedestrians") as PedestrianSystem
	if peds != null:
		for i in people.size():
			var side := 1.0 if i == 0 else -1.0
			peds.put_out(people[i], car.global_transform * Vector3(side * 1.7, 0.0, -1.6), car.global_position)
	if jacked and not people.is_empty():
		var wanted := _world.get_node_or_null("Wanted") as WantedSystem
		if wanted != null:
			wanted.report("car_jacked")

## A patrol car without a call drives like everybody else (T-OW-25): on the street it stands on, the way it points.
func adopt(car: Vehicle) -> bool:
	if suspended or _streamer == null or not _cell_loaded(car.global_position) or drivers.any(func(d): return d["car"] == car):
		return false
	var pos := TrafficPilot.flat(car.global_position)
	var f := TrafficPilot.flat(car.global_basis.z)
	var way := Vector2i(int(signf(f.x)), 0) if absf(f.x) > absf(f.y) else Vector2i(0, int(signf(f.y)))
	if absf(TrafficPilot._off(pos.y if way.x != 0 else pos.x)) > WorldLayout.INTERSECTION_HALF:
		way = Vector2i(0, 1 if f.y >= 0.0 else -1) if way.x != 0 else Vector2i(1 if f.x >= 0.0 else -1, 0)      # across the street
	var n := Vector2i(((pos - Vector2.ONE * WorldLayout.ORIGIN) / WorldLayout.PITCH).round())
	for turned in 2:
		var dist := (pos - TrafficPilot.flat(WorldLayout.node_pos(n.x, n.y))).dot(Vector2(way))
		var a := n if dist > -TrafficPilot.LINE - 1.0 else n - way
		if WorldLayout.valid_node(a.x, a.y) and WorldLayout.valid_node(a.x + way.x, a.y + way.y):
			drivers.append({"car": car, "a": a, "b": a + way, "next": _choose_next(a, a + way), "held": 0.0, "stopped_red": false, "born": clock})
			return true
		way = -way
	return false

func release(car: Vehicle) -> void:
	drivers = drivers.filter(func(d): return d["car"] != car)

func _occupied(pos: Vector3, r: float, in_lane := false) -> bool:
	for c in get_tree().get_nodes_in_group(&"vehicles"):
		if c is Node3D and (c as Node3D).global_position.distance_to(pos) < r and not (in_lane and _at_kerb(c)):
			return true
	return false

## He arrives rolling: not onto the back of a queue or of a car left in the lane.
func _spot_free(pos: Vector3, way: Vector3) -> bool:
	return not (TalkStage.filming() and TalkStage.off_limits(pos, 4.0)) and not _occupied(pos, 12.0) and not _occupied(pos + way.normalized() * 15.0, 7.0, true)

## Parked beside the lanes, not in one (Sam's car stands in the lane: T-OW-23, live find F-2-8).
static func _at_kerb(c: Node3D) -> bool:
	if not (c is Vehicle and c.is_in_group(&"parked_cars")):
		return false
	for k in 2:
		var off := TrafficPilot._off(c.global_position.x if k == 0 else c.global_position.z)
		var side := Vector2(signf(off), 0) if k == 0 else Vector2(0, signf(off))
		if absf(off) < WorldLayout.ROAD_HALF + 1.0 and absf(off) - reach(c, side) < WorldLayout.LANE_OFFSET + 0.7:
			return false
	return true

## Half the length of a car's shadow on the direction `along`.
static func reach(v: Vehicle, along: Vector2) -> float:
	var size := TrafficPilot.size_of(v)
	var f := TrafficPilot.flat(v.global_basis.z).normalized()
	return absf(f.dot(along)) * (size[0] + size[1]) * 0.5 + absf(f.cross(along)) * size[2]

func _choose_next(a: Vector2i, b: Vector2i) -> Vector2i:
	var dir := b - a
	var opts: Array[Vector2i] = []
	for dd in WorldLayout.DIRS:
		if dd == -dir:
			continue
		var n := b + dd
		if WorldLayout.valid_node(n.x, n.y):
			opts.append(n)
	if opts.is_empty():
		return a      # dead end at the map corner: turn around
	var cam := StreetView.camera_of(self) if sabotage() != "uniform" else null
	if cam == null:
		# straight on is twice as likely as a turn
		if opts.has(b + dir) and rng.randf() < 0.5:
			return b + dir
		return opts[rng.randi() % opts.size()]
	# T-OW-11: straight on still counts double, but the lane that stays in (or turns into) the
	# picture is preferred - cars keep to the street the camera looks down instead of leaving it
	var weights: Array[float] = []
	var total := 0.0
	for n in opts:
		var heading := Vector3(n.x - b.x, 0.0, n.y - b.y)
		var w := (2.0 if n == b + dir else 1.0) * (0.25 + StreetView.affinity(cam, WorldLayout.lane_point(b, n, 0.5), heading))
		weights.append(w)
		total += w
	var r := rng.randf() * total
	for k in opts.size():
		r -= weights[k]
		if r <= 0.0:
			return opts[k]
	return opts[opts.size() - 1]

## A right turn joins the outgoing lane before crossing the road centre.
## Waiting for the centre can keep the target behind a car already on its new lane.
static func reached_turn(remaining: float, incoming: Vector2i, outgoing: Vector2i) -> bool:
	var right := Vector2i(-incoming.y, incoming.x)
	return remaining < 1.5 + (WorldLayout.LANE_OFFSET if outgoing == right else 0.0)

func _drive(d: Dictionary, delta: float) -> void:
	var car: Vehicle = d["car"]
	var a: Vector2i = d["a"]
	var b: Vector2i = d["b"]
	var nxt: Vector2i = d["next"]
	var pa := WorldLayout.node_pos(a.x, a.y)
	var seg := WorldLayout.node_pos(b.x, b.y) - pa
	var to_node := seg.length() - (car.global_position - pa).dot(seg.normalized())
	if reached_turn(to_node, b - a, nxt - b):
		d["from"] = a
		d["a"] = b
		d["b"] = nxt
		d["next"] = _choose_next(b, nxt)
		d["stopped_red"] = false
	var pilot: TrafficPilot = _wheel[car.get_instance_id()]
	pilot.drive(delta)
	# hopelessly wedged: taken off the street, but only where nobody sees it go
	if pilot.idle > 40.0 and car.global_position.distance_to(_world.focus_position()) > 35.0 \
			and not StreetView.sees(StreetView.camera_of(self), car.global_position + Vector3(0, 1.0, 0)):
		car.queue_free()

const BOX_CLEAR := 4.5                # m behind the middle of a crossing where a tail is out of the cross lanes

# --- crossings (T-OW-23) --------------------------------------------------------------------------
func vehicles() -> Array:
	if _all_at != Engine.get_physics_frames():
		_all_at = Engine.get_physics_frames()
		_all = get_tree().get_nodes_in_group(&"vehicles").filter(func(v): return v is Vehicle and not v.is_queued_for_deletion())
	return _all

## True for an ambient car with a living driver; everything else that stands in the street is somebody's problem.
func driven(car: Object) -> bool:
	return _pilots.has(car)

func pilot_of(car: Object) -> TrafficPilot:
	return _pilots.get(car)

## Do two ways through the same crossing cut each other? `u` = heading in, `v` = heading out.
static func ways_cross(u1: Vector2i, v1: Vector2i, u2: Vector2i, v2: Vector2i) -> bool:
	if u1 == u2:
		return false                                 # one behind the other
	if v1 == v2:
		return true
	var right1 := v1 == Vector2i(-u1.y, u1.x)
	var right2 := v2 == Vector2i(-u2.y, u2.x)
	if right1 or right2:
		return false
	return not (u1 == -u2 and v1 == u1 and v2 == u2)  # oncoming, both straight on

## Room for a car of `length` in the lane b->n behind the crossing, `more` cars before him. Whatever stands in
## that lane with any part of its body shuts it, a van across the road too (live find F-3-8); cars on their
## way to such an end of the road will stand there before him.
func exit_free(b: Vector2i, n: Vector2i, length: float, more := 0) -> bool:
	var from := TrafficPilot.flat(WorldLayout.node_pos(b.x, b.y))
	var dir := Vector2(n - b)
	var right := TrafficPilot.right_of(dir)
	var room := INF
	var end := INF
	var rolling: Array[float] = []
	for v: Vehicle in vehicles():
		var rel := TrafficPilot.flat(v.global_position) - from
		if rel.length_squared() > 2500.0 or absf(rel.dot(right) - WorldLayout.LANE_OFFSET) > 0.9 + reach(v, right):
			continue
		var along := rel.dot(dir)
		if along <= 3.0:
			continue
		if TrafficPilot.flat(v.linear_velocity).dot(dir) >= 1.5:
			rolling.append(along)
			continue
		end = minf(end, along)
		# behind somebody who drives he may close up; behind an empty car or the player he keeps his distance
		var need := TrafficPilot.BOX_OUT + 1.5 if driven(v) else BOX_CLEAR + TrafficPilot.GAP_FOREIGN
		room = minf(room, along - reach(v, dir) - need)
	for s in rolling:
		if s < end:
			more += 1
	return room >= length + more * 7.6

## A driver at a green line asks for the crossing. No, while somebody whose way cuts his is in it, while he
## could not leave it at the other end, or while something stands in it.
func may_enter(p: TrafficPilot, to_line := 0.0, over := false) -> bool:
	var b: Vector2i = p.d["b"]
	var u: Vector2i = b - p.d["a"]
	var v: Vector2i = p.d["next"] - b
	var more := 0
	for q: TrafficPilot in _pilots.values():
		if q == p:
			continue
		if q.claim == b:
			if ways_cross(u, v, q.into, q.out):
				return false
			if q.out == v and (TrafficPilot.flat(q.car.global_position) - TrafficPilot.flat(WorldLayout.node_pos(b.x, b.y))).dot(Vector2(v)) <= 3.0:
				more += 1                            # beyond that exit_free sees him
		elif q.asked > 8.0 and q.asked > p.asked and q.d["b"] == b and ways_cross(u, v, q.into, q.out):
			return false                             # he has let enough others go first
	var length := p.front + p.rear
	var stuck := not over and p.ahead != null and p.ahead_speed < 1.0 and p.gap < to_line + TrafficPilot.LINE + TrafficPilot.BOX_OUT + length
	if stuck or not exit_free(b, p.d["next"], length, more):
		p.full += get_physics_process_delta_time()
		return false
	p.full = 0.0
	return true

## The street he wanted to take is full: he takes another one that is not.
func other_way(d: Dictionary) -> void:
	var b: Vector2i = d["b"]
	for dd in WorldLayout.DIRS:
		var n := b + dd
		if n != d["next"] and n != d["a"] and WorldLayout.valid_node(n.x, n.y) and exit_free(b, n, 5.5):
			d["next"] = n
			return
