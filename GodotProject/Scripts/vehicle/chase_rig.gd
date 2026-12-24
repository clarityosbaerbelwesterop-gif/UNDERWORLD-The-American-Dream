# UNDERWORLD - chase camera of every car and motorcycle (T-CAM-01). Vehicle owns one and calls snap() / update().
#   The lens wants to be `cam_distance` behind the car, high enough to look over its roof, and follows softly.
#   From a free point above the roof it only goes as far back as nothing solid (World, other Vehicles) is in the
#   way: at a wall it comes closer and higher at once, and eases back when the way is free again.
#   Looking around: mouse or right stick turn it round the car; it swings back behind once he drives on.
class_name ChaseRig
extends Node

const RISE := 0.35            # above the travelling height when it is right over the car
const EASE_OUT := 3.0         # 1/s, way back to full distance
const EASE_SPEED := 5.0       # m/s at most
const MAX_LAG := 4.0          # metres the lens may trail behind its place (a teleport is no camera ride)
const ROAD_SEEN := 20.0       # metres ahead from which on the road shows over the roof
const LOOK_AHEAD_CLOSE := 9.0 # right over the car it looks this far down the road, not at the roof
const ORBIT_HOLD := 1.2       # seconds without look input before it swings back (only while rolling)
const ORBIT_RETURN := 2.5     # 1/s
const ORBIT_ROLL := 3.0       # m/s
const PITCH_DOWN := deg_to_rad(40.0)

var car: Vehicle
var cam: Camera3D
var orbit := Vector2.ZERO     # x = yaw round the car, y = + looks down from higher
var stretch := 1.0            # 0 = right over the roof, 1 = full distance
var _guard := LensGuard.new()
var _pos := Vector3.ZERO      # where the lens would like to be, following softly
var _mouse := Vector2.ZERO
var _idle := 0.0
var _on_foot: CameraRig       # the driver's own camera: his mouse and stick settings
var _roof := 0.0              # hull in car space
var _tail := 0.0
var _height := 2.2
var _distance := 6.0

static func fit(v: Vehicle, camera: Camera3D) -> ChaseRig:
	var r := ChaseRig.new()
	r.name = "ChaseRig"
	r.car = v
	r.cam = camera
	v.add_child(r)
	return r

func _ready() -> void:
	set_process_unhandled_input(false)
	_measure()

func _exit_tree() -> void:
	_guard.release()

## Roof, tail and the height from which one sees the road over the roof, from the car's own hull.
func _measure() -> void:
	var into := car.global_transform.affine_inverse()
	var hull := PackedVector3Array()
	for n in car.find_children("*", "CollisionShape3D", true, false):
		var cs := n as CollisionShape3D
		if cs.shape is ConvexPolygonShape3D:
			for q: Vector3 in (cs.shape as ConvexPolygonShape3D).points:
				hull.append(into * (cs.global_transform * q))
	for q in hull:
		_roof = maxf(_roof, q.y)
		_tail = maxf(_tail, -q.z)
	var front := 0.0
	for q in hull:
		if q.y > _roof * 0.92:
			front = maxf(front, q.z)
	# a rider is taller than his motorcycle
	var seat := car.get_socket(Vehicle.SEAT_SOCKET)
	if seat != null:
		_roof = maxf(_roof, (into * seat.global_position).y + 0.75)
	_distance = maxf(car.data.cam_distance, _tail + 3.2)
	_height = maxf(car.data.cam_height, _roof * (_distance + ROAD_SEEN) / (ROAD_SEEN - front) + 0.05)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _on_foot != null and cam.is_current() \
			and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or not _on_foot.require_mouse_capture):
		_mouse += (event as InputEventMouseMotion).relative

## Flat unit vector from the lens towards what lies ahead.
func _view() -> Vector3:
	var fwd := car.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	return fwd.rotated(Vector3.UP, orbit.x)

func _target() -> Vector3:
	var flat := _distance * cos(orbit.y)
	return car.global_position - _view() * flat + Vector3.UP * (_height + _distance * sin(orbit.y))

## At once in its place: getting in, a new game, a film gives the picture back.
func snap() -> void:
	orbit = Vector2.ZERO
	_mouse = Vector2.ZERO
	_idle = 0.0
	_on_foot = (car.driver as PlayerController).camera_rig if car.driver is PlayerController else null
	set_process_unhandled_input(_on_foot != null)
	_pos = _target()
	_place(-1.0)

