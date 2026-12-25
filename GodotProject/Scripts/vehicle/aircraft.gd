# UNDERWORLD - small aircraft (T-OW-03, M05 "Wings"): arcade flight on a CharacterBody3D.
# The player enters it like a car (group "vehicles", get_enter_distance / enter / request_exit),
# so PlayerController needs no changes. Flight model, deliberately simple and stable:
#   * throttle spools toward the target (sprint = more, crouch = less), thrust minus quadratic drag
#   * on the ground: nose-wheel steering, rotation at V_ROTATE with the stick pulled
#   * in the air the plane flies along its nose; roll sets the bank, bank turns (g * tan(bank) / v)
#   * below V_STALL the nose drops and the plane sinks; hitting anything fast = wrecked
# Model: VH_Plane_Small_01 (+Z forward, sockets SOCKET_Seat_Driver / SOCKET_Exit_Left / _Right).
class_name Aircraft
extends CharacterBody3D

signal entered(p: Node3D)
signal exited(p: Node3D)
signal wrecked

# Audio autoload compiles this script before the first asset import. Resolve the default on instantiation.
@export var model_scene: PackedScene = load("res://Assets/Vehicles/VH_Plane_Small_01/VH_Plane_Small_01.glb")
@export var max_thrust := 7.0          # m/s^2 at full throttle
@export var drag_k := 0.0018           # quadratic drag (top speed ~62 m/s)
@export var v_rotate := 30.0
@export var v_stall := 22.0
@export var pitch_rate := 0.75         # rad/s at full stick
@export var max_bank := 0.85           # rad
@export var crash_speed := 14.0
@export var control_override := false

var driver: Node3D = null
var throttle := 0.0
var speed := 0.0
var yaw := 0.0
var pitch := 0.0                       # nose up = positive
var bank := 0.0
var on_ground := true
var is_wrecked := false
var sockets := {}
var _ext := Vector3.ZERO               # throttle target, pitch stick, roll stick (set_controls)
var _cam: Camera3D
var _guard := LensGuard.new()          # T-CAM-01
var _stretch := 1.0
var _prop: Node3D

func _ready() -> void:
	add_to_group("vehicles")
	add_to_group(&"aircraft")
	collision_layer = 8
	collision_mask = 1 | 8
	var m := model_scene.instantiate() as Node3D
	m.name = "Model"
	add_child(m)
	VisualOnly.strip(m)
	for n in m.find_children("SOCKET_*", "", true, false):
		sockets[StringName(n.name)] = n
	_prop = m.find_child("Propeller", true, false) as Node3D
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 1.6, 7.2)      # fuselage + engine; the wings never touch the street
	cs.shape = box
	cs.position = Vector3(0, 0.8, 0.4)        # box bottom = wheel contact (y 0 in the model)
	add_child(cs)
	_cam = Camera3D.new()
	_cam.name = "ChaseCamera"
	_cam.position = CAM_BEHIND
	_cam.rotation = Vector3(-0.12, PI, 0)
	_cam.far = 4000.0
	add_child(_cam)
	yaw = rotation.y
	floor_snap_length = 0.3

const CAM_BEHIND := Vector3(0, 3.4, -11.5)
const CAM_OVER := Vector3(0, 3.0, 0)   # over the cabin

## T-CAM-01: the same rule as in a car. A hangar wall, a parked car or a low roof brings the lens closer at
## once; it eases back out. `delta` < 0: at once.
func _place_camera(delta: float) -> void:
	if LensGuard.sabotaged("chase"):
		return
	_guard.begin(get_world_3d(), [get_rid()])
	var inside := global_transform * Vector3(0, 1.3, 0)
	var top := global_transform * CAM_OVER
	top = inside.lerp(top, _guard.reach(inside, top, true))
	var free := _guard.reach(top, global_transform * CAM_BEHIND)
	_stretch = free if delta < 0.0 else minf(free, _stretch + (free - _stretch) * (1.0 - exp(-3.0 * delta)) + 0.0005)
	_cam.global_position = top.lerp(global_transform * CAM_BEHIND, _stretch)

func get_socket(n: StringName) -> Node3D:
	return sockets.get(n)

func get_enter_distance(p: Node3D) -> float:
	if driver != null or is_wrecked:
		return INF
	var best := INF
	for s in [&"SOCKET_Exit_Left", &"SOCKET_Exit_Right"]:
		var n := get_socket(s)
		if n != null:
			best = minf(best, n.global_position.distance_to(p.global_position))
	return best if best < 3.0 else INF

func enter(p: Node3D) -> bool:
	if driver != null or is_wrecked:
		return false
	driver = p
	if p.has_method("set_in_vehicle"):
		p.set_in_vehicle(self)
	_place_camera(-1.0)
	_cam.current = true
	throttle = 0.0
	entered.emit(p)
	return true

