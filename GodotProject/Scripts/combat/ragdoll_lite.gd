# UNDERWORLD - ragdoll-lite procedural hit flinch + death collapse (T-GP-02b).
#
# Connects to DamageReceiver.damaged/died signals. Uses a SkeletonModifier3D (child of the
# Skeleton3D) to apply procedural bone poses on top of the animated skeleton, so the flinch
# and collapse persist even when an AnimationTree is re-posing every frame (see aim_spine_modifier.gd).
#
# Works with any Skeleton3D (SK_Jason, NPC humanoids). On death, the full posed body is settled
# against the floor so feet/toes never penetrate it. Hit direction (DamageInfo.direction) drives
# the reaction axis/sign, and DamageInfo.hit_bone_name selects the exact hit bone/chain.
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
var _modifier: RagdollPoseModifier
var _is_dead: bool = false
var _flinch_tween: Tween
var _death_tween: Tween
var _flinch_active: bool = false
## Original poses stored for flinch blend-back (bone_name -> Transform3D).
var _flinch_originals: Dictionary = {}
## Original animated poses stored when the death collapse starts. Clearing the modifier
## targets is not enough: the last modified pose would otherwise remain on the skeleton
## until the animation tree happened to pose that bone again.
var _collapse_originals: Dictionary = {}
## Tracks if we're in headless mode (fixed-fps) where _process_modification_with_delta may not fire.
var _headless_mode: bool = false


## SkeletonModifier3D that applies procedural bone targets on top of the animated pose.
## Must be a child of the Skeleton3D it modifies (SkeletonModifier3D only accepts its parent).
## NOTE: inner classes cannot use `class_name` in Godot 4.
class RagdollPoseModifier extends SkeletonModifier3D:
	## Per-bone target: {"pose": Transform3D (local target), "weight": float (0..1)}.
	## weight = 0 -> pure animated pose; weight = 1 -> fully at target pose.
	var targets: Dictionary = {}

	func set_target(bone_name: String, pose: Transform3D, weight: float = 1.0) -> void:
		targets[bone_name] = {"pose": pose, "weight": clampf(weight, 0.0, 1.0)}

	func set_weight(bone_name: String, weight: float) -> void:
		if targets.has(bone_name):
			targets[bone_name]["weight"] = clampf(weight, 0.0, 1.0)

	func clear_target(bone_name: String) -> void:
		targets.erase(bone_name)

	func clear_all() -> void:
		targets.clear()

	func _process_modification_with_delta(_delta: float) -> void:
		var sk := get_skeleton()
		if sk == null or targets.is_empty():
			return
		for bone_name in targets.keys():
			var entry: Dictionary = targets[bone_name]
			var idx := sk.find_bone(bone_name)
			if idx < 0:
				continue
			var w := clampf(float(entry["weight"]), 0.0, 1.0)
			if w <= 0.0:
				continue
			var animated := sk.get_bone_pose(idx)
			var target: Transform3D = entry["pose"]
			var blended := Transform3D(
				animated.basis.orthonormalized().slerp(target.basis.orthonormalized(), w),
				animated.origin.lerp(target.origin, w)
			)
			sk.set_bone_pose(idx, blended)


func _ready() -> void:
	_receiver = get_node_or_null(receiver_path) as DamageReceiver
	_skeleton = get_node_or_null(skeleton_path) as Skeleton3D
	_hitboxes = get_node_or_null(hitboxes_path) as HumanoidHitboxes

	# Detect headless mode (fixed-fps) where _process_modification_with_delta may not fire.
	_headless_mode = OS.has_feature("headless") or Engine.is_editor_hint()

	# Fallback: if the skeleton path does not resolve (model name varies per character),
	# find the CharacterVisual sibling/child and ask it for its skeleton.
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

	# The pose modifier lives on the skeleton so it runs after the AnimationTree.
	_modifier = RagdollPoseModifier.new()
	_modifier.name = "RagdollPoseModifier"
	_skeleton.add_child(_modifier)

	_receiver.damaged.connect(_on_damaged)
	_receiver.died.connect(_on_died)


func _on_damaged(info: DamageInfo) -> void:
	if _is_dead or _sabotage():
		return

	# Exact hit bone takes precedence over zone-based mapping.
	var bone_name := info.hit_bone_name
	var bone_names: Array[String]
	if bone_name != "" and _skeleton.find_bone(bone_name) >= 0:
		bone_names = [bone_name]
	else:
		bone_names = _zone_to_bones(info.zone)
	if bone_names.is_empty():
		return

	# Direction of the hit (bullet travel: shooter -> victim).
	var hit_dir: Vector3 = info.direction.normalized()
	if hit_dir == Vector3.ZERO:
		hit_dir = Vector3.FORWARD

	# Impulse strength by zone.
	var impulse: float = flinch_impulse_body
	match info.zone:
		Hitbox.Zone.HEAD:
			impulse = flinch_impulse_head
		Hitbox.Zone.LIMB:
			impulse = flinch_impulse_limb

	_apply_flinch(bone_names, hit_dir, impulse)


