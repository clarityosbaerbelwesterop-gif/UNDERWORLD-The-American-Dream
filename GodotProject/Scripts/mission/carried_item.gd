# UNDERWORLD - carried mission item (T-MIS-01, M01 package).
#
# The package crate is a real object with 200 HP once it is picked up. It can be:
#   * CARRIED  - in front of Jason with both hands on it (he cannot sprint, aim or shoot), or, if it is
#                `worn` (the money bag), on his back with both hands free
#   * ON_GROUND- dropped (or spawned on the garage bench before pickup)
#   * LOADED   - placed in the car boot; the car carries it
# The state changes at once, the picture follows (T-MIS-09): the crate comes up into his hands, he puts it through
# the door before he gets in himself. In his hands HandIK sets its place each frame, after the animation, so
# the crate and the palms never part; without a skeleton it follows his facing.
# Negative controls (debug builds only), UW_CARRY_SABOTAGE:
#   side = it hangs at the world's +Z side of him whatever way he faces, hands off (the shipped bug)
#   pop  = into the hands and into the car within one frame (the shipped bug)
#   gun  = the gun stays in his hand (PlayerWeaponController)
class_name CarriedItem
extends Node3D

signal picked_up(by: Node3D)
signal dropped(position: Vector3)
signal loaded_into(vehicle: Node3D)
signal unloaded(position: Vector3)
signal destroyed

enum State { ON_GROUND, CARRIED, LOADED }

## DamageReceiver child (200 HP per M01 design). Optional.
@export var health_path: NodePath = ^"DamageReceiver"
## Where the item sits relative to the carrier's facing when he has no arms to hold it (stand-in capsule).
@export var carry_offset := Vector3(0.0, 1.05, 0.42)
## Where the item sits inside a vehicle (relative to the vehicle origin) unless the body has its own place below.
@export var vehicle_offset := Vector3(0.0, 0.46, -1.45)
## Floor of the load space per body: an open bed and a van carry it higher than a boot.
const LOAD_SPACE := {"VH_Pickup_01": Vector3(0.0, 0.86, -1.55), "VH_Van_01": Vector3(0.0, 0.62, -1.35)}
## Distance beyond which a carried/loaded item counts as "left behind" (M01: 60 m).
@export var stray_distance := 60.0
## Tag used by MissionManager to find this item in the level.
@export var tag := &"package"
## On his back instead of in his hands: the money bag of the bank job, he has to fight with it.
@export var worn := false

const LOAD_TIME := 0.9              ## the way through the door; every enter clip is longer
const LET_GO := Vector2(0.30, 0.52)  ## share of that way on which the hands come off

var state: State = State.ON_GROUND
var carrier: Node3D = null
var vehicle: Node3D = null
var health: DamageReceiver
var _destroyed := false
var _home_transform := Transform3D.IDENTITY
var _box := AABB()
var _t := INF                        ## seconds since it left the ground, or since the door
var _way := 0.0                      ## how long that takes, 0 = it is where it belongs
var _from := Transform3D.IDENTITY   ## the start of that way: in the world, or in the car's space
var _in_hands := Transform3D.IDENTITY   ## last place in his hands, relative to the visual
var _held_at := -10                  ## frame in which HandIK put it there
var _strap: BoneAttachment3D

