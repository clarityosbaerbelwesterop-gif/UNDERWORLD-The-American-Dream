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
	var idx := sk.find_bone("LeftUpperArm")

	# Local (bone-relative) motion of the pure animation.
	var l0 := sk.get_bone_pose(idx)
	await frames(20)
	var l1 := sk.get_bone_pose(idx)
	print("PURE_LOCAL_MOTION quat=", l0.basis.get_rotation_quaternion().angle_to(l1.basis.get_rotation_quaternion()),
		" origin=", (l1.origin - l0.origin).length())

	var hit_local := sk.get_bone_pose(idx)
	var info := DamageInfo.new()
	info.amount = 10.0
	info.zone = Hitbox.Zone.LIMB
	info.hit_bone_name = "LeftUpperArm"
	info.direction = Vector3(0, 0, 1)
	player.health.apply_damage(info)
	await frames(1)

	await frames(40)
	var after_local := sk.get_bone_pose(idx)
	print("LOCAL_AFTER_BLEND quat_to_hit=", after_local.basis.get_rotation_quaternion().angle_to(hit_local.basis.get_rotation_quaternion()),
		" origin_to_hit=", (after_local.origin - hit_local.origin).length())
	print("FROZEN_ORIGINALS ", rag._flinch_originals.keys())

	rag._modifier.clear_all()
	await frames(2)
	var pure_local := sk.get_bone_pose(idx)
	print("LOCAL_PURE quat_to_hit=", pure_local.basis.get_rotation_quaternion().angle_to(hit_local.basis.get_rotation_quaternion()),
		" origin_to_hit=", (pure_local.origin - hit_local.origin).length())
	await frames(20)
	var pure_local2 := sk.get_bone_pose(idx)
	print("LOCAL_PURE_MOTION quat=", pure_local.basis.get_rotation_quaternion().angle_to(pure_local2.basis.get_rotation_quaternion()),
		" origin=", (pure_local2.origin - pure_local.origin).length())

	quit(0)
