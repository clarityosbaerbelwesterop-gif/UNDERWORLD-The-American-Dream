# UNDERWORLD - third-person player controller (T-GP-01).
#
# Scene contract (see Scenes/Player/Player.tscn):
#   Player (CharacterBody3D, this script)
#   ├─ CollisionShape3D   capsule, origin of the body = feet (TD-004)
#   ├─ Visual             CharacterVisual: PT capsule now, SK_Jason.glb + AnimationTree later
#   └─ CameraRig          CameraRig (top_level): yaw -> Pitch -> SpringArm3D -> Camera3D
#
# Conventions: 1 unit = 1 m, Y up, model front = +Z (Vector3.MODEL_FRONT, TD-004).
# Only the Visual node is rotated to face movement/aim; the body itself never yaws,
# so the capsule collision and the camera rig are independent of facing.
#
# Input comes from the InputMap actions defined in project.godot
# (Scripts/tools/setup_input_map.gd). Tests drive it with Input.action_press().
class_name PlayerController
extends CharacterBody3D

signal jumped
signal interacted
signal landed(impact_speed: float)
signal aim_changed(aiming: bool)
signal vehicle_changed(current: Node3D)
signal crouch_changed(crouching: bool)
signal move_state_changed(state: MoveState)
## Emitted when the body was lifted onto a step (T-GP-01c).
signal stepped_up(height: float)
## Emitted when a low obstacle was vaulted with the jump input (T-GP-01b). height = ledge top above the feet.
signal vaulted(height: float)
## Health reached 0 (T-AI-01): input is disabled; mission fail handling = T-MIS-01.
signal died

enum MoveState { IDLE, WALK, RUN, SPRINT, CROUCH, AIR }

@export_group("Speeds (m/s, match A_Jason_* clip speeds)")
@export var walk_speed := 1.4
@export var run_speed := 3.5
@export var sprint_speed := 6.0
@export var crouch_speed := 1.2
@export var aim_move_speed := 2.0
## With a crate in both hands (T-MIS-09): a brisk walk, nobody runs with 0.6 m of wood in front of his belly.
@export var carry_speed := 2.6
## Stick deflection below this is treated as walking (analog walk/run).
@export_range(0.1, 0.9) var walk_stick_threshold := 0.5

@export_group("Acceleration (m/s²)")
@export var ground_accel := 16.0
@export var ground_decel := 20.0
@export var sprint_accel := 10.0
@export_range(0.0, 1.0) var air_control := 0.3

@export_group("Jump & gravity")
@export var jump_height := 1.0
@export var gravity_scale := 1.0
## Extra gravity while falling, gives the jump a heavier feel (pillar "Weight").
@export var fall_gravity_multiplier := 1.5
@export var terminal_velocity := 40.0
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.12

@export_group("Steps (T-GP-01c)")
## Highest step/ledge (m) the player walks onto without jumping. 0 disables step-up.
@export var step_height := 0.35
const STEP_OVERLAP := 0.02
## Ignore "steps" lower than this; the capsule slides over them anyway.
@export var step_min_height := 0.02

@export_group("Vault (T-GP-01b)")
## Lowest obstacle (m above the feet) that a jump vaults over. <= 0 disables vault.
@export var vault_min_height := 0.5
## Highest obstacle (m above the feet) that a jump vaults over (2 m wall is NOT vaultable).
@export var vault_max_height := 1.1
## How far ahead (m) the jump input probes for a vaultable ledge.
@export var vault_probe_distance := 0.65
## Duration (s) of the scripted vault motion (kinematic, collision suspended).
@export var vault_duration := 0.45
## Peak of the vault arc (m) above the higher of start/ledge.
@export var vault_arc_height := 0.3
## Landing spot (m) past the obstacle's face, on the ledge top.
@export var vault_land_offset := 0.45

@export_group("Turning")
## Exponential turn rate of the Visual towards the move/aim direction.
@export var turn_rate := 12.0
@export var aim_turn_rate := 25.0

@export_group("Body shape (cylinder, see T-GP-01c)")
@export var capsule_radius := 0.35
@export var stand_height := 1.8
@export var crouch_height := 1.2

