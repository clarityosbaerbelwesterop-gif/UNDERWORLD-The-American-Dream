extends SceneTree
## Independent L10 round-45 review: vault against real imported open-world assets.
## Not part of test_*.gd auto-discovery; run explicitly with --script.

const PLAYER := "res://Scenes/Player/Player.tscn"
const CHAINLINK := "res://Assets/Environment/LA/SM_LA_Fence_Chainlink/SM_LA_Fence_Chainlink.glb"
const HZ := 60.0

var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(cond: bool, msg: String) -> void:
	if cond:
		print("[GPTEST][PASS] ", msg)
	else:
		print("[GPTEST][FAIL] ", msg)
		failures.append(msg)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func seconds(s: float) -> void:
	await frames(int(round(s * HZ)))

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(1)
	Input.action_release(action)
	await frames(1)

func release_all() -> void:
	Input.action_release("move_forward")
	Input.action_release("jump")

func _box(name: String, size: Vector3, center: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = center
	body.add_child(collision)
	root.add_child(body)
	return body

func _spawn_player(pos: Vector3) -> PlayerController:
	var player := (load(PLAYER) as PackedScene).instantiate() as PlayerController
	root.add_child(player)
	player.global_position = pos
	player.velocity = Vector3.ZERO
	return player

func _count_colliders(n: Node) -> int:
	var count := 1 if n is CollisionShape3D and (n as CollisionShape3D).shape != null else 0
	for child in n.get_children():
		count += _count_colliders(child)
	return count

func _spawn_vehicle(id: String, pos: Vector3) -> Vehicle:
	var car := (load("res://Scenes/Vehicles/VH_Sedan_01.tscn") as PackedScene).instantiate() as Vehicle
	if id != "VH_Sedan_01":
		var data := car.data.duplicate() as VehicleData
		data.id = id
		data.model_scene = load("res://Assets/Vehicles/%s/%s.glb" % [id, id]) as PackedScene
		car.data = data
	car.freeze = true
	root.add_child(car)
	car.global_position = pos
	return car

func _test_chainlink() -> void:
	print("[GPTEST] == real SM_LA_Fence_Chainlink collider blocks vault")
	var fence := (load(CHAINLINK) as PackedScene).instantiate() as Node3D
	root.add_child(fence)
	fence.position = Vector3(0, 0, -3)
	await frames(3)
	check(_count_colliders(fence) > 0, "real chainlink GLB contains collision (%d shapes)" % _count_colliders(fence))
	var player := _spawn_player(Vector3(0, 0, -2.0))
	var vaults: Array = []
	var jumps := [0]
	player.vaulted.connect(func(h): vaults.append(h))
	player.jumped.connect(func(): jumps[0] += 1)
	Input.action_press("move_forward")
	await seconds(0.6)
	var near_z := player.global_position.z
	await tap("jump")
	var max_y := 0.0
	for i in 120:
		await frames(1)
		max_y = maxf(max_y, player.global_position.y)
	release_all()
	await frames(5)
	print("[GPTEST] CHAINLINK near_z=%.3f final=%s max_y=%.3f vaults=%s jumps=%d" % [near_z, player.global_position, max_y, vaults, jumps[0]])
	check(vaults.is_empty(), "real 2.025m chainlink is not vaulted (vaults=%d)" % vaults.size())
	check(jumps[0] == 1, "chainlink jump input remains a normal jump (%d)" % jumps[0])
	check(player.global_position.z > -2.95, "player remains on near side of real chainlink (z=%.3f)" % player.global_position.z)
	check(max_y < 1.15, "normal jump stays below chainlink top (max_y=%.3f)" % max_y)
	player.queue_free()
	fence.queue_free()
	await frames(3)

func _test_vehicle(id: String) -> void:
	print("[GPTEST] == real %s front/hood collider" % id)
	var car := _spawn_vehicle(id, Vector3(0, 0, -7))
	await frames(3)
	check(car.assembly_errors.is_empty(), "%s real Vehicle scene assembles without errors: %s" % [id, car.assembly_errors])
	check(car.collision_shape != null and car.collision_layer == 8, "%s authored UCX collider is on Vehicles layer 4" % id)
	var player := _spawn_player(Vector3(0, 0, -3.5))
	var vaults: Array = []
	var jumps := [0]
	player.vaulted.connect(func(h): vaults.append(h))
	player.jumped.connect(func(): jumps[0] += 1)
	Input.action_press("move_forward")
	await seconds(0.8)
	var near := player.global_position
	var ledge := player._probe_vault_ledge(Vector3(0, 0, -1))
	print("[GPTEST] %s near=%s probe=%s" % [id, near, ledge])
	await tap("jump")
	var max_y := near.y
	var min_z := near.z
	for i in 150:
		await frames(1)
		max_y = maxf(max_y, player.global_position.y)
		min_z = minf(min_z, player.global_position.z)
	release_all()
	await frames(5)
	print("[GPTEST] %s final=%s max_y=%.3f min_z=%.3f vaults=%s jumps=%d" % [id, player.global_position, max_y, min_z, vaults, jumps[0]])
	check(vaults.size() == 1, "%s front/hood produces exactly one vault (got %d)" % [id, vaults.size()])
	check(vaults.size() == 1 and vaults[0] >= 0.48 and vaults[0] <= 1.12, "%s measured vault height is in 0.5–1.1m range: %s" % [id, vaults])
	check(jumps[0] == 0, "%s vault input does not become a normal jump (%d)" % [id, jumps[0]])
	check(min_z < near.z - 0.10 and max_y > 0.75, "%s body moves onto the real hood collider (min_z=%.3f max_y=%.3f)" % [id, min_z, max_y])
	player.queue_free()
	car.queue_free()
	await frames(3)

func _run() -> void:
	await frames(2)
	_box("Floor", Vector3(40, 1, 40), Vector3(0, -0.5, 0))
	await _test_chainlink()
	await _test_vehicle("VH_Sedan_01")
	await _test_vehicle("VH_Muscle_01")
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for failure in failures:
			print("[GPTEST]   - ", failure)
		quit(1)
