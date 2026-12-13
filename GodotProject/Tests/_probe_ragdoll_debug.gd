# Debug probe for ragdoll collapse with detailed logging.
extends SceneTree

const HZ := 60.0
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
	var sk = visual.find_skeleton()
	var ragdoll = p.get_node_or_null("RagdollLite") as RagdollLite

	print("[PROBE] Skeleton: %s" % sk.name)
	print("[PROBE] RagdollLite modifier: %s" % (ragdoll._modifier != null))
	print("[PROBE] RagdollLite modifier targets initially: %s" % ragdoll._modifier.targets if ragdoll._modifier else "none")

	var health = p.health
	var hips_idx = sk.find_bone("Hips")
	var initial_hips_global = sk.get_bone_global_pose(hips_idx)
	print("[PROBE] Initial hips global Y: %.4f" % initial_hips_global.origin.y)

	var info = DamageInfo.new()
	info.amount = 200.0
	info.zone = Hitbox.Zone.BODY
	info.direction = Vector3.FORWARD
	info.position = Vector3(0, 1.2, 0.5)
	info.base_damage = 200.0

	health.apply_damage(info)
	await frames(2)

	print("[PROBE] After damage signal:")
	print("[PROBE]  _is_dead: %s" % ragdoll._is_dead)
	print("[PROBE]  _death_tween valid: %s" % (ragdoll._death_tween != null and ragdoll._death_tween.is_valid()))
	print("[PROBE]  modifier targets: %d" % ragdoll._modifier.targets.size())
	for bn in ragdoll._modifier.targets.keys():
		var e = ragdoll._modifier.targets[bn]
		print("    %s: weight=%.3f, pose_origin=%s" % [bn, e["weight"], e["pose"].origin])

	# Check pelvis local pose after damage
	var hips_local = sk.get_bone_pose(hips_idx)
	print("[PROBE]  Hips local pose after damage: origin=%s" % hips_local.origin)

	# Tick frame by frame
	for frame in range(60):
		await frames(1)
		var hips_global = sk.get_bone_global_pose(hips_idx)
		var left_foot_global = sk.get_bone_global_pose(sk.find_bone("LeftFoot"))
		var right_foot_global = sk.get_bone_global_pose(sk.find_bone("RightFoot"))
		var left_toes_global = sk.get_bone_global_pose(sk.find_bone("LeftToes"))
		var right_toes_global = sk.get_bone_global_pose(sk.find_bone("RightToes"))
		
		var modifier_targets = ragdoll._modifier.targets
		var weights_str = ""
		for bn in modifier_targets.keys():
			weights_str += " %s=%.2f" % [bn, modifier_targets[bn]["weight"]]
		
		print("[PROBE] Frame %d: hips=%.4f, LFoot=%.4f, RFoot=%.4f, LToes=%.4f, RToes=%.4f weights:[%s]" % [
			frame, hips_global.origin.y, left_foot_global.origin.y, right_foot_global.origin.y,
			left_toes_global.origin.y, right_toes_global.origin.y, weights_str
		])

	p.queue_free()
	await frames(2)
	quit(0)