@export_group("Nodes")
@export var camera_rig_path: NodePath = ^"CameraRig"
@export var visual_path: NodePath = ^"Visual"
@export var collision_shape_path: NodePath = ^"CollisionShape3D"

## Disable to freeze player input (cutscenes, vehicle, tests).
@export var input_enabled := true:
	get:
		return input_enabled and not InputGate.closed()     # T-MIS-10: nothing held over a failure acts
## Gameplay can block sprint (M01: carrying the package).
var can_sprint := true

var camera_rig: CameraRig
var visual: CharacterVisual
var _shape: CylinderShape3D
var _collision: CollisionShape3D

## T-GP-04: true from death on - keeps the visual updating for the Death clip.
var dying := false
var is_aiming := false
var is_crouching := false
var is_sprinting := false
var move_state: MoveState = MoveState.IDLE
## Yaw (radians) the Visual faces; 0 = +Z.
var facing_yaw := 0.0
## Last raw move input (x = right, y = back), length <= 1.
var move_input := Vector2.ZERO
## World-space crosshair hit point / collider (updated every physics frame by the CameraRig).
var aim_point := Vector3.ZERO
var aim_collider: Object = null
var air_time := 0.0
## > 0: keep facing the camera/aim direction (set by the weapon controller after hip-fire).
var combat_face_time := 0.0
## Health component + hitboxes (T-AI-01: enemies shoot the player).
var health: DamageReceiver
var hitboxes: HumanoidHitboxes
var _self_rids: Array[RID] = []

## Vehicle the player sits in (T-GP-03), null on foot.
var vehicle: Node3D = null
var _saved_collision := Vector2i(2, 13)

var _coyote := 0.0
var _jump_buffer := 0.0
var _was_on_floor := true
var _last_fall_speed := 0.0
var _jumped_this_frame := false

## T-GP-01b vault state: >= 0 while the scripted vault motion runs (seconds since start), -1 idle.
var _vault_t := -1.0
var _vault_from := Vector3.ZERO
var _vault_to := Vector3.ZERO
var _vault_dir := Vector3.FORWARD
## Peak height of the vault arc (world Y): vault_arc_height above the higher of start/ledge top.
var _vault_apex_y := 0.0
## Fraction of vault_duration spent rising in place before the horizontal crossing (T-GP-01b rework).
const VAULT_RISE_FRAC := 0.45

func _ready() -> void:
	camera_rig = get_node_or_null(camera_rig_path) as CameraRig
	visual = get_node_or_null(visual_path) as CharacterVisual
	_collision = get_node_or_null(collision_shape_path) as CollisionShape3D
	# Flat-bottomed cylinder: rests stably on step edges (a capsule's round bottom
	# slips off stair nosings and loses floor contact); visual stays a capsule.
	assert(_collision != null and _collision.shape is CylinderShape3D, "Player needs a cylinder CollisionShape3D")
	# Each instance resizes its own capsule when crouching.
	_shape = (_collision.shape as CylinderShape3D).duplicate()
	_collision.shape = _shape
	_apply_capsule_height(stand_height)
	# Snap a bit further than the step height so walking DOWN stairs stays grounded
	# (no hop/AIR state), while real drops (> step_height + 0.05) still fall.
	floor_snap_length = step_height + 0.05
	floor_max_angle = deg_to_rad(46.0)
	floor_constant_speed = true
	floor_stop_on_slope = true
	health = get_node_or_null("Health") as DamageReceiver
	hitboxes = get_node_or_null("Visual/Hitboxes") as HumanoidHitboxes
	if health != null:
		health.died.connect(_on_died)
		health.damaged.connect(_on_damaged)
	if camera_rig != null:
		camera_rig.attach(self)
	# T-GP-04: the hitboxes follow the ANIMATED bones instead of fixed rest offsets.
	# CharacterVisual builds its model in _ready (children first), so the skeleton exists here.
	if hitboxes != null and visual != null:
		rebuild_hitboxes()
	_was_on_floor = is_on_floor()

## Re-creates the hitbox set for the current model: bone-bound when the model has the standard
## skeleton, rest offsets otherwise. Called on start and whenever the visual model changes.
func rebuild_hitboxes() -> void:
	if hitboxes == null:
		return
	var sk := visual.find_skeleton() if visual != null else null
	hitboxes.build(health, sk)
	_self_rids.clear()

