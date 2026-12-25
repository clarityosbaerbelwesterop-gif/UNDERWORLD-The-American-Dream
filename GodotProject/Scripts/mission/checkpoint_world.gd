## T-MIS-10: what the open world looks like at a mission checkpoint, beyond what MissionManager keeps (Jason, his
## rounds, the cargo, the dead): the cars of the mission, the car he came in, the clock and his money.
## restore() puts the cars back whole. One that was moved stands at the kerb between two junctions, in driving
## direction, never in a lane or on a crossing. He stands beside the car he was driving, with the cargo in his hands.
## All of it is JSON: the same data goes into the save file.
class_name CheckpointWorld
extends RefCounted

const KERB := 4.0                 # m from the middle of the road: road edge - 1 m, where the city parks
const CROSSING := 16.0            # m from the middle of a junction to the first place to park
const UNMOVED := 3.0              # m; a car that still stands where the mission put it stays there
const BESIDE := 40.0              # m; the car he got out of and left this close still counts as his
const TALK := 2.2                 # m in front of the one he talks to
const NAME := "CheckpointCar"

static func _at(car: Node3D) -> Array:
	var p := car.global_position
	return [p.x, p.y, p.z, car.global_basis.get_euler().y]

static func snapshot(story: StoryMissions, last_car: Vehicle) -> Dictionary:
	var w := story._world
	var out := {"cars": {}, "cash": w.cash}
	for e in story.current.get("set", []):
		var car := story.set_root.get_node_or_null(String(e.name)) as Vehicle if e.type == "car" else null
		if car != null:
			out.cars[String(e.name)] = _at(car)
	var tod := w.get_node_or_null("TimeOfDay") as TimeOfDay
	if tod != null:
		out.hour = tod.hour
	var ride := w.player.vehicle as Vehicle
	var on_foot := ride == null
	if on_foot and is_instance_valid(last_car) and last_car.global_position.distance_to(w.player.global_position) < BESIDE:
		ride = last_car
	if ride != null and not ride.is_wrecked():
		out.ride = {"model": String(ride.data.id), "node": String(ride.name) if ride.get_parent() in [story.set_root, w] else "",
			"at": _at(ride), "in": not on_foot}
	return out

static func _finite(n: Variant) -> bool:
	return (n is float or n is int) and is_finite(n)

static func _place_ok(at: Variant) -> bool:
	return at is Array and at.size() == 4 and at.all(_finite) and absf(at[0]) < 1400 and absf(at[2]) < 1400 and absf(at[1]) < 100

## A file from before T-MIS-10 has no "world"; a broken one is refused before anything is built.
static func valid(data: Variant, station: Dictionary) -> bool:
	if not data is Dictionary or not data.get("cars", {}) is Dictionary:
		return false
	for id in data.get("cars", {}):
		if not station.set.any(func(e): return e.type == "car" and e.name == id) or not _place_ok(data.cars[id]):
			return false
	if data.has("hour") and (not _finite(data.hour) or data.hour < 0 or data.hour > 24):
		return false
	if data.has("cash") and (not _finite(data.cash) or data.cash < 0 or data.cash > 2147483647):
		return false
	if data.has("ride"):
		var r: Variant = data.ride
		if not r is Dictionary or not r.get("model") is String or not r.get("node") is String or not r.get("in") is bool or not _place_ok(r.get("at")):
			return false
	return true

static func whole(car: Vehicle) -> bool:
	return is_instance_valid(car) and not car.is_queued_for_deletion() and not car.is_wrecked() and CarFire.of(car) == null \
		and car.health >= car.data.max_health * 0.98 and car.global_basis.y.y > 0.8

## Damaged, burnt, overturned or lost cars of the mission are built again from its data.
static func renew_cars(story: StoryMissions) -> void:
	for e in story.current.get("set", []):
		if e.type != "car":
			continue
		var old := story.set_root.get_node_or_null(String(e.name)) as Vehicle
		if old != null and whole(old):
			continue
		if old != null:
			story.set_root.remove_child(old)
			old.queue_free()
		story._build(e)

