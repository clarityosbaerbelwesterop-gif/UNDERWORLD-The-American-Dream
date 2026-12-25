# UNDERWORLD - third-person orbit camera with over-shoulder aim mode (T-GP-01).
#
#   CameraRig (Node3D, top_level, yaw)  follows the player's head pivot
#   └─ Pitch (Node3D, pitch)
#      └─ SpringArm3D (carries the camera at the solved length, shoulder offset in local X)
#         └─ Camera3D
#
# T-CAM-01: the SpringArm3D no longer looks for walls itself - it started beside the head, so a shoulder at a
# facade put the start inside the building. _solve() goes from his head up, sideways, then back with a ball the
# size of the lens (LensGuard), checks that the head sees the lens, and sets the arm to that. Inwards at once,
# outwards eased. Squeezed short, the lens rises over his head. Whoever stands at the lens fades.
# Mouse look (captured mouse) and right-stick look ("look_*" actions).
# The player calls update_rig() once per physics frame after move_and_slide(),
# so follow + aim raycast are deterministic and in sync with the body.
class_name CameraRig
extends Node3D

signal shoulder_swapped(side: float)

@export_group("Look")
@export var mouse_sensitivity := 0.0025  ## rad per pixel
@export var stick_look_speed := 3.0      ## rad/s at full deflection
@export var aim_sensitivity_scale := 0.6
@export var invert_y := false
@export_range(-89.0, 0.0) var min_pitch_deg := -70.0
@export_range(0.0, 89.0) var max_pitch_deg := 50.0
## Mouse motion is only applied while the mouse is captured (set false for tests/tools).
@export var require_mouse_capture := true

@export_group("Explore framing")
@export var pivot_height := 1.6
@export var crouch_pivot_height := 1.15
@export var arm_length := 3.2
@export var shoulder_offset := 0.45
@export var fov := 70.0

@export_group("Aim framing (over the shoulder)")
@export var aim_arm_length := 1.3
@export var aim_shoulder_offset := 0.6
@export var aim_pivot_raise := 0.05
@export var aim_fov := 55.0
## Exponential blend rate explore <-> aim (1/s).
@export var aim_blend_rate := 12.0
@export var follow_rate := 20.0

@export_group("Collision (T-CAM-01)")
## 1/s and m/s: how the lens goes back out after a wall, a post or a car has let it go.
@export var ease_out_rate := 4.0
@export var ease_out_speed := 5.0
## After something pushed the lens in, it stays there this long: no pumping along pilasters and fence posts.
@export var ease_out_wait := 0.45
## How far the lens rises when there is no room behind him.
@export var squeeze_rise := 0.32

@export_group("Aim ray")
@export var aim_ray_length := 250.0
## World | Characters | Vehicles | Hitboxes (layer names in project.godot).
@export_flags_3d_physics var aim_ray_mask := 1 | 4 | 8 | 16

@onready var pitch_node: Node3D = $Pitch
@onready var spring_arm: SpringArm3D = $Pitch/SpringArm3D
@onready var camera: Camera3D = $Pitch/SpringArm3D/Camera3D

var player: PlayerController
var yaw := 0.0
var pitch := deg_to_rad(-12.0)
## 0 = explore framing, 1 = full aim framing.
var aim_blend := 0.0
## +1 = camera over the right shoulder, -1 = left.
var shoulder_side := 1.0
var aim_point := Vector3.ZERO
var aim_normal := Vector3.UP
var aim_collider: Object = null
## Weapon recoil offset in radians (x = yaw, y = pitch up), added on top of yaw/pitch and
## recovering to zero at recoil_recovery_rate (1/s, set from WeaponData by the weapon controller).
var recoil_offset := Vector2.ZERO
var recoil_recovery_rate := 8.0
## T-GP-06: gamepad aim help, and the short knock of the view when he is hit (both in the settings).
var aim_help := AimHelp.new()
var hit_kick := true
var _pending_look := Vector2.ZERO
var _pivot := Vector3.ZERO
## Meshes hidden by the B-010 near-plane guard in the previous rig update.
var _near_hidden_meshes: Array[MeshInstance3D] = []
## The rest of him while the lens is in him: only his shadow stays (mesh -> cast_shadow it had).
var _shadow_only := {}
var _guard := LensGuard.new()
## Share of the framing the lens has right now: x = shoulder (negative = the other one), y = arm (0 = at his head).
var _room := Vector2.ONE
var _rise := 0.0
var _wait := 0.0
var _tight := 0.0             ## seconds without room over his shoulder
var _lean := 1.0              ## where the lens goes: 1 = over his shoulder, 0 = straight behind, -1 = over the other one
var _held := 0.0              ## seconds the way back out has been refused although the full place is free
var _fan := [Vector3.ZERO, 0.0, Vector2.ZERO]    ## last _reach(): rig origin, rise, room

