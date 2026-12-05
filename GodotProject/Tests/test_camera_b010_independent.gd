# UNDERWORLD - independent B-010 camera near-plane regression test.
#
# Run from the repository root:
#   GODOT=/home/codespace/uwtools/bin/godot
#   "$GODOT" --headless --fixed-fps 60 --path GodotProject \
#     --script res://Tests/test_camera_b010_independent.gd
#
# Expected results:
#   pre-fix baseline                         -> exit 1 (FAIL)
#   fixed camera, no sabotage                -> exit 0 (PASS)
#   fixed camera, UW_CAMERA_SABOTAGE=1      -> exit 1 (FAIL)
#
# The switch belongs in Scripts/player/camera_rig.gd and must be debug-only:
#   OS.is_debug_build() and OS.get_environment("UW_CAMERA_SABOTAGE") == "1"
#
# Geometry:
#   * standing SK_Jason, real Player.tscn and real SK_Jason mesh bounds;
#   * camera fully blended into aim mode;
#   * wall behind the player at the three requested root-to-wall distances;
#   * every visible character MeshInstance3D AABB is transformed into camera
#     space.  The near clipping slab is camera-local -near <= z <= 0 because a
#     Godot camera looks down -Z.  Any AABB entering that slab is clipped; an
#     AABB wholly behind the camera is skipped.
#
# Exit codes: 0 = all cases pass, 1 = at least one geometric failure/error.
extends SceneTree

const PLAYER_SCENE := "res://Scenes/Player/Player.tscn"
const WORLD_SCENE := "res://Scenes/World/LA_World.tscn"
const WALL_GAPS_M := [0.30, 0.40, 0.50]
# Default framing plus the upward aim angles that reproduce the M01 3:10 defect.
const PITCHES_DEG := [-12.0, 25.0, 50.0]
const WALL_THICKNESS_M := 0.20
const EPSILON_M := 0.001
const WATCHDOG_FRAMES := 60 * 30

var failures: Array[String] = []
var _frames := 0
var _done := false

func _initialize() -> void:
	_run.call_deferred()

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames > WATCHDOG_FRAMES and not _done:
		print("[GPTEST][FAIL] [CAM-B010] watchdog: test did not finish in %d frames" % WATCHDOG_FRAMES)
		quit(1)
	return false

func _check(condition: bool, message: String) -> void:
	if condition:
		print("[GPTEST][PASS] [CAM-B010] ", message)
	else:
		print("[GPTEST][FAIL] [CAM-B010] ", message)
		failures.append(message)

func _physics_frames(count: int) -> void:
	for i in count:
		await physics_frame

func _run() -> void:
	print("[CAM-B010] camera near-plane vs. character AABB")
	print("[CAM-B010] sabotage_env=%s debug_build=%s" % [
		OS.get_environment("UW_CAMERA_SABOTAGE"), OS.is_debug_build()])

	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(20.0, 1.0, 20.0)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	root.add_child(floor_body)

	# The wall's front face sits at z = capsule_radius + gap, so the player's
	# back (capsule rear, not the root) is exactly `gap` in front of the wall.
	# The player starts at the origin and faces -Z while aiming, so the wall is
	# behind the player's back.
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(6.0, 4.0, WALL_THICKNESS_M)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	wall.position = Vector3(0.0, 2.0, 0.35 + WALL_GAPS_M[0] + WALL_THICKNESS_M * 0.5)
	root.add_child(wall)

	var player := (load(PLAYER_SCENE) as PackedScene).instantiate() as PlayerController
	if player == null:
		print("[GPTEST][FAIL] [CAM-B010] Player.tscn did not instantiate")
		quit(1)
		return
	root.add_child(player)
	player.global_position = Vector3.ZERO
	player.velocity = Vector3.ZERO

	await _physics_frames(12)
	var rig := player.camera_rig
	if rig == null:
		print("[GPTEST][FAIL] [CAM-B010] Player has no CameraRig")
		quit(1)
		return

	Input.action_press("aim")
	await _physics_frames(60)

	for gap in WALL_GAPS_M:
		wall.position = Vector3(0.0, 2.0, player.capsule_radius + gap + WALL_THICKNESS_M * 0.5)
		for pitch_deg in PITCHES_DEG:
			player.global_position = Vector3.ZERO
			player.velocity = Vector3.ZERO
			rig.pitch = deg_to_rad(pitch_deg)
			rig._apply_rotation()
			await _physics_frames(30)
			await _check_case(player, rig, wall, gap, pitch_deg)

	Input.action_release("aim")
	player.queue_free()
	wall.queue_free()
	floor_body.queue_free()
	await _physics_frames(2)
	await _check_open_world()
	_done = true
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for failure in failures:
			print("[CAM-B010]   - ", failure)
		quit(1)

