extends SceneTree

const PLAYER := "res://Scenes/Player/Player.tscn"

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _run() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var fcs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 20)
	fcs.shape = box
	floor_body.add_child(fcs)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	for direction in [Vector3(0,0,1), Vector3(0,0,-1), Vector3(1,0,0), Vector3(-1,0,0)]:
		var player := (load(PLAYER) as PackedScene).instantiate() as PlayerController
		player.position = Vector3(0, 0.05, 0)
		root.add_child(player)
		await frames(15)
		var sk := player.visual.find_skeleton()
		var ba := BoneAttachment3D.new()
		ba.bone_name = "LeftUpperArm"
		sk.add_child(ba)
		await frames(2)
		var before := ba.global_transform.basis.get_rotation_quaternion()
		var info := DamageInfo.new()
		info.amount = 1.0
		info.zone = Hitbox.Zone.LIMB
		info.hit_bone_name = "LeftUpperArm"
		info.direction = direction
		player.health.apply_damage(info)
		await frames(1)
		var after := ba.global_transform.basis.get_rotation_quaternion()
		var delta := before.inverse() * after
		print("DIR ", direction, " angle=", rad_to_deg(delta.get_angle()), " axis=", delta.get_axis(), " dotX=", delta.get_axis().dot(Vector3.RIGHT), " dotZ=", delta.get_axis().dot(Vector3.BACK))
		player.queue_free()
		await frames(2)
	quit(0)
