# UNDERWORLD - what bullets and blasts do to a car (T-OW-20): below half its health the bonnet smokes, below a
# quarter it burns, and a car that was shot to pieces blows up a few seconds later and stays behind as a black
# shell. A car wrecked by driving into things just stops, as before: the player gets out alive.
class_name CarFire
extends Node3D

const NODE := &"CarFire"
const SMOKE_AT := 0.5
const FIRE_AT := 0.25
const FUSE := 4.0                 # s from "wrecked" to the blast: long enough to get out and run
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
static var _char: StandardMaterial3D


static func of(car: Node) -> CarFire:
	return car.get_node_or_null(NodePath(NODE)) as CarFire


## Called by Vehicle after every round / blast.
static func update(car: Vehicle, by: Node) -> void:
	if not car.is_inside_tree() or car.health > car.data.max_health * SMOKE_AT:
		return
	var f := of(car)
	if f == null:
		f = CarFire.new()
		f.name = NODE
		f._car = car
		car.add_child(f)
		f.position = Vector3(0.0, 0.95, 1.45)          # under the bonnet
	f._by = by
	f._show()


func _show() -> void:
	if burnt:
		return
	if _smoke == null:
		_smoke = _effect("FX_Smoke")
	if _fire == null and _car.health <= _car.data.max_health * FIRE_AT:
		_fire = _effect("FX_Fire")
	if fuse < 0.0 and _car.is_wrecked():
		fuse = FUSE


## Rides along with the car instead of staying where it started.
func _effect(id: String) -> Node3D:
	var fx := FXEffect.spawn(id, self, global_transform)
	if fx != null:
		fx.top_level = false
		fx.transform = Transform3D.IDENTITY
	return fx


func _physics_process(delta: float) -> void:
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
