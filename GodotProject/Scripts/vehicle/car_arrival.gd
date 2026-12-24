## T-MIS-08 - a car that drives into a scene: down the street at speed, on the brakes, and stands where the story
## wants it, headlamps on. Used by the "drive" of a film car ({"drive": [metres, m/s, wait]}); the position in the
## data is where it stops. Real vehicle physics; whoever is in the way counts like in any other accident.
class_name CarArrival
extends Node

const BRAKING := 7.0                   ## m/s2 the brake manages for sure
var car: Vehicle
var speed := 12.0
var wait := 0.0
var goal := Vector3.ZERO
var way := Vector3.FORWARD
var done := false
var _t := 0.0

static func drive(v: Vehicle, how: Array) -> CarArrival:
	var a := CarArrival.new()
	a.name = "Arrival"
	a.car = v
	a.goal = v.position
	a.way = v.transform.basis.z.normalized()
	a.speed = float(how[1])
	a.wait = float(how[2]) if how.size() > 2 else 0.0
	v.position -= a.way * float(how[0])
	v.add_child(a)
	return a

func _ready() -> void:
	car.can_sleep = false
	if wait > 0.0:
		car.set_controls(0.0, 0.0, 0.0, 1.0)

func _physics_process(delta: float) -> void:
	if car.driver_out:                                 # Jason has it (T-VEH-10)
		done = true
		queue_free()
		return
	_t += delta
	if _t < wait:
		return
	var left := (goal - car.global_position).dot(way)
	var v := car.linear_velocity.dot(way)
	if left <= v * v / (2.0 * BRAKING) + 0.3 or _t > wait + 12.0:
		car.set_controls(0.0, 1.0, 0.0, 1.0 if left < 2.0 else 0.0)
		if v < 0.4:
			_stand()
		return
	if _t - delta < wait or v < speed * 0.5 and _t < wait + 0.5:
		car.roll_on(way * speed)                       # it was on its way before the camera looked
	var side := (goal - car.global_position).slide(way)
	var nose := car.global_basis.z.signed_angle_to(way, Vector3.UP)
	car.set_controls(clampf((speed - v) * 0.4, 0.0, 1.0), 0.0, clampf(nose * 2.0 + side.dot(way.cross(Vector3.UP)) * -0.15, -0.5, 0.5))

func _stand() -> void:
	done = true
	car.set_controls(0.0, 1.0, 0.0, 1.0)
	car.control_override = false
	car.can_sleep = true
	queue_free()
