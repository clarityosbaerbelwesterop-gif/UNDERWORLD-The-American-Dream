## T-OW-18. Drives a car along a fixed route over the street grid: racers, a car to tail, a van that
## brings a crew. The route is a list of intersections; corners are rounded, the speed for every
## metre is worked out beforehand from the bend and the braking distance.
## The caller ticks it every physics frame and owns the car.
class_name RoadDriver
extends RefCounted

const STEP := 3.0            # metres between two route samples
const CORNER := 13.0         # where a corner starts, metres before the intersection
const WIDE := 0.1            # how far inside the middle the turning point of a tight corner may lie
const GRIP := 7.0            # sideways m/s² the driver dares
const BRAKE := 6.5           # m/s² he plans to brake with
const CLEAR := 2.1          # metres from the middle that stay free of the cars parked at both kerbs
const CAR_MASK := 0b1110     # vehicles, characters, police: what he steers around

var car: Vehicle
var points := PackedVector3Array()
var limits := PackedFloat32Array()
var length := 0.0
var node_at := PackedFloat32Array()   # route distance of every intersection in the list
var travelled := 0.0
var cruise := 20.0           # top speed he wants
var stop_at := INF           # route distance where he parks
var resets := 0
var _streamer: WorldStreamer
var _index := 0
var _stuck := 0.0
var _reverse := 0.0
var _offset := 0.0           # metres right of the middle his line runs
var _side := 0.0             # metres he moved over to get past somebody
var _blocked := INF
var _scan := 0.0

## `offset`: metres right of the middle of the road.
func setup(vehicle: Vehicle, streamer: WorldStreamer, nodes: Array, offset := 2.0) -> void:
	car = vehicle
	_streamer = streamer
	_offset = clampf(offset, -CLEAR, CLEAR)
	var path := route(nodes, offset)
	points = path.points
	node_at = path.node_at
	length = (points.size() - 1) * STEP
	_plan()

## Even samples every STEP metres. Returns {"points", "node_at"}.
static func route(nodes: Array, offset := 0.0) -> Dictionary:
	var raw := PackedVector3Array()
	var marks: Array[int] = []
	var at := func(i: int) -> Vector3: return WorldLayout.node_pos(int(nodes[i][0]), int(nodes[i][1]))
	for i in nodes.size():
		var here: Vector3 = at.call(i)
		var into: Vector3 = (here - at.call(i - 1)).normalized() if i > 0 else (at.call(1) - here).normalized()
		var out: Vector3 = (at.call(i + 1) - here).normalized() if i < nodes.size() - 1 else into
		var right_in := Vector3(-into.z, 0, into.x) * offset
		var right_out := Vector3(-out.z, 0, out.x) * offset
		if into.is_equal_approx(out):
			marks.append(raw.size())
			raw.append(here + right_in)
			continue
		var from := here - into * CORNER + right_in
		var to := here + out * CORNER + right_out
		# He swings wide enough to keep the inner kerb (5 m from the middle) clear of his wheels.
		var inside := signf(right_in.dot(out)) if absf(offset) > 0.01 else 0.0
		var swing := minf(1.0, WIDE / absf(offset)) if inside > 0.0 else 1.0
		var bend := here + (right_in + right_out) * swing
		for k in 9:
			if k == 4:
				marks.append(raw.size())
			var t := k / 8.0
			raw.append(from.lerp(bend, t).lerp(bend.lerp(to, t), t))
	var dist := PackedFloat32Array([0.0])
	for i in range(1, raw.size()):
		dist.append(dist[i - 1] + raw[i].distance_to(raw[i - 1]))
	var even := PackedVector3Array()
	var seg := 0
	for k in int(dist[-1] / STEP) + 1:
		var s := k * STEP
		while seg < raw.size() - 2 and dist[seg + 1] < s:
			seg += 1
		even.append(raw[seg].lerp(raw[seg + 1], clampf((s - dist[seg]) / maxf(dist[seg + 1] - dist[seg], 0.001), 0, 1)))
	var node_at := PackedFloat32Array()
	for m in marks:
		node_at.append(dist[m])
	return {"points": even, "node_at": node_at}

func _plan() -> void:
	limits.resize(points.size())
	limits.fill(60.0)
	for i in range(1, points.size() - 1):
		var a := points[i] - points[i - 1]
		var b := points[i + 1] - points[i]
		var turn := absf(a.signed_angle_to(b, Vector3.UP))
		if turn > 0.01:
			limits[i] = clampf(sqrt(GRIP * STEP / turn), 6.5, 60.0)
	for i in range(points.size() - 2, -1, -1):
		limits[i] = minf(limits[i], sqrt(limits[i + 1] * limits[i + 1] + 2.0 * BRAKE * STEP))

func point(s: float) -> Vector3:
	var f := clampf(s, 0.0, length) / STEP
	var i := mini(int(f), points.size() - 2)
	return points[i].lerp(points[i + 1], f - i)

