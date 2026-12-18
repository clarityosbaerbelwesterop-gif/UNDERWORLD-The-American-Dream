extends SceneTree
## The editor can report success when exporting broken .tres files. Load the
## resources and verify the actual slots, including the packed ORM texture.
const TILES := {
	4: ["Asphalt_Worn", "Asphalt_Patch"],
	3: ["Sidewalk_Slab", "Stucco_Cream", "Stucco_Peach", "Stucco_Sand", "Stucco_Mint", "Concrete_Wall", "Roof_Gravel", "Roof_Tile"],
	2: ["Curb_Granite", "Brick_Red", "Brick_NY"],
	1: ["Window_Frame", "Window_Glass_Dirty", "Metal_Painted", "CarPaint_Base"]
}

func _initialize() -> void:
	var failures := 0
	for meters: int in TILES:
		for id: String in TILES[meters]:
			var base := "res://Assets/Materials/Own/MAT_%s/MAT_%s" % [id, id]
			var mat := load(base + ".tres") as ORMMaterial3D
			var scale := 1.0 / meters
			var ok := mat != null and mat.normal_enabled and mat.uv1_scale.is_equal_approx(Vector3(scale, scale, 1.0)) and mat.uv2_scale.is_equal_approx(Vector3.ONE)
			if ok:
				ok = _bound(mat.albedo_texture, base + "_albedo.png") and _bound(mat.normal_texture, base + "_normal.png") and _bound(mat.orm_texture, base + "_orm.png")
			print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", id, " PBR maps and UV scale")
			if not ok:
				failures += 1
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func _bound(tex: Texture2D, path: String) -> bool:
	return tex != null and tex.resource_path == path and tex.get_width() > 0
