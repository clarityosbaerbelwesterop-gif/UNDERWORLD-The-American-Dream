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
	player.position = Vector3(0, FLOOR_TOP + 0.05, 0)
	root.add_child(player)
	await frames(15)
	var sk := player.visual.find_skeleton()
	var names := ["Hips", "Spine", "Chest", "Head", "LeftUpperArm", "RightUpperArm", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"]
	var attachments := {}
	for bone_name in names:
		var ba := BoneAttachment3D.new()
		ba.name = "Probe_" + bone_name
		ba.bone_name = bone_name
		sk.add_child(ba)
		attachments[bone_name] = ba
	await frames(2)
	print_effects("BEFORE", attachments, sk)
	var lethal := DamageInfo.new()
	lethal.amount = 999.0
	lethal.zone = Hitbox.Zone.BODY
	lethal.hit_bone_name = "Chest"
	lethal.direction = Vector3(0, 0, 1)
	(player.health as DamageReceiver).apply_damage(lethal)
	await frames(15)
	print_effects("COLL15", attachments, sk)
	await frames(45)
	print_effects("COLL60", attachments, sk)
	await frames(60)
	print_effects("COLL120", attachments, sk)
	var rag := player.get_node("RagdollLite") as RagdollLite
	print("TARGETS")
	for bone_name in rag._modifier.targets.keys():
		var entry: Dictionary = rag._modifier.targets[bone_name]
		print(bone_name, " w=", entry["weight"], " target=", entry["pose"])
	player.health.reset()
	player.revive()
	await frames(5)
	print_effects("RESET", attachments, sk)
	print("dead=", rag._is_dead)
	quit(0)

func print_effects(label: String, attachments: Dictionary, sk: Skeleton3D) -> void:
	print("EFFECT ", label)
	for bone_name in attachments.keys():
		var ba: BoneAttachment3D = attachments[bone_name]
		var idx := sk.find_bone(bone_name)
		print("E ", label, " ", bone_name, " attach=", ba.global_transform.origin, " animglobal=", sk.get_bone_global_pose(idx).origin)
