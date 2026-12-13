# UNDERWORLD - ragdoll-lite procedural hit flinch + death collapse (T-GP-02b).
#
# Connects to DamageReceiver.damaged/died signals. A SkeletonModifier3D applies the procedural
# poses after the AnimationTree, so reactions also survive on the animated production skeleton.
# DamageInfo.hit_bone_name selects the exact bone and DamageInfo.direction drives the reaction.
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

@export_group("Flinch")
@export var flinch_impulse_head := 12.0
@export var flinch_impulse_body := 8.0
@export var flinch_impulse_limb := 6.0
@export var flinch_hold_time := 0.15
@export var flinch_blend_time := 0.25

@export_group("Death")
@export var collapse_time := 0.9
## Final height of the lying skeleton above the floor (metres).
@export var settle_height := 0.15
@export var floor_ray_distance := 2.0
@export var floor_layers := 1  # layer 1 = WorldStatic

var _receiver: DamageReceiver
var _skeleton: Skeleton3D
var _hitboxes: HumanoidHitboxes
var _bone_mode: bool = false
var _modifier: RagdollPoseModifier
var _is_dead: bool = false
var _flinch_tween: Tween
var _death_tween: Tween
var _flinch_active: bool = false
## Local poses at hit/death time, used to restore the skeleton exactly on reset.
var _flinch_originals: Dictionary = {}
var _collapse_originals: Dictionary = {}


