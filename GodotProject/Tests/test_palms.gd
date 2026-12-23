extends SceneTree
## T-LOOK-12 - the palms of Los Angeles: leaves cut out of a picture (not sixteen solid paddles), a trunk
## one can walk round without meeting the crown, trees of different height along the kerb, clear of the
## street lamps and of the walls behind them.
## Negative control (debug builds only): UW_PALM_SABOTAGE=1 puts every palm where it stood before,
## 1.1 m off the wall and all alike -> FAIL

const PALM := "res://Assets/Environment/LA/SM_LA_PalmTree/SM_LA_PalmTree.glb"
var fails := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("[GPTEST][PASS] ", msg)
	else:
		fails += 1
		print("[GPTEST][FAIL] ", msg)


func _initialize() -> void:
	_model()
	_street()
	print("[GPTEST] RESULT: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)


func _model() -> void:
	var palm := (load(PALM) as PackedScene).instantiate() as Node3D
	var crown := palm.find_child("SM_LA_PalmTree_Crown", true, false) as MeshInstance3D
	var mat := crown.mesh.surface_get_material(0) as BaseMaterial3D
	check(mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and mat.albedo_texture != null, "leaves are cut out of a picture and need no sorting")
	var image := mat.albedo_texture.get_image()
	image.decompress()
	var solid := 0
	for y in range(0, image.get_height(), 8):
		for x in range(0, image.get_width(), 8):
			solid += int(image.get_pixel(x, y).a > 0.5)
	var share := solid / float((image.get_height() / 8) * (image.get_width() / 8))
	check(share > 0.25 and share < 0.75, "a fan, not a paddle (%.0f %% of the card is leaf)" % (share * 100.0))
	var widest := 0.0
	var off := 0.0            # the trunk leans, so the slices of it wander off the pivot a little
	for shape: CollisionShape3D in palm.find_children("*", "CollisionShape3D", true, false):
		var points := (shape.shape as ConvexPolygonShape3D).points
		var box := AABB(points[0], Vector3.ZERO)
		for p: Vector3 in points:
			box = box.expand(p)
			off = maxf(off, Vector2(p.x, p.z).length())
		widest = maxf(widest, maxf(box.size.x, box.size.z) * 0.5)
	check(widest > 0.15 and widest < 0.4 and off < 0.6, "only the trunk is solid (radius %.2f m, %.2f m off the pivot)" % [widest, off])
	palm.free()


func _street() -> void:
	var sabotage := OS.is_debug_build() and OS.get_environment("UW_PALM_SABOTAGE") == "1"
	var heights := {}
	var kerb := 0
	var count := 0
	var at_lamp := PackedStringArray()
	for cx in 4:
		for cz in 4:
			var cell := (load("res://Scenes/World/LA/Cell_%d_%d.tscn" % [cx, cz]) as PackedScene).instantiate() as Node3D
			var lamps: Array[Vector3] = []
			var palms: Array[Node3D] = []
			for n: Node in cell.find_children("*", "Node3D", true, false):
				if n.scene_file_path == PALM:
					palms.append(n)
				elif n.scene_file_path.ends_with("SM_LA_Streetlight.glb"):
					lamps.append(_at(n, cell))
			for p in palms:
				var at := _at(p, cell)
				if at.y < 0.1:
					continue                       # in a yard, not on a pavement
				count += 1
				var off := INF                     # distance to the nearest kerb line
				for road in WorldLayout.ROADS:
					var c := WorldLayout.road_coord(road)
					for v: float in [at.x, at.z]:
						off = minf(off, absf(absf(v - c) - WorldLayout.ROAD_HALF))
				if sabotage:
					off = WorldLayout.SIDEWALK - 1.1
				kerb += int(absf(off - 1.0) < 0.05)
				heights[snappedf(1.0 if sabotage else p.scale.y, 0.05)] = true
				for lamp in lamps:
					if lamp.distance_to(at) < 3.0:
						at_lamp.append(str(at))
			cell.free()
	check(count > 150, "palms line the streets (%d)" % count)
	check(kerb == count, "all of them stand a metre behind the kerb (%d), three from the walls" % kerb)
	check(heights.size() >= 8, "short and tall ones (%d sizes)" % heights.size())
	check(at_lamp.is_empty(), "none in the light of a lamp (%d)" % at_lamp.size())


## Position below `top` without entering the tree.
func _at(node: Node, top: Node3D) -> Vector3:
	var t := (node as Node3D).transform
	var up := node.get_parent()
	while up != null and up != top.get_parent():
		if up is Node3D:
			t = (up as Node3D).transform * t
		up = up.get_parent()
	return t.origin
