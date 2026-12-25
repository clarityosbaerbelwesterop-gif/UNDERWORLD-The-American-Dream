# UNDERWORLD - light street furniture gives way to a car (T-VEH-09, live finding F-2-1). Bins, lawn chairs, tyres and
# the like were built into the ground: a 4 kg chair stopped 1.4 t at full gas, hidden behind the car on the screen.
# A car that is driven into one of KINDS turns it into a loose body just before the bumper meets it; from then on it
# is pushed, tumbles and stays where it lies until its cell is streamed out (the next visit finds it standing again).
# The loose body is on no layer: nothing is ever stopped or lifted by it. Hydrants, poles, meters, fences, dumpsters
# and air conditioners stay as solid as they look.
class_name LooseProps
extends RefCounted

## Asset -> [mass kg, impact sound]. 0 kg = only the collider goes: a bush is driven through and stands up again.
const KINDS := {
	"SM_LA_LawnChair": [4.0, "SFX_IMP_Metal"],
	"SM_LA_TrashCan": [25.0, "SFX_IMP_Metal"],
	"SM_Prop_Barrel": [30.0, "SFX_IMP_Metal"],
	"SM_LA_Grill": [25.0, "SFX_IMP_Metal"],
	"SM_LA_NewspaperBox": [40.0, "SFX_IMP_Metal"],
	"SM_LA_TirePile": [45.0, "SFX_IMP_Wood"],
	"SM_LA_PicnicTable": [45.0, "SFX_IMP_Wood"],
	"SM_LA_Bush": [0.0, ""],
}
const WORLD_MASK := 1
const REACH := 0.15               # m in front of and behind the body

## A car that crushes it against a wall presses it into the wall, and it came out on the other side. As soon as its
## middle would pass the face it is set back, and from then on the car no longer pushes it.
class Thing extends RigidBody3D:
	var middle := Vector3.ZERO
	var half := 0.1
	var _last := Vector3.INF

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		var now := state.transform * middle
		if _last.is_finite() and now != _last and VehicleDamage.sabotage() != "through":
			var hit := state.get_space_state().intersect_ray(PhysicsRayQueryParameters3D.create(_last, now, WORLD_MASK))
			if not hit.is_empty():
				var at := (hit.position as Vector3) + (hit.normal as Vector3) * half
				state.transform.origin += at - now
				state.linear_velocity = Vector3.ZERO
				collision_mask = WORLD_MASK
				now = at
		_last = now

static func give_way(car: Vehicle, query: PhysicsShapeQueryParameters3D) -> void:
	if VehicleDamage.sabotage() == "solid":
		return
	for hit in car.get_world_3d().direct_space_state.intersect_shape(query, 12):
		var item := _item(hit["collider"] as Node)
		if item != null:
			_loosen(item, car)

## The placed asset a static body belongs to, if it is one of KINDS.
static func _item(body: Node) -> Node3D:
	if not body is StaticBody3D:
		return null
	var n := body
	while n != null and n.scene_file_path.is_empty():
		n = n.get_parent()
	return n as Node3D if n != null and KINDS.has(n.scene_file_path.get_file().get_basename()) else null

static func _loosen(item: Node3D, car: Vehicle) -> void:
	var kind: Array = KINDS[item.scene_file_path.get_file().get_basename()]
	var box := AABB()
	for m: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or m.name.begins_with("UCX"):
			continue
		var b := (item.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	for b: StaticBody3D in item.find_children("*", "StaticBody3D", true, false):
		b.collision_layer = 0                 # out of every later query at once
		b.queue_free()
	if float(kind[0]) <= 0.0 or box.size == Vector3.ZERO:
		return
	var body := Thing.new()
	body.name = "Loose_" + String(item.name)
	body.mass = kind[0]
	body.collision_layer = 0
	body.collision_mask = 1 | 8               # World | Vehicles
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box.size * 0.92
	cs.shape = shape
	cs.position = box.get_center()
	body.add_child(cs)
	var at := item.global_transform
	var scale := at.basis.get_scale()
	item.get_parent().add_child(body)
	body.global_transform = Transform3D(at.basis.orthonormalized(), at.origin + Vector3(0, 0.02, 0))
	shape.size *= scale
	cs.position *= scale
	body.middle = cs.position
	body.half = minf(minf(shape.size.x, shape.size.y), shape.size.z) * 0.5
	item.reparent(body, true)
	var away := (at.origin - car.global_position) * Vector3(1, 0, 1)
	body.linear_velocity = car.linear_velocity * 0.8 + away.normalized() * 0.5 + Vector3(0, car.linear_velocity.length() * 0.12, 0)
	if car.linear_velocity.length() > 2.0 and AudioDirector.instance != null:
		AudioDirector.instance.play_at(kind[1], at.origin)