func get_gravity_accel() -> float:
	return float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * gravity_scale

func get_jump_velocity() -> float:
	return sqrt(2.0 * get_gravity_accel() * jump_height)

## Horizontal speed in m/s.
func get_planar_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()

## Unit vector the character faces (model front +Z rotated by facing_yaw).
func get_facing_direction() -> Vector3:
	return Vector3(sin(facing_yaw), 0.0, cos(facing_yaw))

var _latched := {}
var _menu_presses: Dictionary[StringName, InputEvent] = {}

## Compare event identity, so a fresh press in the same tick still works.
func consume_menu_press(event: InputEvent) -> void:
	for action in [&"jump", &"crouch", &"interact", &"enter_vehicle"]:
		if event.is_action_pressed(action):
			_menu_presses[action] = event
			# Wings also reads the held crouch action as throttle cut.
			if action == &"crouch":
				Input.action_release(action)

func _game_pressed(action: StringName) -> bool:
	return Input.is_action_just_pressed(action) and (not _menu_presses.has(action) \
		or not Input.is_action_just_pressed_by_event(action, _menu_presses[action]))

## Hold mode: pressed now. Toggle mode: each press flips a latch (cleared when input is disabled).
func _held_or_latched(action: String, setting: String) -> bool:
	if not bool(UWSettings.values.get(setting, false)):
		_latched.erase(action)
		return Input.is_action_pressed(action)
	if Input.is_action_just_pressed(action):
		_latched[action] = not _latched.get(action, false)
	return bool(_latched.get(action, false))

