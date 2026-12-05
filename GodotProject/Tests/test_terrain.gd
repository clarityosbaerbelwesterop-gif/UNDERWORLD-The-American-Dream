extends SceneTree
## T-TERR-01 - terrain tile contract (TR_LA_SanArdo).
##   * the tile imports at its size (~512 m) with the origin on its lowest point
##   * the splat map ships next to the tile (R dry, G rock, B grass, sum ~1) and all three
##     layers really occur (rock on steep flanks, grass in the valleys)
##   * MaterialPass swaps the *_TerrainSplat material for the splat shader with all 6 maps bound
##   * TerrainTile builds an exact HeightMapShape3D: a ray from above lands within 0.15 m of a mesh vertex
## Negative control: UW_LOOK_SABOTAGE=1 (material pass off) -> the shader check FAILS.
const TERRAIN := "res://Assets/Environment/LA/TR_LA_SanArdo/TR_LA_SanArdo.glb"
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run()

func _run() -> void:
	print("[GPTEST] == terrain (T-TERR-01)")
	var t := (load(TERRAIN) as PackedScene).instantiate() as Node3D
	root.add_child(t)
	MaterialPass.apply(t)
	var hm := TerrainTile.setup(t, "TR_LA_SanArdo")
	check(hm != null and (hm.get_child(0) as CollisionShape3D).shape is HeightMapShape3D, "TerrainTile built a HeightMapShape3D from T_TR_LA_SanArdo_Height.png")
	for i in 3:
		await physics_frame
	var mi: MeshInstance3D = null
	for c in t.find_children("SM_TR_LA_SanArdo*", "MeshInstance3D", true, false):
		if not String(c.name).contains("LOD"):
			mi = c
	check(mi != null, "render mesh SM_TR_LA_SanArdo present")
	if mi == null:
		quit(1)
		return
	var bb := mi.get_aabb()
	check(bb.size.x > 500 and bb.size.z > 500 and absf(bb.position.y) < 0.05, "tile %.0f x %.0f m, lowest point at y=%.2f" % [bb.size.x, bb.size.z, bb.position.y])
	var splat := load("res://Assets/Environment/LA/TR_LA_SanArdo/T_TR_LA_SanArdo_Splat.png") as Texture2D
	check(splat != null, "splat map T_TR_LA_SanArdo_Splat.png ships next to the tile")
	if splat != null:
		var img := splat.get_image()
		if img.is_compressed():
			img.decompress()
		var bad := 0
		var seen := Vector3.ZERO
		for y in range(0, img.get_height(), 8):
			for x in range(0, img.get_width(), 8):
				var c := img.get_pixel(x, y)
				if absf(c.r + c.g + c.b - 1.0) > 0.1:
					bad += 1
				if c.r > 0.5: seen.x += 1
				if c.g > 0.5: seen.y += 1
				if c.b > 0.5: seen.z += 1
		check(bad == 0, "splat weights sum to 1 (%d off)" % bad)
		check(seen.x > 0 and seen.y > 0 and seen.z > 0, "dry / rock / grass all present %s" % [seen])
	var sm := mi.get_surface_override_material(0) as ShaderMaterial
	var bound := 0
	if sm != null:
		for p in ["grass_d", "grass_n", "dry_d", "dry_n", "rock_d", "rock_n", "splat_map"]:
			if sm.get_shader_parameter(p) != null:
				bound += 1
	check(sm != null and bound == 7, "MaterialPass applied the splat shader (%d/7 maps)" % bound)
	var space := t.get_world_3d().direct_space_state
	var worst := 0.0
	var misses := 0
	var faces := mi.mesh.get_faces()
	for k in 40:
		var v := mi.global_transform * faces[(k * 997) % faces.size()] + Vector3(0.01, 0.0, 0.013)  # off the exact vertex
		if absf(v.x) > 250.0 or absf(v.z) > 250.0:
			continue                                  # skip the tile rim (rays along the skirt edge)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(v + Vector3.UP * 300.0, v + Vector3.DOWN * 300.0))
		if hit.is_empty():
			misses += 1
			continue
		worst = maxf(worst, absf((hit.position as Vector3).y - v.y))
	check(misses == 0 and worst < 0.15, "heightfield collision matches the render mesh (%d misses, worst %.3f m)" % [misses, worst])
	t.queue_free()
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)
