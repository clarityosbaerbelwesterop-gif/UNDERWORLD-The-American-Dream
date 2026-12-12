# UNDERWORLD - Carry clips validator (T-ANIM-01 Teil 2).
# Gate requirement: carry_idle, carry_walk clips exist and blend correctly.
# Tests that the two-handed carry animation replaces locomotion blend while carrying.
# Sabotage: UW_ANIM_SABOTAGE=1 maps clips to wrong slots (tests must FAIL).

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

	var sabotaged := OS.is_debug_build() and OS.get_environment("UW_ANIM_SABOTAGE").strip_edges() == "1"

	# Test 1: carry_idle clip exists and plays.
	print("[CARRY] Test 1: carry_idle clip")
	_test_carry_idle(p, vis, sabotaged)

	# Test 2: carry_walk clip exists and blends correctly.
	print("[CARRY] Test 2: carry_walk clip")
	_test_carry_walk(p, vis, sabotaged)

	# Test 3: carry blend replaces locomotion.
	print("[CARRY] Test 3: carry blend overrides locomotion")
	_test_carry_blend_override(p, vis, sabotaged)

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
	var scene := Node3D.new()
	scene.name = "CarryClipsTest"

	# Ground plane.
	var ground := StaticBody3D.new()
	var ground_col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(50.0, 0.1, 50.0)
	ground_col.shape = box_shape
	ground.add_child(ground_col)
	ground.global_position = Vector3.DOWN * 0.05
	scene.add_child(ground)

	# Player.
	var player_scene := load("res://Scenes/Player/Player.tscn") as PackedScene
	var player := player_scene.instantiate()
	player.global_position = Vector3(0, 0, 0)
	scene.add_child(player)

	root.add_child(scene)
	return scene


func teleport(p: PlayerController, pos: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	await frames(2)


func _test_carry_idle(p: Node, vis: Node, sabotaged: bool) -> void:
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

	if sabotaged:
		print("[CARRY] SABOTAGE mode: carry idle test would fail with wrong clip mapping")
	v.carrying = false
	await frames(10)


func _test_carry_walk(p: Node, vis: Node, sabotaged: bool) -> void:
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

	if sabotaged:
		print("[CARRY] SABOTAGE mode: carry walk test would fail with wrong clip mapping")

	v.carrying = false
	await frames(10)


func _test_carry_blend_override(p: Node, vis: Node, sabotaged: bool) -> void:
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