## Post-animation procedural pose layer. Collapse poses are derived from the frozen animated
## global poses on every update instead of blending already-modified local poses cumulatively.
class RagdollPoseModifier extends SkeletonModifier3D:
	## Flinch target: {"pose": Transform3D (bone-local), "weight": float (0..1)}.
	var targets: Dictionary = {}

	var collapse_active := false
	var collapse_weight := 0.0
	var collapse_floor_y := 0.0
	var collapse_settle := 0.15
	var collapse_pelvis := -1
	var collapse_axis := Vector3.RIGHT
	var original_global: Array[Transform3D] = []
	var _debug_last_w := -1.0
	var _debug_last_py := -1.0

	func set_target(bone_name: String, pose: Transform3D, weight: float = 1.0) -> void:
		targets[bone_name] = {"pose": pose, "weight": clampf(weight, 0.0, 1.0)}

	func set_weight(bone_name: String, weight: float) -> void:
		if targets.has(bone_name):
			targets[bone_name]["weight"] = clampf(weight, 0.0, 1.0)

	func clear_target(bone_name: String) -> void:
		targets.erase(bone_name)

	func clear_all() -> void:
		targets.clear()
		collapse_active = false
		collapse_weight = 0.0
		original_global.clear()
		collapse_pelvis = -1

	func begin_collapse(sk: Skeleton3D, pelvis_idx: int, floor_y: float, axis: Vector3, settle: float) -> void:
		targets.clear()
		original_global.clear()
		original_global.resize(sk.get_bone_count())
		for idx in sk.get_bone_count():
			original_global[idx] = sk.get_bone_global_pose(idx)
		collapse_pelvis = pelvis_idx
		collapse_floor_y = floor_y
		collapse_axis = axis.normalized()
		collapse_settle = settle
		collapse_weight = 0.0
		collapse_active = true
		print("[RAGDOLL-DEBUG] begin_collapse: active=", collapse_active, " floor_y=", collapse_floor_y, " settle=", collapse_settle, " pelvis=", collapse_pelvis)

	func _process_modification_with_delta(_delta: float) -> void:
		var sk := get_skeleton()
		if sk == null:
			return
		if collapse_active:
			if absf(collapse_weight - _debug_last_w) > 0.05:
				print("[RAGDOLL-DEBUG] process_mod: collapse_active weight=", collapse_weight)
				_debug_last_w = collapse_weight
			_apply_collapse(sk)
			return
		_apply_flinch_targets(sk)

	func _apply_flinch_targets(sk: Skeleton3D) -> void:
		for bone_name in targets.keys():
			var entry: Dictionary = targets[bone_name]
			var idx := sk.find_bone(bone_name)
			if idx < 0:
				continue
			var weight := clampf(float(entry["weight"]), 0.0, 1.0)
			if weight <= 0.0:
				continue
			var animated := sk.get_bone_pose(idx)
			var target: Transform3D = entry["pose"]
			sk.set_bone_pose(idx, Transform3D(
				Basis(animated.basis.slerp(target.basis, weight).orthonormalized()),
				animated.origin.lerp(target.origin, weight)
			))

	func _apply_collapse(sk: Skeleton3D) -> void:
		if collapse_pelvis < 0 or original_global.size() != sk.get_bone_count():
			return
		var weight := clampf(collapse_weight, 0.0, 1.0)
		var rotation := Basis(collapse_axis, PI * 0.5 * weight)
		var pelvis_original := original_global[collapse_pelvis].origin

		# Rotate the whole posed body into the hit direction. At every intermediate angle,
		# raise the pelvis enough to keep every bone origin above the physical floor. This
		# avoids the foot sweep through the floor produced by a simple pelvis drop + tween.
		var lowest_offset := 0.0
		for pose in original_global:
			var offset: Vector3 = rotation * (pose.origin - pelvis_original)
			lowest_offset = minf(lowest_offset, offset.y)
		var clearance := collapse_settle * weight
		var safe_pelvis_y := collapse_floor_y + clearance - lowest_offset
		var tweened_pelvis_y := lerpf(
			pelvis_original.y, collapse_floor_y + collapse_settle, weight
		)
		var pelvis_target := Vector3(
			pelvis_original.x, maxf(tweened_pelvis_y, safe_pelvis_y), pelvis_original.z
		)
		if absf(weight - _debug_last_w) > 0.05 or absf(pelvis_target.y - _debug_last_py) > 0.01:
			print("[RAGDOLL-DEBUG] apply_collapse: weight=", weight, " pelvis_target.y=", pelvis_target.y, " safe_pelvis_y=", safe_pelvis_y, " lowest_offset=", lowest_offset)
			_debug_last_w = weight
			_debug_last_py = pelvis_target.y

		# Build all target global poses first; Skeleton3D global poses are skeleton-local,
		# not world-space. Convert each one back against its TARGET parent global pose.
		var desired_global: Array[Transform3D] = []
		desired_global.resize(original_global.size())
		for idx in original_global.size():
			var original := original_global[idx]
			desired_global[idx] = Transform3D(
				(rotation * original.basis).orthonormalized(),
				pelvis_target + rotation * (original.origin - pelvis_original)
			)
		for idx in original_global.size():
			var parent_idx := sk.get_bone_parent(idx)
			var parent_global := Transform3D.IDENTITY if parent_idx < 0 else desired_global[parent_idx]
			sk.set_bone_pose(idx, parent_global.affine_inverse() * desired_global[idx])
			if idx == collapse_pelvis and weight > 0.99:
				print("[RAGDOLL-DEBUG] set_bone_pose pelvis(weight=1) -> local y=", sk.get_bone_pose(idx).origin.y, " global y=", sk.get_bone_global_pose(idx).origin.y)


func _ready() -> void:
	_receiver = get_node_or_null(receiver_path) as DamageReceiver
	_skeleton = get_node_or_null(skeleton_path) as Skeleton3D
	_hitboxes = get_node_or_null(hitboxes_path) as HumanoidHitboxes

	if _skeleton == null:
		var visual := _find_character_visual()
		if visual != null:
			_skeleton = visual.find_skeleton()
	if _receiver == null:
		push_error("RagdollLite: no DamageReceiver at ", receiver_path)
		return
	if _skeleton == null:
		push_error("RagdollLite: no Skeleton3D at ", skeleton_path, " (and no CharacterVisual fallback)")
		return

	_bone_mode = _hitboxes != null and _hitboxes.mode == "bone"
	_modifier = RagdollPoseModifier.new()
	_modifier.name = "RagdollPoseModifier"
	_skeleton.add_child(_modifier)
	_receiver.damaged.connect(_on_damaged)
	_receiver.died.connect(_on_died)