func _physics_process(delta: float) -> void:
	_jumped_this_frame = false
	if not input_enabled and not _latched.is_empty():
		_latched.clear()
	# T-GP-01b: while a vault runs the body is moved kinematically along the arc; input,
	# gravity and move_and_slide are suspended for its (short) duration.
	if _vault_t >= 0.0:
		_update_vault(delta)
		if camera_rig != null:
			camera_rig.update_rig(delta)
		if visual != null:
			visual.update_from_player(self, delta)
		return
	# TD-010: only a successful use consumes shared Y. E never boards, F never interacts.
	if input_enabled:
		var board := _game_pressed(&"enter_vehicle")
		var use := _game_pressed(&"interact") and not _sabotage_interact()
		# Debug control: revert to boarding first only when a door actually responds.
		if board and use and OS.is_debug_build() and OS.get_environment("UW_ACTIVITY_SABOTAGE") == "door":
			if try_enter_vehicle():
				return
			board = false
		var used := use and try_interact()
		if board and not used and try_enter_vehicle():
			return
	# T-UI-02: aim and sprint are hold (default) or toggle, per player setting.
	var wants_aim := input_enabled and _held_or_latched("aim", "aim_toggle") and not (visual != null and visual.hands_full())
	_set_aiming(wants_aim)
	if input_enabled and _game_pressed(&"crouch"):
		_set_crouching(not is_crouching)

	move_input = Vector2.ZERO
	if input_enabled:
		move_input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var basis_yaw := camera_rig.get_planar_basis() if camera_rig != null else Basis.IDENTITY
	var wish_dir := basis_yaw * Vector3(move_input.x, 0.0, move_input.y)
	wish_dir.y = 0.0
	var strength := minf(move_input.length(), 1.0)
	if wish_dir.length_squared() > 0.0:
		wish_dir = wish_dir.normalized()

	var on_floor := is_on_floor()
	if on_floor:
		_coyote = coyote_time
		air_time = 0.0
	else:
		_coyote = maxf(_coyote - delta, 0.0)
		air_time += delta

	# --- speed selection -------------------------------------------------
	var wants_sprint := input_enabled and _held_or_latched("sprint", "sprint_toggle")
	if strength <= walk_stick_threshold:
		_latched.erase("sprint")	# a toggled sprint ends when the player stops
	is_sprinting = wants_sprint and can_sprint and not is_aiming and not is_crouching \
		and strength > walk_stick_threshold
	var target_speed := run_speed
	if is_crouching:
		target_speed = crouch_speed
	elif is_aiming:
		target_speed = aim_move_speed
	elif is_sprinting:
		target_speed = sprint_speed
	elif (input_enabled and Input.is_action_pressed("walk")) or strength <= walk_stick_threshold:
		target_speed = walk_speed
	if visual != null and visual.hands_full():
		target_speed = minf(target_speed, carry_speed)
	# Analog: below the walk threshold scale walk speed with stick deflection.
	var analog := 1.0 if strength > walk_stick_threshold else strength / walk_stick_threshold
	var target := wish_dir * target_speed * analog

	# --- horizontal velocity ---------------------------------------------
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var rate := ground_decel if target.length() < hv.length() else (sprint_accel if is_sprinting else ground_accel)
	if not on_floor:
		rate *= air_control
	hv = hv.move_toward(target, rate * delta)
	velocity.x = hv.x
	velocity.z = hv.z

	# --- jump / gravity ---------------------------------------------------
	if input_enabled and _game_pressed(&"jump"):
		_jump_buffer = jump_buffer_time
	else:
		_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	if not _menu_presses.is_empty():
		_menu_presses.clear()
	if _jump_buffer > 0.0 and _coyote > 0.0:
		if is_crouching:
			_set_crouching(false)  # jump from crouch = stand up (if there is room)
			_jump_buffer = 0.0
		else:
			# T-GP-01b: context-sensitive on jump - a low ledge ahead turns the jump into a vault.
			var ledge := _probe_vault_ledge(wish_dir)
			if not ledge.is_empty():
				_jump_buffer = 0.0
				_coyote = 0.0
				_start_vault(ledge)
			else:
				velocity.y = get_jump_velocity()
				_jump_buffer = 0.0
				_coyote = 0.0
				_jumped_this_frame = true
				jumped.emit()
	if not on_floor and not _jumped_this_frame:
		var g := get_gravity_accel()
		if velocity.y < 0.0:
			g *= fall_gravity_multiplier
		velocity.y = maxf(velocity.y - g * delta, -terminal_velocity)
	if velocity.y < 0.0:
		_last_fall_speed = -velocity.y

	if on_floor and not _jumped_this_frame and step_height > 0.0:
		_try_step_up(Vector3(velocity.x, 0.0, velocity.z), delta)

	move_and_slide()

	var now_on_floor := is_on_floor()
	if now_on_floor and not _was_on_floor:
		landed.emit(_last_fall_speed)
		_last_fall_speed = 0.0
	_was_on_floor = now_on_floor

	_update_facing(delta, hv)
	_update_move_state(now_on_floor)
	if camera_rig != null:
		camera_rig.update_rig(delta)
		aim_point = camera_rig.aim_point
		aim_collider = camera_rig.aim_collider
	if visual != null:
		visual.update_from_player(self, delta)