func _ready() -> void:
	top_level = true
	UWSettings.apply_to_rig(self)	# T-UI-02: sensitivity, pad speed, invert Y, FOV from settings.cfg
	if not LensGuard.sabotaged("arm"):
		spring_arm.collision_mask = 0	# _solve() decides, the arm only carries the camera
	_apply_framing()

func attach(p: PlayerController) -> void:
	player = p
	spring_arm.add_excluded_object(p.get_rid())
	p.vehicle_changed.connect(func(v: Node3D) -> void:
		if v != null:            # this camera rests while he drives: nobody stays hidden or faded
			_restore_near_hidden_meshes()
			_guard.release())
	_pivot = p.global_position + Vector3(0.0, pivot_height, 0.0)
	global_position = _pivot
	_apply_rotation()

## In its place at once, without easing: he stands somewhere new (out of a car, after a reset) and the
## very next picture is drawn from here. Look input that piled up meanwhile is dropped.
func snap() -> void:
	if player == null:
		return
	_pending_look = Vector2.ZERO
	recoil_offset = Vector2.ZERO
	_apply_rotation()
	_pivot = player.global_position + Vector3(0.0, _head_height(), 0.0)
	global_position = _pivot
	_apply_framing()
	_solve(-1.0)

## Camera yaw only (no pitch): use to map move input to world space.
func get_planar_basis() -> Basis:
	return Basis(Vector3.UP, yaw)

## Camera forward projected on the ground (unit XZ vector). The upper-body aim layer needs the
## direction the player LOOKS, which is the camera, not the body facing (T-GP-04).
func get_flat_forward() -> Vector3:
	var f := -get_planar_basis().z
	return Vector3(f.x, 0.0, f.z).normalized()


## Add look input in radians (x = yaw right, y = pitch up). Used by mouse, stick and tests.
func apply_look(delta_rad: Vector2) -> void:
	yaw -= delta_rad.x
	pitch = clampf(pitch + delta_rad.y, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_apply_rotation()

func set_yaw(rad: float) -> void:
	yaw = rad
	_apply_rotation()

## Instant camera kick in degrees (x = yaw right, y = pitch up) - T-GP-02 recoil.
func add_recoil(kick_deg: Vector2) -> void:
	recoil_offset += Vector2(-deg_to_rad(kick_deg.x), deg_to_rad(kick_deg.y))
	_apply_rotation()
	_solve(0.0)

## Effective pitch (look + recoil), radians.
func get_effective_pitch() -> float:
	return clampf(pitch + recoil_offset.y, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))

func swap_shoulder() -> void:
	shoulder_side = -shoulder_side
	shoulder_swapped.emit(shoulder_side)

func is_aiming() -> bool:
	return player != null and player.is_aiming

const HIT_KICK := 1.3        ## degrees at a full hit; the recoil's own recovery takes it back
const HIT_KICK_MAX := 1.8

## A hit knocks the view up and away from where it came. `way` is the direction the shot flew.
func knock(way: Vector3, strength: float) -> void:
	if not hit_kick or FairFire.sabotage("nofeedback"):
		return
	var side := clampf(way.normalized().dot(global_basis.x.normalized()), -1.0, 1.0)
	var was := recoil_offset
	add_recoil(Vector2(side, 0.5) * HIT_KICK * strength)
	if recoil_offset.length() > maxf(deg_to_rad(HIT_KICK_MAX), was.length()):
		recoil_offset = recoil_offset.limit_length(maxf(deg_to_rad(HIT_KICK_MAX), was.length()))
		_apply_rotation()

