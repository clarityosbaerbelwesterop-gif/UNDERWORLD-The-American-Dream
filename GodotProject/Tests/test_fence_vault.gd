extends SceneTree
## Quick test: verify vault behavior against actual SM_LA_Fence_Chainlink asset
## Fence height = 2.025m (above vault_max_height=1.1m) -> should NOT vault

const PLAYER := "res://Scenes/Player/Player.tscn"
const HZ := 60.0
const WATCHDOG_FRAMES := 60 * 60

var failures: Array[String] = []
var _frames := 0
var _done := false

func check(cond: bool, msg: String) -> void:
	if cond:
		print("[GPTEST][PASS] ", msg)
	else:
		print("[GPTEST][FAIL] ", msg)
		failures.append(msg)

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
	Input.action_release("move_forward")
	Input.action_release("move_back")
	Input.action_release("move_left")
	Input.action_release("move_right")
	Input.action_release("jump")

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(1)
	Input.action_release(action)
	await frames(1)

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
	get_root().add_child(b)
	return b

func _spawn_player() -> PlayerController:
	var p := (load(PLAYER) as PackedScene).instantiate() as PlayerController
	get_root().add_child(p)
	return p

func _teleport(p: PlayerController, pos: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	await frames(2)

func _dummy_model(extra_clips: Array) -> PackedScene:
	var m := Node3D.new()
	m.name = "PT_DummyModel"
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	m.add_child(ap)
	ap.owner = m
	var lib := AnimationLibrary.new()
	for c in CharacterVisual.CLIP_NAMES.values() + extra_clips:
		var a := Animation.new()
		a.length = 0.6
		a.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(c, a)
	ap.add_animation_library("", lib)
	var ps := PackedScene.new()
	ps.pack(m)
	m.free()
	return ps

func _run_all() -> void:
	await frames(2)
	
	# Floor
	_box("Floor", Vector3(40, 1, 40), Vector3(0, -0.5, 0))
	
	# Test 1: 2.025m fence (SM_LA_Fence_Chainlink height) - should NOT vault
	var fence_2025 = _box("Fence_2025", Vector3(4, 2.025, 0.1), Vector3(0, 2.025/2, -3.0))
	await frames(2)
	await test_tall_fence_blocks(fence_2025)
	fence_2025.queue_free()
	await frames(2)
	
	# Test 2: 1.0m fence - should vault
	var fence_100 = _box("Fence_100", Vector3(4, 1.0, 0.6), Vector3(0, 0.5, -3.0))
	await frames(2)
	await test_fence_vault(fence_100)
	fence_100.queue_free()
	await frames(2)
	
	# Test 3: Car hood height (~1.385m) - should NOT vault
	# Car hood spans z=[-9, -5], player at z=-2.2 walks to face at z=-5
	var car_hood = _box("Car_Hood", Vector3(2.0, 1.385, 4.0), Vector3(0, 1.385/2, -7.0))
	await frames(2)
	await test_car_hood_blocks(car_hood)
	car_hood.queue_free()
	await frames(2)
	
	# Test 4: 1.1m boundary - should vault
	var fence_110 = _box("Fence_110", Vector3(4, 1.1, 0.6), Vector3(0, 0.55, -3.0))
	await frames(2)
	await test_fence_110_boundary(fence_110)
	fence_110.queue_free()
	await frames(2)
	
	_done = true
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[GPTEST]   - ", f)
		quit(1)

func test_tall_fence_blocks(fence: StaticBody3D) -> void:
	print("[GPTEST] == 2.025m fence (SM_LA_Fence_Chainlink) - should NOT vault")
	var p := _spawn_player()
	await frames(5)
	await _teleport(p, Vector3(0, 0, -2.2))
	var vaults: Array = []
	p.vaulted.connect(func(h): vaults.append(h))
	Input.action_press("move_forward")
	await seconds(0.4)
	tap("jump")
	await seconds(2.0)
	release_all()
	check(vaults.size() == 0, "Did not vault over 2.025m fence (correct - exceeds 1.1m max)")
	p.queue_free()
	await frames(2)

func test_fence_vault(fence: StaticBody3D) -> void:
	print("[GPTEST] == 1.0m fence - should vault")
	var p := _spawn_player()
	await frames(5)
	p.visual.set_model(_dummy_model([CharacterVisual.VAULT_CLIP]))
	await frames(2)
	var clips: Array[String] = []
	p.visual.one_shot_played.connect(func(c): clips.append(c))
	var vaults: Array = []
	p.vaulted.connect(func(h): vaults.append(h))
	await _teleport(p, Vector3(0, 0, -2.2))
	Input.action_press("move_forward")
	await seconds(0.4)
	tap("jump")
	await seconds(2.0)
	release_all()
	check(vaults.size() == 1, "Vaulted over 1.0m fence exactly once")
	check(vaults.size() == 1 and vaults[0] >= 0.98 and vaults[0] <= 1.02, "Vault height = 1.0m (got %s)" % [vaults])
	check("A_Jason_Vault" in clips, "A_Jason_Vault one-shot played on vault")
	p.queue_free()
	await frames(2)

func test_car_hood_blocks(car_hood: StaticBody3D) -> void:
	print("[GPTEST] == Car hood (1.385m) - should NOT vault")
	var p := _spawn_player()
	await frames(5)
	var vaults: Array = []
	p.vaulted.connect(func(h): vaults.append(h))
	await _teleport(p, Vector3(0, 0, -2.2))
	Input.action_press("move_forward")
	await seconds(0.4)
	# Debug: check what the vault probe sees
	var ledge = p._probe_vault_ledge(Vector3(0, 0, -1))
	if ledge:
		print("[GPTEST] DEBUG: Probe found ledge: height=%.2f, face=(%.2f,%.2f,%.2f)" % [ledge["height"], ledge["face"].x, ledge["face"].y, ledge["face"].z])
	else:
		print("[GPTEST] DEBUG: Probe found NO ledge")
	tap("jump")
	await seconds(2.0)
	release_all()
	check(vaults.size() == 0, "Did not vault over car hood (1.385m > 1.1m max) - got %d vaults" % vaults.size())
	p.queue_free()
	await frames(2)

func test_fence_110_boundary(fence: StaticBody3D) -> void:
	print("[GPTEST] == 1.1m fence (upper vault boundary) - should vault")
	var p := _spawn_player()
	await frames(5)
	var vaults: Array = []
	p.vaulted.connect(func(h): vaults.append(h))
	await _teleport(p, Vector3(0, 0, -2.2))
	Input.action_press("move_forward")
	await seconds(0.4)
	tap("jump")
	await seconds(2.0)
	release_all()
	check(vaults.size() == 1, "Vaulted over 1.1m boundary fence exactly once")
	check(vaults.size() == 1 and vaults[0] >= 1.08 and vaults[0] <= 1.12, "Vault height = 1.1m boundary (got %s)" % [vaults])
	p.queue_free()
	await frames(2)
