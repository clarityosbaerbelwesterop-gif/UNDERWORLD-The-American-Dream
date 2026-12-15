# TEMP probe (not a lane test): verifies the death collapse in the REAL Player scene
# with the real SK_Jason skeleton, which sits at a non-zero world offset.
extends SceneTree

const HZ := 60.0
const FLOOR_TOP := 0.75

var failures: Array[String] = []
var _done := false

func check(cond: bool, msg: String) -> void:
	if cond:
		print("[PROBE][PASS] ", msg)
	else:
		print("[PROBE][FAIL] ", msg)
		failures.append(msg)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func seconds(s: float) -> void:
	for i in int(s * HZ):
		await physics_frame

func _initialize() -> void:
	_run()

func _run() -> void:
	await frames(1)

	# Floor: box from y=0..FLOOR_TOP (top surface at FLOOR_TOP), world layer 1.
	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, FLOOR_TOP, 20)
	floor_shape.shape = box
	floor_shape.position = Vector3(0, FLOOR_TOP * 0.5, 0)
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)

	# Real player scene.
	var player_scene: PackedScene = load("res://Scenes/Player/Player.tscn")
	var player: Node3D = player_scene.instantiate()
	player.position = Vector3(0, FLOOR_TOP, 0)   # feet on the floor
	root.add_child(player)
	await frames(5)

	var sk := player.get_node_or_null("Visual/Model/SK_Jason/Armature/Skeleton3D") as Skeleton3D
	print("[PROBE] skeleton found: ", sk != null)
	if sk == null:
		print("[PROBE] RESULT: FAIL (no skeleton)")
		quit(1)
		return

	var recv := player.get_node_or_null("Health") as DamageReceiver
	print("[PROBE] receiver found: ", recv != null)

	print("[PROBE] player.global_position=", player.global_position)
	print("[PROBE] skeleton.global_transform=", sk.global_transform)
	print("[PROBE] skeleton.global_transform.origin=", sk.global_transform.origin)

	var hips_idx := sk.find_bone("Hips")
	var head_idx := sk.find_bone("Head")
	print("[PROBE] hips_idx=", hips_idx, " head_idx=", head_idx)
	print("[PROBE] hips rest=", sk.get_bone_rest(hips_idx))
	print("[PROBE] hips pose=", sk.get_bone_pose(hips_idx))
	print("[PROBE] hips global_pose=", sk.get_bone_global_pose(hips_idx))
	print("[PROBE] hips global_pose.origin=", sk.get_bone_global_pose(hips_idx).origin)
	if sk.has_method("get_bone_final_global_pose"):
		print("[PROBE] hips final_global_pose.origin=", sk.get_bone_final_global_pose(hips_idx).origin)

	# Measure bone positions in WORLD space for the feet.
	var foot_idx := sk.find_bone("LeftFoot")
	var toes_idx := sk.find_bone("LeftToes")
	if foot_idx >= 0:
		print("[PROBE] LEFTFOOT world(before)=", sk.global_transform * sk.get_bone_global_pose(foot_idx).origin)
	if toes_idx >= 0:
		print("[PROBE] LEFTTOES world(before)=", sk.global_transform * sk.get_bone_global_pose(toes_idx).origin)

	# Lethal damage -> collapse.
	var info := DamageInfo.new()
	info.amount = 500.0
	info.zone = Hitbox.Zone.BODY
	info.direction = Vector3.FORWARD
	info.position = Vector3(0, 1.2, 0.5)
	info.base_damage = 500.0
	recv.apply_damage(info)
	await frames(2)
	print("[PROBE] is_dead=", recv.is_dead)

	await seconds(1.6)
	await frames(3)

	var hips_world := sk.global_transform * sk.get_bone_global_pose(hips_idx).origin
	print("[PROBE] hips world(after)=", hips_world)
	print("[PROBE] hips pose(after)=", sk.get_bone_pose(hips_idx))
	if foot_idx >= 0:
		var fw := sk.global_transform * sk.get_bone_global_pose(foot_idx).origin
		print("[PROBE] LEFTFOOT world(after)=", fw)
		check(fw.y >= FLOOR_TOP - 0.35, "LeftFoot not below floor after collapse (y=%.3f, floor=%.2f)" % [fw.y, FLOOR_TOP])
		check(fw.y <= FLOOR_TOP + 0.6, "LeftFoot settled near floor after collapse (y=%.3f, floor=%.2f)" % [fw.y, FLOOR_TOP])
	if toes_idx >= 0:
		var tw := sk.global_transform * sk.get_bone_global_pose(toes_idx).origin
		print("[PROBE] LEFTTOES world(after)=", tw)
		check(tw.y >= FLOOR_TOP - 0.35, "LeftToes not below floor after collapse (y=%.3f, floor=%.2f)" % [tw.y, FLOOR_TOP])
	check(hips_world.y <= FLOOR_TOP + 0.6, "Pelvis settled near floor after collapse (y=%.3f, floor=%.2f)" % [hips_world.y, FLOOR_TOP])
	check(hips_world.y >= FLOOR_TOP - 0.05, "Pelvis not below floor after collapse (y=%.3f, floor=%.2f)" % [hips_world.y, FLOOR_TOP])

	if failures.is_empty():
		print("[PROBE] RESULT: PASS")
		quit(0)
	else:
		print("[PROBE] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[PROBE]   - ", f)
		quit(1)
