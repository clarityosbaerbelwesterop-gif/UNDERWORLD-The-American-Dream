# UNDERWORLD - the damage of a car that can be seen and heard (T-OW-20, T-VEH-09). Crashes and bullets take the
# same road (VehicleDamage.Stage): light smoke from the bonnet, then dark smoke and a rough engine, then the
# engine burns. The fire eats the rest of the car's health in BURN_TIME seconds; at zero the engine is dead and
# FUSE seconds later it blows up and stays behind as a black shell. Whoever repairs the car (or a retry that puts
# its health back) takes smoke, fire and soot away.
class_name CarFire
extends Node3D

const NODE := &"CarFire"
const BURN_TIME := 12.0           # s from the first flame to a dead car
const FUSE := 4.0                 # s from a dead engine to the blast: long enough to get out and run
const BLAST_DAMAGE := 260.0
const BLAST_RADIUS := 7.0
const SHELL_TIME := 45.0          # s the shell burns out before it may go
const SHELL_DISTANCE := 90.0      # m, and only out of sight

var fuse := -1.0
var burnt := false
var _car: Vehicle
var _by: Node
var _smoke: Node3D
var _fire: Node3D
var _age := 0.0
var _paint := {}                  # mesh -> [visible, override materials] before the fire
var _dark := false
var _shown := VehicleDamage.Stage.SOUND
static var _char: StandardMaterial3D


static func of(car: Node) -> CarFire:
	return car.get_node_or_null(NodePath(NODE)) as CarFire


## Called by Vehicle whenever it lost health.
static func update(car: Vehicle, by: Node) -> void:
	if not car.is_inside_tree() or VehicleDamage.stage_of(car) == VehicleDamage.Stage.SOUND or VehicleDamage.sabotage() == "silent":
		return
	var f := of(car)
	if f == null:
		f = CarFire.new()
		f.name = NODE
		f._car = car
		car.add_child(f)
		f.position = Vector3(0.0, 0.95, 1.45)          # under the bonnet
	if by != null or not is_instance_valid(f._by):
		f._by = by
	f._show()


func _show() -> void:
	if burnt:
		return
	var stage := VehicleDamage.stage_of(_car)
	_shown = stage
	if _smoke == null:
		_smoke = _effect("FX_Smoke")
		_tint(false)
	if stage >= VehicleDamage.Stage.FAILING and not _dark:
		_tint(true)
	if _fire == null and stage >= VehicleDamage.Stage.BURNING:
		_fire = _effect("FX_Fire")
	# Only a dead engine blows up. A car that is broken by design (the workshop's pickup) just stands there.
	if fuse < 0.0 and (stage == VehicleDamage.Stage.DEAD or (_car.is_wrecked() and VehicleDamage.sabotage() == "design")):
		fuse = FUSE


## Rides along with the car instead of staying where it started.
func _effect(id: String) -> Node3D:
	var fx := FXEffect.spawn(id, self, global_transform)
	if fx != null:
		fx.top_level = false
		fx.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)   # the effects rise along +Z
	return fx

## Light grey wisps first, then thick dark smoke: the same effect, tinted for this car only.
func _tint(dark: bool) -> void:
	_dark = dark
	if _smoke == null:
		return
	for p: GPUParticles3D in _smoke.find_children("*", "GPUParticles3D", true, false):
		var m := p.process_material as ParticleProcessMaterial
		if m == null:
			continue
		m = m.duplicate() as ParticleProcessMaterial
		m.color = Color(0.3, 0.3, 0.3, 1.7) if dark else Color(2.1, 2.1, 2.1, 0.6)
		p.process_material = m
		p.amount_ratio = 1.0 if dark else 0.5

## The car has its health back: nothing smokes, burns or is black any more.
func _heal() -> void:
	for m: MeshInstance3D in _paint:
		if is_instance_valid(m):
			m.visible = _paint[m][0]
			for i in m.get_surface_override_material_count():
				m.set_surface_override_material(i, _paint[m][1][i])
	queue_free()
	name = "CarFireOut"


func _physics_process(delta: float) -> void:
	var stage := VehicleDamage.stage_of(_car)
	if stage < _shown:
		_heal()
		if stage != VehicleDamage.Stage.SOUND:
			CarFire.update.call_deferred(_car, null)
		return
	if burnt:
		_age += delta
		if _age > SHELL_TIME and _fire != null:
			_fire.queue_free()
			_fire = null
		var cam := get_viewport().get_camera_3d()
		if _age > SHELL_TIME and _car.is_in_group(&"traffic") and _car.driver == null and cam != null \
				and cam.global_position.distance_to(_car.global_position) > SHELL_DISTANCE:
			_car.queue_free()
		return
	if fuse < 0.0:
		if stage == VehicleDamage.Stage.BURNING:
			_car.take_damage(_car.data.max_health * VehicleDamage.BURNING_AT / BURN_TIME * delta, _by if is_instance_valid(_by) else null)
		return
	fuse -= delta
	if fuse <= 0.0:
		_blow_up()


func _blow_up() -> void:
	burnt = true
	var by := _by if is_instance_valid(_by) else null
	var blast := WeaponData.new()
	blast.id = &"car_blast"
	blast.damage = BLAST_DAMAGE
	blast.blast_radius = BLAST_RADIUS
	blast.noise_radius = 120.0
	var at := _car.global_position + Vector3(0, 0.8, 0)
	_car.sleeping = false
	_car.damage.forgive()
	_car.apply_central_impulse(Vector3(randf_range(-0.8, 0.8), 5.2, randf_range(-0.8, 0.8)) * _car.mass)
	_car.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * _car.mass * 1.1)
	CarCrew.clear(_car)
	if _char == null:
		_char = StandardMaterial3D.new()
		_char.resource_name = "M_CarBurnt"
		_char.albedo_color = Color(0.035, 0.032, 0.03)
		_char.roughness = 0.92
		_char.metallic = 0.25
	for m: MeshInstance3D in _car.find_children("*", "MeshInstance3D", true, false):
		if is_ancestor_of(m) or m.mesh == null:
			continue
		_paint[m] = [m.visible, range(m.get_surface_override_material_count()).map(m.get_surface_override_material)]
		var glass := true
		for i in m.mesh.get_surface_count():
			var was := m.get_active_material(i)
			glass = glass and was != null and was.resource_name.contains("Glass")
			m.set_surface_override_material(i, _char)
		if glass:
			m.visible = false               # the windows are gone
	Explosion.blast(_car, at, blast, by)
	for who: Node in [_car.driver, _car.passenger]:
		var health := who.get("health") as DamageReceiver if who != null else null
		if health != null:                  # still inside: nobody walks away from this
			var info := DamageInfo.new()
			info.amount = 9999.0
			info.base_damage = info.amount
			info.position = at
			info.source = by
			info.weapon_id = blast.id
			health.apply_damage(info)
	FXEffect.spawn("FX_Explosion", _car.get_parent(), Transform3D(Basis(), at))
	if _fire == null:
		_fire = _effect("FX_Fire")
