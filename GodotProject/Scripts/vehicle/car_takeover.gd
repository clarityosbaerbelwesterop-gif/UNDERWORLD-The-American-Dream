## T-VEH-10 - who has the wheel, and when Jason can get in and out. One place for the three rules; Vehicle keeps the
## state, everybody who drives cars (traffic, police, jobs, story) keeps calling Vehicle.set_controls().
##
##   THE WHEEL   The moment Jason gets in, whoever drove this car before is out (`Vehicle.driver_out`): his pedals and
##               his steering are gone and set_controls() no longer answers him, neither now nor after Jason has left.
##               A car nobody else was driving (his own, a parked one) has no such driver, and a script may still use it.
##               Only Vehicle.hold_still() can take the controls for a moment (the grid of a street race).
##   HELD        While the game has the wheel (a filmed talk, a failure, a death) the car brakes, stays, keeps its doors
##               shut and listens to nobody: Vehicle.taken_away().
##   GETTING IN  The nearest door within reach of a car that stands or rolls at no more than a walking pace. The hint,
##               the mission line and the button all ask reach(). A driver he stops this way brakes, gets out on his
##               own side (TrafficSystem), and the car stands before Jason sits.
##   GETTING OUT At a door. With both doors blocked: from a wreck or a car on its side or roof at once, from any other
##               car at the second press, he climbs out where there is room.
##
## Negative controls (debug builds only), UW_TAKEOVER_SABOTAGE: ai_stays, moving, far_car, deaf_door, prisoner; what
## each breaks stands in Tests/test_car_takeover.gd. dead_hands, talk_drives, thrown_out: Tests/test_car_held.gd.
class_name CarTakeover
extends RefCounted

## m/s, planar. A brisk walk: Jason keeps up with the door (he walks 1.4, runs 3.5), and it is the same speed at which
## he may get out (VehicleData.exit_max_speed). Traffic cruises at 11 and turns at 6.
const WALKING_PACE := 2.0
const UPRIGHT := 0.5                    ## up.y below this = on its side or roof: nobody gets in, he may climb out
const PRESS_AGAIN := 4.0                ## seconds in which a second press means it


static func sabotage(mode: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_TAKEOVER_SABOTAGE") == mode


## Metres from p to the nearest door he can get in at now, INF without one.
static func reach(car: Vehicle, p: Node3D) -> float:
	if car.driver != null or car.state != Vehicle.State.IDLE or car.global_basis.y.y < UPRIGHT:
		return INF
	var best := INF
	for side: StringName in Vehicle.EXIT_DOORS:
		var at := car._enter_probe(side)
		if at != null:
			best = minf(best, at.global_position.distance_to(p.global_position))
	if best > car.data.enter_distance:
		return INF
	if car.linear_velocity.slide(Vector3.UP).length() > WALKING_PACE:
		if sabotage("far_car"):
			return -best
		return best if sabotage("moving") else INF
	return best


## Jason gets in.
static func take(car: Vehicle) -> void:
	if sabotage("ai_stays"):
		return
	car.driver_out = car.driver_out or car.control_override
	release(car)
	car.can_sleep = true


## Nobody's hands or feet are on anything.
static func release(car: Vehicle) -> void:
	car.control_override = false
	car._held = false
	car._ext = Vector4.ZERO
	car.throttle = 0.0
	car.brake_input = 0.0
	car.steer_input = 0.0


static func helpless(car: Vehicle) -> bool:
	return car.is_wrecked() or car.global_basis.y.y < UPRIGHT


## Both doors are blocked: the nearest place round the car where a man can stand and that is not behind a wall, at the
## last the top of the car. INF when there is none.
static func way_out(car: Vehicle) -> Vector3:
	if sabotage("prisoner"):
		return Vector3.INF
	var space := car.get_world_3d().direct_space_state
	var own: Array[RID] = [car.get_rid()]
	if car.driver is CollisionObject3D:
		own.append((car.driver as CollisionObject3D).get_rid())
	var box := AABB(Vector3(-0.9, 0.0, -2.2), Vector3(1.8, 1.4, 4.4))
	var hull := car.collision_shape.shape as ConvexPolygonShape3D if car.collision_shape != null else null
	if hull != null and not hull.points.is_empty():
		box = AABB(hull.points[0], Vector3.ZERO)
		for point in hull.points:
			box = box.expand(point)
		box = car.collision_shape.transform * box
	var centre := car.global_transform * box.get_center()
	for off: float in [0.6, 1.2, 2.0, 3.0]:
		var big := box.grow(off)
		var best := Vector3.INF
		for i in 24:
			# round the car as it lies: the outline of its box, seen from above
			var turn := TAU * i / 24.0
			var dir := Vector3(sin(turn), 0.0, cos(turn))
			var half := car.global_basis.x.abs() * big.size.x * 0.5 + car.global_basis.y.abs() * big.size.y * 0.5 + car.global_basis.z.abs() * big.size.z * 0.5
			var far := minf(half.x / maxf(absf(dir.x), 0.001), half.z / maxf(absf(dir.z), 0.001))
			var at := centre + dir * far
			var wall := PhysicsRayQueryParameters3D.create(centre, at, 1, own)
			if not space.intersect_ray(wall).is_empty():
				continue
			var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 3.0, 1, own)
			var ground := space.intersect_ray(down)
			if ground.is_empty() or (ground.normal as Vector3).y < 0.7:
				continue
			var spot: Vector3 = ground.position
			if _room(car, spot, own.slice(1)) and spot.distance_to(centre) < best.distance_to(centre):
				best = spot
		if best.is_finite():
			return best
	var top := car.global_transform * box
	var roof := Vector3(centre.x, top.end.y + 0.05, centre.z)
	return roof if _room(car, roof, own.slice(1)) else Vector3.INF


## The same cylinder as Vehicle.is_exit_free().
static func _room(car: Vehicle, spot: Vector3, but: Array[RID]) -> bool:
	var man := CylinderShape3D.new()
	man.radius = car.data.exit_check_radius
	man.height = car.data.exit_check_height - 0.1
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = man
	q.transform = Transform3D(Basis.IDENTITY, spot + Vector3.UP * (0.05 + man.height * 0.5))
	q.collision_mask = 1 | 4 | 8
	q.exclude = but
	return car.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()
