# UNDERWORLD - headless gameplay tests for the third-person controller (T-GP-01).
# Run (via Tests/run_gameplay_tests.sh, which imports first so class_names resolve):
#   godot --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_player_controller.gd
# --fixed-fps 60 makes every frame exactly one 1/60 s physics step -> deterministic.
# Input is simulated with Input.action_press()/action_release() on the real InputMap
# actions, and mouse look with Viewport.push_input(InputEventMouseMotion).
# Prints [GPTEST][PASS]/[FAIL] lines; exits 0 on PASS, 1 on any failure.
extends SceneTree

const TEST_RANGE := "res://Scenes/Test/PT_PlayerTestRange.tscn"
const PLAYER := "res://Scenes/Player/Player.tscn"
const MAIN := "res://Scenes/Main.tscn"
const JASON := "res://Assets/Characters/SK_Jason/SK_Jason.glb"
const JASON_MANIFEST := "res://Assets/Characters/SK_Jason/SK_Jason.manifest.json"
const HZ := 60.0
const REQUIRED_ACTIONS := ["move_forward", "move_back", "move_left", "move_right", "look_left",
	"look_right", "look_up", "look_down", "sprint", "walk", "crouch", "jump", "aim", "fire",
	"reload", "interact", "enter_vehicle", "shoulder_swap", "pause"]
const WATCHDOG_FRAMES := 60 * 120

var failures: Array[String] = []
var _frames := 0
var _done := false

func check(cond: bool, msg: String) -> void:
	if cond:
		print("[GPTEST][PASS] ", msg)
	else:
		print("[GPTEST][FAIL] ", msg)
		failures.append(msg)

