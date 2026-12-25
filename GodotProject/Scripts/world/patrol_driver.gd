# UNDERWORLD - the man at the wheel of a patrol car on a call (T-OW-25). WantedSystem says where to; one PatrolDriver
# drives one car there. Without a call the car is ordinary traffic (TrafficSystem.adopt).
#   * He follows a line along the streets with round corners, slow enough for them. The old one steered at the middle of
#     the next crossing at 8 m/s, cut the corner and hung on a house wall for the rest of the chase.
#   * He goes round what stands in his way and stops when he cannot. Only a car that is moving may be rammed.
#   * Nose at a wall, or the way behind him: he backs out with the wheels turned and goes on.
#   * He never stops in a crossing (leave_box).
class_name PatrolDriver
extends RefCounted

const CORNER := 13.0                  # m radius on the middle of the street; clears the inner kerb by 1.5 m
const V_CORNER := 8.5                 # m/s round it
const REPLAN := 2.5                   # s between two looks at the map
const NEAR_NODE := 17.0               # m: no new line in the middle of a corner
const CLEAR := 3.5                    # m he keeps to what blocks him
const SIDES := [0.0, -2.6, 2.6]       # m beside the line, to get round something
const WEDGED := 0.8                   # s of gas without getting anywhere
const BACK := 1.7                     # s one reverse takes
const MASK := 0b1101                  # world, characters, vehicles (TD-010)
const BOX := 5.5                      # m from the middle of a crossing, both ways: inside it

var car: Vehicle
var line := PackedVector2Array()
var limit := PackedFloat32Array()     # m/s per metre of the line
var idx := 0
var side := 0.0
var free := INF                       # m to what blocks the line
var arrived := false                  # end of the line
var _look := 0
var _plan := 0.0
var _stuck := 0.0
var _back := 0.0
var _back_steer := 0.0
var _kerb_for := 0.0
var _turned := 0.0                    # how far off his line he pointed when he began to back out
var _go := 0.0                        # s he drives forward before he may turn round again
var _tries := 0
var _box_for := 0.0
var _from := Vector2.INF

func _init(of: Vehicle) -> void:
	car = of

static func in_box(c: Vehicle) -> bool:
	var s := TrafficPilot.size_of(c)
	for z: float in [s[0], 0.0, -s[1]]:
		if _box_at(TrafficPilot.flat(c.global_transform * Vector3(0, 0, z))):
			return true
	return false

static func _box_at(p: Vector2) -> bool:
	return absf(TrafficPilot._off(p.x)) < BOX and absf(TrafficPilot._off(p.y)) < BOX

## The nearest point on a street: a car does not follow him into a yard.
static func on_street(p: Vector3) -> Vector3:
	var x := TrafficPilot._off(p.x)
	var z := TrafficPilot._off(p.z)
	if minf(absf(x), absf(z)) < WorldLayout.ROAD_HALF:
		return p
	return Vector3(p.x - x, p.y, p.z) if absf(x) < absf(z) else Vector3(p.x, p.y, p.z - z)

# --- the line -------------------------------------------------------------------------------------
func _lay(wps: Array) -> void:
	line.clear()
	limit.clear()
	idx = 0
	arrived = false
	var pts: Array[Vector2] = [TrafficPilot.flat(car.global_position)]
	var off := on_street(car.global_position) - car.global_position
	if off.length() > 1.0 and not wps.is_empty():                  # from a sidewalk or a yard: onto the street first
		var road := car.global_position + off
		var ahead := ((wps[0] as Vector3) - road).slide(Vector3.UP)
		pts.append(TrafficPilot.flat(road + ahead.normalized() * minf(9.0, ahead.length() * 0.5)))
	for w: Vector3 in wps:
		if pts[-1].distance_to(TrafficPilot.flat(w)) > 1.0:
			pts.append(TrafficPilot.flat(w))
	var at := pts[0]
	for k in range(1, pts.size()):
		var into := (pts[k] - pts[k - 1]).normalized()
		var end := pts[k]
		var turn := 0.0
		if k + 1 < pts.size():
			turn = into.angle_to((pts[k + 1] - pts[k]).normalized())
		var cut := 0.0
		if absf(turn) > 0.15 and absf(turn) < 2.6:
			var room := minf(pts[k].distance_to(pts[k + 1]) * 0.5, maxf(at.distance_to(end) - 1.0, 0.5))
			cut = minf(CORNER * tan(absf(turn) * 0.5), room)
		_straight(at, end - into * cut)
		at = end - into * cut
		if cut > 0.0:
			var r := cut / tan(absf(turn) * 0.5)
			var steps := maxi(int(ceil(r * absf(turn))), 1)
			var v := clampf(V_CORNER * sqrt(r / CORNER), 3.0, V_CORNER)
			for s in range(1, steps + 1):
				var a := turn * s / steps
				var centre := at + into.rotated(PI * 0.5 * signf(turn)) * r
				line.append(centre + (at - centre).rotated(a))
				limit.append(v)
			at = line[-1]

