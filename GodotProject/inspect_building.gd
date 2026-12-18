extends SceneTree

func _initialize() -> void:
	var p := "res://Assets/Environment/LA/SM_LA_Bldg_Apartment4F/SM_LA_Bldg_Apartment4F.glb"
	var ps := load(p) as PackedScene
	var n := ps.instantiate()
	print("[INSPECT] root=", n.name, " type=", n.get_class())
	_print_tree(n, 0)
	n.free()
	quit(0)

func _print_tree(n: Node, d: int) -> void:
	if d > 3:
		return
	for c in n.get_children():
		var extra := ""
		if c is CollisionShape3D:
			extra = " shape=" + str((c as CollisionShape3D).shape)
		if c is StaticBody3D:
			extra = " collision_layer=" + str((c as StaticBody3D).collision_layer)
		print("[INSPECT] ", "  ".repeat(d), c.name, " (", c.get_class(), ")", extra)
		_print_tree(c, d + 1)