func approx(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol

func _initialize() -> void:
	_run_all()

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames > WATCHDOG_FRAMES and not _done:
		print("[GPTEST][FAIL] watchdog: tests did not finish in %d frames" % WATCHDOG_FRAMES)
		quit(1)
	return false

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func seconds(s: float) -> void:
	await frames(int(round(s * HZ)))

func release_all() -> void:
	for a in REQUIRED_ACTIONS:
		Input.action_release(a)

## Press for exactly one physics frame (for just_pressed actions).
func tap(action: String) -> void:
	Input.action_press(action)
	await frames(1)
	Input.action_release(action)
	await frames(1)

func spawn(path: String) -> Node:
	var packed: PackedScene = load(path)
	var scene := packed.instantiate()
	root.add_child(scene)
	return scene

func despawn(scene: Node) -> void:
	release_all()
	scene.queue_free()
	await frames(2)

func teleport(p: PlayerController, pos: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	await frames(2)

func _run_all() -> void:
	await frames(1)
	await test_scene_loads()
	await test_gravity_and_landing()
	await test_move_forward_10m()
	await test_camera_relative_movement()
	await test_walk_run_sprint_speeds()
	await test_jump()
	await test_aim_mode()
	await test_mouse_and_stick_look()
	await test_spring_arm_collision()
	await test_crouch_and_low_ceiling()
	await test_slope()
	await test_stairs_up_and_down()
	await test_step_and_ledge()
	await test_no_penetration_main_scene()
	await test_animation_tree_contract()
	await test_jason_model()
	await test_animation_clips_tgp04()
	await test_aim_layer_tgp04()
	await test_bone_hitboxes_tgp04()
	_done = true
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[GPTEST]   - ", f)
		quit(1)

func _has_joy_button(action: String, button: JoyButton) -> bool:
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton and e.button_index == button:
			return true
	return false

func _has_key(action: String, k: Key) -> bool:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey and e.physical_keycode == k:
			return true
	return false

# --- tests ----------------------------------------------------------------

func test_scene_loads() -> void:
	print("[GPTEST] == scene loads")
	for a in REQUIRED_ACTIONS:
		check(InputMap.has_action(a) and not InputMap.action_get_events(a).is_empty(), "input action '%s' defined with events" % a)
	# TD-010 gamepad layout: A = jump only, Y = interact + enter_vehicle, keyboard E/F.
	check(_has_joy_button("jump", JOY_BUTTON_A) and _has_key("jump", KEY_SPACE), "jump = Space / gamepad A")
	check(_has_joy_button("interact", JOY_BUTTON_Y) and _has_key("interact", KEY_E), "interact = E / gamepad Y")
	check(_has_joy_button("enter_vehicle", JOY_BUTTON_Y) and _has_key("enter_vehicle", KEY_F), "enter_vehicle = F / gamepad Y")
	var a_users := REQUIRED_ACTIONS.filter(func(a): return _has_joy_button(a, JOY_BUTTON_A))
	check(a_users == ["jump"], "gamepad A bound to jump only (got %s)" % [a_users])
	var packed: PackedScene = load(TEST_RANGE)
	check(packed != null, "PT_PlayerTestRange.tscn loads")
	var scene := spawn(TEST_RANGE)
	await frames(2)
	var p := scene.get_node_or_null("Player") as PlayerController
	check(p != null, "Player is a PlayerController (CharacterBody3D)")
	if p == null:
		await despawn(scene)
		return
	check(p.camera_rig is CameraRig, "CameraRig attached")
	check(p.visual is CharacterVisual, "CharacterVisual attached")
	check(p.camera_rig.spring_arm is SpringArm3D, "SpringArm3D present")
	check(p.camera_rig.camera == root.get_viewport().get_camera_3d(), "player camera is the current camera")
	var shape := p.get_node("CollisionShape3D").shape as CylinderShape3D
	check(shape != null and approx(shape.height, 1.8, 0.001) and approx(shape.radius, 0.35, 0.001), "collision cylinder 1.8 m x r0.35")
	check(p.get_node_or_null("Visual/PT_Capsule") is MeshInstance3D, "PT_ capsule stand-in mesh present")
	await despawn(scene)

func test_gravity_and_landing() -> void:
	print("[GPTEST] == gravity + landing")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	await frames(1)
	var landed := []
	p.landed.connect(func(v): landed.append(v))
	await teleport(p, Vector3(0, 3, 0))
	check(not p.is_on_floor(), "airborne after spawning at y=3")
	var min_vy := 0.0
	var t := 0
	while not p.is_on_floor() and t < 180:
		min_vy = minf(min_vy, p.velocity.y)
		await frames(1)
		t += 1
	check(p.is_on_floor(), "lands on floor within 3 s (took %.2f s)" % (t / HZ))
	check(min_vy < -5.0, "fell under gravity (min vy %.2f m/s)" % min_vy)
	check(landed.size() == 1, "landed signal emitted once (got %d)" % landed.size())
	await frames(30)
	check(approx(p.global_position.y, 0.0, 0.05), "rests at floor height y=%.3f" % p.global_position.y)
	var before := p.global_position
	await frames(60)
	check(p.global_position.distance_to(before) < 0.01, "stable when idle (drift %.4f m)" % p.global_position.distance_to(before))
	check(p.move_state == PlayerController.MoveState.IDLE, "move state IDLE")
	await despawn(scene)

func test_move_forward_10m() -> void:
	print("[GPTEST] == move 10 m forward")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	await frames(10)
	var start := p.global_position
	Input.action_press("move_forward")
	var t := 0
	while start.distance_to(p.global_position) < 10.0 and t < 600:
		await frames(1)
		t += 1
	var speed := p.get_planar_speed()
	Input.action_release("move_forward")
	await frames(40)
	var d := p.global_position - start
	check(-d.z >= 10.0, "moved >= 10 m forward (-Z, camera forward): dz=%.2f in %.2f s" % [d.z, t / HZ])
	check(-d.z < 10.8, "stops after release (overshoot %.2f m)" % (-d.z - 10.0))
	check(absf(d.x) < 0.05 and approx(p.global_position.y, 0.0, 0.05), "no sideways/vertical drift (dx=%.3f y=%.3f)" % [d.x, p.global_position.y])
	check(approx(speed, p.run_speed, 0.1), "default keyboard speed = run %.2f m/s (got %.2f)" % [p.run_speed, speed])
	check(p.get_facing_direction().dot(Vector3.FORWARD) > 0.99, "visual faces move direction (-Z)")
	check(p.get_planar_speed() < 0.01, "decelerates to stop")
	await despawn(scene)

func test_camera_relative_movement() -> void:
	print("[GPTEST] == camera-relative movement")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	await frames(5)
	p.camera_rig.set_yaw(PI / 2.0)  # camera turned 90° left -> forward is -X
	var start := p.global_position
	Input.action_press("move_forward")
	await seconds(1.0)
	Input.action_release("move_forward")
	var d := p.global_position - start
	check(d.x < -2.0 and absf(d.z) < 0.05, "forward follows camera yaw (d=%s)" % d)
	await frames(40)  # let it decelerate to a stop
	start = p.global_position
	Input.action_press("move_right")
	await seconds(1.0)
	Input.action_release("move_right")
	d = p.global_position - start
	check(d.z < -2.0 and absf(d.x) < 0.05, "right strafes relative to camera (d=%s)" % d)
	await despawn(scene)

func _steady_speed(p: PlayerController, actions: Array) -> float:
	for a in actions:
		Input.action_press(a)
	await seconds(1.5)
	var s := p.get_planar_speed()
	for a in actions:
		Input.action_release(a)
	await seconds(1.0)
	return s

func test_walk_run_sprint_speeds() -> void:
	print("[GPTEST] == walk/run/sprint")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	await frames(5)
	p.camera_rig.set_yaw(PI)  # run towards +Z (open floor)
	await teleport(p, Vector3(0, 0, -20))
	var states := []
	p.move_state_changed.connect(func(s): states.append(s))
	var walk: float = await _steady_speed(p, ["move_forward", "walk"])
	check(approx(walk, p.walk_speed, 0.05), "walk = %.2f m/s (got %.2f)" % [p.walk_speed, walk])
	await teleport(p, Vector3(0, 0, -20))
	var sprint: float = await _steady_speed(p, ["move_forward", "sprint"])
	check(approx(sprint, p.sprint_speed, 0.1), "sprint = %.2f m/s (got %.2f)" % [p.sprint_speed, sprint])
	check(states.has(PlayerController.MoveState.SPRINT) and states.has(PlayerController.MoveState.WALK), "move states WALK and SPRINT reported")
	await teleport(p, Vector3(0, 0, -20))
	p.can_sprint = false
	var blocked: float = await _steady_speed(p, ["move_forward", "sprint"])
	check(approx(blocked, p.run_speed, 0.1), "can_sprint=false caps at run (got %.2f)" % blocked)
	p.can_sprint = true
	# Analog stick: half deflection -> walk-ish speed.
	await teleport(p, Vector3(0, 0, -20))
	Input.action_press("move_forward", 0.4)
	await seconds(1.5)
	var analog := p.get_planar_speed()
	Input.action_release("move_forward")
	check(analog > 0.3 and analog < p.walk_speed + 0.01, "analog 40%% stick -> slow walk (got %.2f)" % analog)
	await despawn(scene)

func test_jump() -> void:
	print("[GPTEST] == jump")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	await frames(20)
	var jumped := [0]
	var landed := [0]
	p.jumped.connect(func(): jumped[0] += 1)
	p.landed.connect(func(_v): landed[0] += 1)
	Input.action_press("jump")
	await frames(1)
	Input.action_release("jump")
	var peak := 0.0
	var t := 0
	while t < 120:
		await frames(1)
		t += 1
		peak = maxf(peak, p.global_position.y)
		if t > 5 and p.is_on_floor():
			break
	check(jumped[0] == 1, "jumped signal once")
	check(approx(peak, p.jump_height, 0.12), "jump apex %.2f m (target %.2f)" % [peak, p.jump_height])
	check(p.is_on_floor() and landed[0] == 1, "lands again after %.2f s" % (t / HZ))
	await despawn(scene)

func test_aim_mode() -> void:
	print("[GPTEST] == aim mode")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	var rig := p.camera_rig
	await frames(10)
	rig.pitch = 0.0
	rig.apply_look(Vector2.ZERO)
	await frames(2)
	check(rig.aim_blend == 0.0 and approx(rig.spring_arm.spring_length, rig.arm_length, 0.01) and approx(rig.camera.fov, rig.fov, 0.01), "explore framing (arm %.2f, fov %.1f)" % [rig.spring_arm.spring_length, rig.camera.fov])
	var changes := []
	p.aim_changed.connect(func(a): changes.append(a))
	Input.action_press("aim")
	await seconds(0.6)
	check(p.is_aiming and changes == [true], "aim toggles on with 'aim' action")
	check(rig.aim_blend > 0.99, "aim blend reached (%.3f)" % rig.aim_blend)
	check(approx(rig.spring_arm.spring_length, rig.aim_arm_length, 0.02), "spring arm zoomed in to %.2f m" % rig.spring_arm.spring_length)
	check(approx(rig.camera.fov, rig.aim_fov, 0.2), "fov narrowed to %.1f" % rig.camera.fov)
	check(approx(rig.spring_arm.position.x, rig.aim_shoulder_offset, 0.02), "over-shoulder offset %.2f m (right)" % rig.spring_arm.position.x)
	# Crosshair ray straight ahead hits the AimWall (front face z = -30).
	check(p.aim_collider != null and String(p.aim_collider.name) == "AimWall", "crosshair ray hits AimWall (got %s)" % [p.aim_collider])
	check(approx(p.aim_point.z, -30.0, 0.05), "aim point on wall face z=%.2f" % p.aim_point.z)
	# Character faces the aim direction even when the camera turns.
	rig.apply_look(Vector2(0.6, 0.0))  # yaw right by 0.6 rad
	await seconds(0.5)
	var cam_fwd := -rig.get_planar_basis().z
	check(p.get_facing_direction().dot(cam_fwd) > 0.995, "character faces aim direction (dot %.4f)" % p.get_facing_direction().dot(cam_fwd))
	# Movement while aiming is capped and sprint is blocked.
	Input.action_press("move_right")
	Input.action_press("sprint")
	await seconds(1.0)
	check(approx(p.get_planar_speed(), p.aim_move_speed, 0.1) and not p.is_sprinting, "aim strafe %.2f m/s, no sprint" % p.get_planar_speed())
	check(p.get_facing_direction().dot(cam_fwd) > 0.99, "keeps facing aim while strafing")
	Input.action_release("move_right")
	Input.action_release("sprint")
	# Shoulder swap.
	await tap("shoulder_swap")
	await seconds(0.3)
	check(rig.shoulder_side < 0.0 and rig.spring_arm.position.x < -0.5, "shoulder swap -> left shoulder (x=%.2f)" % rig.spring_arm.position.x)
	Input.action_release("aim")
	await seconds(0.8)
	check(not p.is_aiming and changes == [true, false], "aim toggles off on release")
	check(rig.aim_blend == 0.0 and approx(rig.spring_arm.spring_length, rig.arm_length, 0.01) and approx(rig.camera.fov, rig.fov, 0.01), "explore framing restored")
	await despawn(scene)

func test_mouse_and_stick_look() -> void:
	print("[GPTEST] == mouse + stick look")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	var rig := p.camera_rig
	await frames(5)
	rig.require_mouse_capture = false  # no real mouse capture in headless
	var yaw0 := rig.yaw
	var pitch0 := rig.pitch
	var ev := InputEventMouseMotion.new()
	ev.relative = Vector2(100, -40)
	root.push_input(ev)
	await frames(2)
	check(approx(rig.yaw, yaw0 - 100 * rig.mouse_sensitivity, 0.001), "mouse right -> yaw right (%.3f -> %.3f)" % [yaw0, rig.yaw])
	check(approx(rig.pitch, pitch0 + 40 * rig.mouse_sensitivity, 0.001), "mouse up -> pitch up (%.3f -> %.3f)" % [pitch0, rig.pitch])
	var yaw1 := rig.yaw
	Input.action_press("look_left", 1.0)
	await seconds(0.5)
	Input.action_release("look_left")
	check(approx(rig.yaw - yaw1, rig.stick_look_speed * 0.5, 0.06), "right stick left -> yaw +%.2f rad (got %.2f)" % [rig.stick_look_speed * 0.5, rig.yaw - yaw1])
	rig.apply_look(Vector2(0, 10))
	check(approx(rig.pitch, deg_to_rad(rig.max_pitch_deg), 0.001), "pitch clamped at max")
	await despawn(scene)

func test_spring_arm_collision() -> void:
	print("[GPTEST] == spring arm camera collision")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	var rig := p.camera_rig
	await frames(5)
	await teleport(p, Vector3(0, 0, -28.8))  # back to the AimWall (face z=-30)
	rig.set_yaw(PI)  # camera looks +Z, so the arm points into the wall
	await frames(10)
	var hit := rig.spring_arm.get_hit_length()
	check(hit < 1.5, "spring arm shortened by wall behind (hit length %.2f m of %.2f)" % [hit, rig.spring_arm.spring_length])
	check(rig.camera.global_position.z > -30.0, "camera stays in front of the wall (z=%.2f)" % rig.camera.global_position.z)
	rig.set_yaw(0.0)
	await seconds(2.5)  # T-CAM-01: the lens waits and eases back out instead of snapping
	check(approx(rig.spring_arm.get_hit_length(), rig.arm_length, 0.01), "full arm length in open space (%.2f)" % rig.spring_arm.get_hit_length())
	await despawn(scene)

func test_crouch_and_low_ceiling() -> void:
	print("[GPTEST] == crouch + low ceiling")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	var shape := p.get_node("CollisionShape3D").shape as CylinderShape3D
	await frames(5)
	# Standing: tunnel (ceiling underside 1.4 m) blocks.
	await teleport(p, Vector3(-12, 0, -4))
	Input.action_press("move_forward")
	await seconds(2.0)
	Input.action_release("move_forward")
	check(p.global_position.z > -7.0 + 0.3, "standing capsule blocked by 1.4 m ceiling (z=%.2f)" % p.global_position.z)
	check(p.global_position.y < 0.05, "did not climb the tunnel (y=%.2f)" % p.global_position.y)
	await tap("crouch")
	check(p.is_crouching and approx(shape.height, p.crouch_height, 0.001), "crouch toggles on, capsule %.2f m" % shape.height)
	Input.action_press("move_forward")
	await seconds(3.0)
	var cspeed := p.get_planar_speed()
	Input.action_release("move_forward")
	await frames(20)
	check(approx(cspeed, p.crouch_speed, 0.05), "crouch speed %.2f (got %.2f)" % [p.crouch_speed, cspeed])
	check(p.global_position.z < -8.0, "crouched capsule fits under ceiling (z=%.2f)" % p.global_position.z)
	check(not p.can_stand_up(), "can_stand_up() false under ceiling")
	await tap("crouch")
	check(p.is_crouching, "cannot stand up under ceiling")
	await tap("jump")
	check(p.is_crouching and p.global_position.y < 0.05, "jump under ceiling does not stand/jump")
	Input.action_press("move_back")
	await seconds(4.0)
	Input.action_release("move_back")
	await frames(10)
	await tap("crouch")
	check(not p.is_crouching and approx(shape.height, p.stand_height, 0.001), "stands up outside tunnel (z=%.2f)" % p.global_position.z)
	await despawn(scene)

func test_slope() -> void:
	print("[GPTEST] == slope 20°")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	await frames(5)
	await teleport(p, Vector3(14, 0, 1))
	Input.action_press("move_forward")
	await seconds(2.5)
	var on_floor := p.is_on_floor()
	var y := p.global_position.y
	Input.action_release("move_forward")
	check(y > 1.0 and on_floor, "walks up 20° ramp (y=%.2f, on_floor=%s)" % [y, on_floor])
	await frames(60)
	var y2 := p.global_position.y
	await frames(60)
	check(absf(p.global_position.y - y2) < 0.02, "does not slide down when idle on slope (dy=%.3f)" % (p.global_position.y - y2))
	await despawn(scene)

func test_stairs_up_and_down() -> void:
	print("[GPTEST] == stairs up/down (T-GP-01c)")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	await frames(5)
	var steps := []
	var landed := []
	p.stepped_up.connect(func(h): steps.append(h))
	p.landed.connect(func(v): landed.append(v))
	# Flat ground never triggers a step.
	await teleport(p, Vector3(-22, 0, 6))
	Input.action_press("move_forward")
	await seconds(1.0)
	check(steps.is_empty(), "no step-up on flat floor")
	# Walk up the 8 x 0.2 m flight onto the 1.6 m landing (landing spans z -2.4..-5.4).
	var air_frames := 0
	var t := 0
	var max_dip := 0.0  # largest frame-to-frame drop in y while climbing (pop = bad)
	var prev_y := p.global_position.y
	while p.global_position.z > -3.9 and t < 300:
		await frames(1)
		t += 1
		if not p.is_on_floor():
			air_frames += 1
		max_dip = maxf(max_dip, prev_y - p.global_position.y)
		prev_y = p.global_position.y
	Input.action_release("move_forward")
	await frames(30)
	check(approx(p.global_position.y, 1.6, 0.03) and p.global_position.z < -2.5, "climbed stairs onto landing (y=%.2f z=%.2f)" % [p.global_position.y, p.global_position.z])
	check(steps.size() == 8 and steps.all(func(h): return h > 0.15 and h < 0.25), "stepped up each 0.2 m riser (%d steps: %s)" % [steps.size(), steps])
	check(air_frames == 0 and landed.is_empty(), "grounded the whole way up (air frames %d, landings %d)" % [air_frames, landed.size()])
	check(max_dip < 0.03, "no step pops: max frame drop while climbing %.3f m" % max_dip)
	check(t < 180, "climb took %.2f s (no stalls at risers)" % (t / HZ))
	# Walk back down (camera turned around), at sprint speed: no hopping.
	p.camera_rig.set_yaw(PI)
	await teleport(p, Vector3(-22, 1.6, -4.0))
	await frames(10)
	landed.clear()
	air_frames = 0
	var max_drop_speed := 0.0
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for i in 90:
		await frames(1)
		if not p.is_on_floor():
			air_frames += 1
		max_drop_speed = maxf(max_drop_speed, -p.velocity.y)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await frames(30)
	check(approx(p.global_position.y, 0.0, 0.03) and p.global_position.z > 0.5, "walked down to the floor (y=%.2f z=%.2f)" % [p.global_position.y, p.global_position.z])
	check(air_frames == 0 and landed.is_empty(), "stays grounded walking down at sprint speed (air frames %d, landings %d)" % [air_frames, landed.size()])
	# A real drop (1.6 m off the landing's side) still falls and lands.
	p.camera_rig.set_yaw(-PI / 2.0)  # forward = +X
	await teleport(p, Vector3(-22, 1.6, -4.0))
	await frames(5)
	landed.clear()
	Input.action_press("move_forward")
	await seconds(1.5)
	Input.action_release("move_forward")
	check(landed.size() == 1 and approx(p.global_position.y, 0.0, 0.03), "walking off a 1.6 m edge falls and lands (landings %d, y=%.2f)" % [landed.size(), p.global_position.y])
	await despawn(scene)

func test_step_and_ledge() -> void:
	print("[GPTEST] == 0.3 m step vs 0.5 m ledge (T-GP-01c)")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	await frames(5)
	var steps := []
	p.stepped_up.connect(func(h): steps.append(h))
	await teleport(p, Vector3(-32, 0, 1))
	Input.action_press("move_forward")
	await seconds(1.5)
	Input.action_release("move_forward")
	await frames(20)
	check(approx(p.global_position.y, 0.3, 0.03) and steps.size() == 1, "walks onto 0.3 m step (y=%.2f, steps %s)" % [p.global_position.y, steps])
	steps.clear()
	await teleport(p, Vector3(-28, 0, 1))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var max_y := 0.0
	for i in 120:
		await frames(1)
		max_y = maxf(max_y, p.global_position.y)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	check(max_y < 0.05 and steps.is_empty(), "0.5 m ledge blocks (max y=%.3f, steps %d)" % [max_y, steps.size()])
	check(p.global_position.z > -2.0 + p.capsule_radius - 0.03, "stopped at the ledge face (z=%.2f)" % p.global_position.z)
	# T-GP-01b: a jump at the ledge now vaults over it (0.5 m is inside the vault range 0.5-1.1 m).
	var vaults := []
	p.vaulted.connect(func(h): vaults.append(h))
	Input.action_press("move_forward")
	await tap("jump")
	await seconds(0.7)
	check(vaults.size() == 1 and approx(vaults[0], 0.5, 0.05), "jump at the 0.5 m ledge vaults onto it (vaults %s)" % [vaults])
	check(approx(p.global_position.y, 0.5, 0.05), "on top of the 0.5 m ledge after the vault (y=%.2f)" % p.global_position.y)
	await seconds(1.0)
	Input.action_release("move_forward")
	await frames(20)
	check(p.global_position.z < -4.0 - p.capsule_radius + 0.05 and p.global_position.y < 0.05,
		"over the ledge: walked off the far side to the floor (z=%.2f, y=%.2f)" % [p.global_position.z, p.global_position.y])
	# Walls are never climbed: run into the 3 m pillar and the 1.5 m crate.
	steps.clear()
	await teleport(p, Vector3(6, 0, 7))
	Input.action_press("move_forward")
	await seconds(1.5)
	Input.action_release("move_forward")
	check(steps.is_empty() and p.global_position.y < 0.05, "no climbing the pillar wall (y=%.2f)" % p.global_position.y)
	await despawn(scene)

func test_no_penetration_main_scene() -> void:
	print("[GPTEST] == Main.tscn ground + PT crate collision")
	var main := spawn(MAIN)
	var p := (load(PLAYER) as PackedScene).instantiate() as PlayerController
	main.add_child(p)
	await frames(2)
	await teleport(p, Vector3(0, 0.5, 4))  # crate is 1x1x1 m at the origin
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var min_y := 99.0
	var min_z := 99.0
	for i in 240:
		await frames(1)
		min_y = minf(min_y, p.global_position.y)
		min_z = minf(min_z, p.global_position.z)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	check(min_y > -0.05, "never sinks into Main ground (min y=%.3f)" % min_y)
	check(min_z >= 0.5 + p.capsule_radius - 0.03, "stopped by PT crate, no penetration (min z=%.3f, limit %.2f)" % [min_z, 0.5 + p.capsule_radius])
	check(p.global_position.y < 0.05, "did not climb the 1 m crate")
	main.queue_free()
	await frames(2)

func _dummy_model(clips: Array) -> PackedScene:
	var m := Node3D.new()
	m.name = "PT_DummyModel"
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	m.add_child(ap)
	ap.owner = m
	var lib := AnimationLibrary.new()
	for c in clips:
		var a := Animation.new()
		a.length = 1.0
		a.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(c, a)
	ap.add_animation_library("", lib)
	var ps := PackedScene.new()
	ps.pack(m)
	m.free()
	return ps

func test_animation_tree_contract() -> void:
	print("[GPTEST] == model swap + AnimationTree contract (dummy clips)")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	await frames(5)
	p.visual.set_model(_dummy_model(CharacterVisual.CLIP_NAMES.values()))
	await frames(2)
	var tree := p.visual.animation_tree
	check(tree != null and tree.active, "AnimationTree built from model's AnimationPlayer")
	check(p.visual.missing_clips.is_empty(), "all required clip names resolved")
	check(not (p.get_node("Visual/PT_Capsule") as Node3D).visible, "PT capsule hidden when a model is set")
	Input.action_press("move_forward")
	await seconds(1.0)
	var bp: float = tree.get("parameters/loco/blend_position")
	check(approx(bp, p.get_planar_speed(), 0.01) and bp > 3.0, "loco blend_position follows speed (%.2f)" % bp)
	Input.action_press("aim")
	await seconds(0.8)
	check(float(tree.get("parameters/aim/blend_amount")) > 0.95, "aim blend amount driven")
	var strafe: Vector2 = tree.get("parameters/aim_loco/blend_position")
	check(strafe.y > 0.9, "aim_loco blend = forward while walking forward (%s)" % strafe)
	Input.action_release("aim")
	Input.action_release("move_forward")
	await frames(30)
	await tap("jump")
	check(bool(tree.get("parameters/jump/active")), "jump_start OneShot fired on jump")
	await seconds(1.2)
	check(p.is_on_floor() and float(tree.get("parameters/air/blend_amount")) < 0.05, "air blend back to 0 after landing")
	# T-ANIM-02: a model with only idle borrows every other slot from the shared humanoid
	# library by suffix (A_Jason_Run <- A_Humanoid_Run) - nothing is missing, every slot plays.
	p.visual.animation_tree.queue_free()
	p.visual.animation_tree = null
	p.visual.missing_clips.clear()
	p.visual.set_model(_dummy_model(["A_Jason_Idle"]))
	await frames(2)
	var unresolved := 0
	for slot in CharacterVisual.CLIP_NAMES:
		if not p.visual.animation_player.has_animation(p.visual.resolve_clip(slot, p.visual.animation_player)):
			unresolved += 1
	check(p.visual.missing_clips.is_empty() and unresolved == 0, "idle-only model: every slot borrowed from the shared library (missing %d, unresolved %d)" % [p.visual.missing_clips.size(), unresolved])
	# Without the library the missing slots are REPORTED instead of failing
	# (the WARNING "model is missing clips" printed here is expected).
	OS.set_environment("UW_ANIM_SABOTAGE", "noshared")
	p.visual.animation_tree.queue_free()
	p.visual.animation_tree = null
	p.visual.missing_clips.clear()
	p.visual.set_model(_dummy_model(["A_Jason_Idle"]))
	await frames(2)
	OS.unset_environment("UW_ANIM_SABOTAGE")
	check(p.visual.missing_clips.size() == CharacterVisual.CLIP_NAMES.size() - 1, "no library: missing clips reported (%d)" % p.visual.missing_clips.size())
	await despawn(scene)


# --- T-GP-04: clips, upper-body aim layer, bone hitboxes ---------------------------
# UW_ANIM_SABOTAGE=1 (a) does not create the aim layer, (b) attaches the hitboxes to the Hips
# bone instead of head/chest/limbs, (c) maps one-shot clips to idle -> checks FAIL.

func test_animation_clips_tgp04() -> void:
	print("[GPTEST] == T-GP-04 clips: shoot / reload / death / car enter-exit")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	await frames(5)
	var v := p.visual
	var wctrl := p.get_node("WeaponController") as PlayerWeaponController
	var w := wctrl.weapon
	# --- Shoot: one clip per shot, driven by the weapon's own fire rate.
	var clips: Array[String] = []
	v.one_shot_played.connect(func(c): clips.append(c))
	# The pistol is semi-auto (300 rpm limit + one shot per pull), so three pulls = three clips.
	for i in 3:
		await tap("fire")
		await seconds(0.25)
	check(clips.count("A_Jason_Shoot_Pistol") == 3 and v.shots_played == 3,
		"every shot plays A_Jason_Shoot_Pistol (%d shots, clips %s)" % [v.shots_played, clips])
	check(v.one_shot_name == "A_Jason_Shoot_Pistol" and v.clip_length("shoot") > 0.2,
		"shoot clip length %.2f s comes from the model" % v.clip_length("shoot"))
	# --- Reload: clip length == weapon reload time (1.6 s), so they cannot drift.
	clips.clear()
	w.ammo = 1
	w.reserve = 50
	await tap("reload")
	await frames(2)
	check(v.reloads_played == 1 and clips.has("A_Jason_Reload_Pistol"),
		"reload plays A_Jason_Reload_Pistol (clips %s)" % [clips])
	check(approx(v.clip_length("reload"), w.data.reload_time, 0.02),
		"reload clip %.2f s == WeaponData.reload_time %.2f s" % [v.clip_length("reload"), w.data.reload_time])
	# --- Carry: the two-handed clips replace the locomotion blend while the package is held.
	check(approx(float(v.animation_tree.get("parameters/carry/blend_amount")), 0.0, 0.01), "not carrying: carry blend 0")
	v.carrying = true
	await seconds(0.6)
	check(float(v.animation_tree.get("parameters/carry/blend_amount")) > 0.9,
		"carrying: carry blend %.2f (Carry_Idle/Carry_Walk)" % float(v.animation_tree.get("parameters/carry/blend_amount")))
	check(v.clip_length("carry_idle") > 0.0 and v.clip_length("carry_walk") > 0.0,
		"carry clips exist (%.2f / %.2f s)" % [v.clip_length("carry_idle"), v.clip_length("carry_walk")])
	v.carrying = false
	await frames(10)
	# --- Death: the clip plays and the pose freezes afterwards.
	check(v.clip_length("death") > 1.0, "death clip exists on the model (%.2f s)" % v.clip_length("death"))
	clips.clear()
	p.health.invulnerable = false
	p.health.apply_damage(_lethal())
	await frames(4)
	check(clips.has("A_Jason_Death"), "death plays A_Jason_Death (%s)" % [clips])
	await seconds(v.clip_length("death") + 0.3)
	check(p.dying and not v.animation_tree.active, "after the death clip the pose freezes (tree off)")
	p.health.reset()
	p.dying = false
	v.dead = false
	v._death_stopped = false
	v.animation_tree.active = true
	# --- Car enter / exit: the vehicle takes its timing from the clip, not from a constant.
	var car := (load("res://Scenes/Vehicles/VH_Sedan_01.tscn") as PackedScene).instantiate() as Vehicle
	scene.add_child(car)
	car.global_position = p.global_position + Vector3(3, 0, 0)
	await frames(4)
	p.global_position = car.get_socket(&"SOCKET_Exit_Left").global_position
	await frames(2)
	check(car.enter(p), "player enters the sedan")
	check(approx(car.enter_duration(), v.clip_length("car_enter"), 0.01),
		"enter duration == A_Jason_Car_Enter_L length (%.2f s)" % car.enter_duration())
	check(not approx(car.enter_duration(), car.data.enter_time, 0.05),
		"the constant in VehicleData (%.2f s) is NOT what drives the sequence" % car.data.enter_time)
	await seconds(car.enter_duration() + 0.1)
	check(car.state == Vehicle.State.DRIVING, "DRIVING only after the whole clip (%.2f s)" % car.enter_duration())
	check(approx(car.exit_duration(), v.clip_length("car_exit"), 0.01),
		"exit duration == A_Jason_Car_Exit_L length (%.2f s)" % car.exit_duration())
	check(car.request_exit(), "exit request accepted")
	await seconds(car.exit_duration() + 0.3)
	check(car.driver == null, "exit sequence over after the exit clip (%.2f s)" % car.exit_duration())
	await despawn(scene)


func test_aim_layer_tgp04() -> void:
	print("[GPTEST] == T-GP-04 upper-body aim layer (spine twist, legs keep their clip)")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	await frames(5)
	var v := p.visual
	var sk := v.find_skeleton()
	check(v.aim_modifier != null and v.aim_modifier.get_parent() == sk,
		"AimSpineModifier exists as a child of the Skeleton3D (SkeletonModifier3D contract)")
	if v.aim_modifier == null:
		await despawn(scene)
		return
	# Legs must never be part of the chain: that IS the "mask from the spine up".
	check(not v.aim_modifier.chain_bones().has("LeftUpperLeg") and not v.aim_modifier.chain_bones().has("Hips"),
		"aim chain = %s (legs/hips keep the locomotion clip)" % [v.aim_modifier.chain_bones()])
	# Godot RESTORES the animated bone poses after SkeletonModifiers run, so the modifier's effect
	# is only visible on the skin - i.e. on the BoneAttachment3D nodes (which is exactly what the
	# hitboxes use). Measure there, never on get_bone_pose_rotation().
	var chest_ba := _bone_attachment(sk, "Chest")
	var leg_ba := _bone_attachment(sk, "LeftUpperLeg")
	check(chest_ba != null and leg_ba != null, "bone attachments for measuring exist")
	if chest_ba == null or leg_ba == null:
		await despawn(scene)
		return
	# 1) Pitch from the camera: aim up, the chest must tilt; the leg must not care.
	Input.action_press("aim")
	await seconds(0.8)
	p.camera_rig.apply_look(Vector2(0, 0.4))   # look up
	await frames(2)
	var aim_pitch := v.aim_modifier.aim_pitch
	check(rad_to_deg(aim_pitch) > 5.0 and is_equal_approx(aim_pitch, p.camera_rig.get_effective_pitch()),
		"aim pitch %.1f deg reaches the layer from the camera" % rad_to_deg(aim_pitch))
	check(v.aim_modifier.weight > 0.9, "layer weight ramps to %.2f while aiming" % v.aim_modifier.weight)
	var chest_with := chest_ba.global_transform.basis
	var leg_with := leg_ba.global_transform.basis
	# Stop update_from_player from ramping weight back up during the comparison.
	p.set_physics_process(false)
	v.aim_modifier.weight = 0.0
	await frames(2)
	check(is_zero_approx(v.aim_modifier.weight), "chest reference really has zero aim influence")
	var chest_without := chest_ba.global_transform.basis
	var leg_without := leg_ba.global_transform.basis
	v.aim_modifier.weight = 1.0
	await frames(2)
	var chest_deg := rad_to_deg(chest_with.get_rotation_quaternion().angle_to(chest_without.get_rotation_quaternion()))
	var leg_deg := rad_to_deg(leg_with.get_rotation_quaternion().angle_to(leg_without.get_rotation_quaternion()))
	check(chest_deg > 4.0, "the layer bends the chest by %.1f deg (same animation, weight 0 vs 1)" % chest_deg)
	check(leg_deg < 1.0, "the legs are NOT touched by the layer (%.2f deg)" % leg_deg)
	# 2) Yaw offset. For the player the body turns to the camera within ~0.1 s, so a yaw offset is
	#    transient (it is what NPCs and hip-fire see). The plumbing from the camera is proven above;
	#    here the pose source is frozen so the layer's own rotation math can be measured exactly.
	Input.action_release("aim")
	await frames(2)
	var yaw_before := chest_ba.global_transform.basis
	v.aim_modifier.weight = 1.0
	v.aim_modifier.aim_pitch = 0.0
	v.aim_modifier.aim_yaw = deg_to_rad(35.0)
	await frames(2)
	var yaw_after := chest_ba.global_transform.basis
	var yaw_deg := rad_to_deg(yaw_before.get_rotation_quaternion().angle_to(yaw_after.get_rotation_quaternion()))
	check(yaw_deg > 5.0, "aim yaw offset twists the upper body (%.1f deg of %.1f deg requested)" % [yaw_deg, 35.0 * AimSpineModifier.CHAIN["Chest"]])
	p.set_physics_process(true)
	check(rad_to_deg(leg_ba.global_transform.basis.get_rotation_quaternion().angle_to(leg_without.get_rotation_quaternion())) < 45.0,
		"legs keep animating while the upper body aims")
	await despawn(scene)


func _lethal() -> DamageInfo:
	var d := DamageInfo.new()
	d.amount = 1000.0
	d.weapon_id = &"test"
	return d


func _zone(hb: HumanoidHitboxes, zone_name: String) -> Hitbox:
	for h in hb.hitboxes:
		if String(h.name) == zone_name:
			return h
	return null


## BoneAttachment3D on `bone` (created for measuring; the hitboxes own their own ones).
func _bone_attachment(sk: Skeleton3D, bone: String) -> BoneAttachment3D:
	for c in sk.get_children():
		if c is BoneAttachment3D and (c as BoneAttachment3D).bone_name == bone and String(c.name).begins_with("M_"):
			return c as BoneAttachment3D
	var ba := BoneAttachment3D.new()
	ba.name = "M_" + bone
	sk.add_child(ba)
	ba.bone_name = bone
	return ba


func test_bone_hitboxes_tgp04() -> void:
	print("[GPTEST] == T-GP-04 hitboxes on BoneAttachment3D (follow the animated bone)")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	await frames(5)
	var hb := p.hitboxes
	var sk := p.visual.find_skeleton()
	check(hb.mode == "bone" and hb.hitboxes.size() == 7, "hitbox set rebuilt in BONE mode with %d zones (mode %s)" % [hb.hitboxes.size(), hb.mode])
	var head := _zone(hb, "Hitbox_Head")
	var chest := _zone(hb, "Hitbox_Body")
	check(head != null and head.get_parent() is BoneAttachment3D and (head.get_parent() as BoneAttachment3D).bone_name == "Head",
		"Hitbox_Head hangs on a BoneAttachment3D(Head)")
	check(chest != null and (chest.get_parent() as BoneAttachment3D).bone_name == "Chest", "Hitbox_Body hangs on a BoneAttachment3D(Chest)")
	check(hb.attachments.size() == 7 and hb.attachments.all(func(a): return a.get_child_count() == 1 and (a.get_child(0) as Node).get_parent() == a),
		"every zone is attached to its own bone (%s)" % [hb.attachments.map(func(a): return a.bone_name)])
	# The hitbox must FOLLOW the bone: animate, then compare the offsets.
	var head_pos_a := (head.get_node("Shape") as Node3D).global_position
	var bone_a := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))
	Input.action_press("move_forward")
	await seconds(0.6)
	Input.action_release("move_forward")
	await frames(2)
	var head_pos_b := (head.get_node("Shape") as Node3D).global_position
	var bone_b := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))
	var moved_bone := head_pos_b.distance_to(head_pos_a)
	check(moved_bone > 0.05, "the head hitbox MOVED with the animation (%.3f m)" % moved_bone)
	check(head_pos_b.distance_to(bone_b.origin + bone_b.basis * Vector3(0, 0.08, 0)) < 0.05,
		"head hitbox stays %.2f m from the Head bone (offset %.4f m)" % [0.08, head_pos_b.distance_to(bone_b.origin + bone_b.basis * Vector3(0, 0.08, 0))])
	# Headshot damage goes through the bone-bound hitbox to the real receiver.
	var w := (p.get_node("WeaponController") as PlayerWeaponController).weapon
	var before := p.health.health
	var mult := w.data.zone_multiplier(Hitbox.Zone.HEAD)
	var d := DamageInfo.new()
	d.amount = 10.0 * mult
	d.zone = Hitbox.Zone.HEAD
	d.headshot = true
	head.get_receiver().apply_damage(d)
	check(mult > 1.0 and approx(p.health.health, before - 10.0 * mult, 0.01),
		"headshot via the bone hitbox: %.1f dmg (x%.2f multiplier)" % [10.0 * mult, mult])
	check(head.get_receiver() == p.health, "bone hitbox forwards to the player's DamageReceiver")
	await despawn(scene)