func _check_open_world() -> void:
	print("[GPTEST] [CAM-B010][CASE] loaded LA world + dialogue camera integration")
	var world := (load(WORLD_SCENE) as PackedScene).instantiate() as WorldRoot
	if world == null:
		_check(false, "LA_World.tscn instantiates for camera integration")
		return
	world.save_slot = ""
	root.add_child(world)
	await _physics_frames(180)
	var player := world.player
	if player == null or player.camera_rig == null:
		_check(false, "open world has a player camera rig")
		world.queue_free()
		await _physics_frames(2)
		return
	(player.get_node("Health") as DamageReceiver).invulnerable = true
	var rig := player.camera_rig
	var visibility_before: Dictionary = {}
	for node in _mesh_instances(player.visual):
		var mesh := node as MeshInstance3D
		visibility_before[mesh] = mesh.visible

	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(6.0, 4.0, WALL_THICKNESS_M)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	world.add_child(wall)
	wall.global_position = player.global_position + Vector3(
		0.0, 2.0, player.capsule_radius + WALL_GAPS_M[0] + WALL_THICKNESS_M * 0.5)
	player.velocity = Vector3.ZERO
	rig.pitch = deg_to_rad(PITCHES_DEG[2])
	rig._apply_rotation()
	Input.action_press("aim")
	await _physics_frames(60)
	await _check_case(player, rig, wall, WALL_GAPS_M[0], PITCHES_DEG[2])

	# Use the real StoryMissions dialogue-camera API. While another camera is
	# current, every mesh must have the same visibility as before the wall case.
	var story := world.get_node("Story") as StoryMissions
	var set_root := Node3D.new()
	set_root.name = "B010_DialogueSet"
	world.add_child(set_root)
	var speaker := Node3D.new()
	speaker.name = "B010_Speaker"
	set_root.add_child(speaker)
	speaker.global_position = player.global_position + Vector3(0.0, 0.0, -2.0)
	story.set_root = set_root
	story.start_dialogue_cam(speaker.name)
	await _physics_frames(2)
	_check(story.dialogue_cam != null and root.get_camera_3d() == story.dialogue_cam,
		"StoryMissions dialogue camera becomes current in the open world")
	_check(not player.input_enabled, "dialogue camera pauses player input")
	var dialogue_visibility_restored := true
	for node in visibility_before:
		var mesh := node as MeshInstance3D
		if not is_instance_valid(mesh) or mesh.visible != bool(visibility_before[node]):
			dialogue_visibility_restored = false
	_check(dialogue_visibility_restored,
		"dialogue camera restores every character mesh changed by the near-plane guard")

	story.end_dialogue_cam()
	story.set_root = null
	set_root.queue_free()
	await _physics_frames(60)
	_check(root.get_camera_3d() == rig.camera and player.input_enabled,
		"ending dialogue restores the player camera and input")
	await _check_case(player, rig, wall, WALL_GAPS_M[0], PITCHES_DEG[2])
	Input.action_release("aim")
	world.queue_free()
	await _physics_frames(2)

