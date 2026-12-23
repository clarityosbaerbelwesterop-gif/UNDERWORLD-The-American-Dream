# UNDERWORLD - ambient traffic (T-OW-01, M3 P0 "Verkehr"). Real Vehicles (vehicle.gd physics,
# the catalogue bodies) driven by a lane follower on the WorldLayout grid:
#   * right-hand lanes, random turn at every intersection (no U-turns, never off the grid)
#   * four-way signals (WorldLayout.signal_green) - stop at the line on red/amber
#   * brake for anything in front (cars, the player, pedestrians) with a forward ray fan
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
	for d in drivers.duplicate():
		var car: Vehicle = d["car"]
		var p := _world.player
		var hijacked := p != null and p.vehicle == car
		if hijacked or car.is_wrecked():
			drivers.erase(d)          # the player took it / it is wrecked: no longer ambient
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
		if dist > spawn_max or not _cell_loaded(pos) or _occupied(pos, 12.0):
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
	drivers.append({"car": car, "a": a, "b": b, "next": _choose_next(a, b), "stuck": 0.0, "stopped_red": false, "born": clock})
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

func _occupied(pos: Vector3, r: float) -> bool:
	for d in drivers:
		if is_instance_valid(d["car"]) and (d["car"] as Node3D).global_position.distance_to(pos) < r:
			return true
	for c in get_tree().get_nodes_in_group(&"vehicles"):
		if c is Node3D and (c as Node3D).global_position.distance_to(pos) < r:
			return true
	return false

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
	var pos := car.global_position
	var pa := WorldLayout.node_pos(a.x, a.y)
	var pb := WorldLayout.node_pos(b.x, b.y)
	var seg := pb - pa
	var t := clampf((pos - pa).dot(seg) / seg.length_squared(), 0.0, 1.2)
	var to_node := (1.0 - t) * seg.length()
	var nxt: Vector2i = d["next"]
	if reached_turn(to_node, b - a, nxt - b):
		d["a"] = b
		d["b"] = nxt
		d["next"] = _choose_next(b, nxt)
		d["stopped_red"] = false
		return
	# look-ahead target: on this lane, or (close to the node) on the next lane
	var look := 9.0
	var target: Vector3
	if to_node - look > WorldLayout.INTERSECTION_HALF:
		target = WorldLayout.lane_point(a, b, minf(1.0, t + look / seg.length()))
	else:
		target = WorldLayout.lane_point(b, nxt, clampf((look - to_node + 4.0) / WorldLayout.PITCH, 0.0, 1.0))
	var turning: bool = (d["next"] - b) != (b - a)
	var want := cruise_speed
	if turning and to_node < 25.0:
		want = turn_speed
	# signals: stop line = intersection edge + 1 m
	var along_z := absi(b.y - a.y) > 0
	var stop_dist := to_node - WorldLayout.INTERSECTION_HALF - 1.5
	if sabotage() != "lights" and stop_dist > -0.5 and stop_dist < 22.0 and not WorldLayout.signal_green(clock, along_z):
		if not d["stopped_red"] and stop_dist < 1.0 and car.forward_speed < 1.0:
			d["stopped_red"] = true
			red_light_stops += 1
		want = minf(want, maxf(0.0, (stop_dist - 0.5) * 0.9))
	# obstacles ahead
	var block := _obstacle_distance(car)
	var gap := 5.0
	if sabotage() != "jam":
		gap = _patience(d, car, block, want, delta)
	if float(d.get("back", 0.0)) > 0.0:
		d["back"] = float(d["back"]) - delta
		car.set_controls(0.0, 0.5 if car.forward_speed > -2.0 else 0.0, 0.0)      # brake at a stop = reverse
		return
	if float(d.get("round", 0.0)) > 0.0:
		target = _round_target(d, target, a, b)
	if block < 16.0:
		want = minf(want, maxf(0.0, (block - gap) * 0.8))
	if gap < 5.0:
		want = minf(want, 2.5 if block < 12.0 else 6.0)
	var local := car.global_transform.affine_inverse() * target
	var steer := clampf(atan2(local.x, maxf(local.z, 0.1)) / 0.55, -1.0, 1.0)
	var speed := car.forward_speed
	var throttle := 0.0
	var brake := 0.0
	if speed < want - 0.5:
		throttle = clampf((want - speed) * 0.35, 0.15, 0.9)
	elif speed > want + 0.8:
		brake = clampf((speed - want) * 0.25, 0.1, 1.0)
	if want < 0.3 and speed < 1.0:
		brake = 1.0
	car.set_controls(throttle, brake, steer)
	# stuck recovery (wedged after a crash): despawn if not visible-ish
	if speed < 0.3 and want > 3.0:
		d["stuck"] = float(d["stuck"]) + delta
		if d["stuck"] > 12.0 and car.global_position.distance_to(_world.focus_position()) > 45.0:
			car.queue_free()
	else:
		d["stuck"] = 0.0