func _input(event: InputEvent) -> void:
	aim_help.heard(event)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if require_mouse_capture and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		var m := (event as InputEventMouseMotion).relative * mouse_sensitivity
		_pending_look += Vector2(m.x, -m.y if not invert_y else m.y)
	elif event is InputEventMouseButton and event.pressed and require_mouse_capture \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("pause") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func update_rig(delta: float) -> void:
	if player == null:
		return
	# Look input: mouse (accumulated) + stick (rate based).
	var sens := lerpf(1.0, aim_sensitivity_scale, aim_blend)
	var stick := Vector2.ZERO
	if player.input_enabled:
		stick = Input.get_vector("look_left", "look_right", "look_down", "look_up")
		if invert_y:
			stick.y = -stick.y
		if Input.is_action_just_pressed("shoulder_swap"):
			swap_shoulder()
		stick = aim_help.stick(self, stick)
	var look := (_pending_look + stick * stick_look_speed * delta) * sens
	if player.input_enabled:
		look += aim_help.pull(self, delta)
	_pending_look = Vector2.ZERO
	if look != Vector2.ZERO:
		apply_look(look)
	if recoil_offset != Vector2.ZERO:
		recoil_offset = recoil_offset.lerp(Vector2.ZERO, 1.0 - exp(-recoil_recovery_rate * delta))
		if recoil_offset.length() < 0.00005:
			recoil_offset = Vector2.ZERO
		_apply_rotation()

	# Blend framing.
	var target_aim := 1.0 if player.is_aiming else 0.0
	aim_blend = lerpf(aim_blend, target_aim, 1.0 - exp(-aim_blend_rate * delta))
	if absf(aim_blend - target_aim) < 0.001:
		aim_blend = target_aim

	# Follow the head pivot (smoothed vertically so steps/landings don't jolt).
	var target_pivot := player.global_position + Vector3(0.0, _head_height(), 0.0)
	var t := 1.0 - exp(-follow_rate * delta)
	_pivot = Vector3(target_pivot.x, lerpf(_pivot.y, target_pivot.y, t), target_pivot.z)
	global_position = _pivot
	_apply_framing()
	_solve(delta)
	_update_aim_ray()
	_prevent_near_plane_clipping()
	if camera.current:
		_guard.begin(get_world_3d(), player.get_self_rids())
		_guard.people(camera.global_position, [player])
	else:
		_guard.release()

func _head_height() -> float:
	return (crouch_pivot_height if player.is_crouching else pivot_height) + aim_pivot_raise * aim_blend

# --- where the lens may be (T-CAM-01) ------------------------------------------

## Puts the camera where nothing is in or before it. `delta` < 0: at once, 0: only check (recoil turned it).
func _solve(delta: float) -> void:
	if player == null or not is_inside_tree() or LensGuard.sabotaged("arm"):
		return
	_guard.begin(get_world_3d(), player.get_self_rids())
	# without rising first: how much room is there? The rise depends on that, never on its own result.
	_reach(0.0, Vector2.ONE)
	var room: Vector2 = _fan[2]
	if room.y < (0.7 if _lean == 1.0 else 0.85):
		_tight += maxf(delta, 0.0)
		if delta < 0.0 or _tight > SIDE_AFTER:
			room = _pick_side(room)
	else:
		_lean = 1.0
		_tight = 0.0
	var side := lerpf(shoulder_offset, aim_shoulder_offset, aim_blend)
	var arm := lerpf(arm_length, aim_arm_length, aim_blend)
	var short := Vector2(room.x * side, room.y * arm).length() / Vector2(side, arm).length()
	var rise := squeeze_rise * (1.0 - smoothstep(0.15, 0.5, short))
	if rise > 0.001:
		_reach(rise, Vector2(_lean, 1.0))
		room = _fan[2]
	var had := _room
	var had_rise := _rise
	if delta < 0.0:
		_room = room
		_rise = rise
		_wait = 0.0
		_held = 0.0
	else:
		_wait = maxf(0.0, _wait - delta)
		_rise = lerpf(_rise, rise, 1.0 - exp(-10.0 * delta))
		if absf(_rise - rise) < 0.002:
			_rise = rise
		# refused for long (a post between here and there): larger steps, so that it gets past
		var ease := (1.0 - exp(-ease_out_rate * delta)) * (1.0 + _held * 6.0) if _wait <= 0.0 else 0.0
		var across := room.x - _room.x
		if signf(room.x) != signf(_room.x) or absf(room.x) < absf(_room.x) or _wait <= 0.0:
			across = clampf(across * (1.0 - exp(-8.0 * delta)), -4.0 * delta, 4.0 * delta) if absf(across) > 0.005 else across
		else:
			across = 0.0
		_room = Vector2(_room.x + across, _ease_out(_room.y, room.y, ease, arm, delta))
	if _rise > 0.0 or _room != Vector2.ONE:      # else the first _reach() already was the full framing
		var wish := _room
		_reach(_rise, _room)
		if _fan[2].y < wish.y - 0.001 and wish.y > had.y:
			# the step out ends in something: rather stand still where it was, if that is still free
			_held += maxf(delta, 0.0)
			_reach(had_rise, had)
		else:
			_held = 0.0
	_room = _fan[2]
	_rise = _fan[1]
	if room.y < 1.0 and room.y < had.y + 0.05:   # it is still there, or something was
		_wait = ease_out_wait
	global_position = _fan[0]
	spring_arm.position = Vector3(side * shoulder_side * _room.x, 0.0, 0.0)
	spring_arm.spring_length = arm * _room.y
	camera.position = Vector3(0.0, 0.0, spring_arm.spring_length)