func update(delta: float) -> void:
	_look_around(delta)
	var to := _target()
	_pos = _pos.lerp(to, 1.0 - exp(-car.data.cam_follow_rate * delta))
	if not LensGuard.sabotaged("chase"):
		_pos = to + (_pos - to).limit_length(MAX_LAG)
	var t := clampf(absf(car.forward_speed) / maxf(car.data.top_speed, 0.1), 0.0, 1.0)
	cam.fov = lerpf(car.data.cam_fov, car.data.cam_fov_at_top_speed, t) + UWSettings.fov_offset()
	_place(delta)

## Same mouse, stick speed and inversion as on foot. The trailing of the lens turns with it.
func _look_around(delta: float) -> void:
	var look := Vector2.ZERO
	if is_instance_valid(_on_foot) and car.driver != null and cam.is_current():
		look = Input.get_vector("look_left", "look_right", "look_down", "look_up") * _on_foot.stick_look_speed * delta
		look += Vector2(_mouse.x, -_mouse.y) * _on_foot.mouse_sensitivity
		if _on_foot.invert_y:
			look.y = -look.y
	_mouse = Vector2.ZERO
	var was := orbit
	var trail := _pos - _target()
	if look != Vector2.ZERO:
		_idle = 0.0
		var lowest := -asin(clampf((_height - _roof - 0.2) / _distance, 0.0, 1.0))
		orbit = Vector2(wrapf(orbit.x - look.x, -PI, PI), clampf(orbit.y - look.y, lowest, PITCH_DOWN))
	else:
		_idle += delta
		if _idle > ORBIT_HOLD and absf(car.forward_speed) > ORBIT_ROLL:
			orbit = orbit.lerp(Vector2.ZERO, 1.0 - exp(-ORBIT_RETURN * delta))
			if orbit.length() < 0.002:
				orbit = Vector2.ZERO
	if orbit != was:
		_pos = _target() + trail.rotated(Vector3.UP, wrapf(orbit.x - was.x, -PI, PI))

func _place(delta: float) -> void:
	var v := car.linear_velocity
	v.y = 0.0
	var ahead := (v * car.data.cam_look_ahead).limit_length(4.0)
	var look := car.global_position + Vector3.UP * (car.data.cam_look_height + _height - car.data.cam_height) + ahead
	if LensGuard.sabotaged("chase"):                     # the camera of the first public build
		cam.global_position = _pos
		cam.look_at(car.global_position + Vector3.UP * car.data.cam_look_height + ahead, Vector3.UP)
		return
	_guard.begin(car.get_world_3d(), [car.get_rid()])
	var base := car.global_position
	# up through his own car (nothing else can be in there), then back
	var tilt := absf(car.global_basis.z.y) * _tail
	var inside := base + car.global_basis.y * maxf(_roof * 0.6, 0.45)      # also when he lies on his side
	var top := base + Vector3.UP * (_height + RISE + tilt)
	var up := _guard.reach(inside, top, true)
	top = inside.lerp(top, up)
	var goal := Vector3(_pos.x, _pos.y if up >= 1.0 else minf(_pos.y, top.y), _pos.z)
	var eye := inside.lerp(top, clampf((_roof * 0.35) / maxf(inside.distance_to(top), 0.1), 0.0, 1.0))      # about his roof
	var free := _seen(eye, top, goal, _guard.reach(top, goal))
	if delta < 0.0 or free <= stretch:
		stretch = free
	else:
		var far := maxf(top.distance_to(goal), 0.1)
		stretch = minf(free, stretch + minf((free - stretch) * (1.0 - exp(-EASE_OUT * delta)) + 0.0005, EASE_SPEED * delta / far))
		stretch = _seen(eye, top, goal, stretch)
	var lens := top.lerp(goal, stretch)
	look += _view() * LOOK_AHEAD_CLOSE * (1.0 - smoothstep(0.0, 1.0, stretch))
	cam.global_position = lens
	if lens.distance_to(look) > 0.1:
		cam.look_at(look, Vector3.UP)
	if cam.is_current():
		_guard.people(lens, [car.passenger, car.driver])
	else:
		_guard.release()

## Largest share up to `share` from which the lens sees the roof of his car.
func _seen(eye: Vector3, top: Vector3, goal: Vector3, share: float) -> float:
	if _guard.clear(eye, top.lerp(goal, share)):
		return share
	var lo := 0.0
	var hi := share
	for i in 10:
		var mid := (lo + hi) * 0.5
		if _guard.clear(eye, top.lerp(goal, mid)):
			lo = mid
		else:
			hi = mid
	return maxf(lo - 0.02, 0.0)