func _on_died(info: DamageInfo) -> void:
	if _is_dead or _sabotage():
		return
	_is_dead = true

	# Stop any active flinch.
	if _flinch_tween != null and _flinch_tween.is_valid():
		_flinch_tween.kill()
	_flinch_tween = null
	_flinch_active = false

	# Collapse to floor (full body settled against floor).
	_collapse(info.direction)


## Finds the CharacterVisual in the same scene (sibling subtree) for skeleton fallback.
func _find_character_visual() -> CharacterVisual:
	var parent := get_parent()
	if parent == null:
		return null
	# Player: Visual is a direct child of the parent. NPC: Pose/Visual/CharacterVisual.
	for path in ["Visual", "Pose/Visual/CharacterVisual", "Pose/Visual"]:
		var n := parent.get_node_or_null(path)
		if n is CharacterVisual:
			return n
		elif n != null:
			for c in n.get_children():
				if c is CharacterVisual:
					return c
	# Last resort: search the whole parent subtree.
	for c in parent.find_children("*", "CharacterVisual", true, false):
		return c as CharacterVisual
	return null


## Reset for revive/checkpoint: clear all pose targets and undeath.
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
	# Restore the poses that were current before the procedural reactions. The active
	# AnimationTree may not rewrite an untouched bone every frame, so clearing the
	# targets alone can leave a visibly collapsed body after a respawn.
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
	"""Map Hitbox.Zone to skeleton bone names."""
	var bones: Array[String] = []
	match zone:
		Hitbox.Zone.HEAD:
			bones = ["Head", "Neck"]
		Hitbox.Zone.BODY:
			bones = ["Chest", "Spine", "Hips"]
		Hitbox.Zone.LIMB:
			bones = ["LeftUpperArm", "RightUpperArm", "LeftUpperLeg", "RightUpperLeg"]
	return bones


## Converts a world-space rotation axis into the local space of the parent bone.
## A bone pose is relative to its parent, so this keeps the visible reaction
## around the requested world axis even when the parent bone is rotated.
func _world_axis_to_bone_parent_space(bone_idx: int, world_axis: Vector3) -> Vector3:
	var parent_idx := _skeleton.get_bone_parent(bone_idx)
	# Godot's get_bone_global_pose() is relative to the Skeleton3D node frame, not
	# to world space. The node's global basis therefore has to be applied exactly
	# once to obtain the parent's world basis.
	var parent_world_basis := _skeleton.global_transform.basis
	if parent_idx >= 0:
		parent_world_basis = parent_world_basis * _skeleton.get_bone_global_pose(parent_idx).basis
	return (parent_world_basis.inverse() * world_axis).normalized()


func _apply_flinch(bone_names: Array[String], hit_dir: Vector3, impulse: float) -> void:
	"""Apply a procedural flinch impulse to the given bones, driven by hit direction."""
	if _flinch_active:
		return  # Don't stack flinches

	_flinch_active = true

	# Rotation axis perpendicular to hit direction and world up, so opposite hit
	# directions (front vs back) produce opposite rotation signs.
	# Front hit (dir=FORWARD) -> axis=RIGHT -> pitch back
	# Back hit (dir=BACK) -> axis=LEFT -> pitch forward
	var axis := Vector3.UP.cross(hit_dir)
	if axis == Vector3.ZERO:
		axis = Vector3.RIGHT
	axis = axis.normalized()
	# hit_dir is a world direction. Bone poses are relative to their parent bone,
	# so the world axis has to be converted into each parent bone's space before
	# it is applied. Converting only into skeleton space is wrong for rigs whose
	# parent bones are rotated (for example SK_Jason's shoulder/head chain).
	var angle := impulse * 0.02  # scale to reasonable radians

	# Store each bone's current pose at hit time as the blend-back reference.
	# Also apply poses immediately so headless tests can detect them.
	for bone_name in bone_names:
		var idx := _skeleton.find_bone(bone_name)
		if idx < 0:
			continue
		var local_axis := _world_axis_to_bone_parent_space(idx, axis)
		var flinch_rot := Quaternion(local_axis, angle)
		var bone_pose := _skeleton.get_bone_pose(idx)
		_flinch_originals[bone_name] = bone_pose  # Store for blend-back restoration.
		var target := Transform3D(
			(Basis(flinch_rot) * bone_pose.basis).orthonormalized(),
			bone_pose.origin
		)
		_modifier.set_target(bone_name, target, 1.0)
		# Apply immediately for headless test compatibility.
		_skeleton.set_bone_pose(idx, target)

	# Hold the flinch, then blend weight back to 0 (pure animation).
	_flinch_tween = create_tween()
	_flinch_tween.tween_callback(func(): _blend_flinch_back(bone_names)).set_delay(flinch_hold_time)