## Step-up: if the horizontal move this frame hits a wall-like surface whose top is a
## walkable floor at most `step_height` above the feet, lift the body onto it and let
## move_and_slide() continue forward. Returns true if the body was lifted.
## Rejects: slopes (handled by move_and_slide), ledges/walls taller than step_height
## (the probe ray starts inside them or finds the top too high), non-walkable tops,
## and steps under a ceiling with no head room.
func _try_step_up(hv: Vector3, delta: float) -> bool:
	var speed := hv.length()
	if speed < 0.05:
		return false
	var dir := hv / speed
	var xf := global_transform
	# Probe this frame's motion (+ a small look-ahead). If the riser is reached we lift
	# AND make sure the base ends up >= STEP_OVERLAP over the tread; otherwise floor
	# snap would pull the body straight back down (one-frame pop).
	var motion_len := speed * delta
	var probe := dir * (motion_len + 0.03)
	var old := OS.is_debug_build() and OS.get_environment("UW_STEP_SABOTAGE") == "corner"
	# T-VEH-09: sweep just above the floor, or the floor itself can be the only contact it reports.
	var feet := xf if old else xf.translated(Vector3(0.0, step_min_height, 0.0))
	var col := KinematicCollision3D.new()
	if not test_move(feet, probe, col, 0.001, false, 1 if old else 6):
		return false
	# T-VEH-09: the contact often lies exactly on a corner of the thing or on the edge of a board. A ray straight
	# down past it then missed the top and a toolbox stopped a sprinting man for good. So look into the obstacle
	# (against its normal), and beside that point.
	var spots: Array[Vector3] = []
	for i in col.get_collision_count():
		var n := col.get_normal(i)
		if n.angle_to(Vector3.UP) <= floor_max_angle:
			continue  # walkable slope, not a step
		var at := col.get_position(i)
		if old:
			spots.append(at + dir * 0.06)
			continue
		var into := -Vector3(n.x, 0.0, n.z).normalized()
		var side := into.cross(Vector3.UP) * 0.03
		spots.append_array([at + into * 0.06, at + into * 0.06 + side, at + into * 0.06 - side])
	var h := 0.0
	for at in spots:
		var from := Vector3(at.x, xf.origin.y + step_height + 0.05, at.z)
		var to := Vector3(at.x, xf.origin.y - 0.05, at.z)
		var q := PhysicsRayQueryParameters3D.create(from, to, collision_mask, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty() or (hit.normal as Vector3).angle_to(Vector3.UP) > floor_max_angle:
			continue
		var top: float = hit.position.y - xf.origin.y
		if top <= step_height:
			h = maxf(h, top)
	if h <= step_min_height:
		return false
	if test_move(xf, Vector3(0.0, h + 0.02, 0.0)):
		return false  # no head room
	if test_move(xf.translated(Vector3(0.0, h + 0.02, 0.0)), probe):
		if old:
			return false
		# Beside the spot something stands higher (the boards of a pallet): put the whole body down on it.
		var high := xf.translated(Vector3(0.0, step_height + 0.02, 0.0))
		if test_move(xf, high.origin - xf.origin) or test_move(high, probe):
			return false  # still blocked above the step -> wall, not a step
		var down := KinematicCollision3D.new()
		if not test_move(high.translated(probe), Vector3(0.0, -step_height - 0.02, 0.0), down):
			return false
		h = clampf(step_height + 0.02 + down.get_travel().y, h, step_height)
	var lift := Vector3(0.0, h + 0.02, 0.0)
	var to_riser := Vector2(col.get_travel().x, col.get_travel().z).length()
	var extra := maxf(0.0, to_riser + STEP_OVERLAP - motion_len)
	global_position += lift + dir * extra
	stepped_up.emit(h)
	return true

# --- vault-lite (T-GP-01b) ---------------------------------------------------------
# A jump pressed while a low obstacle (vault_min_height..vault_max_height above the feet) stands
# ahead is turned into a vault: the body follows a short kinematic arc onto the ledge top just past
# the obstacle's face, then normal physics (floor snap) takes over. Taller walls (e.g. 2 m) fail
# the height check and the input stays a normal jump.

## Negative control (UW_VAULT_SABOTAGE=1): vault never triggers -> the 1.0 m fence blocks.
## Debug builds only (TD-020).
static func _sabotage_vault() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_VAULT_SABOTAGE").strip_edges() == "1"

## Probes for a vaultable ledge ahead of the body. Returns {"height", "face", "dir", "land"}
## (ledge height above the feet, obstacle face point, probe direction, landing point on the ledge
## top) or an empty Dictionary.
func _probe_vault_ledge(wish_dir: Vector3) -> Dictionary:
	if vault_min_height <= 0.0 or _sabotage_vault():
		return {}
	var d := wish_dir
	if d.length_squared() < 0.01:
		d = get_facing_direction()
	d = Vector3(d.x, 0.0, d.z).normalized()
	var origin := global_position
	# Chest-low probe ray: hits the obstacle's face if it is taller than ~vault_min_height.
	var probe_h := maxf(0.3, vault_min_height - 0.05)
	var from := origin + Vector3(0.0, probe_h, 0.0) + d * 0.05
	var q := PhysicsRayQueryParameters3D.create(from, from + d * vault_probe_distance, collision_mask, get_self_rids())
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return {}
	if (hit.normal as Vector3).angle_to(Vector3.UP) < deg_to_rad(60.0):
		return {}  # slope or floor, not a wall face
	var face: Vector3 = hit.position
	# Ledge ray straight down just past the face: finds the obstacle top (only if it is below
	# vault_max_height - a 2 m wall is above the ray origin, so the ray starts inside it and
	# reports nothing, which also rejects it).
	var top_from := Vector3(face.x + d.x * 0.15, origin.y + vault_max_height + 0.1, face.z + d.z * 0.15)
	var q2 := PhysicsRayQueryParameters3D.create(top_from, top_from + Vector3(0.0, -(vault_max_height + 0.3), 0.0), collision_mask, get_self_rids())
	var hit2 := get_world_3d().direct_space_state.intersect_ray(q2)
	if hit2.is_empty():
		return {}
	if (hit2.normal as Vector3).angle_to(Vector3.UP) > floor_max_angle:
		return {}  # top is not walkable
	var h: float = hit2.position.y - origin.y
	if h < vault_min_height - 0.02 or h > vault_max_height + 0.02:
		return {}  # too low (step-up owns it) or too high (wall - jump cannot clear it)
	var top_y: float = hit2.position.y
	# Measure the obstacle depth (ray just above the top, past the face, to the far side)
	# so the landing point is valid for the obstacle depth: always ON the ledge top.
	var depth_from := Vector3(face.x + d.x * 0.06, top_y + 0.05, face.z + d.z * 0.06)
	var qd := PhysicsRayQueryParameters3D.create(depth_from, depth_from + d * (vault_probe_distance + 0.6), collision_mask, get_self_rids())
	var depth_hit := get_world_3d().direct_space_state.intersect_ray(qd)
	var depth := vault_probe_distance
	if not depth_hit.is_empty():
		depth = maxf(0.1, (depth_hit.position as Vector3).distance_to(Vector3(face.x, top_y, face.z)))
	var land_dist := clampf(minf(vault_land_offset, depth + 0.05), 0.15, depth + 0.05)
	var land := Vector3(face.x + d.x * land_dist, top_y, face.z + d.z * land_dist)
	# Head room above the landing spot (a vault under a ceiling is refused).
	var q3 := PhysicsRayQueryParameters3D.create(land + Vector3(0.0, 0.05, 0.0), land + Vector3(0.0, stand_height, 0.0), collision_mask, get_self_rids())
	if not get_world_3d().direct_space_state.intersect_ray(q3).is_empty():
		return {}
	return {"height": h, "face": face, "dir": d, "land": land}

func _start_vault(ledge: Dictionary) -> void:
	_vault_t = 0.0
	_vault_from = global_position
	_vault_to = ledge["land"]
	_vault_dir = ledge["dir"]
	# Rework (l10-review.md): the apex is vault_arc_height ABOVE the higher of start and
	# ledge top, so the collision volume is over the obstacle before any horizontal crossing.
	_vault_apex_y = maxf(_vault_from.y, _vault_to.y) + vault_arc_height
	velocity = Vector3.ZERO
	if visual != null:
		visual.play_one_shot(CharacterVisual.VAULT_CLIP)  # A_Jason_Vault once Bot 2 ships it; no-op until then
	vaulted.emit(ledge["height"])

## Advances the scripted vault motion in two phases (rework per l10-review.md):
## 1) rise in place to the apex (no horizontal motion -> the volume cannot enter the
##    obstacle while the feet are below its top),
## 2) glide over the obstacle and down onto the ledge - the feet stay >= ledge top for
##    the whole horizontal traverse, so the volume never intersects the obstacle.
func _update_vault(delta: float) -> void:
	_vault_t += delta
	var t := clampf(_vault_t / maxf(vault_duration, 0.01), 0.0, 1.0)
	var pos := _vault_from
	if t < VAULT_RISE_FRAC:
		var s := t / VAULT_RISE_FRAC
		s = s * s * (3.0 - 2.0 * s)  # smoothstep
		pos.y = lerpf(_vault_from.y, _vault_apex_y, s)
	else:
		var s := (t - VAULT_RISE_FRAC) / (1.0 - VAULT_RISE_FRAC)
		s = s * s * (3.0 - 2.0 * s)  # smoothstep
		pos = _vault_from.lerp(_vault_to, s)
		pos.y = lerpf(_vault_apex_y, _vault_to.y, s)
	global_position = pos
	velocity = Vector3.ZERO
	if t >= 1.0:
		_vault_t = -1.0
		global_position = _vault_to
		velocity = _vault_dir * run_speed * 0.4  # keep some momentum past the ledge
		_was_on_floor = true

func _update_facing(delta: float, hv: Vector3) -> void:
	var target_yaw := facing_yaw
	var rate := turn_rate
	combat_face_time = maxf(combat_face_time - delta, 0.0)
	if (is_aiming or combat_face_time > 0.0) and camera_rig != null:
		# Face where the camera looks (yaw of camera forward = -Z of the rig).
		var fwd := -camera_rig.get_planar_basis().z
		target_yaw = atan2(fwd.x, fwd.z)
		rate = aim_turn_rate
	elif hv.length() > 0.2:
		target_yaw = atan2(hv.x, hv.z)
	facing_yaw = lerp_angle(facing_yaw, target_yaw, 1.0 - exp(-rate * delta))
	if visual != null:
		visual.rotation.y = facing_yaw

func _update_move_state(on_floor: bool) -> void:
	var speed := get_planar_speed()
	var s: MoveState
	if not on_floor:
		s = MoveState.AIR
	elif is_crouching:
		s = MoveState.CROUCH
	elif speed < 0.1:
		s = MoveState.IDLE
	elif is_sprinting and speed > run_speed * 0.9:
		s = MoveState.SPRINT
	elif speed > (walk_speed + run_speed) * 0.5:
		s = MoveState.RUN
	else:
		s = MoveState.WALK
	if s != move_state:
		move_state = s
		move_state_changed.emit(s)

func _set_aiming(value: bool) -> void:
	if value == is_aiming:
		return
	is_aiming = value
	aim_changed.emit(value)

func _set_crouching(value: bool) -> void:
	if value == is_crouching:
		return
	if not value and not can_stand_up():
		return
	is_crouching = value
	_apply_capsule_height(crouch_height if value else stand_height)
	if hitboxes != null:
		hitboxes.position.y = -(stand_height - crouch_height) if value else 0.0
	crouch_changed.emit(value)

## True if a standing capsule fits at the current position (crouch -> stand).
func can_stand_up() -> bool:
	if not is_inside_tree():
		return true
	var probe := CylinderShape3D.new()
	probe.radius = capsule_radius * 0.95
	probe.height = stand_height - 0.1
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = probe
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0.0, 0.05 + probe.height * 0.5, 0.0))
	q.collision_mask = collision_mask
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _apply_capsule_height(h: float) -> void:
	_shape.radius = capsule_radius
	_shape.height = h
	_collision.position = Vector3(0.0, h * 0.5, 0.0)

