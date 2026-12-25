# UNDERWORLD - drivable car on Godot's VehicleBody3D (T-GP-03, TD-014).
#
# The scene is only "VehicleBody3D + this script + a VehicleData .tres". At _ready the
# asset (VehicleData.model_scene = Bot 2's VH_*.glb) is instanced and wired up:
#   Wheel_FL/FR/RL/RR  -> reparented under generated VehicleWheel3D nodes (spin + steer +
#                         suspension move the asset mesh); rest position = asset wheel centre
#   UCX_*              -> its convex shape becomes this body's CollisionShape3D, the
#                         imported StaticBody3D is removed
#   Door_FL/FR/RL/RR   -> swing around their hinge pivot (local Y) via open_door()/close_door()
#   SOCKET_*           -> seat / enter / exit / light sockets (get_socket()); CR-1 enter
#                         pose via get_enter_pose(), CR-2 steering wheel via
#                         get_steering_wheel_pose() + a "SteeringWheel" node turned with
#                         steer_angle_deg around the column axis
# Driving input (only while a player drives): vehicle_accelerate / vehicle_brake /
# vehicle_handbrake + move_left/right; enter/exit = enter_vehicle (F / gamepad Y).
# Tests and AI drive with set_controls() + control_override.
class_name Vehicle
extends VehicleBody3D

signal entered(driver: Node3D)
signal exited(driver: Node3D)
signal exit_blocked
signal door_changed(door: StringName, open: bool)
signal crashed(impact_speed: float, damage: float)
signal wrecked
signal condition_changed(stage: VehicleDamage.Stage)   # T-VEH-09: sound, smoking, failing, burning, dead
signal held_changed(held: bool)       # T-VEH-09: under gas against something that does not give way
signal shot_at(zone: StringName, source: Node)      # every round that arrives (T-OW-20)

enum State { IDLE, ENTERING, DRIVING, EXITING }

const WHEEL_NAMES: Array[StringName] = [&"Wheel_FL", &"Wheel_FR", &"Wheel_RL", &"Wheel_RR"]
const DOOR_NAMES: Array[StringName] = [&"Door_FL", &"Door_FR", &"Door_RL", &"Door_RR"]
## Exit socket -> door used on that side (driver = left = +X, the car faces +Z).
const EXIT_DOORS := {&"SOCKET_Exit_Left": &"Door_FL", &"SOCKET_Exit_Right": &"Door_FR"}
const SEAT_SOCKET := &"SOCKET_Seat_Driver"
const PASSENGER_SOCKET := &"SOCKET_Seat_Passenger"
## Exit socket -> enter socket on the same side (CR-1, T-ART-04 v1): where the character
## stands when the enter clip starts, in front of the door handle on the ground.
const ENTER_SOCKETS := {&"SOCKET_Exit_Left": &"SOCKET_Enter_Left", &"SOCKET_Exit_Right": &"SOCKET_Enter_Right"}
## Centre of the steering-wheel rim (CR-2, T-ART-04 v1) - driving pose / hand IK target.
const STEERING_SOCKET := &"SOCKET_SteeringWheel"
## World | Vehicles. Not Player | Characters (T-VEH-09): GodotPhysics gives a kinematic body infinite mass, and
## one pressed against the car jumps out of it at up to 100 m/s - that threw 1.4 t across the street. People
## still collide with the car, because THEIR mask has layer 4; the car just does not feel them.
const BODY_MASK := 1 | 8
const DriverInput := preload("res://Scripts/vehicle/driver_input.gd")

@export var data: VehicleData
## Ignore player input and use set_controls() values (tests, AI, cutscenes).
@export var control_override := false
## T-VEH-10: Jason took this car from somebody who was driving it (traffic, police, a script). That driver is out for
## good: set_controls() does nothing any more. The rules are in car_takeover.gd.
var driver_out := false

var state: State = State.IDLE
var driver: Node3D = null
## Marco's seat in M01 (T-MIS-01b). A passenger does not drive and does not block enter/exit.
var passenger: Node3D = null
var model: Node3D
## Wheel name -> generated VehicleWheel3D (asset mesh is its child).
var wheels: Dictionary = {}
## Wheel name -> asset wheel centre in body space (design pose, from the .glb).
var wheel_design_pos: Dictionary = {}
## Wheel name -> asset wheel node (Wheel_FL ...), posed from the physics wheel.
var wheel_meshes: Dictionary = {}
var asset_wheel_radius := 0.0
## Name -> asset node (sockets / doors / panels).
var sockets: Dictionary = {}
var doors: Dictionary = {}
var collision_shape: CollisionShape3D
var chase_camera: Camera3D
var health := 0.0
## Controls 0..1 (steer -1 right .. +1 left).
var throttle := 0.0
var brake_input := 0.0
var steer_input := 0.0
var handbrake_input := 0.0
## Current front wheel angle (deg, + = left).
var steer_angle_deg := 0.0
## Signed speed along the car's forward (+Z) axis, m/s.
var forward_speed := 0.0
var engine_pitch := 1.0
var assembly_errors: PackedStringArray = []

