# Probe testing RagdollLite on real SK_Jason with AnimationTree (production setup).
extends SceneTree

const HZ := 60.0
const SK_JASON_GLB := "res://Assets/Characters/SK_Jason/SK_Jason.glb"
const PLAYER_SCENE := "res://Scenes/Player/Player.tscn"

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
	for i in n:
		await physics_frame

func seconds(s: float) -> void:
	await frames(int(round(s * HZ)))

func _box(name: String, size: Vector3, center: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = name
	b.collision_layer = 1
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = size
	cs.position = center
	b.add_child(cs)
	root.add_child(b)
	return b

func _run_probe() -> void:
	await frames(2)
	_box("Floor", Vector3(40, 1, 40), Vector3(0, -0.5, 0))
	await frames(2)

	var p := (load(PLAYER_SCENE) as PackedScene).instantiate() as PlayerController
	root.add_child(p)

	await frames(5)

	var visual = p.visual
	var sk = null
	if visual != null:
		sk = visual.find_skeleton()
		if sk != null:
			print("[PROBE] Found skeleton: %s with %d bones" % [sk.name, sk.get_bone_count()])
			for i in range(sk.get_bone_count()):
				print("  Bone %d: %s" % [i, sk.get_bone_name(i)])
		else:
			print("[PROBE] No skeleton found on visual")
	else:
		print("[PROBE] No visual on player")

	# Check for AnimationTree
	var at = null
	for c in p.find_children("*", "AnimationTree", true, false):
		at = c
		break
	if at != null:
		print("[PROBE] AnimationTree found: %s, active=%s" % [at.name, at.active])
	else:
		print("[PROBE] No AnimationTree found")

	# Check for RagdollLite
	var ragdoll = p.get_node_or_null("RagdollLite") as RagdollLite
	if ragdoll == null:
		print("[PROBE] No RagdollLite on player - NOT INTEGRATED")
		ragdoll = RagdollLite.new()
		ragdoll.name = "RagdollLite"
		ragdoll.receiver_path = NodePath("../Health")
		ragdoll.skeleton_path = NodePath("../Visual/Skeleton3D")
		ragdoll.hitboxes_path = NodePath("../Visual/Hitboxes")
		p.add_child(ragdoll)

		await frames(2)
		print("[PROBE] Added RagdollLite manually")
	else:
		print("[PROBE] RagdollLite found on player")

	if sk == null:
		sk = ragdoll._skeleton
	if sk == null:
		print("[PROBE] Cannot find skeleton for ragdoll")
		quit(1)

	print("[PROBE] Using skeleton: %s" % sk.name)

	# Test 1: Flinch on head with AnimationTree active
	print("[PROBE] === TEST 1: Flinch head with AnimationTree ===")
	var head_idx = sk.find_bone("Head")
	if head_idx >= 0:
		var initial_pose = sk.get_bone_pose(head_idx)
		print("[PROBE] Initial head pose: origin=%s" % [initial_pose.origin])

		var info = DamageInfo.new()
		info.amount = 25.0
		info.zone = Hitbox.Zone.HEAD
		info.direction = Vector3.FORWARD
		info.position = Vector3(0, 1.68, 0.5)
		info.base_damage = 25.0

		var health = p.health
		if health != null:
			health.apply_damage(info)
			await frames(2)

			var flinch_pose = sk.get_bone_pose(head_idx)
			var pose_changed = not flinch_pose.origin.is_equal_approx(initial_pose.origin) or not flinch_pose.basis.is_equal_approx(initial_pose.basis)
			print("[PROBE] After damage: pose_changed=%s, flinch_origin=%s" % [pose_changed, flinch_pose.origin])

			# Wait for flinch hold + blend back (0.15 + 0.25 = 0.4s)
			await seconds(0.6)

			var final_pose = sk.get_bone_pose(head_idx)
			var back_to_original = final_pose.origin.is_equal_approx(initial_pose.origin) and final_pose.basis.is_equal_approx(initial_pose.basis)
			print("[PROBE] After blend-back: back_to_original=%s, final_origin=%s" % [back_to_original, final_pose.origin])

			if not pose_changed:
				print("[PROBE] FAIL: Flinch did not change pose (AnimationTree may be overriding)")
			elif not back_to_original:
				print("[PROBE] FAIL: Pose did not blend back to animation")
			else:
				print("[PROBE] PASS: Flinch applied and blended back")
		else:
			print("[PROBE] No Health component")
	else:
		print("[PROBE] Head bone not found")

	# Test 2: Death collapse with floor
	print("[PROBE] === TEST 2: Death collapse with floor ===")
	var health2 = p.health
	if health2 != null:
		health2.reset()
		await frames(1)

		var hips_idx = sk.find_bone("Hips")
		if hips_idx < 0:
			hips_idx = sk.find_bone("Pelvis")
		if hips_idx >= 0:
			var initial_hips_global = sk.get_bone_global_pose(hips_idx)
			print("[PROBE] Initial hips global Y: %.4f" % initial_hips_global.origin.y)

			var info = DamageInfo.new()
			info.amount = 200.0
			info.zone = Hitbox.Zone.BODY
			info.direction = Vector3.FORWARD
			info.position = Vector3(0, 1.2, 0.5)
			info.base_damage = 200.0

			health2.apply_damage(info)
			await frames(2)

			await seconds(1.5)

			var final_hips_global = sk.get_bone_global_pose(hips_idx)
			print("[PROBE] Final hips global Y: %.4f" % final_hips_global.origin.y)

			for bone_name in ["LeftFoot", "RightFoot", "LeftToes", "RightToes"]:
				var idx = sk.find_bone(bone_name)
				if idx >= 0:
					var foot_global = sk.get_bone_global_pose(idx)
					print("[PROBE] %s global Y: %.4f" % [bone_name, foot_global.origin.y])
					if foot_global.origin.y < -0.05:
						print("[PROBE] FAIL: %s penetrates floor (y=%.4f)" % [bone_name, foot_global.origin.y])
					else:
						print("[PROBE] PASS: %s at floor level (y=%.4f)" % [bone_name, foot_global.origin.y])

	p.queue_free()
	await frames(2)
	quit(0)