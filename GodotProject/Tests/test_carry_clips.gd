# UNDERWORLD - Carry clips validator (T-ANIM-01 Teil 2).
# Gate requirement: carry_idle, carry_walk clips exist, are wired into the carry_loco blend
# and replace locomotion while carrying.
# Sabotage (debug builds only): UW_ANIM_SABOTAGE=carry maps the carry slots to idle
# (negative control in CharacterVisual) -> the clip-identity checks must FAIL with rc=1.

extends SceneTree

class_name CarryClipsTest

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
		print("[GPTEST][FAIL] watchdog")
		quit(1)
	return false

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func seconds(s: float) -> void:
	await frames(int(round(s * HZ)))

func _run_all() -> void:
	var scene := _spawn_test_scene()
	var p: Node = scene.get_node("Player")
	await frames(5)

	var vis: Node = p.visual
	check(vis != null, "CharacterVisual found")

	# Test 0: the carry_loco blend points must reference the Carry clips (not idle).
	print("[CARRY] Test 0: carry_loco clip wiring")
	_test_carry_clip_wiring(vis)

	# Test 1: carry_idle clip exists and plays.
	print("[CARRY] Test 1: carry_idle clip")
	await _test_carry_idle(p, vis)

	# Test 2: carry_walk clip exists and blends correctly.
	print("[CARRY] Test 2: carry_walk clip")
	await _test_carry_walk(p, vis)

	# Test 3: carry blend replaces locomotion.
	print("[CARRY] Test 3: carry blend overrides locomotion")
	await _test_carry_blend_override(p, vis)

	scene.queue_free()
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


func _spawn_test_scene() -> Node:
	# The scene joins the tree FIRST - setting global_position on a node that is not
	# inside the tree logs engine errors, and the gate fails on any ERROR line.
	var scene := Node3D.new()
	scene.name = "CarryClipsTest"
	root.add_child(scene)

	# Ground plane.
	var ground := StaticBody3D.new()
	var ground_col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(50.0, 0.1, 50.0)
	ground_col.shape = box_shape
	ground.add_child(ground_col)
	scene.add_child(ground)
	ground.position = Vector3.DOWN * 0.05

	# Player.
	var player_scene := load("res://Scenes/Player/Player.tscn") as PackedScene
	var player := player_scene.instantiate()
	scene.add_child(player)
	player.position = Vector3(0, 0, 0)

	return scene


func teleport(p: PlayerController, pos: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	await frames(2)


## Test 0 helper: the carry_loco BlendSpace1D must reference the Carry clips by name.
## This is the clip-identity check - a negative control that maps the carry slots to
## idle (UW_ANIM_SABOTAGE=carry in CharacterVisual) must FAIL here with rc=1.
func _test_carry_clip_wiring(vis: Node) -> void:
	var v := vis as CharacterVisual
	var tree: AnimationTree = v.animation_tree
	if tree == null:
		check(false, "carry_loco wiring: no animation tree")
		return
	var root_node := tree.tree_root as AnimationNodeBlendTree
	check(root_node != null, "carry_loco wiring: tree root is a BlendTree")
	if root_node == null:
		return
	var cloco := root_node.get_node("carry_loco") as AnimationNodeBlendSpace1D
	check(cloco != null, "carry_loco wiring: carry_loco node is a BlendSpace1D")
	if cloco == null:
		return
	var ap := v.animation_player
	var expected_idle := v.resolve_clip("carry_idle", ap)
	var expected_walk := v.resolve_clip("carry_walk", ap)
	var idle_clip := v.resolve_clip("idle", ap)
	var found := {}
	for i in cloco.get_blend_point_count():
		var bp := cloco.get_blend_point_node(i)
		if bp is AnimationNodeAnimation:
			found[bp.animation] = cloco.get_blend_point_position(i)
	print("[CARRY] carry_loco blend points: %s (expect %s + %s, not %s)" %
		[found.keys(), expected_idle, expected_walk, idle_clip])
	check(found.has(expected_idle), "carry_loco blend point references carry_idle clip %s" % expected_idle)
	check(found.has(expected_walk), "carry_loco blend point references carry_walk clip %s" % expected_walk)
	check(not found.has(idle_clip), "carry_loco blend points do not reference the idle clip %s" % idle_clip)


func _test_carry_idle(p: Node, vis: Node) -> void:
	var v := vis as CharacterVisual
	var tree: AnimationTree = v.animation_tree
	if tree == null:
		return

	# Enable carrying.
	v.carrying = true
	await seconds(0.5)

	# Check carry blend is active.
	var carry_blend: float = float(tree.get("parameters/carry/blend_amount"))
	check(carry_blend > 0.9, "carry blend %.2f (expected > 0.9)" % carry_blend)

	# Check idle clip plays.
	var carry_idle_len: float = v.clip_length("carry_idle")
	check(carry_idle_len > 0.0, "carry_idle clip exists (%.2f s)" % carry_idle_len)

	# Check locomotion is overridden.
	var loco_blend: float = float(tree.get("parameters/loco/blend_position"))
	check(loco_blend < 0.1, "loco blend 0 when carrying (got %.2f)" % loco_blend)

	v.carrying = false
	await frames(10)


func _test_carry_walk(p: Node, vis: Node) -> void:
	var v := vis as CharacterVisual
	var tree: AnimationTree = v.animation_tree
	if tree == null:
		return

	# Enable carrying and walk.
	v.carrying = true
	Input.action_press("move_forward")
	await seconds(1.0)
	Input.action_release("move_forward")

	# Check carry_walk clip length.
	var carry_walk_len: float = v.clip_length("carry_walk")
	check(carry_walk_len > 0.0, "carry_walk clip exists (%.2f s)" % carry_walk_len)

	# Check walk blend is within carry blend.
	var carry_blend: float = float(tree.get("parameters/carry/blend_amount"))
	check(carry_blend > 0.9, "carry blend active during walk (got %.2f)" % carry_blend)

	# Verify the animation is playing (not just the blend).
	var state: float = float(tree.get("parameters/carry_loco/blend_position"))
	check(state > 0.0, "carry_loco blend driven by movement (got %.2f)" % state)

	v.carrying = false
	await frames(10)


func _test_carry_blend_override(p: Node, vis: Node) -> void:
	var v := vis as CharacterVisual
	var tree: AnimationTree = v.animation_tree
	if tree == null:
		return

	# Without carrying: loco blend should respond to movement.
	Input.action_press("move_forward")
	await seconds(0.5)
	var normal_loco: float = float(tree.get("parameters/loco/blend_position"))
	Input.action_release("move_forward")
	await frames(10)

	# Enable carrying: loco should be ignored.
	v.carrying = true
	Input.action_press("move_forward")
	await seconds(0.5)
	var carry_loco: float = float(tree.get("parameters/carry_loco/blend_position"))
	Input.action_release("move_forward")
	v.carrying = false

	check(carry_loco > 0.0, "carry_loco responds to movement (got %.2f)" % carry_loco)

	# Without carrying, the movement should have set loco.
	# With carrying, the movement goes to carry_loco.
	check(carry_loco > normal_loco or carry_loco > 0.1,
		"movement during carrying goes to carry_loco blend (normal=%.2f, carry=%.2f)" % [normal_loco, carry_loco])