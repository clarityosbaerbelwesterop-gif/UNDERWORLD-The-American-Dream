extends SceneTree
## T-LOOK-06. Run with UW_SURFACE_SABOTAGE=1 to bypass the shader on real batches.
var failures := 0

func check(ok: bool, label: String) -> void:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", label)
	if not ok:
		failures += 1

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	for city: String in ["LA", "NY"]:
		WorldLayout.set_city(city)
		var surfaces := preload("res://Scripts/game/street_surfaces.gd").new()
		surfaces.set_wetness(0.7)
		surfaces.set_quality(0)
		var meshes := {}
		var materials := {}
		var paint_ok := true
		var shared := true
		for coord in [Vector2i(1, 2), Vector2i(2, 1)]:
			var cell := (load(WorldLayout.cell_path(coord)) as PackedScene).instantiate() as Node3D
			surfaces.prepare(cell)
			root.add_child(cell)
			for batch in cell.get_node("Streets").get_children():
				if not batch is MultiMeshInstance3D:
					continue
				var mesh: Mesh = batch.multimesh.mesh
				var source := load(WorldLayout.cell_dir() + "Shared/" + String(batch.name).trim_prefix("MM_") + ".mesh") as Mesh
				shared = shared and meshes.get(batch.name, mesh) == mesh
				meshes[batch.name] = mesh
				for i in mesh.get_surface_count():
					var old := source.surface_get_material(i)
					var mat := mesh.surface_get_material(i)
					if mat is ShaderMaterial and mat.resource_name.begins_with("M_Street_"):
						shared = shared and materials.get(mat.resource_name, mat) == mat
						materials[mat.resource_name] = mat
						paint_ok = paint_ok and old is StandardMaterial3D and old.resource_path.contains("M_World_")
					else:
						paint_ok = paint_ok and old == mat
			cell.free()
		check(materials.size() == 2, city + " asphalt and sidewalk use the street shader")
		check(paint_ok and shared, city + " shared mesh variants, unchanged markings and source materials")
		for mat: ShaderMaterial in materials.values():
			var label := city + " " + mat.resource_name
			var base := mat.get_shader_parameter("base_map") as Texture2D
			var normal := mat.get_shader_parameter("grain_map") as Texture2D
			check(base != null and normal != null and base.resource_path.contains("Materials/Own/") and normal.resource_path.contains("Materials/Own/"), label + " uses own maps")
			check(is_equal_approx(mat.get_shader_parameter("wetness"), 0.7) and not mat.get_shader_parameter("detailed"), label + " streamed in during rain on Low")
		surfaces.set_quality(2)
		surfaces.set_wetness(0.0)
		for mat: ShaderMaterial in materials.values():
			check(is_zero_approx(mat.get_shader_parameter("wetness")) and mat.get_shader_parameter("detailed"), city + " dries and updates high detail live")
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
