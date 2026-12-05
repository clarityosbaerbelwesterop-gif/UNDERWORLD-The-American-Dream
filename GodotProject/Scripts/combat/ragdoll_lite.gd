# UNDERWORLD - ragdoll-lite procedural hit flinch + death collapse (T-GP-02b).
#
# Connects to DamageReceiver.damaged/died signals. Uses the Skeleton3D from the
# character visual to apply impulses on hit bones and collapse on death.
# Works in both BONE MODE (with HumanoidHitboxes on BoneAttachment3D) and REST MODE
# (PT_ stand-ins). Does NOT require a full physics ragdoll - it's procedural
# bone manipulation on the animated skeleton.
#
# Sabotage: UW_RAGDOLL_SABOTAGE=1 (debug builds only) disables flinch and collapse.
class_name RagdollLite
extends Node

## The DamageReceiver to listen to (set via inspector or code).
@export var receiver_path: NodePath

## The Skeleton3D to manipulate (usually under CharacterVisual/model).
@export var skeleton_path: NodePath

## HumanoidHitboxes reference (for zone->bone mapping in bone mode).
@export var hitboxes_path: NodePath

## Flinch impulse strength per zone (tunable).
@export_group("Flinch")
@export var flinch_impulse_head := 12.0
@export var flinch_impulse_body := 8.0
@export var flinch_impulse_limb := 6.0
## How long the flinch pose is held before blending back to animation (seconds).
@export var flinch_hold_time := 0.15
## Blend time back to animation (seconds).
@export var flinch_blend_time := 0.25

## Death collapse settings.
@export_group("Death")
## Time to complete the collapse (seconds).
@export var collapse_time := 0.9
## Final pelvis height above floor when settled (metres).
@export var settle_height := 0.15
## Raycast distance down from pelvis to find floor.
@export var floor_ray_distance := 2.0
## Physics layers that count as floor.
@export var floor_layers := 1  # layer 1 = WorldStatic

## Internal state.
var _receiver: DamageReceiver
var _skeleton: Skeleton3D
var _hitboxes: HumanoidHitboxes
var _bone_mode: bool = false
var _flinch_tween: Tween
var _death_tween: Tween
var _is_dead: bool = false
var _original_bone_poses: Dictionary = {}
var _flinch_active: bool = false


func _ready() -> void:
	_receiver = get_node_or_null(receiver_path) as DamageReceiver
	_skeleton = get_node_or_null(skeleton_path) as Skeleton3D
	_hitboxes = get_node_or_null(hitboxes_path) as HumanoidHitboxes
	
	if _receiver == null:
		push_error("RagdollLite: no DamageReceiver at ", receiver_path)
		return
	if _skeleton == null:
		push_error("RagdollLite: no Skeleton3D at ", skeleton_path)
		return
	
	_bone_mode = _hitboxes != null and _hitboxes.mode == "bone"
	
	_receiver.damaged.connect(_on_damaged)
	_receiver.died.connect(_on_died)


func _on_damaged(info: DamageInfo) -> void:
	if _is_dead or _sabotage():
		return
	
	# Map DamageInfo.zone (Hitbox.Zone) to bone names and impulse.
	var bone_names: Array[String] = _zone_to_bones(info.zone)
	if bone_names.is_empty():
		return
	
	# Direction of the hit (from shooter to victim).
	var hit_dir: Vector3 = -info.direction.normalized()
	if hit_dir == Vector3.ZERO:
		hit_dir = Vector3.FORWARD
	
	# Apply flinch impulse to the relevant bones.
	_apply_flinch(bone_names, hit_dir, info.zone)


func _on_died(info: DamageInfo) -> void:
	if _is_dead or _sabotage():
		return
	_is_dead = true
	
	# Stop any active flinch.
	if _flinch_tween != null and _flinch_tween.is_valid():
		_flinch_tween.kill()
	_flinch_tween = null
	_flinch_active = false
	
	# Collapse to floor.
	_collapse()


func _zone_to_bones(zone: int) -> Array[String]:
	"""Map Hitbox.Zone to skeleton bone names."""
	var bones: Array[String] = []
	match zone:
		Hitbox.Zone.HEAD:
			bones = ["Head", "Neck"]
		Hitbox.Zone.BODY:
			# Body includes Chest, Spine, Hips in our hitbox setup.
			bones = ["Chest", "Spine", "Hips"]
		Hitbox.Zone.LIMB:
			# Limbs: arms and legs. We'll pick based on hit position if available,
			# but for simplicity apply to all limb bones.
			bones = ["LeftUpperArm", "RightUpperArm", "LeftUpperLeg", "RightUpperLeg"]
	return bones


