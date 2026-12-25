# UNDERWORLD - the man at the wheel of an ambient car (T-OW-23). TrafficSystem owns the cars, the spawns and
# the crossings; one TrafficPilot drives one car.
#   * He follows a line: the lane, a true arc round the corner, the next lane. Right turns keep off the kerb.
#   * He looks along that line, not along the bonnet: the body of his car is moved down the line and tested
#     against the real outline of every car and person near it. The rays used before T-OW-23 started 2.6 m in
#     front of the middle: whoever was closer than that, or stood diagonally, did not exist and was pushed.
#   * A car that is not traffic (the player's, an abandoned one) gets a whole car length. Once he stands, he
#     does not close up again. When it comes towards him he backs up if there is room, else he stands still.
#   * Somebody a little in the way: he keeps to the other side of his lane. Somebody standing in it: over the
#     other lane, when the whole pass is free, one car at a time, always on the road.
#   * A crossing is entered only when its way through and a place behind it are free (TrafficSystem.may_enter).
class_name TrafficPilot
extends RefCounted

const TURN_IN := 8.0                  # m before the middle of a crossing where a corner starts
const R_RIGHT := TURN_IN - WorldLayout.LANE_OFFSET
const R_LEFT := TURN_IN + WorldLayout.LANE_OFFSET
const V_RIGHT := 4.2                  # m/s round a right / left corner
const V_LEFT := 5.5
const LINE := 7.5                     # m from the middle of a crossing: noses stop here
const BOX_OUT := 8.5                  # m behind the middle where the tail is clear of it
const EASY := 2.5                     # m/s2 he plans to brake with
const GAP_FOREIGN := 5.5              # m to the player's car or one nobody drives: a car length
const GAP_QUEUE := 2.6                # m between two traffic cars
const GAP_PERSON := 3.2
const ELBOW := 0.22                   # m he leaves at the side
const SLOPE := 0.42                   # m sideways per metre driven when he moves over
const SEE_EVERY := 4                  # physics frames between two looks
const MASK := 0b1110                  # players, characters, vehicles (TD-010)

var sys: TrafficSystem
var d: Dictionary
var car: Vehicle
var front := 2.5                      # m from the middle to the bumpers, half the width
var rear := 2.5
var half := 0.95
var path := PackedVector2Array()
var slow := PackedFloat32Array()      # speed limit per path metre
var idx := 0
var at := 0.0                         # metres driven past path[idx]
var lat := 0.0                        # metres right of the line
var goal := 0.0                       # where on the lane he wants to be (0 = its middle, minus = left)
var passing := false
var gap := INF                        # free metres in front of the bumper, along the line
var ahead: Object = null              # who ends them
var ahead_speed := 0.0                # his speed along the line (minus: he is coming)
var nose := INF                       # free metres in front of the bonnet with the wheels as they are
var nose_who: Object = null
var nosed := 0.0                      # s he has been standing with his bonnet up against somebody beside the line
var held: float:                      # s he has been standing behind somebody who does not move
	get: return d["held"]
	set(v): d["held"] = v
var backing := 0.0                    # s left of a reverse
var back_steer := 0.0
var back_room := 0.9                  # m he keeps behind him while he does
var standing := false
var wedged := 0.0                     # s of gas without getting anywhere
var idle := 0.0                       # s since he last got on
var idle_at := Vector2.INF
var last_foreign: Vehicle = null      # the player's / an empty car he stands behind
var foreign_moved := 99.0             # s since that one moved
var claim := Vector2i(-1, -1)         # the crossing he may drive through
var into := Vector2i.ZERO
var out := Vector2i.ZERO
var asked := 0.0                      # s he has been waiting at a green line
var full := 0.0                       # s his way out of the crossing has been full
var retry := 0.0                      # s until he tries the next thing against a standstill
var _key := []
var _bodies := []                     # what he saw: [middle, along, across, half length, half width, node, velocity]
var _tick := 0
static var _sizes := {}

func _init(system: TrafficSystem, driver: Dictionary) -> void:
	sys = system
	d = driver
	car = d["car"]
	_tick = int(car.get_instance_id() >> 4) % SEE_EVERY           # not all on the same frame

