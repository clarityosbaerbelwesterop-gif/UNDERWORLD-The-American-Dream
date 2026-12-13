# Debug the exact test_ragdoll.gd logic.
extends SceneTree

const HZ := 60.0

var _frames := 0

func _initialize() -> void:
	_run_probe()

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames > 60 * 60:
		print("[PROBE] Watchdog timeout")
		quit(1)
	return false

func frames(n: int) -> void:
	for i in range(n):
		await physics_frame

func seconds(s: float) -> void:
	await frames(int(round(s * HZ)))

func approx(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol

func approx_v3(a: Vector3, b: Vector3, tol: float) -> bool:
	return (a - b).length() <= tol

func approx_basis(a: Basis, b: Basis, tol: float) -> bool:
	for i in 3:
		if not approx_v3(a[i], b[i], tol):
			return false
	return true

func _run_probe() -> void:
	await frames(2)
	
	# Build the exact test fixture from test_ragdoll.gd
	var scene = Node3D.new()
	scene.name = "RagdollTestRoot"
	root.add_child(scene)
	
	var skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton"
	scene.add_child(skeleton)
	
	var bone_names := [
		"Hips", "Spine", "Chest", "Neck", "Head",
		"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
		"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes",
		"LeftUpperArm", "LeftLowerArm", "LeftHand",
		"RightUpperArm", "RightLowerArm", "RightHand"
	]
	
	for i in range(bone_names.size()):
		var name: String = bone_names[i]
		var idx := skeleton.add_bone(name)
		var parent_idx := -1
		if i == 0:
			parent_idx = -1
		elif name == "Spine":
			parent_idx = skeleton.find_bone("Hips")
		elif name == "Chest":
			parent_idx = skeleton.find_bone("Spine")
		elif name == "Neck":
			parent_idx = skeleton.find_bone("Chest")
		elif name == "Head":
			parent_idx = skeleton.find_bone("Neck")
		elif name in ["LeftUpperLeg", "RightUpperLeg"]:
			parent_idx = skeleton.find_bone("Hips")
		elif name == "LeftLowerLeg":
			parent_idx = skeleton.find_bone("LeftUpperLeg")
		elif name == "LeftFoot":
			parent_idx = skeleton.find_bone("LeftLowerLeg")
		elif name == "LeftToes":
			parent_idx = skeleton.find_bone("LeftFoot")
		elif name == "RightLowerLeg":
			parent_idx = skeleton.find_bone("RightUpperLeg")
		elif name == "RightFoot":
			parent_idx = skeleton.find_bone("RightLowerLeg")
		elif name == "RightToes":
			parent_idx = skeleton.find_bone("RightFoot")
		elif name in ["LeftUpperArm", "RightUpperArm"]:
			parent_idx = skeleton.find_bone("Chest")
		elif name == "LeftLowerArm":
			parent_idx = skeleton.find_bone("LeftUpperArm")
		elif name == "LeftHand":
			parent_idx = skeleton.find_bone("LeftLowerArm")
		elif name == "RightLowerArm":
			parent_idx = skeleton.find_bone("RightUpperArm")
		elif name == "RightHand":
			parent_idx = skeleton.find_bone("RightLowerArm")
		
		if parent_idx >= 0:
			skeleton.set_bone_parent(idx, parent_idx)
		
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
				pose.origin = Vector3(0, -0.05, 0)
			"LeftUpperArm", "RightUpperArm":
				pose.origin = Vector3(0, -0.3, 0)
			"LeftLowerArm", "RightLowerArm":
				pose.origin = Vector3(0, -0.25, 0)
			"LeftHand", "RightHand":
				pose.origin = Vector3(0, -0.1, 0)
		skeleton.set_bone_rest(idx, pose)
		skeleton.set_bone_pose(idx, pose)
	
	var receiver = DamageReceiver.new()
	receiver.name = "DamageReceiver"
	receiver.max_health = 100.0
	scene.add_child(receiver)
	
	var hitboxes = HumanoidHitboxes.new()
	hitboxes.name = "Hitboxes"
	hitboxes.receiver_path = NodePath("../DamageReceiver")
	scene.add_child(hitboxes)
	
	hitboxes.build(receiver, null)
	
	var ragdoll = RagdollLite.new()
	ragdoll.name = "RagdollLite"
	ragdoll.receiver_path = NodePath("../DamageReceiver")
	ragdoll.skeleton_path = NodePath("../Skeleton")
	ragdoll.hitboxes_path = NodePath("../Hitboxes")
	scene.add_child(ragdoll)
	
	await frames(2)
	
	# Now run the EXACT test_flinch_head logic
	print("[PROBE] == flinch head (exact test logic) ==")
	
	var head_idx := skeleton.find_bone("Head")
	var initial_pose := skeleton.get_bone_pose(head_idx)
	print("[PROBE] initial_pose.origin: %s" % initial_pose.origin)
	print("[PROBE] initial_pose.basis: %s" % initial_pose.basis)
	print("[PROBE] initial_pose.basis[0]: %s" % initial_pose.basis[0])
	print("[PROBE] initial_pose.basis[1]: %s" % initial_pose.basis[1])
	print("[PROBE] initial_pose.basis[2]: %s" % initial_pose.basis[2])
	
	var info := DamageInfo.new()
	info.amount = 25.0
	info.zone = Hitbox.Zone.HEAD
	info.direction = Vector3.FORWARD
	info.position = Vector3(0, 1.68, 0.5)
	info.base_damage = 25.0
	
	receiver.apply_damage(info)
	await frames(1)
	
	var flinch_pose := skeleton.get_bone_pose(head_idx)
	print("[PROBE] flinch_pose.origin: %s" % flinch_pose.origin)
	print("[PROBE] flinch_pose.basis: %s" % flinch_pose.basis)
	print("[PROBE] flinch_pose.basis[0]: %s" % flinch_pose.basis[0])
	print("[PROBE] flinch_pose.basis[1]: %s" % flinch_pose.basis[1])
	print("[PROBE] flinch_pose.basis[2]: %s" % flinch_pose.basis[2])
	
	var origin_diff := approx_v3(flinch_pose.origin, initial_pose.origin, 0.001)
	var basis_diff := approx_basis(flinch_pose.basis, initial_pose.basis, 0.001)
	print("[PROBE] approx_v3(origin): %s" % origin_diff)
	print("[PROBE] approx_basis: %s" % basis_diff)
	
	var pose_changed := not origin_diff or not basis_diff
	print("[PROBE] pose_changed: %s" % pose_changed)
	
	if pose_changed:
		print("[PROBE] PASS: Head bone pose changed after head hit (flinch)")
	else:
		print("[PROBE] FAIL: Head bone pose changed after head hit (flinch)")
	
	scene.queue_free()
	await frames(2)
	quit(0)