func _check_case(player: PlayerController, rig: CameraRig, wall: StaticBody3D, requested_gap: float, pitch_deg: float) -> void:
	var camera := rig.camera
	var label := "gap=%.2fm pitch=%+.0fdeg" % [requested_gap, pitch_deg]
	var wall_front_z := wall.global_position.z - WALL_THICKNESS_M * 0.5
	var player_rear_z := player.global_position.z + player.capsule_radius
	var actual_rear_gap := wall_front_z - player_rear_z

	print("[GPTEST] [CAM-B010][CASE] %s wall_front_z=%.4f player_root_z=%.4f actual_rear_gap=%.4f" % [
		label, wall_front_z, player.global_position.z, actual_rear_gap])
	print("[GPTEST] [CAM-B010][CASE] %s cam_pos=%s spring_hit=%.4f spring_len=%.4f near=%.4f aim_blend=%.4f" % [
		label, camera.global_position, rig.spring_arm.get_hit_length(),
		rig.spring_arm.spring_length, camera.near, rig.aim_blend])

	_check(not player.is_crouching, "%s player is standing" % label)
	_check(player.is_aiming and rig.aim_blend > 0.99, "%s aim mode fully active" % label)
	_check(absf(actual_rear_gap - requested_gap) < 0.01,
		"%s back-to-wall distance is %.3fm (requested %.3fm, wall must not displace the player)" % [
			label, actual_rear_gap, requested_gap])

	var worst_name := "<none>"
	var worst_clearance := INF
	var worst_penetration := 0.0
	var camera_inside_name := ""
	var visible_mesh_count := 0

	for node in _mesh_instances(player.get_node("Visual")):
		var mesh := node as MeshInstance3D
		if not mesh.visible:
			continue
		visible_mesh_count += 1
		var world_box := mesh.global_transform * mesh.get_aabb()
		if world_box.has_point(camera.global_position):
			camera_inside_name = String(mesh.name)
		var clearance := _nearest_aabb_depth(camera, world_box)
		if clearance < worst_clearance:
			worst_name = String(mesh.name)
			worst_clearance = clearance
			worst_penetration = maxf(0.0, camera.near - clearance)

	_check(visible_mesh_count > 0, "%s character has visible mesh AABBs" % label)
	_check(camera_inside_name == "", "%s camera is not inside a character mesh AABB%s" % [
		label, "" if camera_inside_name.is_empty() else " (" + camera_inside_name + ")"])
	_check(worst_clearance >= camera.near - EPSILON_M, "%s near-plane clears every visible character AABB; worst=%s clearance=%.4fm required>=%.4fm penetration=%.4fm" % [
		label, worst_name, worst_clearance, camera.near, worst_penetration])

	# Deterministic diagnostic for the player collision AABB.  This is not a
	# second acceptance gate: the visible mesh AABBs above are the visual B-010
	# contract, while the collision AABB is deliberately conservative.
	var collision_shape := player.get_node("CollisionShape3D") as CollisionShape3D
	var cylinder := collision_shape.shape as CylinderShape3D
	var collision_box := AABB(
		player.global_position + Vector3(-cylinder.radius, 0.0, -cylinder.radius),
		Vector3(cylinder.radius * 2.0, cylinder.height, cylinder.radius * 2.0))
	print("[GPTEST] [CAM-B010][CASE] %s collision_aabb=%s collision_near_clearance=%.4fm" % [
		label, collision_box, _nearest_aabb_depth(camera, collision_box)])

# Signed depth of the closest point of a world AABB in front of the camera.
# Camera looks down local -Z. A value >= camera.near is outside the near slab.
# An AABB wholly behind the camera is not clipped and has no finite clearance.
func _nearest_aabb_depth(camera: Camera3D, world_box: AABB) -> float:
	var inverse := camera.global_transform.affine_inverse()
	var closest_depth := INF
	var farthest_depth := -INF
	for x in [world_box.position.x, world_box.end.x]:
		for y in [world_box.position.y, world_box.end.y]:
			for z in [world_box.position.z, world_box.end.z]:
				var local_point := inverse * Vector3(x, y, z)
				var depth := -local_point.z
				closest_depth = minf(closest_depth, depth)
				farthest_depth = maxf(farthest_depth, depth)
	return INF if farthest_depth <= 0.0 else closest_depth

func _mesh_instances(node: Node) -> Array:
	var result: Array = []
	if node is MeshInstance3D:
		result.append(node)
	for child in node.get_children():
		result.append_array(_mesh_instances(child))
	return result