## [front, rear, half width] of a body, from its collision hull.
static func size_of(v: Vehicle) -> Array:
	var id: String = v.data.id
	if not _sizes.has(id):
		var s := [2.5, 2.5, 0.95]
		var hull := (v.collision_shape.shape if v.collision_shape != null else null) as ConvexPolygonShape3D
		if hull != null and not hull.points.is_empty():
			var box := AABB(hull.points[0], Vector3.ZERO)
			for p in hull.points:
				box = box.expand(p)
			s = [box.end.z, -box.position.z, box.size.x * 0.5]
		_sizes[id] = s
	return _sizes[id]

static func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

static func right_of(dir: Vector2) -> Vector2:
	return Vector2(-dir.y, dir.x)

# --- the line -------------------------------------------------------------------------------------
func _lane(a: Vector2i, b: Vector2i, from: float, to: float) -> void:
	var dir := Vector2(b - a).normalized()
	var start := flat(WorldLayout.node_pos(a.x, a.y)) + right_of(dir) * WorldLayout.LANE_OFFSET
	var s := from
	while s < to - 0.01:
		path.append(start + dir * s)
		slow.append(99.0)
		s += 1.0

func _corner(a: Vector2i, n: Vector2i, b: Vector2i) -> void:
	var u := Vector2(n - a).normalized()
	var v := Vector2(b - n).normalized()
	if absf(u.dot(v)) > 0.5:
		_lane(a, n, WorldLayout.PITCH - TURN_IN, WorldLayout.PITCH + TURN_IN)
		return
	var is_right := right_of(u).dot(v) > 0.0
	var r := R_RIGHT if is_right else R_LEFT
	var centre := flat(WorldLayout.node_pos(n.x, n.y)) - u * TURN_IN + right_of(u) * WorldLayout.LANE_OFFSET + v * r
	var steps := int(ceil(r * PI / 2.0))
	for k in steps:
		var t := PI / 2.0 * k / steps
		path.append(centre - v * r * cos(t) + u * r * sin(t))
		slow.append(V_RIGHT if is_right else V_LEFT)

func _line() -> void:
	var key := [d.get("from"), d["a"], d["b"], d["next"]]
	if key == _key:
		return
	_key = key
	path.clear()
	slow.clear()
	var a: Vector2i = d["a"]
	var b: Vector2i = d["b"]
	if key[0] is Vector2i:
		_lane(key[0], a, WorldLayout.PITCH - TURN_IN - 8.0, WorldLayout.PITCH - TURN_IN)
		_corner(key[0], a, b)
	else:
		_lane(a, b, -10.0, TURN_IN)
	_lane(a, b, TURN_IN, WorldLayout.PITCH - TURN_IN)
	_corner(a, b, d["next"])
	_lane(b, d["next"], TURN_IN, 56.0)
	idx = -1

func _tangent(i: int) -> Vector2:
	var k := clampi(i, 0, path.size() - 2)
	return (path[k + 1] - path[k]).normalized()

func _find(pos: Vector2) -> void:
	var from := maxi(idx - 3, 0) if idx >= 0 else 0
	var to := mini(idx + 12, path.size()) if idx >= 0 else path.size()
	var best := INF
	for i in range(from, to):
		var q := pos.distance_squared_to(path[i])
		if q < best:
			best = q
			idx = i
	if best > 64.0 and to - from < path.size():
		idx = -1
		_find(pos)
		return
	var t := _tangent(idx)
	at = clampf((pos - path[idx]).dot(t), -1.0, 1.0)
	lat = (pos - path[idx]).dot(right_of(t))

# --- looking --------------------------------------------------------------------------------------
func _look(middle: Vector2, radius: float) -> Array:
	var shape := SphereShape3D.new()
	shape.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, Vector3(middle.x, car.global_position.y + 0.8, middle.y))
	q.collision_mask = MASK
	q.exclude = [car.get_rid()]
	var seen := []
	for hit in car.get_world_3d().direct_space_state.intersect_shape(q, 48):
		var o := hit["collider"] as Node3D
		if o == null:
			continue
		if o is Vehicle:
			var s := size_of(o)
			var along := flat(o.global_basis.z).normalized()
			seen.append([flat(o.global_position) + along * (s[0] - s[1]) * 0.5, along, right_of(along), (s[0] + s[1]) * 0.5, s[2], o, flat(o.linear_velocity)])
		else:
			var v: Variant = o.get("velocity")
			seen.append([flat(o.global_position), Vector2(0, 1), Vector2(1, 0), 0.35, 0.35, o, flat(v) if v is Vector3 else Vector2.ZERO])
	return seen