func request_exit() -> bool:
	if driver == null or not on_ground or speed > 3.0:
		return false
	var p := driver
	driver = null
	var ex := get_socket(&"SOCKET_Exit_Left")
	var at := ex.global_transform if ex != null else global_transform
	if p.has_method("leave_vehicle"):
		p.leave_vehicle(self, at)
	exited.emit(p)
	return true

## Wings restarts on foot. Park before releasing the driver so normal flight
## still forbids exiting in midair, and the camera returns to the player.
func reset_on_runway(spawn: Transform3D) -> void:
	global_transform = spawn
	yaw = rotation.y
	pitch = 0.0
	bank = 0.0
	speed = 0.0
	throttle = 0.0
	velocity = Vector3.ZERO
	control_override = false
	_ext = Vector3.ZERO
	is_wrecked = false
	on_ground = true
	if driver != null:
		request_exit()

## Tests / AI: throttle target 0..1, pitch stick -1..1 (+ = nose up), roll stick -1..1 (+ = right).
func set_controls(p_throttle: float, p_pitch: float, p_roll: float) -> void:
	control_override = true
	_ext = Vector3(clampf(p_throttle, 0, 1), clampf(p_pitch, -1, 1), clampf(p_roll, -1, 1))

func altitude() -> float:
	return global_position.y

func _inputs() -> Vector3:
	if control_override:
		return _ext
	if driver == null or InputGate.closed():
		return Vector3(0.0, 0.0, 0.0)
	var t := throttle
	if Input.is_action_pressed("sprint"):
		t = 1.0
	elif Input.is_action_pressed("crouch"):
		t = 0.0
	else:
		t = maxf(throttle, 0.0)
	var pitch_in := Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
	var roll_in := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	return Vector3(t, pitch_in, roll_in)

func _physics_process(delta: float) -> void:
	if is_wrecked:
		velocity.y -= 9.8 * delta
		move_and_slide()
		return
	var inp := _inputs()
	if OS.is_debug_build() and OS.get_environment("UW_AIR_SABOTAGE") == "1":
		inp.y = 0.0                                          # negative control: the elevator is dead
	throttle = move_toward(throttle, inp.x, delta * 0.6)
	var acc := throttle * max_thrust - drag_k * speed * speed
	if on_ground:
		acc -= 0.35 if throttle < 0.05 else 0.08            # rolling friction / brakes at idle
	acc -= 9.8 * sin(pitch) * (0.0 if on_ground else 1.0)
	speed = maxf(0.0, speed + acc * delta)
	if on_ground:
		yaw -= inp.z * 0.55 * delta * clampf(speed / 8.0, 0.0, 1.0)
		bank = move_toward(bank, 0.0, delta)
		if speed > v_rotate and inp.y > 0.2:
			pitch = move_toward(pitch, 0.16, pitch_rate * 0.5 * delta)
		else:
			pitch = move_toward(pitch, 0.0, delta)
	else:
		pitch = clampf(pitch + inp.y * pitch_rate * delta, -0.6, 0.6)
		bank = move_toward(bank, inp.z * max_bank, 1.4 * delta)
		yaw -= 9.81 * tan(bank) / maxf(speed, 15.0) * delta
		if speed < v_stall:
			pitch = move_toward(pitch, -0.35, 0.5 * delta)    # stall: the nose drops
	rotation = Vector3(-pitch, yaw, bank)          # +bank = right wing down (+Z forward, right = -X)
	var fwd := global_basis.z
	velocity = fwd * speed
	if on_ground:
		velocity.y = minf(velocity.y, 0.0) - 2.0 if pitch < 0.1 else velocity.y
	elif speed < v_stall:
		velocity.y -= (v_stall - speed) * 0.6
	var impact := speed
	move_and_slide()
	on_ground = is_on_floor()
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y < 0.7 and impact > crash_speed:
			_wreck()
			return
		if c.get_normal().y >= 0.7 and not on_ground and impact > 8.0 and absf(pitch) > 0.35:
			_wreck()
			return
	if _prop != null:
		_prop.rotate_z(throttle * 60.0 * delta + 2.0 * delta * float(driver != null))
	if driver != null and is_instance_valid(driver):
		var seat := get_socket(&"SOCKET_Seat_Driver")
		if seat != null:
			driver.global_position = seat.global_position
		_place_camera(delta)

func _wreck() -> void:
	is_wrecked = true
	speed = 0.0
	throttle = 0.0
	wrecked.emit()
	var fx := "res://Scenes/FX/FX_Explosion.tscn"
	if ResourceLoader.exists(fx):
		var e := (load(fx) as PackedScene).instantiate() as Node3D
		get_parent().add_child(e)
		e.global_position = global_position + Vector3(0, 1.0, 0)
	if driver != null and is_instance_valid(driver):
		var hp := driver.get_node_or_null("Health") as DamageReceiver
		if hp != null and not hp.invulnerable:
			var info := DamageInfo.new()
			info.amount = 999.0
			info.base_damage = 999.0
			hp.apply_damage(info)
