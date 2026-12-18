# UNDERWORLD - headless gameplay tests for vault-lite (T-GP-01b).
# Run (via Tests/run_gameplay_tests.sh, which imports first so class_names resolve):
#   godot --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_vault.gd
# Sabotage (debug builds only, TD-020): UW_VAULT_SABOTAGE=1 must make the fence test FAIL (rc=1).
#
# Arena built in code (metres, player faces -Z = camera forward, like PT_PlayerTestRange):
#   Floor      40 x 40, top at y = 0
#   Fence_100  4.0 x 1.0 x 0.6 box at z = -3.0  -> near face z = -2.70, top y = 1.0, far face z = -3.30
#   Fence_110  4.0 x 1.1 x 0.6 box at (8, z = -5.0) -> near face z = -4.70, top y = 1.1 (upper vault boundary)
#   Wall_200   4.0 x 2.0 x 0.5 box at z = -8.0  -> near face z = -7.75, top y = 2.0
# Acceptance (TASK_BOARD T-GP-01b): the 1.0 m fence is crossed with a jump input, the 2 m wall is not.
# Rework (l10-review.md): the collision volume must CLEAR the obstacle top while it overlaps the
# obstacle footprint (asserted per frame), and the 1.1 m upper vault boundary is tested directly.
extends SceneTree

const PLAYER := "res://Scenes/Player/Player.tscn"
const HZ := 60.0
const REQUIRED_ACTIONS := ["move_forward", "move_back", "move_left", "move_right", "sprint",
	"walk", "crouch", "jump", "aim", "fire", "reload", "interact", "enter_vehicle"]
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

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(1)
	Input.action_release(action)
	await frames(1)