## Behind the black. `clock` is false when the game was loaded: then the clock of the save counts.
static func restore(story: StoryMissions, data: Dictionary, clock: bool) -> void:
	var w := story._world
	for e in story.current.get("set", []):
		var car := story.set_root.get_node_or_null(String(e.name)) as Vehicle if e.type == "car" else null
		if car != null and data.get("cars", {}).has(e.name):
			_put(w, car, data.cars[e.name], WorldLayout.v3(e.pos), float(e.get("rot", 0.0)))
	var tod := w.get_node_or_null("TimeOfDay") as TimeOfDay
	if clock and tod != null and data.has("hour"):
		tod.set_hour(float(data.hour))
	if data.has("cash") and w.cash != int(data.cash):
		w.cash = int(data.cash)
		w.cash_changed.emit(w.cash, 0, "checkpoint")
	if data.has("ride"):
		var r: Dictionary = data.ride
		var car := _ride(story, r)
		if car != null:
			if car.get_parent() != story.set_root:
				_put(w, car, r.at, Vector3.INF, 0.0)
			if r["in"]:
				_stand_beside(w, car)
	_face_the_talk(story)

static func _ride(story: StoryMissions, r: Dictionary) -> Vehicle:
	var w := story._world
	if r.node != "":
		var own := (story.set_root.get_node_or_null(NodePath(r.node)) if story.set_root.has_node(NodePath(r.node)) else w.get_node_or_null(NodePath(r.node))) as Vehicle
		if whole(own):
			return own
	var mine := story.checkpoint_car
	if whole(mine) and String(mine.data.id) == r.model:
		return mine
	var streamer := w.get_node_or_null("WorldStreamer") as WorldStreamer
	var car := streamer.make_car(r.model, Transform3D(Basis(Vector3.UP, r.at[3]), Vector3(r.at[0], r.at[1] + 0.3, r.at[2]))) if streamer != null else null
	if car == null:
		return null
	if is_instance_valid(mine) and mine.name.begins_with(NAME):
		mine.queue_free()
	car.name = NAME
	w.vehicles_root.add_child(car)
	story.checkpoint_car = car
	return car

static func _put(w: WorldRoot, car: Vehicle, at: Array, home: Vector3, home_yaw: float) -> void:
	var pos := Vector3(at[0], at[1], at[2])
	var spot := Transform3D(Basis(Vector3.UP, home_yaw), home)
	if home == Vector3.INF or Vector2(pos.x - home.x, pos.z - home.z).length() > UNMOVED:
		spot = kerb(w, pos, at[3], car)
	car.global_transform = spot
	car.roll_on(Vector3.ZERO)               # the stop is no crash: Vehicle measures one by the jump in speed
	car.angular_velocity = Vector3.ZERO
	hold(car)
	car.control_override = false
	for socket in [&"Door_FL", &"Door_FR"]:
		if car.doors.has(socket):
			car.close_door(socket)

## Everybody takes his new place in the same step. For the physics Jason crosses the way there at that speed, and a car
## he "runs into" flew off at 100 m/s (M08 after Continue). Until all of them have arrived it touches only the world.
static func hold(car: Vehicle) -> void:
	if car.collision_layer == 0 or OS.is_debug_build() and OS.get_environment("UW_CHECKPOINT_SABOTAGE") == "loose_car":
		return
	var was := [car.collision_layer, car.collision_mask]
	car.collision_layer = 0
	car.collision_mask = was[1] & 1
	for i in 3:
		await car.get_tree().physics_frame
		if not is_instance_valid(car) or not car.is_inside_tree():
			return
	car.collision_layer = was[0]
	car.collision_mask = was[1]