func _on_damaged(info: DamageInfo) -> void:
	if _is_dead or _sabotage():
		return

	# The hitbox's attached bone is authoritative; zone mapping is only a fallback.
	var bone_names: Array[String] = []
	if info.hit_bone_name != "" and _skeleton.find_bone(info.hit_bone_name) >= 0:
		bone_names = [info.hit_bone_name]
	else:
		bone_names = _zone_to_bones(info.zone)
	if bone_names.is_empty():
		return

	var hit_dir := info.direction.normalized()
	if hit_dir == Vector3.ZERO:
		hit_dir = Vector3.FORWARD
	var impulse := flinch_impulse_body
	match info.zone:
		Hitbox.Zone.HEAD:
			impulse = flinch_impulse_head
		Hitbox.Zone.LIMB:
			impulse = flinch_impulse_limb
	_apply_flinch(bone_names, hit_dir, impulse)


func _on_died(info: DamageInfo) -> void:
	if _is_dead or _sabotage():
		return
	print("[RAGDOLL-DEBUG] _on_died called dir=", info.direction)
	_is_dead = true
	if _flinch_tween != null and _flinch_tween.is_valid():
		_flinch_tween.kill()
	_flinch_tween = null
	_flinch_active = false
	_collapse(info.direction)


func _find_character_visual() -> CharacterVisual:
	var parent := get_parent()
	if parent == null:
		return null
	for path in ["Visual", "Pose/Visual/CharacterVisual", "Pose/Visual"]:
		var n := parent.get_node_or_null(path)
		if n is CharacterVisual:
			return n
		elif n != null:
			for c in n.get_children():
				if c is CharacterVisual:
					return c
	for c in parent.find_children("*", "CharacterVisual", true, false):
		return c as CharacterVisual
	return null


## Reset for revive/checkpoint: stop both reactions and restore the captured animated poses.
func reset() -> void:
	_is_dead = false
	_flinch_active = false
	if _flinch_tween != null and _flinch_tween.is_valid():
		_flinch_tween.kill()
	_flinch_tween = null
	if _death_tween != null and _death_tween.is_valid():
		_death_tween.kill()
	_death_tween = null
	if _modifier != null:
		_modifier.clear_all()
	_restore_bone_poses(_collapse_originals)
	_restore_bone_poses(_flinch_originals)
	_collapse_originals.clear()
	_flinch_originals.clear()


func _restore_bone_poses(poses: Dictionary) -> void:
	if _skeleton == null:
		return
	for bone_name in poses.keys():
		var idx := _skeleton.find_bone(String(bone_name))
		if idx >= 0 and poses[bone_name] is Transform3D:
			_skeleton.set_bone_pose(idx, poses[bone_name])


func _zone_to_bones(zone: int) -> Array[String]:
	var bones: Array[String] = []
	match zone:
		Hitbox.Zone.HEAD:
			bones = ["Head", "Neck"]
		Hitbox.Zone.BODY:
			bones = ["Chest", "Spine", "Hips"]
		Hitbox.Zone.LIMB:
			bones = ["LeftUpperArm", "RightUpperArm", "LeftUpperLeg", "RightUpperLeg"]
	return bones


func _apply_flinch(bone_names: Array[String], hit_dir: Vector3, impulse: float) -> void:
	if _flinch_active:
		return
	_flinch_active = true

	# DamageInfo.direction is world-space. Convert the rotation axis into skeleton space,
	# then into each bone's parent space before premultiplying its local basis.
	var skeleton_inverse := _skeleton.global_transform.basis.inverse()
	var local_hit_dir := (skeleton_inverse * hit_dir).normalized()
	var local_up := (skeleton_inverse * Vector3.UP).normalized()
	var axis_skeleton := local_up.cross(local_hit_dir)
	if axis_skeleton.length_squared() < 0.000001:
		axis_skeleton = Vector3.RIGHT
	axis_skeleton = axis_skeleton.normalized()
	var angle := impulse * 0.02
	var applied: Array[String] = []

	for bone_name in bone_names:
		var idx := _skeleton.find_bone(bone_name)
		if idx < 0:
			continue
		var bone_pose := _skeleton.get_bone_pose(idx)
		var parent_idx := _skeleton.get_bone_parent(idx)
		var parent_basis := Basis.IDENTITY
		if parent_idx >= 0:
			parent_basis = _skeleton.get_bone_global_pose(parent_idx).basis
		var axis_local := (parent_basis.inverse() * axis_skeleton).normalized()
		var target := Transform3D(
			(Basis(Quaternion(axis_local, angle)) * bone_pose.basis).orthonormalized(),
			bone_pose.origin
		)
		_flinch_originals[bone_name] = bone_pose
		_modifier.set_target(bone_name, target, 1.0)
		_skeleton.set_bone_pose(idx, target)  # immediate signal feedback; modifier persists it
		applied.append(bone_name)

	if applied.is_empty():
		_flinch_active = false
		return
	_flinch_tween = create_tween()
	_flinch_tween.tween_callback(func(): _blend_flinch_back(applied)).set_delay(flinch_hold_time)


