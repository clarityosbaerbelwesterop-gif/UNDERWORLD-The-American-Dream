# UNDERWORLD - people in the way of a moving car (T-VEH-09). A person does not stop or push a car (Vehicle.BODY_MASK),
# so the car has to do something with the person: whoever is touched is thrown to the side he stands on, out of the
# car's way. If JASON drives, it also hurts, from HURT_SPEED on (about 45 km/h kills); a killed person stays on the road.
# Light street furniture in the way is LooseProps' business; it uses the same look around the car.
# Ambient cars only push: every dead passer-by is put on Jason's account (WantedSystem), and they brake for people.
class_name VehiclePeople
extends RefCounted

const MIN_SPEED := 2.0            # m/s: below that people step back by themselves
const HURT_SPEED := 5.0
const HURT_PER_MPS := 14.0
const ASIDE := 5.0                # m/s to the side
const AGAIN := 1.0                # s before the same car can hurt the same person again
const PEOPLE_MASK := 2 | 4        # Player | Characters

var _car: Vehicle
var _query := PhysicsShapeQueryParameters3D.new()
var _ahead := PhysicsShapeQueryParameters3D.new()
var _size := Vector3.ZERO
var _middle := Vector3.ZERO
var _hurt := {}                   # instance id -> time of the last hit
var _clock := 0.0

func _init(car: Vehicle) -> void:
	_car = car
	var box := AABB(Vector3(-0.9, 0.3, -2.3), Vector3(1.8, 1.0, 4.6))
	var hull := car.collision_shape.shape as ConvexPolygonShape3D if car.collision_shape != null else null
	if hull != null and not hull.points.is_empty():
		box = AABB(car.collision_shape.transform * hull.points[0], Vector3.ZERO)
		for p in hull.points:
			box = box.expand(car.collision_shape.transform * p)
	var shape := BoxShape3D.new()
	shape.size = box.size + Vector3(0.1, 0.0, 0.3)
	_middle = box.get_center()
	_query.shape = shape
	_query.collision_mask = PEOPLE_MASK
	_size = box.size
	_ahead.shape = BoxShape3D.new()
	_ahead.collision_mask = LooseProps.WORLD_MASK

func step(delta: float) -> void:
	_clock += delta
	var speed := _car.linear_velocity.length()
	if speed > 0.3 or _car.throttle > 0.05 or _car.brake_input > 0.05:
		(_ahead.shape as BoxShape3D).size = _size + Vector3(0.1, 0.0, 2.0 * (LooseProps.REACH + speed * delta * 1.5))
		_ahead.transform = _car.global_transform * Transform3D(Basis.IDENTITY, _middle)
		LooseProps.give_way(_car, _ahead)
	if speed < MIN_SPEED or VehicleDamage.sabotage() == "shove":
		return
	_query.transform = _car.global_transform * Transform3D(Basis.IDENTITY, _middle)
	for hit in _car.get_world_3d().direct_space_state.intersect_shape(_query, 8):
		var who := hit["collider"] as CharacterBody3D
		if who != null and who != _car.driver and who != _car.passenger:
			_touch(who, speed)

func _touch(who: CharacterBody3D, speed: float) -> void:
	var from := who.global_position - _car.global_position
	var way := _car.linear_velocity / speed
	if from.dot(way) < 0.0:
		return                                # the car is already past him
	var side := from - way * from.dot(way)
	side.y = 0.0
	side = side.normalized() if side.length() > 0.05 else _car.global_basis.x
	who.velocity = side * ASIDE + Vector3(0, who.velocity.y, 0)
	var id := who.get_instance_id()
	if speed < HURT_SPEED or _clock - float(_hurt.get(id, -99.0)) < AGAIN:
		return
	_hurt[id] = _clock
	if AudioDirector.instance != null:
		AudioDirector.instance.play_at("SFX_IMP_Flesh", who.global_position)
	var health := who.get("health") as DamageReceiver
	if health == null or not (_car.driver is PlayerController):
		return
	var info := DamageInfo.new()
	info.amount = (speed - HURT_SPEED) * HURT_PER_MPS
	info.base_damage = info.amount
	info.position = who.global_position + Vector3(0, 0.8, 0)
	info.normal = -way
	info.direction = way
	info.source = _car.driver
	info.weapon_id = "car"
	health.apply_damage(info)