func _box(name: String, size: Vector3, center: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = name
	b.collision_layer = 1  # World
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = size
	cs.position = center
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	(mi.mesh as BoxMesh).size = size
	mi.position = center
	b.add_child(mi)
	root.add_child(b)
	return b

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

func _spawn_player() -> PlayerController:
	var p := (load(PLAYER) as PackedScene).instantiate() as PlayerController
	root.add_child(p)
	return p

func _teleport(p: PlayerController, pos: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	await frames(2)

func _run_all() -> void:
	await frames(2)
	_box("Floor", Vector3(40, 1, 40), Vector3(0, -0.5, 0))
	_box("Fence_100", Vector3(4, 1.0, 0.6), Vector3(0, 0.5, -3.0))
	_box("Fence_110", Vector3(4, 1.1, 0.6), Vector3(8, 0.55, -5.0))
	_box("Wall_200", Vector3(4, 2.0, 0.5), Vector3(0, 1.0, -8.0))
	await frames(2)
	await test_fence_vault()
	await test_fence_110_boundary()
	await test_wall_blocks()
	await test_open_jump_stays_jump()
	_done = true
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[GPTEST]   - ", f)
		quit(1)

## Per-frame collision-clearance assertion (l10-review.md rework): while the player's
## collision volume overlaps the obstacle footprint, the feet must be above the obstacle
## top. box = {"x": [min,max], "y": [min,max], "z": [min,max]} of the solid obstacle.
func _count_penetrations(p: PlayerController, box: Dictionary) -> Dictionary:
	var c := p.global_position
	var r: float = p.capsule_radius
	var h: float = p.stand_height
	var x_overlap: float = minf(c.x + r, box["x"][1]) - maxf(c.x - r, box["x"][0])
	var z_overlap: float = minf(c.z + r, box["z"][1]) - maxf(c.z - r, box["z"][0])
	# Capsule origin is at feet (TD-004), so capsule spans [c.y, c.y + h].
	# Feet are at c.y, head at c.y + h.
	var y_overlap: float = minf(c.y + h, box["y"][1]) - maxf(c.y, box["y"][0])
	var res := {"violations": 0, "min_feet": 99.0}
	if x_overlap > 0.02 and z_overlap > 0.02 and y_overlap > 0.02:
		res["violations"] = 1
		# Feet are at c.y (capsule origin = feet). Check if feet are above obstacle top.
		res["min_feet"] = c.y
	return res

## Acceptance: the 1.0 m fence is crossed with a jump input.
func test_fence_vault() -> void:
	print("[GPTEST] == 1.0 m fence vaulted with jump input (T-GP-01b)")
	var p := _spawn_player()
	await frames(5)
	# Dummy model WITH the vault clip: proves the A_Jason_Vault one-shot is wired to the vault.
	p.visual.set_model(_dummy_model([CharacterVisual.VAULT_CLIP]))
	await frames(2)
	var clips: Array[String] = []
	p.visual.one_shot_played.connect(func(c): clips.append(c))
	var vaults: Array = []
	p.vaulted.connect(func(h): vaults.append(h))
	var jumps := [0]
	p.jumped.connect(func(): jumps[0] += 1)
	await _teleport(p, Vector3(0, 0, -2.2))
	Input.action_press("move_forward")
	await seconds(0.4)  # walk into the fence, stop at its face
	var z_face: float = p.global_position.z
	check(z_face > -2.75 and z_face < -2.2, "stopped at the fence face (z=%.2f)" % z_face)
	var fence := {"x": [-2.0, 2.0], "y": [0.0, 1.0], "z": [-3.30, -2.70]}
	await tap("jump")
	var max_y := 0.0
	var violations := 0
	var min_feet := 99.0
	for i in 150:  # 2.5 s: vault, land on the ledge, walk off the far side, drop to the floor
		await frames(1)
		max_y = maxf(max_y, p.global_position.y)
		var pen := _count_penetrations(p, fence)
		violations += pen["violations"]
		min_feet = minf(min_feet, pen["min_feet"])
	Input.action_release("move_forward")
	await frames(10)
	check(vaults.size() == 1, "vaulted signal emitted exactly once (%d)" % vaults.size())
	check(vaults.size() == 1 and approx(vaults[0], 1.0, 0.05), "vault height = fence top 1.0 m (got %s)" % [vaults])
	check(jumps[0] == 0, "a vault is not a normal jump (jumped=%d)" % jumps[0])
	check(max_y >= 0.95, "body was on the ledge top during the vault (max y=%.2f)" % max_y)
	check(violations == 0, "collision volume clears the 1.0 m fence, never intersects it (violations=%d, min feet while overlapping=%.2f)" % [violations, min_feet])
	check(p.global_position.z < -4.0, "crossed the fence (far face z=-3.30, now z=%.2f)" % p.global_position.z)
	check(p.global_position.y < 0.05, "back on the floor past the fence (y=%.2f)" % p.global_position.y)
	check(clips.has(CharacterVisual.VAULT_CLIP), "A_Jason_Vault one-shot played on vault (%s)" % [clips])
	check(not p.is_dead(), "player alive")
	release_all()
	p.queue_free()
	await frames(2)

## Boundary (l10-review.md): the 1.1 m upper vault limit is vaulted directly.
func test_fence_110_boundary() -> void:
	print("[GPTEST] == 1.1 m fence (upper vault boundary) vaulted with jump input")
	var p := _spawn_player()
	await frames(5)
	var vaults: Array = []
	p.vaulted.connect(func(h): vaults.append(h))
	var jumps := [0]
	p.jumped.connect(func(): jumps[0] += 1)
	await _teleport(p, Vector3(8, 0, -4.0))
	Input.action_press("move_forward")
	await seconds(0.4)  # walk into the 1.1 m fence, stop at its near face (z = -4.70)
	var fence := {"x": [6.0, 10.0], "y": [0.0, 1.1], "z": [-5.30, -4.70]}
	await tap("jump")
	var violations := 0
	var min_feet := 99.0
	for i in 150:
		await frames(1)
		var pen := _count_penetrations(p, fence)
		violations += pen["violations"]
		min_feet = minf(min_feet, pen["min_feet"])
	Input.action_release("move_forward")
	await frames(10)
	check(vaults.size() == 1, "1.1 m fence vaulted exactly once (%d)" % vaults.size())
	check(vaults.size() == 1 and approx(vaults[0], 1.1, 0.05), "vault height = 1.1 m boundary (got %s)" % [vaults])
	check(jumps[0] == 0, "boundary vault is not a normal jump (jumped=%d)" % jumps[0])
	check(violations == 0, "collision volume clears the 1.1 m fence (violations=%d, min feet while overlapping=%.2f)" % [violations, min_feet])
	check(p.global_position.z < -5.6, "crossed the 1.1 m fence (far face z=-5.30, now z=%.2f)" % p.global_position.z)
	check(p.global_position.y < 0.05, "back on the floor past the 1.1 m fence (y=%.2f)" % p.global_position.y)
	release_all()
	p.queue_free()
	await frames(2)

## Acceptance: the 2 m wall is NOT crossed - the jump stays a normal jump and the wall blocks.
func test_wall_blocks() -> void:
	print("[GPTEST] == 2.0 m wall not vaulted (T-GP-01b)")
	var p := _spawn_player()
	await frames(5)
	var vaults: Array = []
	p.vaulted.connect(func(h): vaults.append(h))
	var jumps := [0]
	p.jumped.connect(func(): jumps[0] += 1)
	await _teleport(p, Vector3(0, 0, -7.0))
	Input.action_press("move_forward")
	await seconds(0.8)  # walk into the wall, stop at its face (near face z = -7.75)
	check(p.global_position.z > -7.6, "stopped at the wall face (z=%.2f)" % p.global_position.z)
	await tap("jump")
	var max_y := 0.0
	for i in 100:  # 1.67 s: full jump + landing
		await frames(1)
		max_y = maxf(max_y, p.global_position.y)
	Input.action_release("move_forward")
	await frames(10)
	check(vaults.is_empty(), "no vault on a 2 m wall (vaults=%d)" % vaults.size())
	check(jumps[0] == 1, "the input stayed a normal jump (jumped=%d)" % jumps[0])
	check(max_y < 1.15, "jump apex below the wall top (max y=%.2f < 2.0)" % max_y)
	check(p.global_position.z > -7.7, "never crossed the wall (z=%.2f, near face -7.75)" % p.global_position.z)
	check(p.global_position.y < 0.05, "landed back on the near side (y=%.2f)" % p.global_position.y)
	release_all()
	p.queue_free()
	await frames(2)

## In open ground a jump must stay a jump (no phantom vault).
func test_open_jump_stays_jump() -> void:
	print("[GPTEST] == open-ground jump unchanged")
	var p := _spawn_player()
	await frames(5)
	var vaults: Array = []
	p.vaulted.connect(func(h): vaults.append(h))
	var jumps := [0]
	p.jumped.connect(func(): jumps[0] += 1)
	await _teleport(p, Vector3(10, 0, 5))
	await tap("jump")
	var peak := 0.0
	for i in 90:
		await frames(1)
		peak = maxf(peak, p.global_position.y)
	check(jumps[0] == 1 and vaults.is_empty(), "jump in the open = jump, no vault (jumped=%d vaults=%d)" % [jumps[0], vaults.size()])
	check(approx(peak, p.jump_height, 0.12), "jump apex %.2f m (target %.2f)" % [peak, p.jump_height])
	check(p.is_on_floor(), "landed again")
	release_all()
	p.queue_free()
	await frames(2)
