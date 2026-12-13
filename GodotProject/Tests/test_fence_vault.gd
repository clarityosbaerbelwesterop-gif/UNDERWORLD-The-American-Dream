extends SceneTree
## Quick test: verify vault behavior against actual SM_LA_Fence_Chainlink asset
## Fence height = 2.025m (above vault_max_height=1.1m) -> should NOT vault

const HZ := 60.0
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func seconds(s: float) -> void:
	for i in int(s * HZ):
		await physics_frame

func _initialize() -> void:
	_run()

func _run() -> void:
	var root = get_root()
	# Load the fence scene
	var fence_scene = load("res://Assets/Environment/LA/SM_LA_Fence_Chainlink/SM_LA_Fence_Chainlink.glb")
	var fence_instance = fence_scene.instantiate()
	root.add_child(fence_instance)
	
	# Find collision shape in the instantiated scene
	await seconds(0.2)
	_find_collision(fence_instance, 0)
	
	# Now test vault against a simple box fence at 2.025m height
	var tall_fence = StaticBody3D.new()
	var tf_shape = CollisionShape3D.new()
	tf_shape.shape = BoxShape3D.new()
	tf_shape.shape.size = Vector3(3.0, 2.025, 0.1)
	tall_fence.add_child(tf_shape)
	tall_fence.global_position = Vector3(0, 2.025/2, -3)
	tall_fence.collision_layer = 1
	root.add_child(tall_fence)
	
	var player_scene = load("res://Scenes/Player/Player.tscn")
	var player = player_scene.instantiate()
	player.global_position = Vector3(0, 0, 0)
	root.add_child(player)
	
	await seconds(0.5)
	
	var vaulted_count = 0
	player.vaulted.connect(func(h): vaulted_count += 1)
	
	# Press jump to attempt vault over 2.025m fence
	player.input_event(InputEventKey.new().setup(KEY_SPACE, true))
	await seconds(2.0)
	
	# The fence is 2.025m tall, vault_max_height is 1.1m -> should NOT vault
	check(vaulted_count == 0, "Did not vault over 2.025m fence (correct - exceeds 1.1m max)")
	
	# Test with a 1.0m box (should vault)
	tall_fence.queue_free()
	
	var box = StaticBody3D.new()
	var box_shape = CollisionShape3D.new()
	box_shape.shape = BoxShape3D.new()
	box_shape.shape.size = Vector3(2.0, 1.0, 1.0)
	box.add_child(box_shape)
	box.global_position = Vector3(0, 0.5, -3)
	box.collision_layer = 1
	root.add_child(box)
	
	player.global_position = Vector3(0, 0, 0)
	await seconds(0.5)
	player.input_event(InputEventKey.new().setup(KEY_SPACE, true))
	await seconds(2.0)
	
	check(vaulted_count == 1, "Vaulted over 1.0m box (correct)")
	
	_finalize()

func _find_collision(node: Node, depth: int) -> void:
	if depth > 4:
		return
	if node is CollisionObject3D:
		print("[GPTEST] Found collision object: ", node.name, " type: ", node.get_class())
		for child in node.get_children():
			if child is CollisionShape3D:
				var shape = child.shape
				if shape:
					if shape is ConvexPolygonShape3D:
						var bbox = shape.get_bounding_box()
						print("[GPTEST]   Collision bbox: ", bbox, " height: ", bbox.size.y)
					else:
						if shape.has_method("get_aabb"):
							var aabb = shape.get_aabb()
							print("[GPTEST]   Collision AABB: ", aabb, " height: ", aabb.size.y)
	for child in node.get_children():
		_find_collision(child, depth + 1)

func _finalize() -> void:
	if failures.size() == 0:
		print("[GPTEST] ALL CHECKS PASSED")
	else:
		print("[GPTEST] FAILURES: ", failures)
	quit(failures.size())
