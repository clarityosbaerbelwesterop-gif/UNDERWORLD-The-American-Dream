# Debug probe for ragdoll test fixture.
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
	
	print("[PROBE] Skeleton: %s" % skeleton.name)
	print("[PROBE] Skeleton global_transform: %s" % skeleton.global_transform)
	print("[PROBE] Hips bone idx: %d" % skeleton.find_bone("Hips"))
	print("[PROBE] Hips rest: %s" % skeleton.get_bone_rest(skeleton.find_bone("Hips")))
	print("[PROBE] Hips pose: %s" % skeleton.get_bone_pose(skeleton.find_bone("Hips")))
	print("[PROBE] Hips global: %s" % skeleton.get_bone_global_pose(skeleton.find_bone("Hips")))
	print("[PROBE] Ragdoll _skeleton: %s" % ragdoll._skeleton)
	print("[PROBE] Ragdoll _modifier: %s" % ragdoll._modifier)
	if ragdoll._modifier != null:
		print("[PROBE] Modifier parent: %s" % ragdoll._modifier.get_parent())
		print("[PROBE] Modifier skeleton: %s" % ragdoll._modifier.get_skeleton())
	
	# Test flinch
	print("[PROBE] === TEST FLINCH HEAD ===")
	var head_idx = skeleton.find_bone("Head")
	var initial_pose = skeleton.get_bone_pose(head_idx)
	print("[PROBE] Initial head pose: %s" % initial_pose)
	
	var info = DamageInfo.new()
	info.amount = 25.0
	info.zone = Hitbox.Zone.HEAD
	info.direction = Vector3.FORWARD
	info.position = Vector3(0, 1.68, 0.5)
	info.base_damage = 25.0
	
	receiver.apply_damage(info)
	await frames(1)
	
	var flinch_pose = skeleton.get_bone_pose(head_idx)
	print("[PROBE] After damage signal + 1 frame:")
	print("[PROBE]  head pose: %s" % flinch_pose)
	print("[PROBE]  modifier targets: %s" % ragdoll._modifier.targets if ragdoll._modifier else "none")
	
	# Call _process manually to see if it applies
	ragdoll._process(1.0/60.0)
	var after_process = skeleton.get_bone_pose(head_idx)
	print("[PROBE]  after _process: %s" % after_process)
	
	ragdoll._physics_process(1.0/60.0)
	var after_physics = skeleton.get_bone_pose(head_idx)
	print("[PROBE]  after _physics_process: %s" % after_physics)
	
	# Test collapse
	print("[PROBE] === TEST COLLAPSE ===")
	receiver.reset()
	await frames(1)
	
	var hips_idx = skeleton.find_bone("Hips")
	var initial_hips_global = skeleton.get_bone_global_pose(hips_idx)
	print("[PROBE] Initial hips global: %s" % initial_hips_global)
	
	var info2 = DamageInfo.new()
	info2.amount = 200.0
	info2.zone = Hitbox.Zone.BODY
	info2.direction = Vector3.FORWARD
	info2.position = Vector3(0, 1.2, 0.5)
	info2.base_damage = 200.0
	
	receiver.apply_damage(info2)
	await frames(1)
	
	print("[PROBE] After damage signal + 1 frame:")
	print("[PROBE]  _is_dead: %s" % ragdoll._is_dead)
	print("[PROBE]  _death_tween valid: %s" % (ragdoll._death_tween != null and ragdoll._death_tween.is_valid()))
	print("[PROBE]  modifier targets: %d" % ragdoll._modifier.targets.size() if ragdoll._modifier else 0)
	for bn in ragdoll._modifier.targets.keys():
		var e = ragdoll._modifier.targets[bn]
		print("    %s: weight=%.3f" % [bn, e["weight"]])
	
	# Wait for collapse
	await seconds(1.5)
	await frames(3)
	
	var final_hips_global = skeleton.get_bone_global_pose(hips_idx)
	print("[PROBE] Final hips global: %s" % final_hips_global)
	print("[PROBE] Final hips local: %s" % skeleton.get_bone_pose(hips_idx))
	
	scene.queue_free()
	await frames(2)
	quit(0)