func _blend_flinch_back(bone_names: Array[String]) -> void:
	"""Blend flinch weights back to 0 over flinch_blend_time, restoring original poses."""
	var tween := create_tween()
	tween.set_parallel(true)
	for bone_name in bone_names:
		tween.tween_method(func(w: float): _modifier.set_weight(bone_name, w), 1.0, 0.0, flinch_blend_time)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		# Store original pose for restoration when weight reaches 0.
	tween.finished.connect(func(): _flinch_active = false)


## World height of the lowest foot/toe bone in the current pose.
## Used as floor reference when the floor raycast finds nothing, so the body
## collapses in place instead of being teleported to the world origin.
func _feet_world_y(default_y: float) -> float:
	var lowest: float = INF
	for bone_name in ["LeftFoot", "RightFoot", "LeftToes", "RightToes"]:
		var idx := _skeleton.find_bone(bone_name)
		if idx < 0:
			continue
		var bone_world := _skeleton.global_transform * _skeleton.get_bone_global_pose(idx).origin
		lowest = minf(lowest, bone_world.y)
	if lowest == INF:
		return default_y
	return lowest


func _collapse(hit_dir: Vector3) -> void:
	"""Collapse the character to the floor, settling the full body against it."""
	var pelvis_idx := _skeleton.find_bone("Hips")
	if pelvis_idx < 0:
		pelvis_idx = _skeleton.find_bone("Pelvis")
	if pelvis_idx < 0:
		return

	# Bone poses live in skeleton space, the physics query and the floor height live
	# in world space. The skeleton is NOT at the world origin in production (the
	# SK_Jason armature sits on an offset below the Visual node and the floor is
	# not at y=0), so every floor height is applied in world space and transformed
	# back into skeleton space afterwards. Mixing both spaces silently offsets the
	# whole body by the skeleton's world offset.
	var sk_xform := _skeleton.global_transform
	var sk_inv := sk_xform.affine_inverse()

	var pelvis_global := _skeleton.get_bone_global_pose(pelvis_idx)
	var pelvis_world := sk_xform * pelvis_global.origin
	var ray_from := pelvis_world
	var ray_to := ray_from + Vector3.DOWN * floor_ray_distance

	var space_state := _skeleton.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to, floor_layers)
	var result := space_state.intersect_ray(query)

	# Floor Y (top of floor). No floor under the pelvis (death in mid-air, over a
	# ledge, or a floor that is not on floor_layers): falling back to world y=0
	# would teleport the body through the real floor. Instead the body collapses
	# in place - the feet keep their current world height and the pelvis settles
	# settle_height above them.
	var floor_y: float = 0.0
	if result:
		floor_y = result.position.y as float
	else:
		floor_y = _feet_world_y(pelvis_world.y - settle_height)

	var target_pelvis_y := floor_y + settle_height

	# Build target poses for every major bone. Limbs are posed so feet/toes rest on the floor.
	var major_bones := ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
		"LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm",
		"LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg",
		"LeftFoot", "RightFoot", "LeftToes", "RightToes"]

	# Cache original (animated) poses at death moment.
	var originals: Dictionary = {}
	for bone_name in major_bones:
		var idx := _skeleton.find_bone(bone_name)
		if idx >= 0:
			originals[bone_name] = _skeleton.get_bone_pose(idx)

	# Hit direction (bullet travel) drives the fall direction: shot from front -> fall back.
	var fall_dir := hit_dir.normalized()
	if fall_dir == Vector3.ZERO:
		fall_dir = Vector3.FORWARD
	# Flatten to horizontal for the lean direction.
	var lean_dir := Vector3(fall_dir.x, 0.0, fall_dir.z).normalized()
	if lean_dir == Vector3.ZERO:
		lean_dir = Vector3.FORWARD

	# Foot target Y = floor level (feet rest on the floor, no penetration).
	var foot_y := floor_y

	# Build collapse targets.
	var targets: Dictionary = {}

	# Hips: drop to settle_height above floor, slight forward lean.
	# The pose origin is skeleton space -> place the pelvis in world space and
	# convert it back, otherwise the body floats by the skeleton's world offset.
	var hips_orig: Transform3D = originals.get("Hips", _skeleton.get_bone_pose(pelvis_idx))
	var hips_target: Transform3D = hips_orig
	hips_target.basis = (Basis(Quaternion(Vector3.RIGHT, PI * 0.15)) * hips_orig.basis).orthonormalized()
	var hips_world_target := sk_xform * hips_target
	hips_world_target.origin.y = target_pelvis_y
	hips_target.origin = sk_inv * hips_world_target.origin
	targets["Hips"] = hips_target

	# Spine / Chest / UpperChest / Neck / Head: fold forward, amount scaled by lean direction.
	var fold_bones := [
		["Spine", PI * 0.35], ["Chest", PI * 0.5], ["UpperChest", PI * 0.55],
		["Neck", PI * 0.6], ["Head", PI * 0.7]
	]
	for pair in fold_bones:
		var bone_name := String(pair[0])
		var fold_angle := float(pair[1])
		var idx := _skeleton.find_bone(bone_name)
		if idx < 0:
			continue
		var orig: Transform3D = originals.get(bone_name, _skeleton.get_bone_pose(idx))
		var targ: Transform3D = orig
		# Fold around an axis perpendicular to lean_dir and UP (sideways axis).
		# lean_dir is a world direction, the bone basis is skeleton space -> rotate
		# the axis into skeleton space before it is used.
		var fold_axis := Vector3.UP.cross(lean_dir)
		if fold_axis == Vector3.ZERO:
			fold_axis = Vector3.RIGHT
		fold_axis = fold_axis.normalized()
		fold_axis = (sk_inv.basis * fold_axis).normalized()
		targ.basis = (Basis(Quaternion(fold_axis, fold_angle)) * orig.basis).orthonormalized()
		targets[bone_name] = targ

	# Arms go limp.
	for bone_name in ["LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm"]:
		var idx := _skeleton.find_bone(bone_name)
		if idx < 0:
			continue
		var orig: Transform3D = originals.get(bone_name, _skeleton.get_bone_pose(idx))
		var targ: Transform3D = orig
		targ.basis = (Basis(Quaternion(Vector3.RIGHT, PI * 0.25)) * orig.basis).orthonormalized()
		targets[bone_name] = targ

	# Legs: fold at knees so feet rest on the floor. The chain (hips -> upper leg
	# -> lower leg -> foot -> toes) is composed in WORLD space, so the feet and
	# toes land on the floor no matter where the skeleton sits in the world.
	var leg_specs := [
		["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes"],
		["RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"],
	]
	for spec in leg_specs:
		var upper_name := String(spec[0])
		var lower_name := String(spec[1])
		var foot_name := String(spec[2])
		var toes_name := String(spec[3])
		var upper_idx := _skeleton.find_bone(upper_name)
		var lower_idx := _skeleton.find_bone(lower_name)
		var foot_idx := _skeleton.find_bone(foot_name)
		var toes_idx := _skeleton.find_bone(toes_name)
		if upper_idx < 0 or lower_idx < 0:
			continue
		var upper_orig: Transform3D = originals.get(upper_name, _skeleton.get_bone_pose(upper_idx))
		var lower_orig: Transform3D = originals.get(lower_name, _skeleton.get_bone_pose(lower_idx))

		# Upper leg: angled down and slightly out from the hip.
		var upper_target: Transform3D = upper_orig
		var knee_angle := PI * 0.6  # bent knee
		var side := 1.0 if upper_name == "LeftUpperLeg" else -1.0
		var leg_axis := Vector3(side * 0.3, 1.0, 0.0).normalized()
		upper_target.basis = (Basis(Quaternion(leg_axis, knee_angle)) * upper_orig.basis).orthonormalized()
		targets[upper_name] = upper_target

		# Lower leg: vertical so the foot reaches the floor.
		var lower_target: Transform3D = lower_orig
		# Bend the lower leg slightly so the foot plants flat.
		lower_target.basis = (Basis(Quaternion(Vector3.RIGHT, PI * 0.4)) * lower_orig.basis).orthonormalized()
		targets[lower_name] = lower_target

		# World transforms of the leg chain under the target poses.
		var upper_world_target := hips_world_target * upper_target
		var lower_world_target := upper_world_target * lower_target

		# Foot: rest on the floor - compute the local transform that places the
		# foot at floor_y in world space.
		if foot_idx >= 0:
			var foot_orig: Transform3D = originals.get(foot_name, _skeleton.get_bone_pose(foot_idx))
			# Foot global position using target lower leg pose and original foot local pose:
			var foot_world := lower_world_target * foot_orig
			# Adjust global Y to floor level, keep X/Z from the chain.
			foot_world.origin.y = floor_y
			# Convert back to the space of the lower leg.
			var foot_target: Transform3D = lower_world_target.affine_inverse() * foot_world
			# Flatten foot rotation to plant flat on the floor.
			foot_target.basis = (Basis(Quaternion(Vector3.RIGHT, PI * 0.1)) * foot_orig.basis).orthonormalized()
			targets[foot_name] = foot_target

			# Toes: also rest on the floor, but stay attached to the foot.
			if toes_idx >= 0:
				var toes_orig: Transform3D = originals.get(toes_name, _skeleton.get_bone_pose(toes_idx))
				var foot_world_target := lower_world_target * foot_target
				# Toes global position using target foot pose and original toes local pose:
				var toes_world := foot_world_target * toes_orig
				# Adjust global Y to floor level.
				toes_world.origin.y = floor_y
				# Convert back to the space of the foot.
				var toes_target: Transform3D = foot_world_target.affine_inverse() * toes_world
				# Flatten toes rotation slightly.
				toes_target.basis = (Basis(Quaternion(Vector3.RIGHT, PI * 0.1)) * toes_orig.basis).orthonormalized()
				targets[toes_name] = toes_target

	# Store originals for post-collapse restoration.
	_collapse_originals = originals.duplicate(true)

	# Apply targets with weight 0 -> tween to 1 over collapse_time.
	for bone_name in targets.keys():
		var idx := _skeleton.find_bone(bone_name)
		if idx < 0:
			continue
		_modifier.set_target(bone_name, targets[bone_name], 0.0)

	_death_tween = create_tween()
	_death_tween.set_parallel(true)
	for bone_name in targets.keys():
		_death_tween.tween_method(func(w: float): _modifier.set_weight(bone_name, w), 0.0, 1.0, collapse_time)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Sabotage check: UW_RAGDOLL_SABOTAGE=1 in debug builds only.