# --- T-GP-01c-Jason: SK_Jason v2 is the player visual ------------------------------
# UW_JASON_SABOTAGE=1 maps jump_loop back to the old "A_Jason_Jump_Loop" -> suite must FAIL.

func _bone_pos(sk: Skeleton3D, bone: String) -> Vector3:
	var i := sk.find_bone(bone)
	return sk.global_transform * sk.get_bone_global_pose(i).origin if i >= 0 else Vector3(INF, INF, INF)

func _bone_rot(sk: Skeleton3D, bone: String) -> Quaternion:
	var i := sk.find_bone(bone)
	return sk.get_bone_pose_rotation(i) if i >= 0 else Quaternion()

func test_jason_model() -> void:
	print("[GPTEST] == SK_Jason v2 player visual (model, clips, scale, AnimationTree states)")
	var scene := spawn(TEST_RANGE)
	var p := scene.get_node("Player") as PlayerController
	var v := p.visual
	if OS.get_environment("UW_JASON_SABOTAGE") == "1":
		print("[GPTEST] SABOTAGE: jump_loop -> A_Jason_Jump_Loop")
		v.clip_names["jump_loop"] = "A_Jason_Jump_Loop"
		v.set_model(load(JASON))
	await frames(5)
	# Model + contract.
	check(v.model_scene != null and v.model_scene.resource_path == JASON, "Player.tscn Visual.model_scene = SK_Jason.glb")
	check(v.model != null and v.animation_player != null and v.animation_tree != null and v.animation_tree.active, "SK_Jason instanced, AnimationTree built + active")
	check(not (p.get_node("Visual/PT_Capsule") as Node3D).visible and not (p.get_node("Visual/PT_FrontMarker") as Node3D).visible, "PT capsule + front marker hidden")
	var sk := v.model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D if v.model != null else null
	check(sk != null and sk.get_bone_count() == 53, "Skeleton3D with 53 bones")
	var errs := v.validate_clips()
	check(errs.is_empty() and v.missing_clips.is_empty(), "all %d mapped clips exist in the imported glb %s" % [v.clip_names.size(), errs])
	check(v.clip_names["jump_loop"] == "A_Jason_Jump_Air", "jump_loop slot -> A_Jason_Jump_Air")
	var ap := v.animation_player
	var loops_ok := true
	for slot in ["idle", "walk", "run", "sprint", "crouch_idle", "crouch_walk", "jump_loop", "aim_idle", "aim_walk_fwd"]:
		loops_ok = loops_ok and ap.has_animation(v.clip_names[slot]) and ap.get_animation(v.clip_names[slot]).loop_mode == Animation.LOOP_LINEAR
	for slot in ["jump_start", "land"]:
		loops_ok = loops_ok and ap.has_animation(v.clip_names[slot]) and ap.get_animation(v.clip_names[slot]).loop_mode == Animation.LOOP_NONE
	check(loops_ok, "loop modes from the manifest: locomotion/air loop, jump_start/land play once")
	var m = JSON.parse_string(FileAccess.get_file_as_string(JASON_MANIFEST))
	var speeds := {}
	for a in m.get("animations", []):
		speeds[a["name"]] = float(a.get("speed_mps", 0.0))
	var sp_ok := true
	for slot in CharacterVisual.CLIP_SPEEDS:
		sp_ok = sp_ok and approx(speeds.get(v.clip_names[slot], -1.0), CharacterVisual.CLIP_SPEEDS[slot], 0.01)
	sp_ok = sp_ok and approx(speeds.get("A_Jason_Walk", -1), p.walk_speed, 0.01) and approx(speeds.get("A_Jason_Run", -1), p.run_speed, 0.01) \
		and approx(speeds.get("A_Jason_Sprint", -1), p.sprint_speed, 0.01) and approx(speeds.get("A_Jason_Aim_Pistol_Walk_F", -1), p.aim_move_speed, 0.01)
	check(sp_ok, "clip speeds (manifest speed_mps) = CLIP_SPEEDS = controller speeds")
	# Scale / height / feet.
	var aabb: Dictionary = m.get("aabb_godot", {})
	var h: float = aabb.get("size", [0, 0, 0])[1]
	check(approx(h, p.stand_height, 0.06) and approx(float(aabb.get("min", [0, 1, 0])[1]), 0.0, 0.005), "model height %.3f m vs collision 1.8 m, feet at y = 0 (manifest AABB)" % h)
	check(v.model.scale.is_equal_approx(Vector3.ONE) and v.model.position.is_equal_approx(Vector3.ZERO), "model unscaled at the Visual origin (1 u = 1 m)")
	var col := p.get_node("CollisionShape3D") as CollisionShape3D
	check(col.shape is CylinderShape3D and approx((col.shape as CylinderShape3D).radius, 0.35, 0.001) and approx((col.shape as CylinderShape3D).height, 1.8, 0.001), "collision stays the TD-011 cylinder r 0.35 h 1.8")
	await seconds(1.0)
	var feet := minf(_bone_pos(sk, "LeftToes").y, _bone_pos(sk, "RightToes").y) - p.global_position.y
	var ankle := minf(_bone_pos(sk, "LeftFoot").y, _bone_pos(sk, "RightFoot").y) - p.global_position.y
	var head := _bone_pos(sk, "Head").y - p.global_position.y
	check(feet > -0.03 and feet < 0.08 and ankle > 0.0 and ankle < 0.15, "idle pose: toes %.3f m / ankles %.3f m above the floor" % [feet, ankle])
	check(head > 1.45 and head < 1.8, "idle pose: head bone at %.2f m" % head)
	# Weapon on the hand socket.
	var wctrl := p.get_node("WeaponController") as PlayerWeaponController
	var w := wctrl.weapon
	var sock := w.get_parent() as Node3D
	var ba := sock.get_parent() as BoneAttachment3D
	check(sock.name == "SOCKET_RightHand_Weapon" and ba != null and ba.bone_name == "RightHand", "weapon attached to SOCKET_RightHand_Weapon (BoneAttachment3D RightHand)")
	check(w.global_position.distance_to(_bone_pos(sk, "RightHand")) < 0.2, "weapon within 0.2 m of the right hand (%.3f m)" % w.global_position.distance_to(_bone_pos(sk, "RightHand")))
	# AnimationTree states driven by the controller, and the skeleton really moves.
	var tree := v.animation_tree
	var leg_idle := _bone_rot(sk, "LeftUpperLeg")
	check(approx(float(tree.get("parameters/loco/blend_position")), 0.0, 0.05) and float(tree.get("parameters/aim/blend_amount")) < 0.05 and float(tree.get("parameters/air/blend_amount")) < 0.05, "idle: loco 0, aim 0, air 0")
	Input.action_press("move_forward")
	Input.action_press("walk")
	await seconds(1.0)
	check(approx(float(tree.get("parameters/loco/blend_position")), p.walk_speed, 0.1), "walk: loco blend %.2f (1.4)" % float(tree.get("parameters/loco/blend_position")))
	Input.action_release("walk")
	await seconds(1.0)
	var bp_run := float(tree.get("parameters/loco/blend_position"))
	var hips := _bone_pos(sk, "Hips") - p.global_position
	var leg_run := _bone_rot(sk, "LeftUpperLeg")
	check(approx(bp_run, p.run_speed, 0.1), "run: loco blend %.2f (3.5)" % bp_run)
	check(leg_idle.angle_to(leg_run) > deg_to_rad(5.0), "skeleton pose changes idle -> run: LeftUpperLeg %.1f deg (tree drives SK_Jason)" % rad_to_deg(leg_idle.angle_to(leg_run)))
	check(Vector2(hips.x, hips.z).length() < 0.3, "in-place clips: hips stay over the body (%.2f m)" % Vector2(hips.x, hips.z).length())
	Input.action_press("sprint")
	await seconds(1.0)
	check(approx(float(tree.get("parameters/loco/blend_position")), p.sprint_speed, 0.15), "sprint: loco blend %.2f (6.0)" % float(tree.get("parameters/loco/blend_position")))
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await seconds(1.0)
	await tap("jump")
	var jumped := bool(tree.get("parameters/jump/active"))
	await seconds(0.3)
	check(jumped and float(tree.get("parameters/air/blend_amount")) > 0.5, "jump: jump_start OneShot + air blend (Jump_Air) %.2f" % float(tree.get("parameters/air/blend_amount")))
	var landed_fire := false
	for i in 90:
		await frames(1)
		landed_fire = landed_fire or bool(tree.get("parameters/land/active"))
	check(landed_fire and p.is_on_floor(), "land OneShot fires on landing")
	Input.action_press("aim")
	await seconds(0.8)
	check(float(tree.get("parameters/aim/blend_amount")) > 0.95, "aim: aim blend %.2f" % float(tree.get("parameters/aim/blend_amount")))
	Input.action_release("aim")
	await seconds(0.5)
	# Negative control: a wrong clip name must be detected.
	var v2 := CharacterVisual.new()
	v2.clip_names["jump_loop"] = "A_Jason_Jump_Loop"
	scene.add_child(v2)
	v2.set_model(load(JASON))
	await frames(2)
	var neg := v2.validate_clips()
	check(neg.size() == 2 and v2.missing_clips.has("jump_loop"), "NEGATIVE: A_Jason_Jump_Loop is reported (missing + _Loop suffix) %s" % neg)
	v2.queue_free()
	await despawn(scene)