## Moves the car down its line, over to `side`, `reach` metres far. Returns [free metres in front of the
## bumper, who is there, his speed along the line, metres of line up to him].
func sweep(side: float, reach: float, bodies: Array) -> Array:
	var best := [INF, null, 0.0, INF]
	var last := mini(idx + int(reach), path.size() - 1)
	for b in bodies:
		var person := not (b[5] is Vehicle)
		var room := half + (0.55 if person else ELBOW)
		for j in range(idx + 1, last + 1):
			var s := j - idx - at
			if s - front > best[0] + 2.0:
				break
			var t := _tangent(j)
			var p := path[j] + right_of(t) * move_toward(lat, side, SLOPE * s)
			var rel: Vector2 = b[0] - p
			# whoever is already beside him is no obstacle as long as they do not touch
			var r := room if s > front else half
			if rel.length_squared() > (r + b[3] + 1.0) * (r + b[3] + 1.0):
				continue
			var z: float = rel.dot(b[1])
			var x: float = rel.dot(b[2])
			var near: Vector2 = rel - b[1] * clampf(z, -b[3], b[3]) - b[2] * clampf(x, -b[4], b[4])
			if near.length_squared() < r * r:
				var free := s + near.dot(t) - front
				if free < best[0]:
					best = [free, b[5], (b[6] as Vector2).dot(t), s]
				break
	return best

## The bonnet itself, not the line: metres his front corners get with the wheels as they are now, INF from 3 m on.
func _nose() -> float:
	var axle := flat(car.global_transform * Vector3(0, 0, -1.4))
	var yaw := flat(car.global_basis.z).angle()
	var bend := -tan(deg_to_rad(car.steer_angle_deg)) / 2.95    # wheels left (+) = angle down in the x-z plane
	var r := half * 0.5
	nose_who = null
	for k in 7:
		var dir := Vector2.from_angle(yaw)
		for side in [-r, r]:
			var p: Vector2 = axle + dir * (1.4 + front - r) + right_of(dir) * float(side)
			for b in _bodies:
				var rel: Vector2 = b[0] - p
				var near: Vector2 = rel - b[1] * clampf(rel.dot(b[1]), -b[3], b[3]) - b[2] * clampf(rel.dot(b[2]), -b[4], b[4])
				if near.length_squared() < (r + 0.1) * (r + 0.1):
					nose_who = b[5]
					return maxf(0.0, k * 0.5 - 0.25)
		axle += dir * 0.5
		yaw += bend * 0.5
	return INF

## Room behind the car, up to `far` metres.
func _room_behind(far := 6.0) -> float:
	var back := -flat(car.global_basis.z).normalized()
	var here := flat(car.global_position)
	var free := far
	for b in _look(here + back * (rear + far * 0.5), far * 0.5 + 2.5):
		for k in int(far * 2.0) + 2:
			var s := k * 0.5
			var rel: Vector2 = b[0] - (here + back * (rear - half + s))
			var near: Vector2 = rel - b[1] * clampf(rel.dot(b[1]), -b[3], b[3]) - b[2] * clampf(rel.dot(b[2]), -b[4], b[4])
			if near.length() < half + 0.1:
				free = minf(free, maxf(0.0, s - 0.5))
				break
	var tail := car.global_position + Vector3(0, 0.7, 0) - car.global_basis.z * rear
	for off in [-0.7, 0.7]:
		var from: Vector3 = tail + car.global_basis.x * float(off)
		var hit := car.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - car.global_basis.z * far, 1))
		if not hit.is_empty():
			free = minf(free, from.distance_to(hit["position"]))
	# back onto the sidewalk is no way out
	for k in [1.0, 2.0, 3.0]:
		if k < free and _on_kerb(here + back * (rear + k)):
			free = k - 1.0
			break
	return free