var _ext := Vector4.ZERO   # throttle, brake, steer, handbrake from set_controls()
## T-VEH-08: the player's hands and feet; null under UW_DRIVE_SABOTAGE=raw (debug builds only).
var _hands: DriverInput = null if OS.is_debug_build() and OS.get_environment("UW_DRIVE_SABOTAGE") == "raw" else DriverInput.new()
var _state_time := 0.0

var _exit_socket: StringName = &""
## Global pose where the driver's enter clip starts (get_enter_pose of the used side).
var enter_pose := Transform3D.IDENTITY
## Asset "SteeringWheel" node turned with steer_angle_deg (CR-2), null when the model has none.
var _steer_wheel: Node3D = null
var _steer_wheel_base := Transform3D.IDENTITY
var _door_open: Dictionary = {}     # name -> 0..1 current
var _door_target: Dictionary = {}   # name -> 0..1
var _door_closed: Dictionary = {}   # name -> closed Transform3D
var _door_sign: Dictionary = {}     # name -> +1/-1 (outward swing)
var damage: VehicleDamage          # T-VEH-09
var _people: VehiclePeople
var _stage := VehicleDamage.Stage.SOUND
var _parked_idle := false
var _doors_moving := false
var _stuck_parked := OS.is_debug_build() and OS.get_environment("UW_PARK_SABOTAGE") == "wake"
var _chase: ChaseRig
var _engine_audio: AudioStreamPlayer3D

func _ready() -> void:
	add_to_group("vehicles")
	assert(data != null and data.model_scene != null, "Vehicle needs VehicleData with model_scene")
	mass = data.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = data.center_of_mass
	collision_layer = 1 << 3  # layer 4 "Vehicles"
	collision_mask = BODY_MASK | (2 | 4 if VehicleDamage.sabotage() == "shove" else 0)
	contact_monitor = true
	max_contacts_reported = 8
	can_sleep = true
	health = data.max_health
	_assemble()
	_apply_sabotage()
	chase_camera = get_node_or_null("ChaseCamera") as Camera3D
	if chase_camera == null:
		chase_camera = Camera3D.new()
		chase_camera.name = "ChaseCamera"
		add_child(chase_camera)
	chase_camera.top_level = true
	chase_camera.current = false
	chase_camera.fov = data.cam_fov + UWSettings.fov_offset()
	_engine_audio = get_node_or_null("EngineAudio") as AudioStreamPlayer3D
	damage = VehicleDamage.new(self)
	_people = VehiclePeople.new(self)
	_snap_camera()
	CarLights.fit(self)                # T-VEH-07

# --- asset wiring -------------------------------------------------------------

## TD-020 debug-only sabotage: UW_VEHICLE_SABOTAGE=3 puts the car back on the unstable
## B-009 tuning (centre of mass 0.45 m, no anti-roll) -> the kerb test must FAIL.
## A release build never honours the switch, the tests run the debug build.
func _apply_sabotage() -> void:
	if not OS.is_debug_build():
		return
	if OS.get_environment("UW_VEHICLE_SABOTAGE") != "3":
		return
	center_of_mass = Vector3(0, 0.45, 0)
	for wn in wheels:
		(wheels[wn] as VehicleWheel3D).wheel_roll_influence = 0.1
	push_warning("Vehicle %s: SABOTAGE UW_VEHICLE_SABOTAGE=3 -> old B-009 tuning" % data.id)

