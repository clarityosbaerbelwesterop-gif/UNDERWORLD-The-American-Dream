extends SceneTree
## Asset-free WaterVolume proof of concept. Not loaded by any world or shipping script.
## Headless Godot: --path Tests/fixtures/water_volume --script res://test_water_volume_probe.gd

class PrototypeWater extends Area3D:
	const HALF_WIDTH := 4.0
	const HALF_DEPTH := 4.0
	const FLOOR_Y := -8.0
	const BODY_RADIUS := 0.5
	const LINEAR_DRAG := 3.0
	var enabled := true
	var wet: Dictionary = {}

	func _ready() -> void:
		collision_layer = 0
		collision_mask = 1
		var bounds := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.0 * HALF_WIDTH, -FLOOR_Y, 2.0 * HALF_DEPTH)
		bounds.shape = box
		bounds.position.y = FLOOR_Y * 0.5
		add_child(bounds)

	func _physics_process(_dt: float) -> void:
		wet.clear()
		if not enabled:
			return
		var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
		for node in get_overlapping_bodies():
			var body := node as RigidBody3D
			if body == null:
				continue
			var p := to_local(body.global_position)
			# The broadphase can overlap a trailing edge after a body's center exits.
			if absf(p.x) >= HALF_WIDTH or absf(p.z) >= HALF_DEPTH or p.y < FLOOR_Y:
				continue
			var fraction := clampf((BODY_RADIUS - p.y) / (2.0 * BODY_RADIUS), 0.0, 1.0)
			if fraction <= 0.0:
				continue
			wet[body.get_instance_id()] = fraction
			# A deliberately simple rigid-sphere model: neutral at half submergence.
			# This is not a floatation model for vehicles, characters or boats.
			var buoyancy := Vector3.UP * 2.0 * gravity * fraction
			var drag := -body.linear_velocity * LINEAR_DRAG * fraction
			body.apply_central_force(body.mass * (buoyancy + drag))

var failed := 0

func _initialize() -> void:
	run.call_deferred()

func sphere(at: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.position = at
	body.can_sleep = false
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = PrototypeWater.BODY_RADIUS
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)
	return body

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func check(ok: bool, message: String) -> void:
	print("[WATER] ", "PASS " if ok else "FAIL ", message)
	failed += 0 if ok else 1

func run() -> void:
	var water := PrototypeWater.new()
	water.enabled = not OS.get_cmdline_user_args().has("--no-water-force")
	root.add_child(water)
	var floating := sphere(Vector3(0, 2.5, 0))
	var dry := sphere(Vector3(7, 2.5, 0))
	var key := floating.get_instance_id()
	await frames(12)
	check(not water.wet.has(key) and absf(floating.linear_velocity.y - dry.linear_velocity.y) < 0.05,
		"above water, gravity matches dry control and no extra force applies")
	var immersed := false
	for i in range(120):
		if water.wet.has(key):
			immersed = true
			break
		await physics_frame
	check(immersed and not water.wet.has(dry.get_instance_id()), "crossing the surface engages only the wet rigid body")
	await frames(300)
	check(absf(floating.global_position.y) < 0.25 and absf(floating.linear_velocity.y) < 0.35
		and dry.global_position.y < -10.0,
		"buoyancy settles near the surface while dry control continues to fall")
	print("[WATER] float_y=", floating.global_position.y, " float_vy=", floating.linear_velocity.y,
		" dry_y=", dry.global_position.y)
	floating.apply_central_impulse(Vector3(2.0, 0, 0))
	await frames(30)
	check(water.wet.has(key) and floating.linear_velocity.x > 0.25 and floating.linear_velocity.x < 1.5,
		"contact drag slows a horizontal impulse while still submerged")
	floating.apply_central_impulse(Vector3(18.0, 0, 0))
	var outside := false
	for i in range(120):
		if floating.global_position.x > PrototypeWater.HALF_WIDTH + PrototypeWater.BODY_RADIUS:
			outside = true
			break
		await physics_frame
	var exit_y := floating.global_position.y
	await frames(25)
	check(outside and not water.wet.has(key) and floating.global_position.y < exit_y - 0.45
		and floating.linear_velocity.y < -2.0,
		"leaving the lateral boundary removes water forces and gravity takes over")
	print("[WATER] exit_y=", exit_y, " final_y=", floating.global_position.y,
		" final_vy=", floating.linear_velocity.y)
	quit(0 if failed == 0 else 1)