static func _on_kerb(p: Vector2) -> bool:
	return absf(_off(p.x)) > WorldLayout.ROAD_HALF and absf(_off(p.y)) > WorldLayout.ROAD_HALF

static func _off(v: float) -> float:
	return v - (WorldLayout.ORIGIN + WorldLayout.PITCH * roundf((v - WorldLayout.ORIGIN) / WorldLayout.PITCH))

func _foreign(o: Object) -> bool:
	return o is Vehicle and not sys.driven(o)

func _see(speed: float, to_line: float) -> void:
	var reach := clampf(front + GAP_FOREIGN + 4.0 + speed * speed / (2.0 * EASY), 14.0, 42.0)
	if to_line < 12.0:
		reach = maxf(reach, to_line + front + BOX_OUT + LINE + rear + GAP_FOREIGN)
	var mid := path[mini(idx + int(reach * 0.5), path.size() - 1)]
	_bodies = _look(mid, reach * 0.5 + 5.0)
	var free := sweep(0.0, reach, _bodies)
	var mode := TrafficSystem.sabotage()
	if passing:
		# back to his own lane as soon as the other one is behind him
		if free[0] > 7.0 or free[1] == null:
			passing = false
			goal = 0.0
		else:
			free = sweep(goal, reach, _bodies)
	elif free[1] != null and free[2] < 2.0 and mode != "jam" and mode != "push":
		var dodge := goal
		goal = 0.0
		var tries := [dodge] if dodge != 0.0 else []
		tries.append_array([-0.35, -0.7, -1.1, 0.4, 0.8])
		for g: float in tries:
			var other := sweep(g, reach, _bodies)
			if other[1] == null or other[0] > free[0] + 6.0:
				goal = g
				free = other
				break
	else:
		goal = 0.0
	if mode == "push" and free[1] != null and _foreign(free[1]) and free[0] < GAP_FOREIGN + 1.0 and held > 3.0:
		free = [INF, null, 0.0, INF]
	nose = _nose()
	gap = free[0]
	ahead = free[1]
	ahead_speed = free[2]

# --- getting past ---------------------------------------------------------------------------------
## The whole pass on the other lane: free of everybody, nobody coming, and over before the next crossing.
func _try_pass(to_node: float) -> bool:
	var other := ahead as Vehicle
	if other == null:
		return false
	var s := size_of(other)
	var length: float = gap + front + s[0] + s[1] + 9.0
	if length > to_node - LINE:
		if d["next"] - d["b"] != d["b"] - d["a"] or not WorldLayout.signal_green(sys.clock + 5.0, d["a"].x == d["b"].x) or length > to_node + 40.0:
			return false
		if not sys.may_enter(self, 0.0, true):
			return false
	var bodies := _look(path[mini(idx + int(length * 0.5), path.size() - 1)], length * 0.5 + 5.0)
	var side := 0.0
	var tries := [-1.5, -2.0, -2.5, -3.0, -3.5, -4.0, -4.5]
	if TrafficSystem.sabotage() == "kerb":
		tries = [2.5, 3.0, 3.5, 4.0]
	for g: float in tries:
		if g < 0.0 and WorldLayout.LANE_OFFSET + g - half < -WorldLayout.ROAD_HALF + 0.25:
			break
		var hit := sweep(g, length, bodies)
		if hit[1] == null:
			side = g
			break
	if side == 0.0:
		return false
	var dir := _tangent(idx)
	var here := flat(car.global_position)
	var secs: float = length / 3.5
	for v in sys.vehicles():
		if v == car or v == other:
			continue
		var rel := flat(v.global_position) - here
		var along := rel.dot(dir)
		var across := rel.dot(right_of(dir))
		var way := flat(v.linear_velocity).dot(dir)
		if absf(across) < 1.4 and along > gap and along < length + front + 3.0 and way < 1.5 and sys.driven(v):
			return false                       # a queue stands behind him: no place to come back to
		if absf(across + WorldLayout.LANE_OFFSET * 2.0) > 2.2:
			continue
		if absf(along) < front + rear + 2.5 and absf(across + WorldLayout.LANE_OFFSET * 2.0) < 1.5:
			return false                       # somebody stands right beside him: no room to swing out
		if way < -0.4 and along > -4.0 and along < length - way * secs + 6.0:
			return false                       # somebody is coming
		if way > 1.5 and along <= 2.0 and along > -way * 3.0 - 8.0:
			return false                       # somebody is already going past us both
	goal = side
	passing = true
	return true