func _assemble() -> void:
	model = data.model_scene.instantiate() as Node3D
	model.name = "Model"
	add_child(model)
	MaterialPass.apply(model)  # T-LOOK-02: clear-coat paint (glTF drops Blender's coat layer)
	var to_body := global_transform.affine_inverse()
	# Collision from the authored convex hull(s).
	var ucx: Array[Node] = []
	_find_prefix(model, "UCX_", ucx)
	for body in ucx:
		for c in body.get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape != null:
				var cs := CollisionShape3D.new()
				cs.name = "Collision_" + String(body.name)
				cs.shape = (c as CollisionShape3D).shape
				cs.transform = to_body * (c as CollisionShape3D).global_transform
				add_child(cs)
				if collision_shape == null:
					collision_shape = cs
		body.get_parent().remove_child(body)
		body.queue_free()
	if collision_shape == null:
		assembly_errors.append("no UCX_* collision in model")
	# Asset-declared wheel radius (glTF extras on the vehicle root).
	var extras_node := _find_extras_root(model)
	if extras_node != null:
		asset_wheel_radius = float(extras_node.get_meta("extras").get("uw_wheel_radius_m", 0.0))
	# Wheels.
	var sag := get_design_sag()
	for wn in WHEEL_NAMES:
		var mesh := model.find_child(String(wn), true, false) as Node3D
		if mesh == null:
			assembly_errors.append("wheel node %s missing" % wn)
			continue
		var centre := (to_body * mesh.global_transform).origin
		wheel_design_pos[wn] = centre
		if asset_wheel_radius <= 0.0 and mesh is MeshInstance3D:
			asset_wheel_radius = (mesh as MeshInstance3D).get_aabb().size.y * 0.5
		var w := VehicleWheel3D.new()
		w.name = "VW_" + String(wn)
		# Suspension attach point above the rest centre so that the static sag puts the
		# wheel centre back on the asset position when the car stands still.
		w.position = centre + Vector3.UP * (data.suspension_rest_length - sag)
		var front := centre.z > 0.0
		w.use_as_steering = front
		w.use_as_traction = (data.drive == 2) or (data.drive == 0 and not front) or (data.drive == 1 and front)
		w.wheel_radius = data.wheel_radius
		w.wheel_rest_length = data.suspension_rest_length
		w.suspension_travel = data.suspension_travel
		w.suspension_stiffness = data.suspension_stiffness
		w.suspension_max_force = data.suspension_max_force
		w.damping_compression = data.damping_compression
		w.damping_relaxation = data.damping_relaxation
		w.wheel_friction_slip = data.friction_slip_front if front else data.friction_slip_rear
		w.wheel_roll_influence = data.roll_influence
		add_child(w)
		# The asset mesh stays in the asset hierarchy (LOD children follow it); its pose is
		# copied from the physics wheel every frame in _update_wheel_visuals().
		wheels[wn] = w
		wheel_meshes[wn] = mesh
	if asset_wheel_radius > 0.0 and absf(asset_wheel_radius - data.wheel_radius) > 0.01:
		assembly_errors.append("data.wheel_radius %.3f != asset %.3f" % [data.wheel_radius, asset_wheel_radius])
	# Doors (hinge pivot = node origin, vertical hinge = local Y).
	for dn in DOOR_NAMES:
		var d := model.find_child(String(dn), true, false) as Node3D
		if d == null:
			# Rear doors are optional: coupes and muscle cars have two (T-VEH-01).
			if dn != &"Door_RL" and dn != &"Door_RR":
				assembly_errors.append("door node %s missing" % dn)
			continue
		doors[dn] = d
		_door_closed[dn] = d.transform
		_door_open[dn] = 0.0
		_door_target[dn] = 0.0
		# Door leaf extends backwards (-Z) from the hinge: swing outward = rotate the
		# rear edge away from the centre line (left side +X -> negative yaw).
		_door_sign[dn] = -1.0 if (to_body * d.global_transform).origin.x > 0.0 else 1.0
	var found: Array[Node] = []
	_find_prefix(model, "SOCKET_", found)
	for s in found:
		sockets[StringName(s.name)] = s
	for need in [SEAT_SOCKET, PASSENGER_SOCKET, &"SOCKET_Exit_Left", &"SOCKET_Exit_Right"]:
		if not sockets.has(need):
			assembly_errors.append("socket %s missing" % need)
	# CR-2 (T-ART-04 v1): a separate SteeringWheel node is turned with steer_angle_deg.
	_steer_wheel = model.find_child("SteeringWheel", true, false) as Node3D
	if _steer_wheel != null:
		_steer_wheel_base = _steer_wheel.global_transform
	for e in assembly_errors:
		push_warning("Vehicle %s: %s" % [data.id, e])

## Godot 4.7.2 (GodotPhysics) VehicleBody3D static suspension compression, measured:
## 4.0 / suspension_stiffness metres, independent of mass (0.100 m at k = 40, 0.050 m at 80).
## (Theory g / (4 k) = 0.061 m does not match the engine.) test_vehicle.gd checks that the
## parked body origin sits on the ground (+-1 cm) - recalibrate here if that test fails.
const STATIC_SAG_K := 4.0

## Static suspension compression (m) the wheel attach points are raised by, so a parked car
## stands at its design height (asset origin on the ground, tyres touching it).
func get_design_sag() -> float:
	return STATIC_SAG_K / maxf(data.suspension_stiffness, 0.01)

static func _find_prefix(n: Node, prefix: String, out: Array[Node]) -> void:
	for c in n.get_children():
		if String(c.name).begins_with(prefix):
			out.append(c)
		_find_prefix(c, prefix, out)

static func _find_extras_root(n: Node) -> Node:
	if n.has_meta("extras") and n.get_meta("extras") is Dictionary and n.get_meta("extras").has("uw_wheel_radius_m"):
		return n
	for c in n.get_children():
		var r := _find_extras_root(c)
		if r != null:
			return r
	return null

func get_socket(socket_name: StringName) -> Node3D:
	return sockets.get(socket_name) as Node3D

# --- controls -----------------------------------------------------------------

## Drive without the input map (tests / AI). Enables control_override.
func set_controls(p_throttle: float, p_brake: float, p_steer: float, p_handbrake := 0.0) -> void:
	if driver_out:
		return
	control_override = true
	_held = false
	_ext = Vector4(clampf(p_throttle, 0, 1), clampf(p_brake, 0, 1), clampf(p_steer, -1, 1), clampf(p_handbrake, 0, 1))
	if _parked_idle and sleeping and (_ext.x > 0.0 or _ext.y > 0.0):
		sleeping = false

var _held := false                      # see hold_still()