static func _sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_RAGDOLL_SABOTAGE").strip_edges() == "1"


func _process(delta: float) -> void:
	# In headless mode with --fixed-fps 60, SkeletonModifier3D's _process_modification_with_delta
	# may not run or run at an unpredictable time. We manually apply the modifier targets
	# in _process (which runs AFTER AnimationTree in the frame) to ensure pose changes
	# are visible and persist against the animation tree.
	__apply_modifier_targets()


func _physics_process(delta: float) -> void:
	# Ensure modifier targets are applied in physics frame too, which is what tests use.
	# This is especially important for the synthetic test fixture which advances time
	# via `await physics_frame` and may not trigger _process between frames.
	__apply_modifier_targets()


func __apply_modifier_targets() -> void:
	# Skip if no modifiers or skeleton.
	if _modifier == null or _skeleton == null or _modifier.targets.is_empty():
		return
	# During flinch, poses are applied immediately in _apply_flinch.
	# During collapse, we apply targets with their current weights.
	# After collapse completes (tween finished), we CONTINUE applying at weight 1.0
	# to maintain the collapsed pose against the AnimationTree.
	for bone_name in _modifier.targets.keys():
		var entry: Dictionary = _modifier.targets.get(bone_name, {})
		if not entry is Dictionary:
			continue
		var w := clampf(float(entry.get("weight", 0.0)), 0.0, 1.0)
		var idx := _skeleton.find_bone(bone_name)
		if idx < 0:
			continue
		
		if w < 0.001:
			# Weight is effectively 0: rest to original pose (rest pose = animated when no animation).
			var original_pose = _flinch_originals.get(bone_name)
			if original_pose is Transform3D:
				_skeleton.set_bone_pose(idx, original_pose)
		else:
			# Apply blend between animated and target.
			var animated := _skeleton.get_bone_pose(idx)
			var target: Transform3D = entry.get("pose", animated)
			var blended := Transform3D(
				animated.basis.orthonormalized().slerp(target.basis.orthonormalized(), w),
				animated.origin.lerp(target.origin, w)
			)
			_skeleton.set_bone_pose(idx, blended)


func _exit_tree() -> void:
	if _receiver != null and _receiver.is_connected("damaged", _on_damaged):
		_receiver.damaged.disconnect(_on_damaged)
	if _receiver != null and _receiver.is_connected("died", _on_died):
		_receiver.died.disconnect(_on_died)
	if _modifier != null and is_instance_valid(_modifier):
		_modifier.queue_free()
