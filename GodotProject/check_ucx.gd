extends SceneTree

func _initialize():
	var scene = load("res://Assets/Environment/LA/SM_LA_Bldg_Hangar/SM_LA_Bldg_Hangar.glb")
	var inst = scene.instantiate()
	root.add_child(inst)
	await physics_frame
	await physics_frame
	
	print("=== All nodes in imported hangar scene ===")
	_print_tree(inst, 0)
	
	print("\n=== UCX StaticBody3D nodes ===")
	var ucx_bodies = inst.find_children("UCX_*", "StaticBody3D", true, false)
	print("Found %d UCX StaticBody3D nodes" % ucx_bodies.size())
	for b in ucx_bodies:
		print("  %s: layer=%d mask=%d children=%d" % [b.name, b.collision_layer, b.collision_mask, b.get_child_count()])
		for c in b.get_children():
			if c is CollisionShape3D:
				print("    CollisionShape3D: shape=%s" % c.shape.get_class() if c.shape != null else "null")
	
	print("\n=== All StaticBody3D nodes ===")
	var all_bodies = inst.find_children("*", "StaticBody3D", true, false)
	print("Found %d StaticBody3D nodes" % all_bodies.size())
	for b in all_bodies:
		print("  %s: layer=%d" % [b.name, b.collision_layer])
	
	quit(0)

func _print_tree(node, depth):
	var indent = "  " * depth
	print("%s%s (%s)" % [indent, node.name, node.get_class()])
	for c in node.get_children():
		_print_tree(c, depth + 1)
