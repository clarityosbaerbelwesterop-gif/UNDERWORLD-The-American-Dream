extends SceneTree

const PLAYER := "res://Scenes/Player/Player.tscn"

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _run() -> void:
	var floor_body := StaticBody3D.new()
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
	print("SKELETON global=", sk.global_transform, " bone_count=", sk.get_bone_count())
	var wc := player.get_node("WeaponController") as PlayerWeaponController
	print("WEAPON=", wc.weapon, " data=", wc.weapon.data if wc.weapon else null)
	print("HITBOXES mode=", player.hitboxes.mode, " leftbone=", player.hitboxes.bone_of("Hitbox_Arm_L"), " rightbone=", player.hitboxes.bone_of("Hitbox_Arm_R"))
	for i in sk.get_bone_count():
		var parent := sk.get_bone_parent(i)
		var rest := sk.get_bone_rest(i)
		var pose := sk.get_bone_pose(i)
		var global_pose := sk.get_bone_global_pose(i)
		print("BONE ", i, " ", sk.get_bone_name(i), " parent=", parent, " parent_name=", sk.get_bone_name(parent) if parent >= 0 else "-", " rest_o=", rest.origin, " pose_o=", pose.origin, " global_o=", global_pose.origin, " rest_y=", rest.basis.y, " pose_y=", pose.basis.y)
	quit(0)