const SIDE_AFTER := 0.3       # a post he walks past is no reason to change sides

## A wall on the side of his shoulder leaves the arm no room. Over the other shoulder, or straight behind him, there
## often is: the side with clearly more of it wins, and the one in use keeps a lead so that it does not flip.
## Not straight behind him while he aims: his head would cover the crosshair.
func _pick_side(own: Vector2) -> Vector2:
	var best := own
	var pick := 1.0
	var score := own.y + (0.15 if _lean == 1.0 else 0.0)
	for lean: float in ([0.0, -1.0] if aim_blend < 0.5 else [-1.0]):
		_reach(0.0, Vector2(lean, 1.0))
		var room: Vector2 = _fan[2]
		var s := room.y + (0.15 if _lean == lean else 0.0)
		if s > score + 0.05:
			best = room
			pick = lean
			score = s
	_lean = pick
	return best

func _ease_out(now: float, want: float, share: float, length: float, delta: float) -> float:
	if want <= now or (want - now < 0.002 and share > 0.0):
		return want
	return minf(want, now + minf((want - now) * share, ease_out_speed * delta / maxf(length, 0.1)))

## From his head up to the pivot and the rise, sideways to the shoulder, back along the arm, and the straight
## line from the head to the lens. Fills _fan with what is free of `want`.
func _reach(rise: float, want: Vector2) -> void:
	var body := player.crouch_height if player.is_crouching else player.stand_height
	var head := player.global_position + Vector3.UP * minf(_head_height(), body - LensGuard.RADIUS - 0.03)
	var origin := _pivot + Vector3.UP * rise
	origin = head.lerp(origin, _guard.reach(head, origin, true))
	var right := global_basis.x.normalized() * lerpf(shoulder_offset, aim_shoulder_offset, aim_blend) * shoulder_side
	var back := pitch_node.global_basis.z.normalized() * lerpf(arm_length, aim_arm_length, aim_blend)
	var room := want
	room.x *= _guard.reach(origin, origin + right * room.x)
	var shoulder := origin + right * room.x
	room.y *= _guard.reach(shoulder, shoulder + back * room.y)
	var straight := _guard.reach(head, shoulder + back * room.y) if not _guard.clear(head, shoulder + back * room.y) else 1.0
	_fan = [head.lerp(origin, straight), rise * straight, room * straight]

func _exit_tree() -> void:
	_restore_near_hidden_meshes()
	_guard.release()

func _apply_rotation() -> void:
	rotation = Vector3(0.0, yaw + recoil_offset.x, 0.0)
	if pitch_node != null:
		pitch_node.rotation = Vector3(get_effective_pitch(), 0.0, 0.0)

func _apply_framing() -> void:
	spring_arm.spring_length = lerpf(arm_length, aim_arm_length, aim_blend) * _room.y
	spring_arm.position = Vector3(lerpf(shoulder_offset, aim_shoulder_offset, aim_blend) * shoulder_side * _room.x, 0.0, 0.0)
	camera.fov = lerpf(fov, aim_fov, aim_blend)

