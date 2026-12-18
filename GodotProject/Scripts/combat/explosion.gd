# UNDERWORLD - area damage for thrown weapons (T-WPN-06).
# blast(): every DamageReceiver with a hitbox inside blast_radius takes damage once (its nearest
# hitbox counts), full inside the inner quarter of the radius and falling linearly to 0 at the edge,
# only with a clear line from the blast to that hitbox (a wall shields). Vehicles in the radius take
# the same amount through Vehicle.apply_hit_damage. Head/limb multipliers do not apply to a blast.
# start_fire(): a molotov's burning patch - burn_dps to everyone standing in it, for FIRE_TIME.
class_name Explosion
extends RefCounted

const HITBOX_MASK := 1 << 4
const VEHICLE_MASK := 1 << 3
const WORLD_MASK := 1
const FULL_FRACTION := 0.25
const FIRE_TIME := 6.0
const FIRE_TICK := 0.5

## Damage at distance d for a weapon (1.0 inside FULL_FRACTION of the radius, 0 at the edge).
static func falloff(d: float, radius: float) -> float:
	if radius <= 0.0:
		return 0.0
	var inner := radius * FULL_FRACTION
	if d <= inner:
		return 1.0
	return clampf(1.0 - (d - inner) / (radius - inner), 0.0, 1.0)

static func blast(host: Node, pos: Vector3, data: WeaponData, source: Node) -> Array:
	var out: Array = []
	if host == null or not host.is_inside_tree() or data == null:
		return out
	var fx := "FX_Molotov" if data.burn_dps > 0.0 else "FX_Explosion_Grenade"
	FXEffect.spawn(fx, host, Transform3D(Basis(), pos))
	AIPerception.emit_noise(host.get_tree(), pos, data.noise_radius, source, "explosion")
	var space := (host as Node3D).get_world_3d().direct_space_state if host is Node3D else host.get_viewport().get_world_3d().direct_space_state
	var nearest := {}  # receiver id -> [distance, hitbox]
	for c in _overlap(space, pos, data.blast_radius, HITBOX_MASK, true, false):
		var box := c as Hitbox
		if box == null:
			continue
		var recv := box.get_receiver()
		if recv == null or recv.is_dead:
			continue
		var at := _aim_point(box)
		var d := pos.distance_to(at)
		var key := recv.get_instance_id()
		if not nearest.has(key) or d < float(nearest[key][0]):
			nearest[key] = [d, box, recv, at]
	for key in nearest:
		var d: float = nearest[key][0]
		var box: Hitbox = nearest[key][1]
		var recv: DamageReceiver = nearest[key][2]
		var at: Vector3 = nearest[key][3]
		if not _clear(space, pos, at, _owner_rids(box)):
			continue
		var f := falloff(d, data.blast_radius)
		if f <= 0.0:
			continue
		var info := DamageInfo.new()
		info.distance = d
		info.base_damage = data.damage
		info.falloff = f
		info.zone = Hitbox.Zone.BODY
		info.amount = data.damage * f
		info.position = at
		info.normal = (at - pos).normalized()
		info.direction = info.normal
		info.source = source
		info.weapon_id = data.id
		info.armor_penetration = data.armor_penetration
		recv.apply_damage(info)
		out.append(info)
	for c in _overlap(space, pos, data.blast_radius, VEHICLE_MASK, false, true):
		if c is Vehicle and _clear(space, pos, (c as Vehicle).global_position + Vector3(0, 0.6, 0), [(c as Vehicle).get_rid()]):
			var v := c as Vehicle
			v.apply_hit_damage(data.damage * falloff(pos.distance_to(v.global_position), data.blast_radius), pos, source)
	return out

static func _overlap(space: PhysicsDirectSpaceState3D, pos: Vector3, radius: float, mask: int, areas: bool, bodies: bool) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var sp := SphereShape3D.new()
	sp.radius = maxf(radius, 0.1)
	q.shape = sp
	q.transform = Transform3D(Basis(), pos)
	q.collision_mask = mask
	q.collide_with_areas = areas
	q.collide_with_bodies = bodies
	var res: Array = []
	for r in space.intersect_shape(q, 128):
		res.append(r["collider"])
	return res

## True if nothing on the World layer sits between the blast and the target point. `skip` = the
## target's own bodies (a dummy or a car body must not shield its own hitbox).
static func _clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, skip: Array = []) -> bool:
	var start := from + Vector3(0, 0.15, 0)
	var ex: Array[RID] = []
	for r in skip:
		ex.append(r)
	var q := PhysicsRayQueryParameters3D.create(start, to, WORLD_MASK, ex)
	return space.intersect_ray(q).is_empty()

## Where a hitbox really is: the centre of its first collision shape (an Area3D's own origin often
## sits at the feet of the body it belongs to, and a ray to the feet is stopped by the ground).
static func _aim_point(box: Node3D) -> Vector3:
	for c in box.get_children():
		if c is CollisionShape3D:
			return (c as CollisionShape3D).global_position
	return box.global_position

## RIDs of the physics bodies the hitbox belongs to (walks up to the first two CollisionObject3Ds).
static func _owner_rids(box: Node) -> Array:
	var out: Array = []
	var n := box.get_parent()
	while n != null and out.size() < 2:
		if n is CollisionObject3D:
			out.append((n as CollisionObject3D).get_rid())
		n = n.get_parent()
	return out

## A molotov's burning patch: FX_Fire for FIRE_TIME, burn_dps * FIRE_TICK every tick to each
## receiver with a hitbox inside 0.75 * blast_radius (fire does not need a line of sight).
static func start_fire(host: Node, pos: Vector3, data: WeaponData, source: Node) -> FireZone:
	if host == null or not host.is_inside_tree():
		return null
	var z := FireZone.new()
	z.data = data
	z.source = source
	z.name = "FireZone_%s" % data.id
	host.add_child(z)
	z.global_position = pos
	return z

class FireZone extends Node3D:
	var data: WeaponData
	var source: Node
	var left := FIRE_TIME
	var tick := 0.0
	var ticks := 0

	func _ready() -> void:
		FXEffect.spawn("FX_Fire", self, global_transform)

	func _physics_process(delta: float) -> void:
		left -= delta
		tick -= delta
		if tick <= 0.0:
			tick = FIRE_TICK
			burn()
		if left <= 0.0:
			queue_free()

	func burn() -> int:
		var space := get_world_3d().direct_space_state
		var seen := {}
		for c in Explosion._overlap(space, global_position, data.blast_radius * 0.75, HITBOX_MASK, true, false):
			var box := c as Hitbox
			if box == null:
				continue
			var recv := box.get_receiver()
			if recv == null or recv.is_dead or seen.has(recv.get_instance_id()):
				continue
			seen[recv.get_instance_id()] = true
			var info := DamageInfo.new()
			info.base_damage = data.burn_dps
			info.amount = data.burn_dps * FIRE_TICK
			info.zone = Hitbox.Zone.BODY
			info.position = box.global_position
			info.source = source
			info.weapon_id = data.id + "_burn"
			recv.apply_damage(info)
		ticks += 1
		return seen.size()