func _straight(a: Vector2, b: Vector2) -> void:
	var l := a.distance_to(b)
	for s in range(1, int(l) + 1):
		line.append(a.move_toward(b, s))
		limit.append(99.0)

func _dir(i: int) -> Vector2:
	var k := clampi(i, 0, line.size() - 2)
	return (line[k + 1] - line[k]).normalized() if line.size() > 1 else TrafficPilot.flat(car.global_basis.z).normalized()

# --- what stands there ----------------------------------------------------------------------------
## Free metres in front of the bumper along the line, moved over to `off`.
func _sweep(off: float, reach: float, chased: Vehicle) -> float:
	var nose: float = TrafficPilot.size_of(car)[0]
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.1, 0.7, 2.4)
	q.shape = box
	q.collision_mask = MASK
	q.exclude = [car.get_rid()]
	var s := nose + 1.6
	while s < nose + reach:
		var j := idx + int(s)
		if j >= line.size():
			break
		var d := _dir(j)
		var p := line[j] + TrafficPilot.right_of(d) * move_toward(0.0, off, 0.42 * s)
		q.transform = Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(p.x, car.global_position.y + 1.0, p.y))
		for hit in car.get_world_3d().direct_space_state.intersect_shape(q, 6):
			var o: Object = hit["collider"]
			if o is Vehicle and (o as Vehicle).linear_velocity.length() > (1.5 if o == chased else 4.0):
				continue
			return maxf(0.0, s - nose - 1.2)
		s += 2.2
	return INF

func room_behind(far := 3.0) -> float:
	var tail: float = TrafficPilot.size_of(car)[1]
	var best := far
	for x in [-0.8, 0.0, 0.8]:
		var from: Vector3 = car.global_transform * Vector3(x, 0.7, -tail + 0.2)
		var q := PhysicsRayQueryParameters3D.create(from, from - car.global_basis.z * (far + 0.2), MASK, [car.get_rid()])
		var hit := car.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			best = minf(best, from.distance_to(hit["position"]) - 0.2)
	return best

# --- pedals ---------------------------------------------------------------------------------------
func hold() -> void:
	car.set_controls(0.001, 1.0, 0.0, 1.0)         # the brake alone would be the reverse gear once he stands

func _reverse(speed: float, steer: float) -> void:
	var v := car.forward_speed
	if v > 0.8:
		car.set_controls(0.001, 1.0, steer, 1.0)
	else:
		car.set_controls(0.0, clampf((v + speed) * 0.9, 0.0, 1.0) if v > -speed else 0.0, steer)

func _roll(want: float, steer: float) -> void:
	var v := car.forward_speed
	if want < 0.5 and v < 1.2:
		car.set_controls(0.001, 1.0, steer, 1.0)
	elif v > want + 0.5:
		car.set_controls(0.001 if v < 1.2 else 0.0, clampf((v - want) * 0.4, 0.05, 1.0), steer)
	else:
		car.set_controls(clampf((want - v) * 0.3, 0.0, 1.0), 0.0, steer)

func back_off(speed := 2.0) -> void:
	if room_behind() > 0.7:
		_reverse(speed, 0.0)
	else:
		hold()

## He is to stop here, but this is a crossing: on to the other side, or back when somebody is in front.
## True while he is still at it.
func leave_box(ahead: float, delta: float) -> bool:
	if WantedSystem.sabotage_mode() == "box":
		return false
	var v := maxf(car.forward_speed, 0.0)
	var f := TrafficPilot.flat(car.global_basis.z).normalized()
	var stop := TrafficPilot.flat(car.global_position) + f * (v * v / 12.0)
	var s := TrafficPilot.size_of(car)
	if not (in_box(car) or v > 1.0 and (_box_at(stop + f * float(s[0])) and not _box_at(stop - f * 4.0))) or _box_for > 8.0:
		if not in_box(car):
			_box_for = 0.0
		return false
	_box_for += delta
	if not in_box(car):                               # he can still stop in front of it
		_roll(0.0, 0.0)
		return true
	if _tries_ahead(f) < 1.5 or ahead < 9.0 or _box_for > 4.0:
		back_off(3.0)
	else:
		_roll(4.5, clampf(f.angle_to(_axis(f)) * -1.5, -1.0, 1.0))
	return true

func _tries_ahead(f: Vector2) -> float:
	var from := car.global_position + Vector3(0, 0.8, 0) + Vector3(f.x, 0, f.y) * float(TrafficPilot.size_of(car)[0])
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(f.x, 0, f.y) * 5.0, MASK, [car.get_rid()])
	var hit := car.get_world_3d().direct_space_state.intersect_ray(q)
	return INF if hit.is_empty() else from.distance_to(hit["position"])