func _apply_flinch(bone_names: Array[String], hit_dir: Vector3, zone: int) -> void:
	"""Apply a procedural flinch impulse to the given bones."""
	if _flinch_active:
		return  # Don't stack flinches
	
	_flinch_active = true
	
	# Store original poses for blend-back.
	for bone_name in bone_names:
		var idx := _skeleton.find_bone(bone_name)
		if idx >= 0:
			_original_bone_poses[bone_name] = _skeleton.get_bone_pose(idx)
	
	# Determine impulse strength by zone.
	var impulse: float = flinch_impulse_body
	if zone == Hitbox.Zone.HEAD:
		impulse = flinch_impulse_head
	elif zone == Hitbox.Zone.LIMB:
		impulse = flinch_impulse_limb
	
	# Apply rotation impulse to each bone.
	# The impulse rotates the bone away from the hit direction.
	for bone_name in bone_names:
		var idx := _skeleton.find_bone(bone_name)
		if idx < 0:
			continue
		
		# Get bone's global transform to determine local rotation axis.
		var bone_global := _skeleton.get_bone_global_pose(idx)
		var bone_local := _skeleton.get_bone_pose(idx)
		
		# Rotate around an axis perpendicular to hit direction and bone's forward.
		# For simplicity, rotate around bone's local X axis (pitch back).
		var rot_axis: Vector3 = Vector3.RIGHT
		var rot_angle: float = impulse * 0.02  # Scale to reasonable radians
		
		# Add the flinch rotation on top of current pose.
		var flinch_rot := Quaternion(rot_axis, rot_angle)
		var new_pose := bone_local
		new_pose.basis = (Basis(flinch_rot) * bone_local.basis).orthonormalized()
		
		_skeleton.set_bone_pose(idx, new_pose)
	
	# Hold, then blend back to animation (tween_callback with bound args; tween_method
	# would call the method with a single interpolated float, which does not fit the
	# 2-argument blend method).
	_flinch_tween = create_tween()
	_flinch_tween.tween_callback(_blend_back_to_animation.bind(bone_names, flinch_blend_time)).set_delay(flinch_hold_time)


## One tween step of a bone-pose lerp. tween_method calls this with the interpolated
## weight w as first argument, the bound args (idx, from, to) are appended.
## (Skeleton3D has no tweenable "bone_poses/N:basis" property path, so poses are
## animated via tween_method + set_bone_pose.)
func _tween_bone_pose_step(w: float, idx: int, from: Transform3D, to: Transform3D) -> void:
	var pose := Transform3D(Basis(from.basis.slerp(to.basis, w).orthonormalized()), from.origin.lerp(to.origin, w))
	_skeleton.set_bone_pose(idx, pose)