## Holds the car on the brakes, whoever sits in it (the grid of a street race, a cruiser whose officers are out), and
## gives it back. Unlike set_controls(0, 1, 0) it never turns into reverse once the car stands.
func hold_still(on: bool) -> void:
	CarTakeover.release(self)
	if on:
		control_override = true
		_held = true
		_ext = Vector4(0, 1, 0, 1)

const TALK_GRACE := 0.35                ## s after a talk: a press this soon was still meant for the talk (DialogueSkip)

## The game takes the wheel from Jason for as long as somebody holds it: a filmed talk (hold_for), or a failure, a death
## or an arrest (InputGate, asked here so that it also covers the car a retry puts him into). The car brakes to a stop
## and stays, whoever drove it before and whatever set_controls() says, and he cannot get out. Each holder only takes
## back its own hold.
var _holders := {}
var _taken := false                     # the answer of this tick
var _free_for := 1.0                    # seconds since he has the car back
func hold_for(who: StringName, on: bool) -> void:
	if on and not CarTakeover.sabotage("talk_drives"):
		_holders[who] = true
	else:
		_holders.erase(who)

func taken_away() -> bool:
	return not _holders.is_empty() or (driver is PlayerController and InputGate.closed() and not CarTakeover.sabotage("dead_hands"))

func is_wrecked() -> bool:
	return health <= data.max_health * data.wreck_health_fraction

## The player is driving himself (not traffic, not a scripted ride).
func _by_hand() -> bool:
	return _hands != null and state == State.DRIVING and not control_override and not _taken

func _wheelbase() -> float:
	var front: Vector3 = wheel_design_pos.get(&"Wheel_FL", Vector3(0, 0, 1.4))
	var rear: Vector3 = wheel_design_pos.get(&"Wheel_RL", Vector3(0, 0, -1.4))
	return front.z - rear.z

## What full deflection gives the player at this speed (degrees at the front wheels).
func player_lock_deg(speed: float, stick: bool) -> float:
	return data.get_max_steer_deg(speed) if _hands == null else DriverInput.lock_deg(data, _wheelbase(), speed, stick)

func _read_controls(delta: float) -> void:
	if _by_hand():
		_hands.update(delta, data, forward_speed)
		throttle = _hands.gas
		brake_input = maxf(_hands.brake, _hands.back)
		steer_input = _hands.steer
		handbrake_input = Input.get_action_strength("vehicle_handbrake")
		return
	if _hands != null:
		_hands.reset()
	if _taken:
		throttle = 0.0; brake_input = 1.0; steer_input = 0.0
		handbrake_input = 1.0 if absf(forward_speed) < 1.0 else 0.0      # pulled at speed it would throw the tail out
	elif control_override:
		throttle = _ext.x; brake_input = _ext.y; steer_input = _ext.z; handbrake_input = _ext.w
	elif state == State.DRIVING:
		throttle = Input.get_action_strength("vehicle_accelerate")
		brake_input = Input.get_action_strength("vehicle_brake")
		steer_input = Input.get_axis("move_right", "move_left")
		handbrake_input = Input.get_action_strength("vehicle_handbrake")
	else:
		throttle = 0.0; brake_input = 0.0; steer_input = 0.0
		handbrake_input = 1.0 if driver == null else 0.0  # parked = handbrake on

func _physics_process(delta: float) -> void:
	_state_time += delta
	# Finish one full update on entering sleep. The physics body stays live:
	# a contact, driver or external control resumes the usual path immediately.
	var parked := sleeping and state == State.IDLE and driver == null and passenger == null \
		and not control_override and steer_angle_deg == 0.0
	if _parked_idle and (parked or _stuck_parked):
		if _doors_moving:
			_update_doors(delta)
		return
	_parked_idle = parked
	forward_speed = linear_velocity.dot(global_basis.z)
	_taken = taken_away()
	_free_for = 0.0 if _taken else _free_for + delta
	_read_controls(delta)
	_update_state()
	_apply_drive(delta)
	damage.step(delta)
	_people.step(delta)
	_update_stage()
	_update_doors(delta)
	_update_wheel_visuals()
	_update_steering_wheel()
	if driver != null:
		_attach_driver()
	if passenger != null:
		_attach_passenger()
	if state == State.DRIVING or state == State.ENTERING:
		_update_camera(delta)
	_update_audio()