# --- combat hooks (T-AI-01) -------------------------------------------------

## Body + own hitboxes: excluded from the player's own shots and crosshair ray.
func get_self_rids() -> Array[RID]:
	if _self_rids.is_empty():
		_self_rids.append(get_rid())
		if hitboxes != null:
			_self_rids.append_array(hitboxes.get_rids())
	return _self_rids

## Points AI perception tests for line of sight: [head, chest] (lower when crouched).
func get_visibility_points() -> Array:
	var drop := (stand_height - crouch_height) if is_crouching else 0.0
	return [global_position + Vector3(0, 1.65 - drop, 0), global_position + Vector3(0, 1.15 - drop, 0)]

func is_dead() -> bool:
	return health != null and health.is_dead

## Checkpoint restart (B-M01-04, T-BUILD-02): undo everything _on_died() switched off. Before
## this, MissionManager reset the health but input stayed disabled - after the first death a
## player could never move again (the API tests only checked the health value).
func revive() -> void:
	dying = false
	velocity = Vector3.ZERO
	input_enabled = true
	if visual != null:
		visual.set_dead(false)
		# update_generic() freezes the tree after the death clip. Respawn must undo that
		# freeze and abort the old one-shot, otherwise restored bones never animate again.
		visual._death_stopped = false
		visual.one_shot_left = 0.0
		if visual.animation_tree != null:
			visual.animation_tree.set("parameters/oneshot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
			visual.animation_tree.active = true
	var ragdoll := get_node_or_null("RagdollLite") as RagdollLite
	if ragdoll != null:
		ragdoll.reset()

## T-GP-06: he feels it. Not in a car: the camera there is another one.
func _on_damaged(info: DamageInfo) -> void:
	if vehicle == null and camera_rig != null and info.source != null and not health.is_dead:
		camera_rig.knock(info.direction, clampf(info.amount / 30.0, 0.25, 1.0))

func _on_died(_info: DamageInfo) -> void:
	input_enabled = false
	# T-GP-04: the Death clip is the last thing the body does. The visual keeps updating for
	# the length of the clip (see character_visual.update_generic), so `dying` stays true.
	if visual != null:
		visual.set_dead(true)
	dying = true
	died.emit()

# --- vehicles (T-GP-03) -------------------------------------------------------

func can_use_on_foot() -> bool:
	return input_enabled and vehicle == null and not is_dead() and _vault_t < 0.0 and can_process()

## Routes an interact press to whoever handles interactions (MissionManager joins the
## "interaction_handlers" group). True if something was used.
func try_interact() -> bool:
	if not can_use_on_foot():
		return false
	for h in get_tree().get_nodes_in_group(&"interaction_handlers"):
		if h.can_process() and not h.is_queued_for_deletion() and h.has_method("try_interact") and h.try_interact(self):
			interacted.emit()
			return true
	return false

## Negative control for Tests/test_playthrough.gd (UW_PLAYTHROUGH_SABOTAGE=1): the interact
## input is ignored again, exactly the shipped bug. Debug builds only (TD-020).
static func _sabotage_interact() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_PLAYTHROUGH_SABOTAGE").strip_edges() == "1"

## The vehicle the enter action would open right now, null without one. Hints and mission lines ask this
## very test, so what they promise is what the button does (T-MIS-09).
func enterable_vehicle() -> Node3D:
	if not can_use_on_foot():
		return null
	var best: Node3D = null
	var bd := INF
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v.has_method("get_enter_distance"):
			var d: float = v.get_enter_distance(self)
			if d < bd:
				bd = d
				best = v
	return best

## Enter the nearest vehicle whose door is within its enter distance.
func try_enter_vehicle() -> bool:
	var v := enterable_vehicle()
	return v != null and v.enter(self)

## Called by Vehicle.enter(): player is hidden, collision/hitboxes/input off and the
## vehicle keeps it on the seat socket.
func set_in_vehicle(v: Node3D) -> void:
	vehicle = v
	vehicle_changed.emit(vehicle)
	input_enabled = false
	velocity = Vector3.ZERO
	_set_aiming(false)
	if is_crouching:
		_set_crouching(false)
	set_physics_process(false)
	# Body leaves the physics world while seated (layer/mask 0, restored on exit).
	_saved_collision = Vector2i(collision_layer, collision_mask)
	collision_layer = 0
	collision_mask = 0
	if visual != null:
		visual.visible = visual.is_staying()     # T-MIS-09: he is still putting the crate in
	if hitboxes != null:
		hitboxes.set_enabled(false)

## Called by Vehicle when the exit sequence ends: stand at `at` (exit socket), facing the
## car's heading, camera behind the player looking the same way.
func leave_vehicle(_v: Node3D, at: Transform3D) -> void:
	vehicle = null
	vehicle_changed.emit(vehicle)
	global_transform = Transform3D(Basis.IDENTITY, at.origin)
	facing_yaw = at.basis.get_euler().y
	velocity = Vector3.ZERO
	if visual != null:
		visual.end_stay()
		visual.visible = true
		visual.rotation.y = facing_yaw
	if camera_rig != null:
		camera_rig.set_yaw(facing_yaw + PI)
		camera_rig.snap()      # T-CAM-01: not one picture from where he got in
		camera_rig.camera.current = true
	# GodotPhysics applies a kinematic body's new transform at the NEXT physics step and
	# sweeps it there from the old one (the seat, inside the car) - restoring collision in
	# this frame would hit the car with that sweep velocity and launch it. So collision,
	# movement and input come back two physics frames later, at the exit socket.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if vehicle != null:
		return  # got back in meanwhile
	collision_layer = _saved_collision.x
	collision_mask = _saved_collision.y
	if hitboxes != null:
		hitboxes.set_enabled(true)
	set_physics_process(true)
	input_enabled = not is_dead()