func heading(s: float) -> Vector3:
	var i := clampi(int(s / STEP), 0, points.size() - 2)
	return (points[i + 1] - points[i]).normalized()

func transform_at(s: float, side := 0.0) -> Transform3D:
	var dir := heading(s)
	return Transform3D(Basis.looking_at(-dir, Vector3.UP), point(s) + Vector3(-dir.z, 0, dir.x) * side + Vector3.UP * 0.25)

func finished() -> bool:
	return travelled >= minf(length, stop_at) - STEP * 1.5

func _on_the_map(s: float) -> bool:
	return _streamer == null or _streamer.loaded.has(WorldLayout.cell_of(point(s)))

func tick(delta: float) -> void:
	if not is_instance_valid(car) or car.is_wrecked() or car.driver_out:
		return
	var ground := _on_the_map(travelled)
	if car.freeze:
		# streets that are not loaded have no ground: he goes on without a body until they are back
		travelled = minf(travelled + minf(limits[clampi(int(travelled / STEP), 0, limits.size() - 1)], cruise) * 0.85 * delta, minf(length, stop_at))
		car.global_position = point(travelled) + Vector3.UP * 0.25
		if ground:
			_place(travelled)
		return
	if not ground:
		car.freeze = true
		car.visible = false
		return
	_index = clampi(int(travelled / STEP), 0, points.size() - 2)
	var pos := car.global_position
	var best := INF
	for i in range(_index, mini(_index + 14, points.size())):
		var d := pos.distance_squared_to(points[i])
		if d < best:
			best = d
			_index = i
	travelled = maxf(travelled, _index * STEP)
	var speed := car.forward_speed
	var want := minf(limits[mini(_index + 1, limits.size() - 1)], cruise)
	var left := minf(length, stop_at) - travelled
	want = minf(want, sqrt(maxf(left - 2.0, 0.0) * 2.0 * 4.0))
	_look_ahead(delta, speed)
	if _blocked < 14.0:
		want = minf(want, maxf(3.0, _blocked * 1.1))
	var ahead := travelled + 5.0 + absf(speed) * 0.5
	var goal := transform_at(ahead, _side).origin
	var local := car.global_transform.affine_inverse() * goal
	var steer := clampf(atan2(local.x, maxf(local.z, 0.1)) * 1.6 / deg_to_rad(car.data.get_max_steer_deg(speed)), -1, 1)
	if _reverse > 0.0:
		_reverse -= delta
		car.set_controls(0, 1, -steer)
		return
	var gas := clampf((want - speed) * 0.45, 0.0, 1.0)
	var brake := clampf((speed - want - 0.6) * 0.3, 0.0, 1.0)
	if want < 0.6:
		gas = 0.0
		brake = 1.0 if speed > 0.4 else 0.0
	car.set_controls(gas, brake, steer, 1.0 if want < 0.6 and speed < 1.0 else 0.0)
	_unstick(delta, want, speed, sqrt(best))

func _unstick(delta: float, want: float, speed: float, off_road: float) -> void:
	var trouble := (want > 3.0 and absf(speed) < 1.2) or car.global_basis.y.y < 0.35 or off_road > 11.0
	_stuck = _stuck + delta if trouble else maxf(0.0, _stuck - delta * 2.0)
	if _stuck > 5.5 or (off_road > 11.0 and _stuck > 2.0):
		_place(travelled + STEP)
		resets += 1
	elif _stuck > 1.8 and fmod(_stuck, 2.4) < delta:
		_reverse = 1.1

func _place(s: float) -> void:
	_stuck = 0.0
	_reverse = 0.0
	car.freeze = false
	car.visible = true
	car.global_transform = transform_at(s)
	car.linear_velocity = heading(s) * minf(9.0, limits[clampi(int(s / STEP), 0, limits.size() - 1)])
	car.angular_velocity = Vector3.ZERO
	travelled = s

func _look_ahead(delta: float, speed: float) -> void:
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.1
		_blocked = INF
		var space := car.get_world_3d().direct_space_state
		var reach := 9.0 + absf(speed) * 0.7
		var side := 0.0
		for off: float in [-0.8, 0.0, 0.8]:
			var from := car.global_transform * Vector3(off, 0.7, 2.6)
			var q := PhysicsRayQueryParameters3D.create(from, from + car.global_basis.z * reach, CAR_MASK, [car.get_rid()])
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and from.distance_to(hit.position) < _blocked:
				_blocked = from.distance_to(hit.position)
				side = signf((car.global_transform.affine_inverse() * ((hit.collider as Node3D).global_position)).x)
		if _blocked < INF:
			# local +x is his left: somebody left of the middle is passed on the right
			_side = clampf(_side + (0.9 if side >= 0.0 else -0.9), maxf(-2.6, -CLEAR - _offset), minf(2.6, CLEAR - _offset))
	if _blocked == INF:
		_side = move_toward(_side, 0.0, delta * 1.2)