static func sabotage(mode: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_CARRY_SABOTAGE") == mode

func _ready() -> void:
	add_to_group(&"mission_items")
	health = get_node_or_null(health_path) as DamageReceiver
	if health != null:
		health.died.connect(_on_health_died)
	_home_transform = global_transform

func is_carried() -> bool:
	return state == State.CARRIED

func is_loaded() -> bool:
	return state == State.LOADED

func is_held() -> bool:
	return state == State.CARRIED or state == State.LOADED

func pick_up(by: Node3D) -> bool:
	if _destroyed or state == State.CARRIED:
		return false
	if state == State.LOADED:
		return false
	state = State.CARRIED
	_sync_world_collision()
	carrier = by
	vehicle = null
	var here := global_transform
	top_level = true
	global_transform = here
	# Dropping the parent keeps the world transform stable across the reparent.
	picked_up.emit(by)
	_from = Transform3D(here.basis.orthonormalized(), here.origin)
	_t = 0.0
	var gap := here.origin.distance_to(by.global_position)
	_way = 0.0 if gap > 5.0 or sabotage("pop") or sabotage("side") else clampf(gap * 0.32, 0.35, 0.9)     # far away = a checkpoint gives it back
	_held_at = -10
	_in_hands = Transform3D(Basis.IDENTITY, carry_offset)
	_set_carrier_carrying(by, true)
	if by.has_signal("vehicle_changed") and not by.is_connected("vehicle_changed", _on_carrier_vehicle):
		by.connect("vehicle_changed", _on_carrier_vehicle)
	_snap_to_carrier()
	return true

func drop() -> bool:
	if state != State.CARRIED:
		return false
	var pos := global_position
	_let_go()
	state = State.ON_GROUND
	_sync_world_collision()
	top_level = false
	dropped.emit(pos)
	return true

func load_into(car: Node3D) -> bool:
	if _destroyed:
		return false
	if state == State.LOADED:
		return false
	var by := carrier
	var here := Transform3D(global_transform.basis.orthonormalized(), global_transform.origin)
	_way = 0.0
	# He puts it in: only when he is standing at the door with it, not when a checkpoint restores it in the boot.
	var vis := _visual_of(by)
	if vis != null and by.get("vehicle") == car and vis.is_visible_in_tree() and here.origin.distance_to(car.global_position) < 6.0 and not sabotage("pop"):
		_way = LOAD_TIME
		_t = 0.0
		_from = car.global_transform.orthonormalized().affine_inverse() * here
		var to_car := car.global_transform * _place_in(car) - vis.global_position
		vis.stay_behind(LOAD_TIME, atan2(to_car.x, to_car.z))
	state = State.LOADED
	vehicle = car
	if _way > 0.0:
		_unstrap()
		if not worn and not sabotage("side"):
			vis.cargo = self                   # the hands go with it until they let go (_process)
	else:
		_let_go()
	_sync_world_collision()
	top_level = true
	loaded_into.emit(car)
	_snap_to_vehicle(car)
	return true

func unload(pos: Vector3) -> void:
	if state != State.LOADED:
		return
	state = State.ON_GROUND
	_let_go()
	_sync_world_collision()
	vehicle = null
	top_level = false
	global_position = pos
	unloaded.emit(pos)

## Distance from the package to the player who has to bring it along.
##
## While the package is *carried* it is parented to the carrier (it snaps to his hands every
## physics frame), so measuring against the carrier would always be 0 - the "left > 60 m behind"
## fail (Docs/Missions/M01_DeadDrop.md) could never trigger. The meaningful reference is the
## player: he may walk away and leave the crate standing on the bench. Once loaded into the car
## the reference is the car itself (a stopped car does not "leave the package behind").
func distance_from_holder(player: Node3D = null) -> float:
	if state == State.CARRIED and player != null:
		return global_position.distance_to(player.global_position)
	var holder: Node3D = vehicle if state == State.LOADED else carrier
	if holder == null:
		return 0.0
	var p := (holder as Node3D).global_position
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()

# --- in his hands (T-MIS-09) ------------------------------------------------------------

## The item as a box in its own space, measured on its model.
func box() -> AABB:
	if _box.size == Vector3.ZERO:
		for m: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			var a := global_transform.affine_inverse() * m.global_transform * m.get_aabb()
			_box = a if _box.size == Vector3.ZERO else _box.merge(a)
		if _box.size == Vector3.ZERO:
			_box = AABB(Vector3(-0.3, 0.0, -0.2), Vector3(0.6, 0.4, 0.4))
	return _box

## What it is, for the lines of MissionGuide: "crate", "gold", "bag".
func kind() -> String:
	if worn:
		return "bag"
	return "gold" if box().size.x < 0.4 else "crate"

## HandIK asks once per drawn frame: `held` is where the crate is when he simply carries it.
func pose_for(held: Transform3D) -> Transform3D:
	_held_at = Engine.get_process_frames()
	if state == State.LOADED:
		return _on_the_way_in(vehicle) if is_instance_valid(vehicle) else global_transform
	if _t < _way:
		var from := _from
		if from.basis.z.dot(held.basis.z) < 0.0:          # a box has no front: the short way round
			from.basis = from.basis.rotated(Vector3.UP, PI)
			from.origin = _from.origin
		held = from.interpolate_with(held, smoothstep(0.0, 1.0, _t / _way))
	var vis := _visual_of(carrier)
	if vis != null:
		_in_hands = vis.global_transform.orthonormalized().affine_inverse() * held
	return held

## 0..1: how firmly his hands are on it.
func grip_weight() -> float:
	if state == State.LOADED:
		return 1.0 - smoothstep(LET_GO.x, LET_GO.y, _t / maxf(_way, 0.01))
	return smoothstep(0.35, 0.95, _t / _way) if _t < _way else 1.0

func _place_in(car: Node3D) -> Vector3:
	var data = car.get("data")
	return LOAD_SPACE.get(data.id, vehicle_offset) if data is VehicleData else vehicle_offset

## From his hands through the open door to its place behind the seats.
func _on_the_way_in(car: Node3D) -> Transform3D:
	var frame := car.global_transform.orthonormalized()
	var place := Transform3D(Basis.IDENTITY, _place_in(car))
	if _t >= _way:
		return frame * place
	var s := smoothstep(0.0, 1.0, _t / _way)
	var seat := (car as Vehicle).get_socket(&"SOCKET_Seat_Driver") if car is Vehicle else null
	var door := Vector3(signf(_from.origin.x) * 0.55, 1.0, 0.0)
	if seat != null:
		var at := frame.affine_inverse() * seat.global_position
		door = Vector3(signf(_from.origin.x) * 0.55, at.y + 0.30, at.z)
	var turn := _from.basis.get_rotation_quaternion().slerp(Quaternion.IDENTITY if _from.basis.z.z > 0.0 else Quaternion(Vector3.UP, PI), s)
	var way := _from.origin.lerp(door, s).lerp(door.lerp(place.origin, s), s)
	return frame * Transform3D(Basis(turn), way)

static func _visual_of(by: Node3D) -> CharacterVisual:
	return by.get("visual") as CharacterVisual if by != null and is_instance_valid(by) else null

## T-GP-04: the two-handed Carry clips replace locomotion while the carrier holds the item.
## Set on pickup/drop, so the visual never has to poll the mission state.
func _set_carrier_carrying(by: Node3D, on: bool) -> void:
	if by == null or not is_instance_valid(by):
		return
	var vis := _visual_of(by)
	if vis != null:
		vis.carrying = on and not worn
		if not on:
			if vis.cargo == self:
				vis.cargo = null
		elif sabotage("side"):
			pass
		elif worn:
			_strap_on(vis)
		else:
			vis.cargo = self
	if "can_sprint" in by and not worn and not sabotage("side"):
		by.set("can_sprint", not on)
	var guns := by.get_node_or_null("WeaponController") as PlayerWeaponController
	if guns != null:
		guns._show_weapon()

## Nobody holds it any more.
func _let_go() -> void:
	_unstrap()
	_set_carrier_carrying(carrier, false)
	if carrier != null and is_instance_valid(carrier) and carrier.has_signal("vehicle_changed") and carrier.is_connected("vehicle_changed", _on_carrier_vehicle):
		carrier.disconnect("vehicle_changed", _on_carrier_vehicle)
	carrier = null

## The bag hangs on the bone between his shoulder blades.
func _strap_on(vis: CharacterVisual) -> void:
	_unstrap()
	var sk := vis.find_skeleton()
	var bone := sk.find_bone("UpperChest") if sk != null else -1
	if sk != null and bone < 0:
		bone = sk.find_bone("Chest")
	if bone < 0:
		return
	_strap = BoneAttachment3D.new()
	_strap.name = "CargoStrap"
	sk.add_child(_strap)
	_strap.bone_name = sk.get_bone_name(bone)
	var rest := sk.get_bone_global_rest(bone)
	var size := box()
	var tilt := Basis(Vector3.BACK, deg_to_rad(28.0))
	var middle := rest.origin + Vector3(0.0, -0.06, -(0.13 + size.size.z * 0.5))
	var pull := RemoteTransform3D.new()
	pull.update_scale = false
	_strap.add_child(pull)
	pull.transform = rest.affine_inverse() * Transform3D(tilt, middle - tilt * size.get_center())
	pull.remote_path = pull.get_path_to(self)
	global_transform = sk.global_transform * sk.get_bone_global_pose(bone) * pull.transform

func _unstrap() -> void:
	if is_instance_valid(_strap):
		_strap.queue_free()
		for c in _strap.get_children():
			(c as RemoteTransform3D).remote_path = NodePath()
	_strap = null

func _on_carrier_vehicle(ride: Node3D) -> void:
	# At the moment he gets in, before he is hidden: he puts it in first.
	if state == State.CARRIED and is_instance_valid(ride) and not _sabotage_autoload():
		load_into(ride)

func _process(delta: float) -> void:
	if _t < _way:
		_t += delta
		if state == State.LOADED and is_instance_valid(carrier):
			var vis := _visual_of(carrier)
			if vis != null and (_t >= _way * LET_GO.y or not vis.is_staying()):
				_let_go()
		if state == State.LOADED and is_instance_valid(vehicle):
			_snap_to_vehicle(vehicle)

func _physics_process(_delta: float) -> void:
	if state == State.CARRIED and is_instance_valid(carrier):
		# B-M01-02 (T-BUILD-02): nothing loaded the package when Jason got into the car, so the
		# DELIVER objective (requires a LOADED package) could never complete in real play.
		var ride = carrier.get("vehicle")
		if ride is Node3D and is_instance_valid(ride) and not _sabotage_autoload():
			load_into(ride)
			return
		_snap_to_carrier()
	elif state == State.LOADED and is_instance_valid(vehicle):
		_snap_to_vehicle(vehicle)

## B-M01-06 (T-BUILD-02): the crate's imported static collision (UCX_ hull) stayed solid while
## the item was snapped in front of Jason every frame - he climbed onto his own package (seen at
## y = 2.8 m in the playthrough), and in the boot it would fight the car body. Solid only on
## the ground; the Interact area and the DamageReceiver (hit by hitscan) are unaffected.
var _world_layers: Dictionary = {}

func _sync_world_collision() -> void:
	var solid := state == State.ON_GROUND
	for n in find_children("*", "CollisionObject3D", true, false):
		var co := n as CollisionObject3D
		if co is Area3D:
			continue
		if not _world_layers.has(co):
			_world_layers[co] = co.collision_layer
		co.collision_layer = _world_layers[co] if solid else 0

## Negative control (UW_PLAYTHROUGH_SABOTAGE=2): the package stays "carried" inside the car,
## the shipped bug. Debug builds only (TD-020).
static func _sabotage_autoload() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_PLAYTHROUGH_SABOTAGE").strip_edges() == "2"

## Between two drawn frames, and for a carrier without arms: in front of the way he FACES. The body of the player
## never turns, only his visual does - the old snap to the body left the crate at his side or behind him.
func _snap_to_carrier() -> void:
	if not is_instance_valid(carrier) or is_instance_valid(_strap):
		return
	var vis := _visual_of(carrier)
	if sabotage("side") or vis == null:
		var basis := (carrier as Node3D).global_transform.basis.orthonormalized()
		global_transform = Transform3D(basis, (carrier as Node3D).global_position + basis * carry_offset)
		return
	if carrier.get("dying") == true:
		global_position.y = move_toward(global_position.y, carrier.global_position.y, 0.05)     # it falls from his hands
		return
	if _t < _way and Engine.get_process_frames() - _held_at < 3:
		return
	global_transform = vis.global_transform.orthonormalized() * _in_hands

func _snap_to_vehicle(car: Node3D) -> void:
	global_transform = _on_the_way_in(car)

func _on_health_died(_info: DamageInfo) -> void:
	_destroyed = true
	_let_go()
	state = State.ON_GROUND
	_sync_world_collision()
	destroyed.emit()

## Restore the pre-mission state (checkpoint restart / tests).
func reset_item() -> void:
	_destroyed = false
	state = State.ON_GROUND
	_let_go()
	_sync_world_collision()
	_way = 0.0
	vehicle = null
	top_level = false
	global_transform = _home_transform
	visible = true
	if health != null:
		health.reset()

func _exit_tree() -> void:
	_let_go()