func _apply_drive(delta: float) -> void:
	var engine := 0.0
	var brake_v := 0.0
	var dead := is_wrecked()
	if throttle > 0.0 and not dead:
		engine = data.engine_force * throttle * data.power_factor(forward_speed) * damage.power()
	var by_hand := _by_hand()
	if by_hand:
		brake_v = data.brake_force * _hands.brake
		if _hands.back > 0.0 and not dead:
			engine = -data.reverse_force * _hands.back
	elif brake_input > 0.0:
		if forward_speed > data.reverse_switch_speed or throttle > 0.0:
			brake_v = data.brake_force * brake_input
		elif not dead and forward_speed > -data.reverse_top_speed:
			engine = -data.reverse_force * brake_input
	if _held or _taken or state == State.ENTERING or state == State.EXITING:
		engine = 0.0                     # it stands before he sits or steps out (T-VEH-10)
		brake_v = data.brake_force
	if engine == 0.0 and brake_v == 0.0:
		brake_v = data.coast_brake if by_hand and _hands.coasting and absf(forward_speed) < 6.0 else data.idle_brake
	# A body the physics server has put to rest gets no wheel forces at all: full gas and not a centimetre. Whether that was
	# live finding F-2-1 is not proven; it can no longer happen.
	if engine != 0.0 and sleeping and not _stuck_parked:
		sleeping = false
	# Rolling resistance + aero drag on the planar velocity.
	var v := linear_velocity
	v.y = 0.0
	var spd := v.length()
	if spd > 0.05:
		apply_central_force(-v / spd * (data.rolling_resistance + data.air_drag * spd * spd))
	# Steering: speed-dependent limit, rate-limited.
	var target := steer_input * data.get_max_steer_deg(forward_speed)
	if by_hand:
		target = steer_input * _hand_lock_deg()
	steer_angle_deg = move_toward(steer_angle_deg, target, data.steer_rate_deg * delta)
	steering = deg_to_rad(steer_angle_deg)
	var n_traction := 0
	for wn in wheels:
		if (wheels[wn] as VehicleWheel3D).use_as_traction:
			n_traction += 1
	for wn in wheels:
		var w := wheels[wn] as VehicleWheel3D
		var rear: bool = not w.use_as_steering
		w.engine_force = engine / maxf(n_traction, 1) if w.use_as_traction else 0.0
		var b := brake_v
		if rear and handbrake_input > 0.0:
			b += data.handbrake_force * handbrake_input
			w.engine_force = 0.0  # Godot ignores brake on a wheel with engine force
			w.wheel_friction_slip = lerpf(data.friction_slip_rear, data.handbrake_rear_slip, handbrake_input)
		elif rear:
			w.wheel_friction_slip = data.friction_slip_rear
		w.brake = b

## Usable lock now. In a slide the wheels may also turn as far as the car is sideways, or he could
## not catch it.
func _hand_lock_deg() -> float:
	var lock := player_lock_deg(forward_speed, _hands.on_stick())
	var side := linear_velocity.dot(global_basis.x)
	if forward_speed > 4.0 and side * steer_input > 0.0:
		lock += rad_to_deg(atan2(absf(side), forward_speed))
	return minf(lock, data.steer_max_deg)

## Asset wheel pose = physics wheel spin/steer basis, centre one radius above the ground
## contact along the suspension axis (VehicleWheel3D's own node position is drawn ~1.5/k m
## too low by Godot 4.7.2, which would sink the tyres into the road).
func _update_wheel_visuals() -> void:
	var up := global_basis.y.normalized()
	for wn in wheels:
		var w := wheels[wn] as VehicleWheel3D
		var centre := w.global_position
		if w.is_in_contact():
			centre = w.get_contact_point() + up * w.wheel_radius
		(wheel_meshes[wn] as Node3D).global_transform = Transform3D(w.global_basis, centre)

## How long the enter/exit sequence takes (T-GP-04). The CLIP drives it: SK_Jason's
## A_Jason_Car_Enter_L/R / A_Jason_Car_Exit_L/R lengths are the real timings, and VehicleData only
## supplies a fallback for a driver without a character model. Both are pure lookups (a clip
## length does not change while the car is in use), so there is no cached value to go stale.
func enter_duration() -> float:
	var side := "left" if _exit_socket == &"SOCKET_Exit_Left" else "right"
	return _driver_clip_length("car_enter_" + side, data.enter_time)


func exit_duration() -> float:
	var side := "left" if _exit_socket == &"SOCKET_Exit_Left" else "right"
	return _driver_clip_length("car_exit_" + side, data.exit_time)


func _driver_clip_length(slot: String, fallback: float) -> float:
	var vis := _driver_visual()
	if vis != null:
		var l := vis.clip_length(slot)
		if l > 0.0:
			return l
	return fallback


func _driver_visual() -> CharacterVisual:
	if driver == null:
		return null
	return driver.get("visual") as CharacterVisual


## Plays the driver's enter/exit clip (no-op for drivers without a character model). With
## right_side (door was SOCKET_Exit_Right) the visual picks the _R clip when the model ships
## it (L12 export: A_Jason_Car_Enter_R/_Exit_R) and falls back to the _L clip otherwise.
func _play_driver_clip(slot: String, right_side := false) -> void:
	var vis := _driver_visual()
	if vis != null:
		vis.play_one_shot(vis.car_clip_name(slot, right_side))


