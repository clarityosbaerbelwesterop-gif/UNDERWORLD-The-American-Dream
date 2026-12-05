extends SceneTree

func _initialize() -> void:
	var ps := load("res://Assets/Vehicles/VH_Sedan_01/VH_Sedan_01.glb") as PackedScene
	var root := ps.instantiate()
	for c in root.get_children():
		_walk(c, 1)
	quit(0)

func _walk(n: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	var extra := ""
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		extra = " vr_begin=%.1f vr_end=%.1f vr_margin=%.1f" % [
			mi.visibility_range_begin, mi.visibility_range_end, mi.visibility_range_end_margin]
		var ex = mi.get_meta("extras", null)
		if ex is Dictionary:
			extra += " extras=%s" % str(ex).substr(0, 120)
	print(pad, n.name, extra)
	for c in n.get_children():
		_walk(c, depth + 1)
