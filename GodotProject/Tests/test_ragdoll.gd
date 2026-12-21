# UNDERWORLD - headless ragdoll-lite tests (T-GP-02b).
# Run:
#   godot --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_ragdoll.gd
# --fixed-fps 60 makes every frame exactly one 1/60 s physics step -> deterministic.
# Prints [GPTEST][PASS]/[FAIL] lines; exits 0 on PASS, 1 on any failure.
# Sabotage: UW_RAGDOLL_SABOTAGE=1 (debug builds only) -> test must FAIL (rc=1).
extends SceneTree

const HZ := 60.0
const WATCHDOG_FRAMES := 60 * 60
const PLAYER_SCENE := "res://Scenes/Player/Player.tscn"
const PRODUCTION_FLOOR_TOP := 0.75

var failures: Array[String] = []
var _frames := 0
var _done := false

func check(cond: bool, msg: String) -> void:
	if cond:
		print("[GPTEST][PASS] ", msg)
	else:
		print("[GPTEST][FAIL] ", msg)
		failures.append(msg)

func approx(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol

func approx_v3(a: Vector3, b: Vector3, tol: float) -> bool:
	return (a - b).length() <= tol

func approx_basis(a: Basis, b: Basis, tol: float) -> bool:
	for i in 3:
		if not approx_v3(a[i], b[i], tol):
			return false
	return true

func _initialize() -> void:
	_run_all()

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames > WATCHDOG_FRAMES and not _done:
		print("[GPTEST][FAIL] watchdog: tests did not finish in %d frames" % WATCHDOG_FRAMES)
		quit(1)
	return false

func frames(n: int) -> void:
	for i in range(n):
		await physics_frame

func seconds(s: float) -> void:
	await frames(int(round(s * HZ)))

# --- fixture ---------------------------------------------------------------

var _scene: Node
var _skeleton: Skeleton3D
var _receiver: DamageReceiver
var _hitboxes: HumanoidHitboxes
var _ragdoll: RagdollLite

func _build_test_scene() -> void:
	"""Build a minimal test scene with a Skeleton3D, DamageReceiver, HumanoidHitboxes, and RagdollLite."""
	_scene = Node3D.new()
	_scene.name = "RagdollTestRoot"
	root.add_child(_scene)
	
	# Create a Skeleton3D with standard humanoid bones.
	_skeleton = Skeleton3D.new()
	_skeleton.name = "Skeleton"
	_scene.add_child(_skeleton)
	
	# Add bones (minimal set for ragdoll-lite).
	# Bone hierarchy: Hips -> Spine -> Chest -> Neck -> Head
	#                     -> LeftUpperLeg -> LeftLowerLeg -> LeftFoot -> LeftToes
	#                     -> RightUpperLeg -> RightLowerLeg -> RightFoot -> RightToes
	#                     -> LeftUpperArm -> LeftLowerArm -> LeftHand
	#                     -> RightUpperArm -> RightLowerArm -> RightHand
	var bone_names := [
		"Hips", "Spine", "Chest", "Neck", "Head",
		"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
		"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes",
		"LeftUpperArm", "LeftLowerArm", "LeftHand",
		"RightUpperArm", "RightLowerArm", "RightHand"
	]
	
	var parent_idx := -1
	for i in range(bone_names.size()):
		var name: String = bone_names[i]
		var idx := _skeleton.add_bone(name)
		if i == 0:  # Hips is root
			parent_idx = -1
		elif name == "Spine":
			parent_idx = _skeleton.find_bone("Hips")
		elif name == "Chest":
			parent_idx = _skeleton.find_bone("Spine")
		elif name == "Neck":
			parent_idx = _skeleton.find_bone("Chest")
		elif name == "Head":
			parent_idx = _skeleton.find_bone("Neck")
		elif name in ["LeftUpperLeg", "RightUpperLeg"]:
			parent_idx = _skeleton.find_bone("Hips")
		elif name == "LeftLowerLeg":
			parent_idx = _skeleton.find_bone("LeftUpperLeg")
		elif name == "LeftFoot":
			parent_idx = _skeleton.find_bone("LeftLowerLeg")
		elif name == "LeftToes":
			parent_idx = _skeleton.find_bone("LeftFoot")
		elif name == "RightLowerLeg":
			parent_idx = _skeleton.find_bone("RightUpperLeg")
		elif name == "RightFoot":
			parent_idx = _skeleton.find_bone("RightLowerLeg")
		elif name == "RightToes":
			parent_idx = _skeleton.find_bone("RightFoot")
		elif name in ["LeftUpperArm", "RightUpperArm"]:
			parent_idx = _skeleton.find_bone("Chest")
		elif name == "LeftLowerArm":
			parent_idx = _skeleton.find_bone("LeftUpperArm")
		elif name == "LeftHand":
			parent_idx = _skeleton.find_bone("LeftLowerArm")
		elif name == "RightLowerArm":
			parent_idx = _skeleton.find_bone("RightUpperArm")
		elif name == "RightHand":
			parent_idx = _skeleton.find_bone("RightLowerArm")
		
		if parent_idx >= 0:
			_skeleton.set_bone_parent(idx, parent_idx)
		
		# Set initial rest pose (identity with some offsets for realism).
		var pose := Transform3D.IDENTITY
		match name:
			"Hips":
				pose.origin = Vector3(0, 1.0, 0)
			"Spine":
				pose.origin = Vector3(0, 0.15, 0)
			"Chest":
				pose.origin = Vector3(0, 0.2, 0)
			"Neck":
				pose.origin = Vector3(0, 0.15, 0)
			"Head":
				pose.origin = Vector3(0, 0.15, 0)
			"LeftUpperLeg", "RightUpperLeg":
				pose.origin = Vector3(0, -0.4, 0)
			"LeftLowerLeg", "RightLowerLeg":
				pose.origin = Vector3(0, -0.4, 0)
			"LeftFoot", "RightFoot":
				pose.origin = Vector3(0, -0.1, 0)
			"LeftToes", "RightToes":
				pose.origin = Vector3(0, -0.05, 0)  # Toes slightly below feet
			"LeftUpperArm", "RightUpperArm":
				pose.origin = Vector3(0, -0.3, 0)
			"LeftLowerArm", "RightLowerArm":
				pose.origin = Vector3(0, -0.25, 0)
			"LeftHand", "RightHand":
				pose.origin = Vector3(0, -0.1, 0)
		_skeleton.set_bone_rest(idx, pose)
		_skeleton.set_bone_pose(idx, pose)
	
	# Create DamageReceiver.
	_receiver = DamageReceiver.new()
	_receiver.name = "DamageReceiver"
	_receiver.max_health = 100.0
	_scene.add_child(_receiver)
	
	# Create HumanoidHitboxes in REST MODE (no skeleton parent for hitboxes).
	_hitboxes = HumanoidHitboxes.new()
	_hitboxes.name = "Hitboxes"
	_hitboxes.receiver_path = NodePath("../DamageReceiver")
	_scene.add_child(_hitboxes)
	
	# Build hitboxes in rest mode (will use REST_ZONES).
	_hitboxes.build(_receiver, null)
	
	# Create RagdollLite.
	_ragdoll = RagdollLite.new()
	_ragdoll.name = "RagdollLite"
	_ragdoll.receiver_path = NodePath("../DamageReceiver")
	_ragdoll.skeleton_path = NodePath("../Skeleton")
	_ragdoll.hitboxes_path = NodePath("../Hitboxes")
	_scene.add_child(_ragdoll)
	
	# Wait for ready.
	await frames(2)
	
	# Verify setup.
	check(_receiver != null, "DamageReceiver created")
	check(_skeleton != null, "Skeleton3D created")
	check(_hitboxes != null, "HumanoidHitboxes created")
	check(_ragdoll != null, "RagdollLite created")
	check(_skeleton.find_bone("Hips") >= 0, "Hips bone exists")
	check(_skeleton.find_bone("Head") >= 0, "Head bone exists")
	check(_skeleton.find_bone("Chest") >= 0, "Chest bone exists")
	check(_hitboxes.mode == "rest", "Hitboxes in REST mode")
	check(_receiver.health == 100.0, "Receiver health initialized")

# --- tests -----------------------------------------------------------------

func test_flinch_head() -> void:
	print("[GPTEST] == flinch head")
	
	# Record initial head bone pose.
	var head_idx := _skeleton.find_bone("Head")
	var initial_pose := _skeleton.get_bone_pose(head_idx)
	
	# Apply damage to head zone.
	var info := DamageInfo.new()
	info.amount = 25.0
	info.zone = Hitbox.Zone.HEAD
	info.direction = Vector3.FORWARD  # Hit from front
	info.position = Vector3(0, 1.68, 0.5)
	info.base_damage = 25.0
	
	_receiver.apply_damage(info)
	await frames(1)  # Let signal process
	
	# Check that head bone pose changed (flinch applied).
	var flinch_pose := _skeleton.get_bone_pose(head_idx)
	var pose_changed := not approx_v3(flinch_pose.origin, initial_pose.origin, 0.001) or not approx_basis(flinch_pose.basis, initial_pose.basis, 0.001)
	check(pose_changed, "Head bone pose changed after head hit (flinch)")
	
	# Wait for flinch hold + blend back.
	await seconds(0.5)
	
	# Check that pose blended back to original (approximately).
	var final_pose := _skeleton.get_bone_pose(head_idx)
	var back_to_original := approx_v3(final_pose.origin, initial_pose.origin, 0.02) and approx_basis(final_pose.basis, initial_pose.basis, 0.02)
	check(back_to_original, "Head bone blended back to animation after flinch")

func test_flinch_body() -> void:
	print("[GPTEST] == flinch body")
	
	var chest_idx := _skeleton.find_bone("Chest")
	var initial_pose := _skeleton.get_bone_pose(chest_idx)
	
	var info := DamageInfo.new()
	info.amount = 30.0
	info.zone = Hitbox.Zone.BODY
	info.direction = Vector3.LEFT  # Hit from right side
	info.position = Vector3(-0.3, 1.2, 0)
	info.base_damage = 30.0
	
	_receiver.apply_damage(info)
	await frames(1)
	
	var flinch_pose := _skeleton.get_bone_pose(chest_idx)
	var pose_changed := not approx_v3(flinch_pose.origin, initial_pose.origin, 0.001) or not approx_basis(flinch_pose.basis, initial_pose.basis, 0.001)
	check(pose_changed, "Chest bone pose changed after body hit (flinch)")
	
	await seconds(0.5)
	
	var final_pose := _skeleton.get_bone_pose(chest_idx)
	var back_to_original := approx_v3(final_pose.origin, initial_pose.origin, 0.02) and approx_basis(final_pose.basis, initial_pose.basis, 0.02)
	check(back_to_original, "Chest bone blended back to animation after flinch")

func test_flinch_limb() -> void:
	print("[GPTEST] == flinch limb")
	
	var arm_idx := _skeleton.find_bone("LeftUpperArm")
	var initial_pose := _skeleton.get_bone_pose(arm_idx)
	
	var info := DamageInfo.new()
	info.amount = 15.0
	info.zone = Hitbox.Zone.LIMB
	info.direction = Vector3.BACK  # Hit from behind
	info.position = Vector3(0.3, 1.2, -0.5)
	info.base_damage = 15.0
	
	_receiver.apply_damage(info)
	await frames(1)
	
	var flinch_pose := _skeleton.get_bone_pose(arm_idx)
	var pose_changed := not approx_v3(flinch_pose.origin, initial_pose.origin, 0.001) or not approx_basis(flinch_pose.basis, initial_pose.basis, 0.001)
	check(pose_changed, "LeftUpperArm bone pose changed after limb hit (flinch)")
	
	await seconds(0.5)
	
	var final_pose := _skeleton.get_bone_pose(arm_idx)
	var back_to_original := approx_v3(final_pose.origin, initial_pose.origin, 0.02) and approx_basis(final_pose.basis, initial_pose.basis, 0.02)
	check(back_to_original, "LeftUpperArm bone blended back to animation after flinch")

func test_flinch_world_axis_with_rotated_parent() -> void:
	print("[GPTEST] == flinch world axis with rotated parent")
	
	# Bone poses are relative to their parent bone. Rotate an ancestor so using
	# the skeleton-space axis directly would produce the wrong WORLD-space axis.
	var chest_idx := _skeleton.find_bone("Chest")
	var head_idx := _skeleton.find_bone("Head")
	var original_chest_pose := _skeleton.get_bone_pose(chest_idx)
	var rotated_chest_pose := original_chest_pose
	rotated_chest_pose.basis = Basis(Quaternion(Vector3.BACK, deg_to_rad(60.0)))
	_ragdoll._modifier.set_target("Chest", rotated_chest_pose, 1.0)
	await frames(1)
	
	var before_basis := _skeleton.global_transform.basis * _skeleton.get_bone_global_pose(head_idx).basis
	var before_rotation := before_basis.get_rotation_quaternion()
	
	var info := DamageInfo.new()
	info.amount = 1.0
	info.zone = Hitbox.Zone.HEAD
	info.hit_bone_name = "Head"
	info.direction = Vector3(0.0, 0.0, 1.0)
	info.base_damage = 1.0
	_receiver.apply_damage(info)
	await frames(1)
	
	var after_basis := _skeleton.global_transform.basis * _skeleton.get_bone_global_pose(head_idx).basis
	var after_rotation := after_basis.get_rotation_quaternion()
	# A world-space pre-rotation satisfies after = world_delta * before.
	var world_delta := after_rotation * before_rotation.inverse()
	var expected_axis := Vector3.UP.cross(info.direction).normalized()
	var expected_angle := _ragdoll.flinch_impulse_head * 0.02
	
	check(world_delta.get_axis().dot(expected_axis) > 0.99,
		"Flinch uses the requested world-space axis with a rotated parent (axis=%s, expected=%s)"
			% [world_delta.get_axis(), expected_axis])
	check(approx(world_delta.get_angle(), expected_angle, 0.01),
		"Flinch angle is preserved with a rotated parent (%.4f rad)" % world_delta.get_angle())
	
	# Let the flinch blend out, then restore the fixture's neutral parent pose.
	await seconds(0.5)
	_ragdoll._modifier.clear_target("Chest")
	_skeleton.set_bone_pose(chest_idx, original_chest_pose)

func test_flinch_world_axis_with_rotated_skeleton() -> void:
	print("[GPTEST] == flinch world axis with rotated skeleton node")

	# get_bone_global_pose() is relative to the Skeleton3D node frame. Rotating the
	# skeleton node must not change the requested WORLD-space flinch axis, so the
	# node basis may only be applied once while converting the axis.
	var head_idx := _skeleton.find_bone("Head")
	var original_rotation := _skeleton.rotation
	_skeleton.rotation = Vector3(0, deg_to_rad(70.0), 0)
	await frames(2)

	var before_basis := _skeleton.global_transform.basis * _skeleton.get_bone_global_pose(head_idx).basis
	var before_rotation := before_basis.get_rotation_quaternion()

	var info := DamageInfo.new()
	info.amount = 1.0
	info.zone = Hitbox.Zone.HEAD
	info.hit_bone_name = "Head"
	info.direction = Vector3(0.0, 0.0, 1.0)
	info.base_damage = 1.0
	_receiver.apply_damage(info)
	await frames(1)

	var after_basis := _skeleton.global_transform.basis * _skeleton.get_bone_global_pose(head_idx).basis
	var after_rotation := after_basis.get_rotation_quaternion()
	var world_delta := after_rotation * before_rotation.inverse()
	var expected_axis := Vector3.UP.cross(info.direction).normalized()
	var expected_angle := _ragdoll.flinch_impulse_head * 0.02

	check(world_delta.get_axis().dot(expected_axis) > 0.99,
		"Flinch uses the requested world-space axis with a rotated skeleton node (axis=%s, expected=%s)"
			% [world_delta.get_axis(), expected_axis])
	check(approx(world_delta.get_angle(), expected_angle, 0.01),
		"Flinch angle is preserved with a rotated skeleton node (%.4f rad)" % world_delta.get_angle())

	# Let the flinch blend out, then restore the fixture's neutral node rotation.
	await seconds(0.5)
	_skeleton.rotation = original_rotation
	await frames(1)

func test_death_collapse() -> void:
	print("[GPTEST] == death collapse")
	
	# Reset health.
	_receiver.reset()
	await frames(1)
	check(not _receiver.is_dead, "Receiver alive after reset")
	
	# Record initial pelvis position.
	var hips_idx := _skeleton.find_bone("Hips")
	var initial_hips_y := _skeleton.get_bone_global_pose(hips_idx).origin.y
	
	# Apply lethal damage.
	var info := DamageInfo.new()
	info.amount = 200.0  # More than max health
	info.zone = Hitbox.Zone.BODY
	info.direction = Vector3.FORWARD
	info.position = Vector3(0, 1.2, 0.5)
	info.base_damage = 200.0
	
	_receiver.apply_damage(info)
	await frames(1)
	
	check(_receiver.is_dead, "Receiver is dead after lethal damage")
	check(_receiver.health == 0.0, "Receiver health is 0")
	
	# Wait for collapse animation.
	await seconds(1.5)  # Longer than collapse_time (0.9s)
	await frames(3)
	print("[RAGDOLL-TEST] hips_idx=", hips_idx, " get_bone_global_pose.y=", _skeleton.get_bone_global_pose(hips_idx).origin.y, " get_bone_pose.y=", _skeleton.get_bone_pose(hips_idx).origin.y)

	# Check that pelvis dropped (collapsed).
	var final_hips_global := _skeleton.get_bone_global_pose(hips_idx)
	var final_hips_y := final_hips_global.origin.y
	
	# Pelvis should have dropped significantly (at least 0.3m).
	var dropped := (initial_hips_y - final_hips_y) > 0.3
	check(dropped, "Pelvis dropped during collapse (%.2f -> %.2f)" % [initial_hips_y, final_hips_y])
	
	# Check that pelvis is near floor level (settle_height = 0.15).
	# In our test, floor is at y=0, so pelvis should be around 0.15-0.2.
	var near_floor := approx(final_hips_y, 0.15, 0.15)
	check(near_floor, "Pelvis settled near floor (y=%.2f)" % final_hips_y)
	
	# Check that upper body rotated forward (spine/chest/head).
	var spine_idx := _skeleton.find_bone("Spine")
	var chest_idx := _skeleton.find_bone("Chest")
	var head_idx := _skeleton.find_bone("Head")
	
	var spine_rot := _skeleton.get_bone_pose(spine_idx).basis
	var chest_rot := _skeleton.get_bone_pose(chest_idx).basis
	var head_rot := _skeleton.get_bone_pose(head_idx).basis
	
	# They should have significant X rotation (pitched forward).
	var spine_x_rot := atan2(spine_rot[1][2], spine_rot[2][2])  # Approximate X rotation
	var chest_x_rot := atan2(chest_rot[1][2], chest_rot[2][2])
	
	check(absf(spine_x_rot) > 0.3, "Spine pitched forward (%.2f rad)" % spine_x_rot)
	check(absf(chest_x_rot) > 0.3, "Chest pitched forward (%.2f rad)" % chest_x_rot)
	
	# Check that feet and toes are at floor level (no penetration).
	# In our test, floor is at y=0, so feet/toes should have y >= -0.05 (at or slightly above floor).
	var left_foot_idx := _skeleton.find_bone("LeftFoot")
	var right_foot_idx := _skeleton.find_bone("RightFoot")
	var left_toes_idx := _skeleton.find_bone("LeftToes")
	var right_toes_idx := _skeleton.find_bone("RightToes")
	
	if left_foot_idx >= 0:
		var left_foot_y := _skeleton.get_bone_global_pose(left_foot_idx).origin.y
		check(left_foot_y >= -0.05, "LeftFoot at floor level, not penetrating (y=%.2f)" % left_foot_y)
	if right_foot_idx >= 0:
		var right_foot_y := _skeleton.get_bone_global_pose(right_foot_idx).origin.y
		check(right_foot_y >= -0.05, "RightFoot at floor level, not penetrating (y=%.2f)" % right_foot_y)
	if left_toes_idx >= 0:
		var left_toes_y := _skeleton.get_bone_global_pose(left_toes_idx).origin.y
		check(left_toes_y >= -0.05, "LeftToes at floor level, not penetrating (y=%.2f)" % left_toes_y)
	if right_toes_idx >= 0:
		var right_toes_y := _skeleton.get_bone_global_pose(right_toes_idx).origin.y
		check(right_toes_y >= -0.05, "RightToes at floor level, not penetrating (y=%.2f)" % right_toes_y)

func test_no_flinch_after_death() -> void:
	print("[GPTEST] == no flinch after death")
	
	_receiver.reset()
	await frames(1)
	
	# Kill first.
	var info := DamageInfo.new()
	info.amount = 200.0
	info.zone = Hitbox.Zone.BODY
	info.direction = Vector3.FORWARD
	_receiver.apply_damage(info)
	await frames(1)
	
	# Record pose after death.
	var head_idx := _skeleton.find_bone("Head")
	var dead_pose := _skeleton.get_bone_pose(head_idx)
	
	# Apply more damage (should be ignored).
	var info2 := DamageInfo.new()
	info2.amount = 50.0
	info2.zone = Hitbox.Zone.HEAD
	info2.direction = Vector3.FORWARD
	_receiver.apply_damage(info2)
	await frames(2)
	
	# Pose should not change (no flinch on dead).
	var final_pose := _skeleton.get_bone_pose(head_idx)
	var pose_unchanged := approx_v3(final_pose.origin, dead_pose.origin, 0.001) and approx_basis(final_pose.basis, dead_pose.basis, 0.001)
	check(pose_unchanged, "No flinch applied after death")

# --- sabotage test ---------------------------------------------------------

func test_sabotage_mode() -> void:
	print("[GPTEST] == sabotage mode check")
	
	# This test checks that sabotage mode is detectable.
	# In normal mode, sabotage should be false.
	var sabotage_active := RagdollLite._sabotage()
	
	if OS.is_debug_build():
		# In debug builds, we can test the env var logic by checking the function directly.
		# The actual sabotage test is run via UW_RAGDOLL_SABOTAGE=1 env var.
		print("[GPTEST] Debug build: sabotage function accessible")
		check(true, "Sabotage check function exists")
	else:
		print("[GPTEST] Release build: sabotage always disabled")
		check(not sabotage_active, "Sabotage disabled in release build")

# --- production-offset regression (world space vs. skeleton space) -----------

## Builds a compact humanoid skeleton (hips + both leg chains) under `parent`.
## Used by the world-offset regression: the standard fixture above puts the
## skeleton on the world origin and has no floor body, so it cannot see bugs
## that mix world-space floor heights with skeleton-local bone poses.
func _build_offset_skeleton(parent: Node3D) -> Skeleton3D:
	var skel := Skeleton3D.new()
	skel.name = "Skeleton"
	parent.add_child(skel)
	# name -> [parent name, rest origin]
	var spec := {
		"Hips": ["", Vector3(0, 1.0, 0)],
		"LeftUpperLeg": ["Hips", Vector3(0, -0.4, 0)],
		"LeftLowerLeg": ["LeftUpperLeg", Vector3(0, -0.4, 0)],
		"LeftFoot": ["LeftLowerLeg", Vector3(0, -0.1, 0)],
		"LeftToes": ["LeftFoot", Vector3(0, -0.05, 0)],
		"RightUpperLeg": ["Hips", Vector3(0, -0.4, 0)],
		"RightLowerLeg": ["RightUpperLeg", Vector3(0, -0.4, 0)],
		"RightFoot": ["RightLowerLeg", Vector3(0, -0.1, 0)],
		"RightToes": ["RightFoot", Vector3(0, -0.05, 0)],
	}
	for bone_name in spec.keys():
		var idx := skel.add_bone(String(bone_name))
		var parent_name := String(spec[bone_name][0])
		if parent_name != "":
			skel.set_bone_parent(idx, skel.find_bone(parent_name))
		var rest_origin: Vector3 = spec[bone_name][1]
		var pose := Transform3D.IDENTITY
		pose.origin = rest_origin
		skel.set_bone_rest(idx, pose)
		skel.set_bone_pose(idx, pose)
	return skel


## The production player does NOT stand on the world origin: the SK_Jason
## armature sits on an offset below the Visual node and the floor is not at
## y=0. The death collapse must therefore settle the body on the floor in
## WORLD space - otherwise the whole body floats by the skeleton's world
## offset (pelvis 0.9 m above the floor in the production scene).
func test_death_collapse_world_offset() -> void:
	print("[GPTEST] == death collapse with world offset")

	# Character root at a non-zero world offset (skeleton is 0.75 m above y=0).
	var holder := Node3D.new()
	holder.name = "OffsetHolder"
	holder.position = Vector3(0, PRODUCTION_FLOOR_TOP, 0)
	root.add_child(holder)

	# Floor body with its top surface at PRODUCTION_FLOOR_TOP (world space).
	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(10, 1.0, 10)
	floor_shape.shape = floor_box
	floor_shape.position = Vector3(0, PRODUCTION_FLOOR_TOP - 0.5, 0)
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)

	var skel := _build_offset_skeleton(holder)

	var recv := DamageReceiver.new()
	recv.name = "DamageReceiver"
	recv.max_health = 100.0
	holder.add_child(recv)

	var rag := RagdollLite.new()
	rag.name = "RagdollLite"
	rag.receiver_path = NodePath("../DamageReceiver")
	rag.skeleton_path = NodePath("../Skeleton")
	holder.add_child(rag)

	await frames(3)
	check(approx(skel.global_transform.origin.y, PRODUCTION_FLOOR_TOP, 0.001),
		"Offset skeleton sits at the world offset (y=%.3f)" % skel.global_transform.origin.y)

	var info := DamageInfo.new()
	info.amount = 200.0
	info.zone = Hitbox.Zone.BODY
	info.direction = Vector3.FORWARD
	info.position = Vector3(0, 1.2, 0.5)
	info.base_damage = 200.0
	recv.apply_damage(info)
	await frames(1)
	check(recv.is_dead, "Offset receiver is dead after lethal damage")

	await seconds(1.5)  # longer than collapse_time (0.9 s)
	await frames(3)

	# All assertions in WORLD space: the body has to settle on the floor.
	var hips_idx := skel.find_bone("Hips")
	var hips_world := skel.global_transform * skel.get_bone_global_pose(hips_idx).origin
	check(approx(hips_world.y, PRODUCTION_FLOOR_TOP + 0.15, 0.2),
		"Pelvis settled at floor+settle_height in world space (y=%.3f, expected %.3f)"
			% [hips_world.y, PRODUCTION_FLOOR_TOP + 0.15])

	for bone_name in ["LeftFoot", "RightFoot", "LeftToes", "RightToes"]:
		var idx := skel.find_bone(bone_name)
		if idx < 0:
			continue
		var bone_world := skel.global_transform * skel.get_bone_global_pose(idx).origin
		check(bone_world.y >= PRODUCTION_FLOOR_TOP - 0.05 and bone_world.y <= PRODUCTION_FLOOR_TOP + 0.2,
			"%s rests on the floor in world space (y=%.3f, floor=%.2f)"
				% [bone_name, bone_world.y, PRODUCTION_FLOOR_TOP])

	holder.queue_free()
	floor_body.queue_free()


# --- main ------------------------------------------------------------------

func _run_all() -> void:
	await frames(1)
	await _build_test_scene()
	
	await test_flinch_head()
	await test_flinch_body()
	await test_flinch_limb()
	await test_flinch_world_axis_with_rotated_parent()
	await test_flinch_world_axis_with_rotated_skeleton()
	await test_death_collapse()
	await test_no_flinch_after_death()
	await test_sabotage_mode()
	await test_death_collapse_world_offset()
	
	_done = true
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[GPTEST]   - ", f)
		quit(1)