func _blend_back_to_animation(bone_names: Array[String], duration: float) -> void:
	"""Blend bone poses back to their animated state."""
	if _is_dead:
		return

	var tween := create_tween()
	tween.set_parallel(true)

	for bone_name in bone_names:
		var idx := _skeleton.find_bone(bone_name)
		if idx < 0:
			continue
		var original_pose: Transform3D = _original_bone_poses.get(bone_name, Transform3D.IDENTITY)
		var current_pose := _skeleton.get_bone_pose(idx)
		tween.tween_method(_tween_bone_pose_step.bind(idx, current_pose, original_pose), 0.0, 1.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	tween.finished.connect(func(): _flinch_active = false)


func _collapse() -> void:
	"""Collapse the character to the floor procedurally."""
	# Find floor under pelvis.
	var pelvis_idx := _skeleton.find_bone("Hips")
	if pelvis_idx < 0:
		pelvis_idx = _skeleton.find_bone("Pelvis")
	if pelvis_idx < 0:
		return
	
	var pelvis_global := _skeleton.get_bone_global_pose(pelvis_idx)
	var ray_from := pelvis_global.origin
	var ray_to := ray_from + Vector3.DOWN * floor_ray_distance
	
	var space_state := _skeleton.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to, floor_layers)
	var result := space_state.intersect_ray(query)
	
	# No floor under the pelvis (e.g. bare test scene): assume world floor at y = 0.
	var floor_y: float = settle_height
	if result:
		floor_y = result.position.y + settle_height
	
	# Target: move pelvis down to floor_y, rotate upper body forward.
	var target_pelvis_y := floor_y
	var current_pelvis_y := pelvis_global.origin.y
	var drop_distance := current_pelvis_y - target_pelvis_y
	
	if drop_distance < 0.01:
		return  # Already on floor
	
	# Store original poses for all major bones.
	var major_bones := ["Hips", "Spine", "Chest", "Neck", "Head",
		"LeftUpperArm", "RightUpperArm", "LeftForearm", "RightForearm",
		"LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg"]
	
	for bone_name in major_bones:
		var idx := _skeleton.find_bone(bone_name)
		if idx >= 0:
			_original_bone_poses[bone_name] = _skeleton.get_bone_pose(idx)
	
	# Animate collapse.
	_death_tween = create_tween()
	_death_tween.set_parallel(true)
	
	# Pelvis drops down to the floor.
	var pelvis_orig: Transform3D = _original_bone_poses.get("Hips", _skeleton.get_bone_pose(pelvis_idx))
	var pelvis_target := pelvis_orig
	pelvis_target.origin.y -= drop_distance

	_death_tween.tween_method(_tween_bone_pose_step.bind(pelvis_idx, pelvis_orig, pelvis_target), 0.0, 1.0, collapse_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	# Spine/Chest/Neck/Head rotate forward (collapse).
	var spine_idx := _skeleton.find_bone("Spine")
	if spine_idx >= 0:
		var spine_orig: Transform3D = _original_bone_poses.get("Spine", _skeleton.get_bone_pose(spine_idx))
		var spine_target := spine_orig
		spine_target.basis = (Basis(Quaternion(Vector3.RIGHT, PI * 0.4)) * spine_orig.basis).orthonormalized()
		_death_tween.tween_method(_tween_bone_pose_step.bind(spine_idx, spine_orig, spine_target), 0.0, 1.0, collapse_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	var chest_idx := _skeleton.find_bone("Chest")
	if chest_idx >= 0:
		var chest_orig: Transform3D = _original_bone_poses.get("Chest", _skeleton.get_bone_pose(chest_idx))
		var chest_target := chest_orig
		chest_target.basis = (Basis(Quaternion(Vector3.RIGHT, PI * 0.5)) * chest_orig.basis).orthonormalized()
		_death_tween.tween_method(_tween_bone_pose_step.bind(chest_idx, chest_orig, chest_target), 0.0, 1.0, collapse_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	# Head hangs down.
	var neck_idx := _skeleton.find_bone("Neck")
	if neck_idx >= 0:
		var neck_orig: Transform3D = _original_bone_poses.get("Neck", _skeleton.get_bone_pose(neck_idx))
		var neck_target := neck_orig
		neck_target.basis = (Basis(Quaternion(Vector3.RIGHT, PI * 0.6)) * neck_orig.basis).orthonormalized()
		_death_tween.tween_method(_tween_bone_pose_step.bind(neck_idx, neck_orig, neck_target), 0.0, 1.0, collapse_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	var head_idx := _skeleton.find_bone("Head")
	if head_idx >= 0:
		var head_orig: Transform3D = _original_bone_poses.get("Head", _skeleton.get_bone_pose(head_idx))
		var head_target := head_orig
		head_target.basis = (Basis(Quaternion(Vector3.RIGHT, PI * 0.7)) * head_orig.basis).orthonormalized()
		_death_tween.tween_method(_tween_bone_pose_step.bind(head_idx, head_orig, head_target), 0.0, 1.0, collapse_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	
	# Limbs go limp.
	_death_tween.tween_callback(_limbs_limp).set_delay(collapse_time * 0.3)


func _limbs_limp() -> void:
	"""Let limbs go limp after initial collapse."""
	var limb_bones := ["LeftUpperArm", "RightUpperArm", "LeftForearm", "RightForearm",
		"LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg"]
	
	var tween := create_tween()
	tween.set_parallel(true)
	
	for bone_name in limb_bones:
		var idx := _skeleton.find_bone(bone_name)
		if idx < 0:
			continue
		var orig: Transform3D = _original_bone_poses.get(bone_name, _skeleton.get_bone_pose(idx))
		# Relax to a slightly bent pose.
		var target := orig
		target.basis = (Basis(Quaternion(Vector3.RIGHT, PI * 0.2)) * orig.basis).orthonormalized()
		tween.tween_method(_tween_bone_pose_step.bind(idx, orig, target), 0.0, 1.0, collapse_time * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Sabotage check: UW_RAGDOLL_SABOTAGE=1 in debug builds only.
static func _sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_RAGDOLL_SABOTAGE").strip_edges() == "1"


func _exit_tree() -> void:
	if _receiver != null and _receiver.is_connected("damaged", _on_damaged):
		_receiver.damaged.disconnect(_on_damaged)
	if _receiver != null and _receiver.is_connected("died", _on_died):
		_receiver.died.disconnect(_on_died)