## Crosshair ray [origin, direction]: from the camera along its -Z (screen centre),
## computed from the arm so it is valid before SpringArm3D's own update.
func get_aim_ray() -> Array:
	var arm_xf := spring_arm.global_transform
	var length := spring_arm.spring_length
	if LensGuard.sabotaged("arm") and spring_arm.get_hit_length() > 0.0:
		length = spring_arm.get_hit_length()
	var origin := arm_xf.origin + arm_xf.basis.z.normalized() * length
	return [origin, -arm_xf.basis.z.normalized()]

## Crosshair = screen centre = camera -Z. Ray starts at the camera, excludes the player.
func _update_aim_ray() -> void:
	var r := get_aim_ray()
	var origin: Vector3 = r[0]
	var dir: Vector3 = r[1]
	var to := origin + dir * aim_ray_length
	var excl: Array[RID] = player.get_self_rids() if player.has_method("get_self_rids") else [player.get_rid()]
	var q := PhysicsRayQueryParameters3D.create(origin, to, aim_ray_mask, excl)
	q.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		aim_point = to
		aim_normal = -dir
		aim_collider = null
	else:
		aim_point = hit.position
		aim_normal = hit.normal
		aim_collider = hit.collider

const GUARD_WITHIN := 0.95      # metres from his axis; the lens at full aim framing stands 1.0 to 1.4 m away

## B-010: a wall can shorten the spring arm until Jason crosses the near plane.
## Meshes straddling that plane are hidden instead of rendering clipped body parts. T-CAM-01: one hidden piece
## leaves a hollow jacket, loose hair or eyes, so then all of him goes (his shadow stays), until the lens is clear.
## Their previous visible state is restored on the next update, so normal framing,
## dialogue cameras and vehicle cameras are unaffected.
func _prevent_near_plane_clipping() -> void:
	# a little more room before he comes back than before he goes: no flicker on the edge
	var margin := camera.near + (0.05 if not _near_hidden_meshes.is_empty() else 0.0)
	_restore_near_hidden_meshes()
	if not camera.current or player == null or player.visual == null:
		return
	if OS.is_debug_build() and OS.get_environment("UW_CAMERA_SABOTAGE") == "1":
		return
	# at arm's length nothing of him can reach the near plane; the boxes below are far bigger than he is
	var off := camera.global_position - player.global_position
	off.y -= clampf(off.y, 0.0, player.stand_height)
	if off.length() > GUARD_WITHIN and not LensGuard.sabotaged("body"):
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_visible_meshes(player.visual, meshes)
	var inverse := camera.global_transform.affine_inverse()
	for mesh in meshes:
		var world_box := mesh.global_transform * mesh.get_aabb()
		var depths := _aabb_depth_range(inverse, world_box)
		# depth.x <= depth.y; a box entirely behind the camera cannot be clipped.
		if depths.y > 0.0 and depths.x < margin:
			mesh.visible = false
			_near_hidden_meshes.append(mesh)
	if _near_hidden_meshes.is_empty() or LensGuard.sabotaged("body"):
		return
	for mesh in meshes:
		if mesh.visible:
			_shadow_only[mesh] = mesh.cast_shadow
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

func _restore_near_hidden_meshes() -> void:
	for mesh in _near_hidden_meshes:
		if is_instance_valid(mesh):
			mesh.visible = true
	_near_hidden_meshes.clear()
	for mesh in _shadow_only:
		if is_instance_valid(mesh):
			mesh.cast_shadow = _shadow_only[mesh]
	_shadow_only.clear()

func _collect_visible_meshes(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).is_visible_in_tree():
		result.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_visible_meshes(child, result)

## Minimum/maximum distance in front of the camera for a world-space AABB.
func _aabb_depth_range(inverse: Transform3D, box: AABB) -> Vector2:
	var depths := Vector2(INF, -INF)
	for x in [box.position.x, box.end.x]:
		for y in [box.position.y, box.end.y]:
			for z in [box.position.z, box.end.z]:
				var depth := -(inverse * Vector3(x, y, z)).z
				depths.x = minf(depths.x, depth)
				depths.y = maxf(depths.y, depth)
	return depths