## The free place to park nearest to `pos`. Off the streets (a yard, the farm) the car stays where it was, on its wheels.
static func kerb(w: WorldRoot, pos: Vector3, yaw: float, car: Node3D = null) -> Transform3D:
	var road := Vector2(_line(pos.x), _line(pos.z))
	var off := Vector2(pos.x, pos.z) - road
	var on_x := absf(off.y) <= WorldLayout.ROAD_HALF + 0.5             # on a road that runs along x
	var on_z := absf(off.x) <= WorldLayout.ROAD_HALF + 0.5
	if not WorldLayout.in_district(pos) or not (on_x or on_z):
		return Transform3D(Basis(Vector3.UP, yaw), pos + Vector3.UP * 0.15)
	if on_x and on_z:
		on_x = absf(sin(yaw)) > 0.7
	var side := signf(off.y if on_x else off.x)
	if side == 0.0:
		side = (1.0 if sin(yaw) > 0.0 else -1.0) if on_x else (-1.0 if cos(yaw) > 0.0 else 1.0)
	var along := pos.x if on_x else pos.z
	var from := WorldLayout.ORIGIN + floorf((along - WorldLayout.ORIGIN) / WorldLayout.PITCH) * WorldLayout.PITCH
	from = clampf(from, WorldLayout.ORIGIN, WorldLayout.ORIGIN + WorldLayout.PITCH * (WorldLayout.ROADS - 2))
	var wish := clampf(along - from, CROSSING, WorldLayout.PITCH - CROSSING)
	var heading := (PI * 0.5 if side > 0.0 else -PI * 0.5) if on_x else (0.0 if side < 0.0 else PI)
	var best := Vector3.INF
	for i in 60:
		var t := wish + (i + 1) / 2 * (1.0 if i % 2 == 0 else -1.0)
		if t < CROSSING or t > WorldLayout.PITCH - CROSSING:
			continue
		var p := Vector3(from + t, 0.3, road.y + side * KERB) if on_x else Vector3(road.x + side * KERB, 0.3, from + t)
		if best == Vector3.INF:
			best = p
		if _is_free(w, p, car):
			best = p
			break
	return Transform3D(Basis(Vector3.UP, heading), best)

static func _line(v: float) -> float:
	return WorldLayout.ORIGIN + clampf(roundf((v - WorldLayout.ORIGIN) / WorldLayout.PITCH), 0.0, WorldLayout.ROADS - 1) * WorldLayout.PITCH

static func _is_free(w: WorldRoot, p: Vector3, car: Node3D) -> bool:
	for v in w.get_tree().get_nodes_in_group(&"vehicles"):
		if v != car and v is Node3D and not v.is_queued_for_deletion() and (v as Node3D).global_position.distance_to(p) < 6.0:
			var d: Vector3 = (v as Node3D).global_position - p
			if minf(absf(d.x), absf(d.z)) < 2.0:                # not the car in the next lane
				return false
	return true

## At the door, on the pavement side if it is free.
static func _stand_beside(w: WorldRoot, car: Vehicle) -> void:
	var p := w.player
	var best := car.get_socket(&"SOCKET_Exit_Right")
	var left := car.get_socket(&"SOCKET_Exit_Left")
	if best == null or not car.is_exit_free(&"SOCKET_Exit_Right") and car.is_exit_free(&"SOCKET_Exit_Left"):
		best = left
	p.global_position = best.global_position + Vector3.UP * 0.12
	p.velocity = Vector3.ZERO
	p.facing_yaw = car.global_rotation.y
	if p.camera_rig != null:
		p.camera_rig.set_yaw(p.facing_yaw + PI)

## The step he goes on with is a talk: he stands in front of the other one, not at a car down the street.
static func _face_the_talk(story: StoryMissions) -> void:
	var i := story.manager.checkpoint_index + 1
	if i <= 0 or i >= story.manager.mission.objectives.size():
		return
	var obj := story.manager.mission.objectives[i]
	var who := story.set_root.get_node_or_null(String(obj.get_meta(&"uw_cam_on", ""))) as Node3D
	var p := story._world.player
	if who == null or who is AllyCompanion or obj.has_meta(&"uw_teleport"):
		return
	var way := p.global_position - who.global_position
	way.y = 0.0
	if way.length() > 4.0:
		p.global_position = who.global_position + way.normalized() * TALK + Vector3.UP * 0.1
		p.velocity = Vector3.ZERO
