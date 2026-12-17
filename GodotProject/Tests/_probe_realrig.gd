extends SceneTree

const PLAYER := "res://Scenes/Player/Player.tscn"
const FLOOR_TOP := 0.75

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _run() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var fcs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 20)
	fcs.shape = box
	floor_body.add_child(fcs)
	floor_body.position.y = FLOOR_TOP - 0.5
	root.add_child(floor_body)

	var player := (load(PLAYER) as PackedScene).instantiate() as PlayerController
	player.position = Vector3(0, FLOOR_TOP + 0.02, 0)
	root.add_child(player)
	await frames(30)

	var sk := player.visual.find_skeleton()
	var rag := player.get_node("RagdollLite") as RagdollLite
	print("MODE hitboxes=", player.hitboxes.mode, " ragdoll_bone_mode=", rag._bone_mode)
	print("SKELETON path_ok=", sk != null, " global=", sk.global_transform, " bones=", sk.get_bone_count())
	for z in player.hitboxes.zones:
		print("ZONE ", z[0], " zone=", z[1], " bone=", z[2])
	print("BONE_OF arm_l=", player.hitboxes.bone_of("Hitbox_Arm_L"), " head=", player.hitboxes.bone_of("Hitbox_Head"))

	# Idle motion of the arm bone (is the animation actually moving it?)
	var idx := sk.find_bone("LeftUpperArm")
	var p0 := sk.get_bone_global_pose(idx)
	await frames(30)
	var p1 := sk.get_bone_global_pose(idx)
	var q0 := p0.basis.get_rotation_quaternion()
	var q1 := p1.basis.get_rotation_quaternion()
	print("IDLE orig_delta=", (p1.origin - p0.origin).length(), " quat_delta=", q0.angle_to(q1))

	# Flinch on the exact bone.
	var before := sk.get_bone_global_pose(idx)
	var before_q := before.basis.get_rotation_quaternion()
	var right_idx := sk.find_bone("RightUpperArm")
	var right_before := sk.get_bone_global_pose(right_idx)
	var info := DamageInfo.new()
	info.amount = 10.0
	info.zone = Hitbox.Zone.LIMB
	info.hit_bone_name = "LeftUpperArm"
	info.direction = Vector3(0, 0, 1)
	player.health.apply_damage(info)
	await frames(1)
	var after := sk.get_bone_global_pose(idx)
	var after_q := after.basis.get_rotation_quaternion()
	var delta := after_q * before_q.inverse()
	print("FLINCH angle_deg=", rad_to_deg(delta.get_angle()), " axis=", delta.get_axis())
	var right_after := sk.get_bone_global_pose(right_idx)
	print("OTHER_BONE right_arm_delta=", (right_after.origin - right_before.origin).length(),
		" quat_delta=", right_before.basis.get_rotation_quaternion().angle_to(right_after.basis.get_rotation_quaternion()))
	print("TARGETS_AFTER_HIT ", rag._modifier.targets.keys())

	# Wait for hold (0.15) + blend (0.25) + margin.
	await frames(40)
	var after_blend := sk.get_bone_global_pose(idx)
	var after_blend_q := after_blend.basis.get_rotation_quaternion()
	print("AFTER_BLEND delta_to_hit_time=", after_blend_q.angle_to(before_q), " orig_delta=", (after_blend.origin - before.origin).length())
	print("TARGETS_AFTER_BLEND ", rag._modifier.targets.keys())
	print("WEIGHTS ", rag._modifier.targets)

	# What does the pure animation look like?
	rag._modifier.clear_all()
	await frames(2)
	var pure := sk.get_bone_global_pose(idx)
	var pure_q := pure.basis.get_rotation_quaternion()
	print("PURE_ANIM delta_to_hit_time=", pure_q.angle_to(before_q), " orig_delta=", (pure.origin - before.origin).length())
	await frames(20)
	var pure2 := sk.get_bone_global_pose(idx)
	print("PURE_ANIM_MOTION quat_delta=", pure.basis.get_rotation_quaternion().angle_to(pure2.basis.get_rotation_quaternion()),
		" orig_delta=", (pure2.origin - pure.origin).length())

	quit(0)