func _back_up(secs: float, steer: float, need := 1.6) -> bool:
	if _room_behind() < need:
		return false
	back_room = minf(need, 0.9)
	backing = secs
	back_steer = steer
	return true

## Nothing red and nobody he should queue behind, yet he stands: what a driver does about it.
func _sort_out(delta: float, to_node: float) -> void:
	retry -= delta
	if retry > 0.0:
		return
	retry = 0.4
	var other := ahead as Vehicle
	if other == null:
		# for people he waits; one who has run up against his bonnet cannot walk on: he goes back a little
		if ahead is CharacterBody3D and not (ahead is PlayerController) and held > 3.0 and gap < GAP_PERSON - 0.7:
			_back_up(1.2, 0.0, 1.0)
		return
	if _foreign(other):
		if held > 3.0 and foreign_moved > 3.0:
			if gap < 4.0 and _back_up(1.2, 0.0):
				return
			if _try_pass(to_node):
				held = 0.0
		return
	var facing := flat(other.global_basis.z).dot(flat(car.global_basis.z))
	if facing > 0.7 and gap > 0.4:
		return                                     # a queue: the first one has to sort it out
	var his: TrafficPilot = sys.pilot_of(other)
	# nose to nose or across: the one who is past somebody goes on, otherwise the older one
	var mine := car.get_instance_id() < other.get_instance_id()
	if his != null and his.passing != passing:
		mine = passing
	if held > (6.0 if mine else 2.5) and gap < 7.0:
		if _back_up(1.8, 0.0):
			held = 0.0
			retry = 3.0
		elif held > 4.0 and _try_pass(to_node):
			held = 0.0
	elif held > 4.0 and _try_pass(to_node):
		held = 0.0

# --- driving --------------------------------------------------------------------------------------
func _hold(steer := 0.0) -> void:
	# the brake alone would be the reverse gear once he stands
	car.set_controls(0.001, 1.0, steer, 1.0)

func _reverse(speed: float, steer: float) -> void:
	var v := car.forward_speed
	if v > 0.8:
		_hold(steer)
	elif v > -speed:
		car.set_controls(0.0, clampf((v + speed) * 0.7, 0.15, 0.8), steer)
	else:
		car.set_controls(0.0, 0.0, steer)

