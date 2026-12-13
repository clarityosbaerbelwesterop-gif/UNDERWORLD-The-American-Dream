extends SceneTree

const PLAYER := "res://Scenes/Player/Player.tscn"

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
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	var player := (load(PLAYER) as PackedScene).instantiate() as PlayerController
	player.position = Vector3(0, 0.05, 0)
	root.add_child(player)
	await frames(15)
	var sk := player.visual.find_skeleton()
	print("PLAYER y=", player.global_position.y, " floor=", player.is_on_floor())
	print("TREE active=", player.visual.animation_tree.active, " modifiers=", sk.get_children().filter(func(n): return n is SkeletonModifier3D).map(func(n): return n.name))
	print("HB mode=", player.hitboxes.mode, " count=", player.hitboxes.hitboxes.size())
	print("BONES=", sk.get_bone_count())
	for i in sk.get_bone_count():
		print("BONE ", i, " ", sk.get_bone_name(i), " parent=", sk.get_bone_parent(i), " rest=", sk.get_bone_rest(i), " pose=", sk.get_bone_pose(i), " global=", sk.get_bone_global_pose(i))
	for h in player.hitboxes.hitboxes:
		var ba := h.get_parent() as BoneAttachment3D
		print("HB ", h.name, " zone=", h.zone, " bone=", ba.bone_name, " ba=", ba.global_transform, " shape=", (h.get_node("Shape") as CollisionShape3D).global_transform)
	var left := _zone(player.hitboxes, "Hitbox_Arm_L")
	var left_ba := left.get_parent() as BoneAttachment3D
	var right := _zone(player.hitboxes, "Hitbox_Arm_R")
	var right_ba := right.get_parent() as BoneAttachment3D
	var before := left_ba.global_transform.basis
	var before_right := right_ba.global_transform.basis
	var info := DamageInfo.new()
	info.amount = 1.0
	info.zone = Hitbox.Zone.LIMB
	info.hit_bone_name = "LeftUpperArm"
	info.direction = Vector3(0, 0, 1)
	(player.health as DamageReceiver).apply_damage(info)
	await frames(1)
	print("AFTER1 left=", left_ba.global_transform.basis, " delta=", rad_to_deg(before.get_rotation_quaternion().angle_to(left_ba.global_transform.basis.get_rotation_quaternion())), " rightdelta=", rad_to_deg(before_right.get_rotation_quaternion().angle_to(right_ba.global_transform.basis.get_rotation_quaternion())))
	await frames(5)
	print("AFTER6 left=", left_ba.global_transform.basis, " delta=", rad_to_deg(before.get_rotation_quaternion().angle_to(left_ba.global_transform.basis.get_rotation_quaternion())), " rightdelta=", rad_to_deg(before_right.get_rotation_quaternion().angle_to(right_ba.global_transform.basis.get_rotation_quaternion())))
	await frames(30)
	print("AFTER36 left=", left_ba.global_transform.basis, " delta=", rad_to_deg(before.get_rotation_quaternion().angle_to(left_ba.global_transform.basis.get_rotation_quaternion())), " rightdelta=", rad_to_deg(before_right.get_rotation_quaternion().angle_to(right_ba.global_transform.basis.get_rotation_quaternion())))
	var lethal := DamageInfo.new()
	lethal.amount = 999.0
	lethal.zone = Hitbox.Zone.BODY
	lethal.hit_bone_name = "Chest"
	lethal.direction = Vector3(0, 0, 1)
	(player.health as DamageReceiver).apply_damage(lethal)
	await frames(120)
	for b in ["Hips", "Spine", "Chest", "Head", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"]:
		var idx := sk.find_bone(b)
		print("COLL ", b, " idx=", idx, " local=", sk.get_bone_pose(idx), " global=", sk.get_bone_global_pose(idx))
	for h in player.hitboxes.hitboxes:
		var ba := h.get_parent() as BoneAttachment3D
		print("COLLHB ", h.name, " bone=", ba.bone_name, " global=", ba.global_transform)
	print("RAG dead=", player.get_node("RagdollLite")._is_dead)
	player.health.reset()
	await frames(5)
	print("AFTERRESET dead=", player.get_node("RagdollLite")._is_dead, " hips=", sk.get_bone_global_pose(sk.find_bone("Hips")))
	quit(0)

func _zone(hb: HumanoidHitboxes, zone_name: String) -> Hitbox:
	for h in hb.hitboxes:
		if String(h.name) == zone_name:
			return h
	return null