## What is a driver to do who stands with nothing red in front of him? Two cars that met in a junction used
## to wait for each other for ever, and the street behind them filled up (T-MIS-07; M07 ended there).
## Behind a queue he waits. Nose to nose with another standing car he feels his way past, and if that does not
## help he backs up. Round a car nobody drives (parked in the lane, or Jason's with Jason in it) he goes over
## the other lane when that is empty. For people on foot he always waits.
## Returns how much room he leaves in front of him.
const NOSE := 2.6                     # ray start in front of the car's middle
func _patience(d: Dictionary, car: Vehicle, block: float, want: float, delta: float) -> float:
	if float(d.get("feel", 0.0)) > 0.0:
		d["feel"] = float(d["feel"]) - delta
		if not (_ahead is Vehicle):
			return 5.0
		return 0.8
	if float(d.get("round", 0.0)) > 0.0:
		var facing := _ahead as Vehicle
		return 0.8 if facing != null and absf(facing.forward_speed) < 0.4 else 5.0
	var standing := absf(car.forward_speed) < 0.4 and block < 6.5 and want > 1.0
	if not standing:
		if absf(car.forward_speed) > 2.0:
			d["held"] = 0.0
		return 5.0
	var other := _ahead as Vehicle
	if other == null or absf(other.forward_speed) > 0.4:
		return 5.0
	d["held"] = float(d.get("held", 0.0)) + delta
	var held: float = d["held"]
	var ambient := drivers.any(func(e): return is_instance_valid(e["car"]) and e["car"] == other)
	if ambient and other.global_basis.z.dot(car.global_basis.z) > 0.75:
		return 5.0                                    # a queue: the first one has to sort it out
	if not ambient and held > 4.0 and _other_lane_free(car, other):
		d["round"] = other.global_position.distance_to(car.global_position) + 9.0
		d["round_from"] = car.global_position
		d["held"] = 0.0
		return 0.8
	# not both at the same moment: the one who has been on the road longer moves first
	var first := 2.5 if car.get_instance_id() < other.get_instance_id() else 5.0
	if held > first + 5.0:
		d["held"] = first - 1.5                       # then feel forward again soon
		if _room_behind(car):
			d["back"] = 1.6
	elif held > first and float(d.get("felt", -99.0)) < clock - 5.0:
		d["felt"] = clock
		d["feel"] = 3.5
	return 5.0

func _clear(car: Vehicle, from: Vector3, to: Vector3, but: Vehicle = null) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [car.get_rid()] if but == null else [car.get_rid(), but.get_rid()]
	q.collision_mask = 0b1110
	return car.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _room_behind(car: Vehicle) -> bool:
	var tail := car.global_position + Vector3(0, 0.8, 0) - car.global_basis.z * NOSE
	return _clear(car, tail, tail - car.global_basis.z * 4.0)

func _other_lane_free(car: Vehicle, other: Vehicle) -> bool:
	var left := car.global_basis.x * WorldLayout.LANE_OFFSET * 2.0
	for off in [-0.9, 0.0, 0.9]:
		var from: Vector3 = car.global_position + Vector3(0, 0.8, 0) + left + car.global_basis.x * float(off) - car.global_basis.z * 3.0
		if not _clear(car, from, from + car.global_basis.z * 38.0, other):
			return false
	return true

## Over the other lane until the standing car is behind him.
func _round_target(d: Dictionary, target: Vector3, a: Vector2i, b: Vector2i) -> Vector3:
	var gone: float = (d["car"] as Vehicle).global_position.distance_to(d["round_from"])
	if gone > float(d["round"]) or (d["a"] != d.get("round_a", d["a"])):
		d["round"] = 0.0
		d.erase("round_a")
		return target
	d["round_a"] = d["a"]
	var dir := Vector3(b.x - a.x, 0.0, b.y - a.y)
	return target + Vector3(dir.z, 0.0, -dir.x) * WorldLayout.LANE_OFFSET * 2.0

var _ahead: Object = null             # what _obstacle_distance found nearest
func _obstacle_distance(car: Vehicle) -> float:
	_ahead = null
	var space := car.get_world_3d().direct_space_state
	var best := INF
	var fwd := car.global_basis.z
	var right := -car.global_basis.x
	for off in [-0.7, 0.0, 0.7]:
		var from: Vector3 = car.global_position + Vector3(0, 0.8, 0) + fwd * 2.6 + right * float(off)
		var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 18.0)
		q.exclude = [car.get_rid()]
		q.collision_mask = 0b1110          # vehicles, characters, NPCs (not the static world)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var dist := from.distance_to(hit["position"])
			if dist < best:
				best = dist
				_ahead = hit["collider"]
	return best