func _blend_flinch_back(bone_names: Array[String]) -> void:
	_flinch_tween = create_tween()
	_flinch_tween.set_parallel(true)
	for bone_name in bone_names:
		_flinch_tween.tween_method(
			func(weight: float): _modifier.set_weight(bone_name, weight),
			1.0, 0.0, flinch_blend_time
		).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flinch_tween.finished.connect(_finish_flinch)


func _finish_flinch() -> void:
	if _modifier != null:
		_modifier.targets.clear()
	_restore_bone_poses(_flinch_originals)
	_flinch_originals.clear()
	_flinch_active = false
	_flinch_tween = null


func _collapse(hit_dir: Vector3) -> void:
	var pelvis_idx := _skeleton.find_bone("Hips")
	if pelvis_idx < 0:
		pelvis_idx = _skeleton.find_bone("Pelvis")
	if pelvis_idx < 0:
		return

	_collapse_originals.clear()
	for idx in _skeleton.get_bone_count():
		_collapse_originals[_skeleton.get_bone_name(idx)] = _skeleton.get_bone_pose(idx)

	# Physics queries return world-space points; Skeleton3D global poses are skeleton-space.
	var pelvis_world := _skeleton.global_transform * _skeleton.get_bone_global_pose(pelvis_idx).origin
	var query := PhysicsRayQueryParameters3D.create(
		pelvis_world, pelvis_world + Vector3.DOWN * floor_ray_distance, floor_layers
	)
	var result := _skeleton.get_world_3d().direct_space_state.intersect_ray(query)
	# Character/Skeleton origins are at the feet (TD-004), a safer fallback than world y=0.
	var floor_y := _skeleton.global_transform.origin.y
	if not result.is_empty():
		floor_y = result.position.y as float
	var floor_y_skeleton := (_skeleton.global_transform.affine_inverse() * Vector3(0, floor_y, 0)).y

	var fall_dir := hit_dir.normalized()
	if fall_dir == Vector3.ZERO:
		fall_dir = Vector3.FORWARD
	var lean_dir := Vector3(fall_dir.x, 0.0, fall_dir.z).normalized()
	if lean_dir == Vector3.ZERO:
		lean_dir = Vector3.FORWARD
	var axis_world := Vector3.UP.cross(lean_dir).normalized()
	var axis_skeleton := (_skeleton.global_transform.basis.inverse() * axis_world).normalized()

	_modifier.begin_collapse(_skeleton, pelvis_idx, floor_y_skeleton, axis_skeleton, settle_height)
	print("[RAGDOLL-DEBUG] _collapse: pelvis_idx=", pelvis_idx, " floor_y_skeleton=", floor_y_skeleton, " axis=", axis_skeleton, " collapse_active=", _modifier.collapse_active)
	_death_tween = create_tween()
	_death_tween.tween_method(
		func(weight: float): _modifier.collapse_weight = weight,
		0.0, 1.0, collapse_time
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)


static func _sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_RAGDOLL_SABOTAGE").strip_edges() == "1"


func _exit_tree() -> void:
	if _receiver != null and _receiver.is_connected("damaged", _on_damaged):
		_receiver.damaged.disconnect(_on_damaged)
	if _receiver != null and _receiver.is_connected("died", _on_died):
		_receiver.died.disconnect(_on_died)
	if _modifier != null and is_instance_valid(_modifier):
		_modifier.queue_free()