## Damage entry point for gunfire (T-AI-03). Applies TD-015: the car always takes the hit, the
## driver only takes `driver_window_fraction` of a hit that comes through his window.
## Returns the DamageInfo that was applied to the CAR so callers can report a hit.
func apply_hit_damage(amount: float, hit_position: Vector3, source: Node = null) -> DamageInfo:
	var split := VehicleTargeting.split_damage(self, hit_position, amount)
	shot_at.emit(VehicleTargeting.hit_zone(self, hit_position, 0.6), source)
	var info := DamageInfo.new()
	info.amount = float(split["car"])
	info.base_damage = amount
	info.position = hit_position
	info.source = source
	info.weapon_id = &"vehicle_hit"
	if info.amount > 0.0:
		take_damage(info.amount, source)
	var drv: float = split["driver"]
	if drv > 0.0 and driver != null and driver.has_method("get") and driver.get("health") is DamageReceiver:
		var dinfo := DamageInfo.new()
		dinfo.amount = drv
		dinfo.base_damage = amount
		dinfo.position = hit_position
		dinfo.source = source
		dinfo.weapon_id = &"driver_window"
		(driver.get("health") as DamageReceiver).apply_damage(dinfo)
	return info

## World-space centre of the drawn wheel (tests).
func get_wheel_visual_centre(wn: StringName) -> Vector3:
	return (wheel_meshes[wn] as Node3D).global_position

## Already rolling at this speed: a car that enters a scene in motion did not hit anything to get there.
func roll_on(velocity: Vector3) -> void:
	linear_velocity = velocity
	if damage != null:
		damage.forgive()

## The one way a car loses health (T-VEH-09): a crash (`impact` = closing speed, m/s), a bullet or blast, the fire.
func take_damage(amount: float, by: Node = null, impact := 0.0) -> void:
	var was := is_wrecked()
	health = maxf(health - amount, 0.0)
	if amount > 0.0:
		CarFire.update(self, by)
	crashed.emit(impact, amount)
	if not was and is_wrecked():
		wrecked.emit()
	_update_stage()

## Back to `share` of full health; smoke, fire and soot go (retry, workshop).
func repair(share := 1.0) -> void:
	health = data.max_health * clampf(share, 0.0, 1.0)
	damage.forgive()
	_update_stage()

func condition() -> VehicleDamage.Stage:
	return _stage

func _update_stage() -> void:
	var now := VehicleDamage.stage_of(self)
	if now != _stage:
		_stage = now
		condition_changed.emit(now)

func _update_audio() -> void:
	engine_pitch = lerpf(data.pitch_idle, data.pitch_max, data.rpm_fraction(forward_speed))
	if damage.held:                           # it strains against the pole, it does not idle there
		engine_pitch = lerpf(data.pitch_idle, data.pitch_max, 0.45 * maxf(throttle, brake_input))
	if damage.misfires() and VehicleDamage.sabotage() != "silent":
		engine_pitch = maxf(engine_pitch * 0.72, data.pitch_idle * 0.8)
	if _engine_audio != null:
		_engine_audio.pitch_scale = engine_pitch

# --- doors --------------------------------------------------------------------

func open_door(door: StringName) -> void:
	if doors.has(door) and _door_target[door] != 1.0:
		_door_target[door] = 1.0
		_doors_moving = true
		door_changed.emit(door, true)

func close_door(door: StringName) -> void:
	if doors.has(door) and _door_target[door] != 0.0:
		_door_target[door] = 0.0
		_doors_moving = true
		door_changed.emit(door, false)

## 0 = closed .. 1 = fully open.
func get_door_open(door: StringName) -> float:
	return float(_door_open.get(door, 0.0))

func _update_doors(delta: float) -> void:
	_doors_moving = false
	var rate := 1.0 / maxf(data.door_swing_time, 0.01)
	for dn in doors:
		var cur: float = _door_open[dn]
		var tgt: float = _door_target[dn]
		if cur == tgt:
			continue
		cur = move_toward(cur, tgt, rate * delta)
		if cur != tgt:
			_doors_moving = true
		_door_open[dn] = cur
		var closed: Transform3D = _door_closed[dn]
		var yaw: float = _door_sign[dn] * deg_to_rad(data.door_open_deg) * cur
		(doors[dn] as Node3D).transform = Transform3D(closed.basis * Basis(Vector3.UP, yaw), closed.origin)

# --- enter / exit -------------------------------------------------------------

## The socket that marks where a character stands to enter on this side: the CR-1
## SOCKET_Enter_* when the asset has it (v1), otherwise the exit socket (v0 assets).
func _enter_probe(exit_socket: StringName) -> Node3D:
	var enter_sn: StringName = ENTER_SOCKETS.get(exit_socket, &"")
	var s := get_socket(enter_sn) if enter_sn != &"" else null
	return s if s != null else get_socket(exit_socket)

## Metres from p to the nearest door he can get in at now, INF without one. The one test for hint and button (T-VEH-10).
func get_enter_distance(p: Node3D) -> float:
	if is_wrecked() and VehicleDamage.sabotage() != "wreck":
		return INF                            # T-VEH-09: a dead car is not offered
	return CarTakeover.reach(self, p)

