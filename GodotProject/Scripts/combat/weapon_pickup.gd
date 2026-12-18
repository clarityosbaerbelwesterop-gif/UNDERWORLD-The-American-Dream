# UNDERWORLD - a weapon or ammo pickup lying in the world (T-WPN-07, C4).
# The player takes it by walking through it on foot (never from a car: the seated player has
# collision layer 0). A new weapon is added with its magazine + reserve; an owned gun gets
# `rounds` more reserve; an owned melee weapon is left lying (nothing to add).
# World pickups come back after `respawn_secs`; drops from dead enemies vanish after `lifetime`.
# The model is the real weapon glb from CombatDB, spinning slowly at hip height.
class_name WeaponPickup
extends Area3D

signal picked(by: PlayerController, weapon_id: String, rounds: int)

const RADIUS := 0.9          # m: reach from the pickup centre (~ one step)
const HOVER := 0.8           # m: model centre above the ground
const SPIN := 1.6            # rad/s
const BOB := 0.04            # m
const PLAYER_LAYER := 2      # TD-010 layer 2 = Player (bit value 2)
const VIEW_RANGE := 90.0     # m: model and glow are not drawn beyond this

@export var weapon_id := "WPN_Pistol_01"
## Rounds given: -1 = WeaponData default (full magazine + reserve for a new weapon,
## one magazine + reserve as ammo for an owned one). A drop carries what the enemy had left.
@export var rounds := -1
## "weapon": adds the weapon (or its ammo if owned). "ammo": only ammo, only for an owned gun.
@export var kind := "weapon"
## Seconds until a taken pickup comes back; 0 = never (drops).
@export var respawn_secs := 300.0
## Seconds until an untouched pickup disappears; 0 = stays (world pickups).
@export var lifetime := 0.0

var available := true
var taken_count := 0
var _respawn_left := 0.0
var _life_left := 0.0
var _t := 0.0
var _model: Node3D

## Negative control (debug builds only): pickups give nothing and never come back.
static func sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_PICKUP_SABOTAGE") == "1"

## A drop at `pos` (e.g. where an enemy died) with what it had left.
static func drop(parent: Node, pos: Vector3, id: String, rnds: int, life := 30.0) -> WeaponPickup:
	if parent == null or CombatDB.weapon(id) == null:
		return null
	var p := WeaponPickup.new()
	p.name = "Drop_%s" % id
	p.weapon_id = id
	p.rounds = maxi(rnds, 0)
	p.respawn_secs = 0.0
	p.lifetime = life
	parent.add_child(p)
	p.global_position = pos
	return p

func _ready() -> void:
	add_to_group(&"weapon_pickups")
	collision_layer = 0
	collision_mask = PLAYER_LAYER
	monitorable = false
	var cs := CollisionShape3D.new()
	cs.name = "Reach"
	var sh := SphereShape3D.new()
	sh.radius = RADIUS
	cs.shape = sh
	cs.position = Vector3(0, HOVER, 0)
	add_child(cs)
	_build_model()
	_life_left = lifetime
	_set_available(true)

func weapon_data() -> WeaponData:
	return CombatDB.weapon(weapon_id)

func _build_model() -> void:
	var wd := weapon_data()
	_model = Node3D.new()
	_model.name = "Model"
	_model.position = Vector3(0, HOVER, 0)
	add_child(_model)
	if wd != null and wd.scene != null:
		var m := wd.scene.instantiate() as Node3D
		if m != null:
			# held pose (barrel +Z, TD-004), spinning around the up axis through the mesh centre
			m.position = -_mesh_center(m)
			_model.add_child(m)
			for n in m.find_children("*", "GeometryInstance3D", true, false):
				var gi := n as GeometryInstance3D
				gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				gi.visibility_range_end = VIEW_RANGE
	# small warm light so a pickup reads at night and in alleys (no shadow: cheap)
	var l := OmniLight3D.new()
	l.name = "Glow"
	l.light_color = Color(1.0, 0.82, 0.45) if kind == "weapon" else Color(0.55, 0.85, 1.0)
	l.light_energy = 0.6
	l.omni_range = 1.6
	l.shadow_enabled = false
	l.position = Vector3(0, HOVER + 0.25, 0)
	l.distance_fade_enabled = true
	l.distance_fade_begin = VIEW_RANGE * 0.6
	l.distance_fade_length = VIEW_RANGE * 0.4
	add_child(l)

## Centre of the weapon's mesh bounds, so it spins around its middle, not its grip.
func _mesh_center(m: Node3D) -> Vector3:
	var box := AABB()
	var first := true
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var b: AABB = mi.transform * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box.get_center() if not first else Vector3.ZERO

func _set_available(on: bool) -> void:
	available = on
	monitoring = on
	visible = on

func _physics_process(delta: float) -> void:
	_t += delta
	if available:
		if _model != null:
			_model.rotation.y = fmod(_t * SPIN, TAU)
			_model.position.y = HOVER + sin(_t * 2.2) * BOB
		if lifetime > 0.0:
			_life_left -= delta
			if _life_left <= 0.0:
				queue_free()
				return
		for b in get_overlapping_bodies():
			if b is PlayerController and try_take(b as PlayerController):
				return
	elif respawn_secs > 0.0 and not sabotage():
		_respawn_left -= delta
		if _respawn_left <= 0.0:
			_set_available(true)

## What the player would get: {"rounds": int, "new": bool}, or {} if this pickup is useless to him.
func offer_for(wc: PlayerWeaponController) -> Dictionary:
	var wd := weapon_data()
	if wc == null or wd == null:
		return {}
	var owned := wc.has_weapon(weapon_id)
	if not owned and kind == "ammo":
		return {}
	if owned and wd.is_melee():
		return {}
	if owned:
		return {"rounds": rounds if rounds >= 0 else wd.magazine_size + wd.reserve_ammo, "new": false}
	return {"rounds": rounds if rounds >= 0 else wd.reserve_ammo, "new": true}

## Takes the pickup for `p` if he is on foot, alive and it gives him something.
func try_take(p: PlayerController) -> bool:
	if not available or p == null or p.vehicle != null or p.is_dead():
		return false
	var wc := p.get_node_or_null("WeaponController") as PlayerWeaponController
	var offer := offer_for(wc)
	if offer.is_empty():
		return false
	if not sabotage():
		wc.give(weapon_id, rounds)
	taken_count += 1
	picked.emit(p, weapon_id, int(offer["rounds"]))
	var w := WorldRoot.of(self)
	if w != null:
		var wd := weapon_data()
		var label := wd.display_name if wd != null else weapon_id
		w.show_notice(("%s" % label) if bool(offer["new"]) else ("%s +%d" % [label, int(offer["rounds"])]), 2.0)
	if respawn_secs > 0.0:
		_respawn_left = respawn_secs
		_set_available(false)
	else:
		queue_free()
	return true
