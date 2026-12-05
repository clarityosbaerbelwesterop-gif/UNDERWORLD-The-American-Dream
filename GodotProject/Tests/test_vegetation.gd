extends SceneTree
## T-VEG-01 - vegetation set + terrain scatter.
##   * the 3 vegetation assets import (bush x2, oak) with a mesh and <= 1200 triangles each
##   * TerrainTile.scatter() grows >= 800 plants on TR_LA_SanArdo, reproducibly (same seed = same count)
##   * every plant stands on the ground (within 0.5 m of the heightfield) and none grows on rock
## Negative control: UW_VEG_SABOTAGE=1 lifts every instance 3 m before the ground check -> FAIL.
const TERRAIN := "res://Assets/Environment/LA/TR_LA_SanArdo/TR_LA_SanArdo.glb"
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run()

func _run() -> void:
	print("[GPTEST] == vegetation (T-VEG-01)")
	for id in TerrainTile.VEGETATION:
		var m := TerrainTile._veg_mesh(id)
		var tris := 0
		if m != null:
			for si in m.get_surface_count():
				tris += (m.surface_get_arrays(si)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		check(m != null and tris > 100 and tris <= 1200, "%s imports (%d tris)" % [id, tris])
	var t := (load(TERRAIN) as PackedScene).instantiate() as Node3D
	root.add_child(t)
	TerrainTile.setup(t, "TR_LA_SanArdo")
	var n1 := TerrainTile.scatter(t, "TR_LA_SanArdo", 7)
	check(n1 >= 800, "scatter grows %d plants (>= 800)" % n1)
	var t2 := (load(TERRAIN) as PackedScene).instantiate() as Node3D
	root.add_child(t2)
	var n2 := TerrainTile.scatter(t2, "TR_LA_SanArdo", 7)
	check(n1 == n2, "same seed, same scatter (%d == %d)" % [n1, n2])
	t2.free()
	for i in 3:
		await physics_frame
	var space := t.get_world_3d().direct_space_state
	var splat := (load("res://Assets/Environment/LA/TR_LA_SanArdo/T_TR_LA_SanArdo_Splat.png") as Texture2D).get_image()
	if splat.is_compressed():
		splat.decompress()
	var lift := 3.0 if OS.is_debug_build() and OS.get_environment("UW_VEG_SABOTAGE") == "1" else 0.0
	var floating := 0
	var on_rock := 0
	var checked := 0
	for mmi in t.find_children("Scatter_*", "MultiMeshInstance3D", true, false):
		var pts: PackedVector3Array = (mmi as MultiMeshInstance3D).get_meta("uw_points", PackedVector3Array())
		check(pts.size() == (mmi as MultiMeshInstance3D).multimesh.instance_count, "%s: points recorded (%d)" % [mmi.name, pts.size()])
		for i in range(0, pts.size(), 9):
			var p := pts[i] + Vector3(0, lift, 0)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0.01, 200, 0.013), p + Vector3(0.01, -200, 0.013)))
			if hit.is_empty() or absf((hit.position as Vector3).y - p.y) > 0.5:
				floating += 1
			var u := p.x / 512.0 + 0.5
			var v := p.z / 512.0 + 0.5
			if splat.get_pixel(int(u * (splat.get_width() - 1)), int(v * (splat.get_height() - 1))).g > 0.25:
				on_rock += 1
			checked += 1
	check(checked > 50 and floating == 0, "every sampled plant stands on the ground (%d of %d off)" % [floating, checked])
	check(on_rock == 0, "no plant on rock (%d)" % on_rock)
	t.queue_free()
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)