## CR-1 (T-ART-04 v1): global start pose of the enter clip on this side - position of
## SOCKET_Enter_* (ground, in front of the door handle), +Z horizontal facing the door,
## Y up. The facing is derived from the door geometry so it holds in Godot no matter how
## the socket axes were authored in Blender. Falls back to the exit socket on v0 assets.
func get_enter_pose(exit_socket: StringName) -> Transform3D:
	var s := _enter_probe(exit_socket)
	if s == null:
		return global_transform
	var door: Node3D = doors.get(EXIT_DOORS.get(exit_socket, &"")) as Node3D
	var facing := (door.global_position if door != null else s.global_position) - s.global_position
	facing.y = 0.0
	if facing.length() < 0.01:
		facing = -global_basis.z
		facing.y = 0.0
	if facing.length() < 0.01:
		facing = Vector3.FORWARD
	# Basis.looking_at points -Z along the argument, so -facing puts +Z on the facing.
	return Transform3D(Basis.looking_at(-facing.normalized(), Vector3.UP), s.global_position)

## CR-2 (T-ART-04 v1): global pose of the steering-wheel rim centre (SOCKET_SteeringWheel)
## - driving pose / hand IK target.
func get_steering_wheel_pose() -> Transform3D:
	var s := get_socket(STEERING_SOCKET)
	return s.global_transform if s != null else global_transform

## CR-2 (T-ART-04 v1): the steering column axis, from the rim centre towards the driver
## seat. Derived from geometry so it is correct regardless of the authored socket axes.
func get_steering_column_axis() -> Vector3:
	var s := get_socket(STEERING_SOCKET)
	var seat := get_socket(SEAT_SOCKET)
	if s == null or seat == null:
		return global_basis.z
	return (seat.global_position - s.global_position).normalized()

## The rim tilts towards the driver's shoulders. The line to the seat socket
## points at the hips instead. See wheel_frame() in vehicles/interior.py.
func get_steering_rim_axis() -> Vector3:
	return (global_basis * Vector3(0.0, 0.55, -0.83)).normalized()

## Called by PlayerController (enter_vehicle pressed near the car).
func enter(p: Node3D) -> bool:
	if get_enter_distance(p) == INF:
		return false
	var side := _nearest_side(p.global_position)
	if side == &"SOCKET_Exit_Right" and CarTakeover.sabotage("deaf_door"):
		return false
	enter_pose = get_enter_pose(side)
	CarTakeover.take(self)
	driver = p
	if p.has_method("set_in_vehicle"):
		p.set_in_vehicle(self)
	_play_driver_clip("car_enter", side == &"SOCKET_Exit_Right")
	_exit_socket = side
	open_door(EXIT_DOORS[side])
	_set_state(State.ENTERING)
	sleeping = false
	_snap_camera()
	chase_camera.current = true
	entered.emit(p)
	return true

## Seats an ally on the passenger side (Marco in M01). Unlike enter() this does not change the
## vehicle state, takes no input and never opens a door sequence: the passenger is simply
## parented to the seat socket. False if the seat is taken or the node is not a Node3D.
func enter_passenger(p: Node3D) -> bool:
	if p == null or passenger != null or p == driver:
		return false
	var seat := get_socket(PASSENGER_SOCKET)
	if seat == null:
		push_error("%s: no %s socket" % [name, PASSENGER_SOCKET])
		return false
	passenger = p
	_attach_passenger()
	return true

## Frees the passenger seat. The caller decides where the body goes (see AllyCompanion.unboard).
func leave_passenger() -> Node3D:
	var p := passenger
	passenger = null
	return p

func _attach_passenger() -> void:
	var seat := get_socket(PASSENGER_SOCKET)
	if seat != null and passenger != null and is_instance_valid(passenger):
		passenger.global_transform = seat.global_transform

var _way_out := Vector3.INF             # where he climbs out when both doors are blocked
var _blocked_press := -100000           # physics frame of the last press at two blocked doors

## Starts the exit sequence; false if too fast or both exits are blocked. He is never locked in for good (T-VEH-10):
## out of a wreck or a car on its side he climbs at once, out of any other at the second press.
func request_exit() -> bool:
	if state != State.DRIVING or driver == null or taken_away() and not CarTakeover.sabotage("thrown_out"):
		return false
	if absf(forward_speed) > data.exit_max_speed:
		return false
	_way_out = Vector3.INF
	var side := &""
	var lies := global_basis.y.y < CarTakeover.UPRIGHT      # its doors point at the ground and the sky
	for sn in [&"SOCKET_Exit_Left", &"SOCKET_Exit_Right"]:
		if not lies and is_exit_free(sn):
			side = sn
			break
	if side == &"":
		var now := Engine.get_physics_frames()
		var again := now - _blocked_press < CarTakeover.PRESS_AGAIN * Engine.physics_ticks_per_second
		_blocked_press = now
		if again or CarTakeover.helpless(self):
			_way_out = CarTakeover.way_out(self)
		if not _way_out.is_finite():
			exit_blocked.emit()
			return false
		side = &"SOCKET_Exit_Left"
	_exit_socket = side
	if not _way_out.is_finite():
		open_door(EXIT_DOORS[side])
	_set_state(State.EXITING)
	return true