static func _axis(f: Vector2) -> Vector2:
	return Vector2(signf(f.x), 0) if absf(f.x) > absf(f.y) else Vector2(0, signf(f.y))

# --- driving --------------------------------------------------------------------------------------
## `wps`: the streets to him (WantedSystem.route_to), asked for only when a new line is due.
func drive(route: Callable, chased: Vehicle, top: float, delta: float) -> void:
	var here := TrafficPilot.flat(car.global_position)
	var wedge := WantedSystem.sabotage_mode() == "wedge"
	_plan -= delta
	var corner := absf(TrafficPilot._off(here.x)) < NEAR_NODE and absf(TrafficPilot._off(here.y)) < NEAR_NODE
	if line.is_empty() or arrived or _plan <= 0.0 and (not corner or _plan < -4.0):
		_plan = REPLAN
		_lay(route.call())
		if line.size() < 3:
			arrived = true
			hold()
			return
	var best := INF
	for i in range(idx, mini(idx + 14, line.size())):
		var q := here.distance_squared_to(line[i])
		if q < best:
			best = q
			idx = i
	if best > 100.0:
		_plan = minf(_plan, 0.0)
	arrived = idx >= line.size() - 4
	var v := car.forward_speed

	if _back > 0.0 and not wedge:
		var kerb := TrafficPilot._on_kerb(here) or TrafficPilot._on_kerb(TrafficPilot.flat(car.global_transform * Vector3(0, 0, 1.4)))
		if not kerb or _kerb_for > 4.0 or absf(v) < 0.1:
			_back -= delta                             # down from the sidewalk first, slowly as that goes
		_kerb_for += delta
		var points := absf(TrafficPilot.flat(car.global_basis.z).angle_to(_dir(idx + 6)))
		if room_behind() < 0.6 or not kerb and _turned > 1.0 and points < 0.7:
			_back = 0.0                                # round far enough
		_reverse(3.0, _back_steer * (0.3 if kerb else 1.0))
		_go = 1.2
		return

	# the wheel
	var far := clampf(4.5 + 0.5 * absf(v), 5.0, 14.0)
	var j := mini(idx + int(far), line.size() - 1)
	var aim := line[j] + TrafficPilot.right_of(_dir(j)) * side
	var local := car.global_transform.affine_inverse() * Vector3(aim.x, car.global_position.y, aim.y)
	var turn := atan2(local.x, local.z + 1.4)
	var reach := maxf(Vector2(local.x, local.z + 1.4).length(), 1.0)
	var steer := clampf(atan(2.0 * 2.95 * sin(turn) / reach) / deg_to_rad(car.data.get_max_steer_deg(v)), -1.0, 1.0)
	if absf(turn) > 1.0:
		steer = signf(turn)

	# how fast
	var want := top
	for i in range(idx, mini(idx + 45, line.size())):
		if limit[i] < want:
			want = minf(want, sqrt(limit[i] * limit[i] + 9.0 * maxf(0.0, i - idx - 2.0)))
	if absf(turn) > 0.6:
		want = minf(want, 5.0)
	_look += 1
	if _look % 6 == 0:
		_choose(clampf(8.0 + v * v / 9.0, 10.0, 40.0), chased)
	free -= maxf(v, 0.0) * delta
	want = minf(want, sqrt(10.0 * maxf(0.0, free - CLEAR)))

	# no way on
	_go -= delta
	if _from.distance_to(here) > 6.0:
		_from = here
		_tries = 0
	_stuck = _stuck + delta if absf(v) < 0.3 else 0.0
	if not wedge and (_stuck > WEDGED or absf(turn) > 1.2 and v < 2.5 and _go <= 0.0) and room_behind() > 0.9:
		_stuck = 0.0
		_tries += 1
		_kerb_for = 0.0
		_turned = absf(turn)
		_back = BACK + 0.5 * mini(_tries - 1, 3)
		_back_steer = -signf(turn) if absf(turn) > 0.35 else (0.6 if _tries % 2 == 0 else -0.6) * float(_tries > 1)
		_plan = -10.0
		return
	if _stuck > WEDGED:
		want = 3.0                                    # nothing behind him either: turn on the spot as far as it goes
	_roll(want, steer)

## Keeps to the line, or to one side of it when something stands there.
func _choose(reach: float, chased: Vehicle) -> void:
	var best := -INF
	var pick := side
	for off: float in SIDES:
		var f := minf(_sweep(off, reach, chased), 99.0)
		var worth := f - absf(off) - (0.0 if off == side else 1.5)
		if worth > best:
			best = worth
			pick = off
			free = f
	side = pick
