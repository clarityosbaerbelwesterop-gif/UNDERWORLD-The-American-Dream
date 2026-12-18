extends SceneTree
## Verify coverage, pane coordinates and shared materials on the saved buildings.
## UW_WINDOWS_SABOTAGE=1 leaves the original glass and must fail in both cities.
## UW_WINDOWS_SABOTAGE=grime drops the shared ORM from every window material.
var failures := 0

func check(ok: bool, label: String) -> void:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", label)
	if not ok:
		failures += 1

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	for city in ["LA", "NY"]:
		WorldLayout.set_city(city)
		var windows := preload("res://Scripts/game/city_windows.gd").new()
		windows.set_night(1.0)
		windows.set_quality(0)
		var seen := {}
		var total := 0
		var covered := 0
		var reused := true
		var mapped := true
		var setup_us := 0
		for z in WorldLayout.CELLS:
			for x in WorldLayout.CELLS:
				var scene := load(WorldLayout.cell_path(Vector2i(x, z))) as PackedScene
				var cell := scene.instantiate() as Node3D
				var start := Time.get_ticks_usec()
				windows.prepare(cell)
				setup_us += Time.get_ticks_usec() - start
				for building in cell.get_node("Buildings").get_children():
					total += 1
					var has_glass := false
					for node in building.find_children("*", "MeshInstance3D", true, false):
						var mi := node as MeshInstance3D
						for i in mi.mesh.get_surface_count():
							var mat := mi.get_active_material(i) as ShaderMaterial
							if mat == null or mat.shader != windows.GLASS:
								continue
							has_glass = true
							var key := Vector2i(mi.mesh.get_instance_id() & 0x7fffffff, i)
							if seen.has(key):
								reused = reused and seen[key] == mat
								continue
							seen[key] = mat
							var lookup := mat.get_shader_parameter("panes") as Texture2D
							mapped = mapped and lookup != null and lookup.get_width() == mi.mesh.surface_get_array_len(i)
							mapped = mapped and mi.mesh.surface_get_material(i) is BaseMaterial3D
							mapped = mapped and is_equal_approx(mat.get_shader_parameter("night"), 1.0) and not mat.get_shader_parameter("detailed")
					if has_glass:
						covered += 1
				cell.free()
		print("[GPTEST][INFO] %s window setup across 16 cells %.2f ms" % [city, setup_us / 1000.0])
		check(covered > 0 and covered >= total * 0.75, "%s buildings with window glass %d/%d" % [city, covered, total])
		check(reused and not seen.is_empty() and seen.size() < covered, "%s shared variants (%d)" % [city, seen.size()])
		var grime := load(windows.GRIME_PATH) as Texture2D
		check(grime != null and not seen.is_empty() and seen.values().all(func(mat): return mat.get_shader_parameter("grime") == grime),
			city + " glass shares the imported window ORM texture")
		check(mapped and not seen.is_empty(), city + " pane data and low quality at night, original materials intact")
		windows.set_night(0.0)
		windows.set_quality(2)
		check(not seen.is_empty() and seen.values().all(func(mat): return is_zero_approx(mat.get_shader_parameter("night")) and mat.get_shader_parameter("detailed")), city + " daylight and high detail applied live")
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