## Wheel compression can put a door socket below the road. Only lift the feet
## onto a walkable step; the full exit cylinder must still fit there.
func _exit_position(socket: Node3D) -> Vector3:
	var pos := socket.global_position
	var player := driver as PlayerController
	if player == null or player.step_height <= 0.0:
		return pos
	var ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * player.step_height, pos, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and (hit.normal as Vector3).angle_to(Vector3.UP) <= player.floor_max_angle:
		return hit.position
	return pos

## True if a standing player cylinder fits at the exit socket (own car included).
func is_exit_free(socket_name: StringName) -> bool:
	var s := get_socket(socket_name)
	if s == null:
		return false
	var probe := CylinderShape3D.new()
	probe.radius = data.exit_check_radius
	probe.height = data.exit_check_height - 0.1
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = probe
	q.transform = Transform3D(Basis.IDENTITY, _exit_position(s) + Vector3.UP * (0.05 + probe.height * 0.5))
	q.collision_mask = 1 | 4 | 8  # World | Characters | Vehicles
	if driver is CollisionObject3D:
		q.exclude = [(driver as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

## The exit side whose enter/exit socket is nearest to pos.
func _nearest_side(pos: Vector3) -> StringName:
	var best := &"SOCKET_Exit_Left"
	var bd := INF
	for sn in EXIT_DOORS:
		var s := _enter_probe(sn)
		if s != null and s.global_position.distance_to(pos) < bd:
			bd = s.global_position.distance_to(pos)
			best = sn
	return best

## CR-2 (T-ART-04 v1): turns the asset's SteeringWheel node (when the model has one) with
## steer_angle_deg around the steering column axis, pivoting on the rim centre socket.
func _update_steering_wheel() -> void:
	if _steer_wheel == null or not is_instance_valid(_steer_wheel):
		return
	var s := get_socket(STEERING_SOCKET)
	if s == null:
		return
	var axis := get_steering_column_axis()
	var rot := Transform3D(Basis(axis, deg_to_rad(steer_angle_deg)), Vector3.ZERO)
	_steer_wheel.global_transform = Transform3D(Basis.IDENTITY, s.global_position) * rot * Transform3D(Basis.IDENTITY, -s.global_position) * _steer_wheel_base

func _set_state(s: State) -> void:
	state = s
	_state_time = 0.0
	# B-011: the driver is drawn in the seat (sit clip) while DRIVING. The enter/exit clips are
	# not yet aligned to the door, so the body stays hidden during ENTERING / EXITING.
	if s == State.DRIVING:
		_seat_driver_visual(true)
	elif s == State.EXITING:
		_seat_driver_visual(false)
		_play_driver_clip("car_exit", _exit_socket == &"SOCKET_Exit_Right")


## Shows the driver on SOCKET_Seat_Driver with the sit clip (on) or hides him again (off).
func _seat_driver_visual(on: bool) -> void:
	var vis := _driver_visual()
	if vis == null:
		return
	if on:
		vis.visible = vis.set_seated("sit_driver", get_socket(SEAT_SOCKET))
	else:
		vis.set_seated("")
		vis.visible = false

func _update_state() -> void:
	match state:
		State.ENTERING:
			handbrake_input = 1.0
			if _state_time >= enter_duration():
				close_door(EXIT_DOORS[_exit_socket])
				_set_state(State.DRIVING)
		State.DRIVING:
			if not control_override and _state_time > 0.2 and (_free_for > TALK_GRACE or CarTakeover.sabotage("thrown_out")) and Input.is_action_just_pressed("enter_vehicle"):
				request_exit()
		State.EXITING:
			handbrake_input = 1.0
			if _state_time >= exit_duration():
				_finish_exit()

## Immediate driver removal without the exit clip - for checkpoint restarts when Jason died
## behind the wheel (B-M01-05, T-BUILD-02). Same end state as a normal exit.
func eject_driver() -> void:
	if driver == null:
		return
	_way_out = Vector3.INF
	if _exit_socket == &"" or not EXIT_DOORS.has(_exit_socket):
		_exit_socket = &"SOCKET_Exit_Left"
	_finish_exit()

func _finish_exit() -> void:
	var p := driver
	var pos := _way_out if _way_out.is_finite() else _exit_position(get_socket(_exit_socket))
	_way_out = Vector3.INF
	close_door(EXIT_DOORS[_exit_socket])
	_seat_driver_visual(false)  # eject_driver() comes straight from DRIVING
	driver = null
	CarTakeover.release(self)
	_set_state(State.IDLE)
	chase_camera.current = false
	var yaw := global_rotation.y
	var at := Transform3D(Basis(Vector3.UP, yaw), pos)
	if p.has_method("leave_vehicle"):
		p.leave_vehicle(self, at)
	else:
		p.global_transform = at
	exited.emit(p)

func _attach_driver() -> void:
	var seat := get_socket(SEAT_SOCKET)
	if seat != null:
		driver.global_position = seat.global_position

# --- chase camera (T-CAM-01: Scripts/vehicle/chase_rig.gd) -------------------

func _snap_camera() -> void:
	if _chase == null:
		_chase = ChaseRig.fit(self, chase_camera)
	_chase.snap()

func _update_camera(delta: float) -> void:
	_chase.update(delta)
