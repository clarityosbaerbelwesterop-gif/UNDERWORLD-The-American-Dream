# UNDERWORLD - a thrown grenade or molotov (T-WPN-06).
# Flies as a small rigid body with continuous collision (no tunnelling through a thin wall), shows
# the weapon's own model, and goes off on its fuse (grenade, combat.json reload-free 2.5 s) or on
# the first contact (molotov). The blast itself is Explosion.blast(); a molotov leaves a FireZone.
class_name ThrownExplosive
extends RigidBody3D

signal detonated(position: Vector3, hits: Array)

## Grenade fuse from the throw. A molotov breaks on contact instead.
const FUSE := 2.5
## Lost throws (fell out of the world, stuck in a tree) still go off after this.
const MAX_AGE := 8.0
## World | Vehicles - the throw bounces off what a body would.
const THROW_MASK := 1 | 8

var data: WeaponData
var shooter: Node
var age := 0.0
var exploded := false
var impact_fuse := false

func setup(d: WeaponData, from: Node) -> void:
	data = d
	shooter = from
	impact_fuse = d != null and d.burn_dps > 0.0
	name = "Thrown_%s" % (d.id if d != null else "X")

func _ready() -> void:
	collision_layer = 0
	collision_mask = THROW_MASK
	mass = 0.6
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.25 if not impact_fuse else 0.0
	pm.friction = 0.8
	physics_material_override = pm
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.07
	cs.shape = sp
	add_child(cs)
	if data != null and data.scene != null:
		var m := data.scene.instantiate() as Node3D
		if m != null:
			m.name = "Model"
			Weapon.strip_collision(m)
			add_child(m)
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	age += delta
	if exploded:
		return
	if (not impact_fuse and age >= FUSE) or age >= MAX_AGE:
		detonate()

func _on_body_entered(_body: Node) -> void:
	if impact_fuse and age > 0.04:
		detonate()

func detonate() -> Array:
	if exploded or data == null or not is_inside_tree():
		return []
	exploded = true
	var pos := global_position
	var host: Node = get_parent()
	var hits := Explosion.blast(host, pos, data, shooter)
	if data.burn_dps > 0.0:
		Explosion.start_fire(host, pos, data, shooter)
	detonated.emit(pos, hits)
	queue_free()
	return hits