func drive(delta: float) -> void:
	_line()
	var pos := flat(car.global_position)
	_find(pos)
	var mode := TrafficSystem.sabotage()
	var speed := car.forward_speed
	var a: Vector2i = d["a"]
	var b: Vector2i = d["b"]
	var u := Vector2(b - a)
	var to_node := (flat(WorldLayout.node_pos(b.x, b.y)) - pos).dot(u)
	var to_line := to_node - LINE - front
	if claim == a and a != b and WorldLayout.PITCH - to_node > TrafficSystem.BOX_CLEAR + rear or claim != a and claim != b:
		claim = Vector2i(-1, -1)

	if not is_instance_valid(nose_who):
		nose_who = null
	# 1. what is on the line
	_tick += 1
	gap -= speed * delta
	if not is_instance_valid(ahead):
		ahead = null
		gap = INF
	if _tick % SEE_EVERY == 0:
		_see(maxf(speed, 0.0), to_line if to_line > -1.0 else INF)
	var want := sys.cruise_speed
	for j in range(maxi(idx, 0), mini(idx + 18, path.size())):
		if slow[j] < 90.0:
			want = minf(want, sqrt(slow[j] * slow[j] + 4.4 * maxf(0.0, j - idx - 2.0)))
	if passing:
		want = minf(want, 5.0)
	var foreign := _foreign(ahead)
	var keep := GAP_QUEUE
	if foreign:
		keep = GAP_FOREIGN
	elif ahead != null and not (ahead is Vehicle):
		keep = GAP_PERSON
	elif ahead != null and ahead_speed < -0.3:
		keep = GAP_FOREIGN
	if passing and foreign:
		keep = 1.5                                  # the one he is passing is beside him by now
	if mode == "tailgate":
		keep = 0.3
	if ahead != null:
		var lead := maxf(ahead_speed, 0.0)
		var room := gap - keep
		if ahead_speed < -0.3:
			room -= ahead_speed * ahead_speed / 8.0     # he needs his own way to stop
			if passing and lat > goal + 1.2:
				passing = false                          # not out yet and somebody is coming: he stays where he is
				goal = 0.0
		want = minf(want, sqrt(lead * lead + 2.0 * EASY * maxf(0.0, room)))
		if gap < keep:
			want = minf(want, maxf(0.0, lead - 0.5))

	# a talk is filmed ahead: he waits in front of it (T-CINE-01)
	var stage := TalkStage.road_left(car, path, idx, half)
	if stage < INF:
		want = minf(want, sqrt(2.0 * EASY * maxf(0.0, stage - at - front - 1.0)))

	# 2. the crossing
	var red := false
	var green := mode == "lights" or WorldLayout.signal_green(sys.clock, a.x == b.x)
	if to_line > -0.7 and to_line < maxf(speed * speed / (2.0 * EASY) + 3.0, 6.0):
		red = not green
		if claim == b and red and speed * speed / 10.0 < to_line:
			claim = Vector2i(-1, -1)                 # it changed and he can still stop
		if claim != b and not red:
			into = b - a
			out = d["next"] - b
			if mode == "jam" or mode == "box" or sys.may_enter(self, maxf(to_line, 0.0)):
				claim = b
				asked = 0.0
			elif speed < 1.0:
				asked += delta
		if claim != b:
			want = minf(want, sqrt(2.0 * EASY * maxf(0.0, to_line - 0.15)))
			if red and speed < 1.0 and to_line < 1.5 and not d["stopped_red"]:
				d["stopped_red"] = true
				sys.red_light_stops += 1
			if full > 5.0 and speed < 0.5:
				full = 0.0
				sys.other_way(d)
	else:
		asked = 0.0

	# 3. standing behind somebody
	var stands := absf(speed) < 0.4
	if foreign:
		if last_foreign != ahead:
			last_foreign = ahead
			foreign_moved = 99.0
	elif not is_instance_valid(last_foreign) or last_foreign.global_position.distance_to(car.global_position) > 16.0:
		last_foreign = null
	if last_foreign != null:
		foreign_moved = 0.0 if last_foreign.linear_velocity.length() > 0.15 else foreign_moved + delta
	if ahead != null and stands and absf(ahead_speed) < 0.4 and gap < keep + 4.0 and not (claim != b and to_line > -0.7 and to_line < 1.0):
		held += delta
	elif speed > 1.5:
		held = 0.0
	if standing and not passing and mode != "tailgate" and mode != "push":
		# he does not close up while he waits, and never drives into the gap the player is opening
		if ahead != null and gap < keep + (3.0 if foreign else 1.0) and lead_is_slow():
			want = 0.0
		if last_foreign != null and foreign_moved < 1.5 and mode != "barge" and last_foreign.linear_velocity.length() < 4.0 \
				and (car.global_transform.affine_inverse() * last_foreign.global_position).z > 0.0:
			want = 0.0

	# 4. somebody comes back towards him: give room
	if ahead is Vehicle and ahead_speed < -0.2 and gap < 5.0 and speed < 1.0 and mode != "barge" and mode != "jam" and mode != "tailgate" and mode != "push":
		if _tick % SEE_EVERY == 0:
			d["room"] = _room_behind()
		if float(d.get("room", 0.0)) > 1.0:
			standing = true
			_reverse(clampf(0.6 - ahead_speed, 1.0, 3.5) if gap < 4.2 else 0.8, _steer_back())
			return
		standing = true
		_hold()
		return

	if mode != "jam":
		if held > 2.0 and stands:
			_sort_out(delta, to_node)
		if backing > 0.0:
			backing -= delta
			if _tick % SEE_EVERY == 0 and _room_behind(3.0) < back_room:
				backing = 0.0
			_reverse(1.6, back_steer if back_steer != 0.0 else _steer_back())
			standing = true
			return

	# 5. the wheel
	var look := clampf(3.8 + 0.45 * absf(speed), 4.2, 9.0)
	var j := mini(idx + int(roundf(look + at)), path.size() - 1)
	var aim := path[j] + right_of(_tangent(j)) * move_toward(lat, goal, SLOPE * 1.3 * look)
	var axle := car.global_transform * Vector3(0, 0, -1.4)
	var local := car.global_transform.affine_inverse() * Vector3(aim.x, car.global_position.y, aim.y)
	var turn := atan2(local.x, local.z + 1.4)
	var far := flat(axle).distance_to(aim)
	var steer := clampf(atan(2.0 * 2.95 * sin(turn) / maxf(far, 1.0)) / deg_to_rad(car.data.get_max_steer_deg(speed)), -1.0, 1.0)
	if passing and absf(lat - goal) > 1.0 and not (ahead == null and speed > 4.0):
		# out from behind him: slowly, on full lock, until the bonnet points past him
		want = minf(want, 1.8)
		var swung := flat(car.global_basis.z).angle_to(_tangent(idx)) * signf(lat - goal)
		steer = signf(lat - goal) if swung < 0.6 else 0.0
	if absf(turn) > 1.0:
		steer = signf(turn)
	if want > 0.5 and absf(turn) > 1.0 and speed < 2.0 and mode != "jam":
		# bumped off his line, nose the wrong way: back round instead of over the sidewalk
		if _back_up(1.6, -signf(turn)):
			return
	if absf(turn) > 0.5:
		want = minf(want, 3.0)

	if mode != "tailgate" and mode != "push":
		want = minf(want, sqrt(6.0 * maxf(0.0, nose - 0.6)))
		if passing and stands and nose < 0.9 and foreign_moved > 2.0:
			_back_up(1.3, -steer)                    # too tight to swing out: a bit more run-up
		# two bonnets (or a bonnet and a passer-by who cannot get on) up against each other beside the line: one of them goes back a little and straightens up
		nosed = nosed + delta if stands and nose < 0.9 and not passing and nose_who != null and not (nose_who is PlayerController) and mode != "jam" else 0.0
		var after := 2.0
		if is_instance_valid(nose_who) and nose_who.get_instance_id() < car.get_instance_id():
			after = 4.5
		if nosed > after and not (_foreign(nose_who) and foreign_moved < 2.0):
			nosed = 0.0
			_back_up(1.5, -steer, 0.6)

	# 6. the pedals
	if want < 0.5 and (speed < 1.2):
		standing = true
		_hold(steer)
	else:
		if speed > 1.0:
			standing = false
		var gas := 0.0
		var brake := 0.0
		if speed < want - 0.3:
			gas = clampf((want - speed) * 0.35, 0.15, 0.9)
		elif speed > want + 0.4:
			brake = clampf((speed - want) * 0.6, 0.1, 1.0)
		if ahead != null and speed > 1.0 and speed * speed / 9.0 > gap - 1.0 and ahead_speed < speed - 0.5:
			brake = 1.0
			gas = 0.0
		if brake > 0.0 and speed < 1.1:
			_hold(steer)
		else:
			car.set_controls(gas, brake, steer)

	# 7. gas and no way: a pole, a wall, a kerb
	wedged = wedged + delta if want > 1.0 and absf(speed) < 0.25 else 0.0
	if wedged > 2.0 and mode != "jam":
		wedged = 0.0
		_back_up(1.6, -steer)
	if idle_at.distance_to(pos) > 2.5:
		idle_at = pos
		idle = 0.0
	elif not red:
		idle += delta

func lead_is_slow() -> bool:
	return ahead_speed < 1.0

## Wheels for backing up along the lane.
func _steer_back() -> float:
	var j := maxi(idx - 5, 0)
	var aim := path[j] + right_of(_tangent(j)) * goal
	var local := car.global_transform.affine_inverse() * Vector3(aim.x, car.global_position.y, aim.y)
	if local.z > -1.0:
		return 0.0
	return clampf(atan2(local.x, -local.z) * 1.4, -0.6, 0.6)
