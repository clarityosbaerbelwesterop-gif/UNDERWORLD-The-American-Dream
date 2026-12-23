extends SceneTree
## T-LOOK-11 / T-LVL-03 - the land between the houses is a surface, not a colour, in both cities and around the
## Dead Drop block; it takes the rain with the streets; and the garage of Dead Drop shows its own walls and
## furniture instead of grey boxes standing in front of them.
## Negative control: UW_SURFACE_SABOTAGE=1 (the lots miss the rain).
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for city in ["LA", "NY"]:
		var lots := 0
		var flat := PackedStringArray()
		var zones := {}
		var dry := 0
		var surfaces := preload("res://Scripts/game/street_surfaces.gd").new()
		for x in 4:
			for z in 4:
				var cell := (load("res://Scenes/World/%s/Cell_%d_%d.tscn" % [city, x, z]) as PackedScene).instantiate() as Node3D
				surfaces.prepare(cell)
				surfaces.set_wetness(0.8)
				for lot in cell.get_children():
					if not String(lot.name).begins_with("Lot_"):
						continue
					lots += 1
					var m := (lot as MeshInstance3D).material_override as ShaderMaterial
					if m == null or m.shader == null or m.get_shader_parameter("grain_map") == null:
						flat.append(lot.name)
						continue
					zones[m.resource_path.get_file()] = m.get_shader_parameter("tint")
					dry += int(float(m.get_shader_parameter("wetness") if m.get_shader_parameter("wetness") != null else 0.0) < 0.79)
				cell.free()
		surfaces.set_wetness(0.0)
		check(lots == 64 and flat.is_empty(), "%s: %d lots, none a flat colour %s" % [city, lots, flat])
		check(zones.size() == 4, "%s: each of the four districts has its own (%d)" % [city, zones.size()])
		check(dry == 0, "%s: rain wets the yards too (%d stay dry)" % [city, dry])
	var level := (load("res://Scenes/Levels/LA_CallowayAve.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(level)
	for i in 5:
		await physics_frame
	var g := (level.find_child("Bldg_GarageM01", true, false) as Node3D).global_position
	var grey := PackedStringArray()
	for n in level.get_node("BlockBuildings").get_children():
		if not String(n.name).begins_with("Garage_") or n is Light3D or String(n.name).contains("Pillar"):
			continue
		var models := n.find_children("Visual_*", "", true, false).size()
		var own := n.find_children("*", "MeshInstance3D", false, false).filter(func(m): return m.visible).size()
		if models == 0 or own > 0:
			grey.append(n.name)
	check(grey.is_empty(), "every cover in the garage is drawn by models %s" % grey)
	# from the middle of the room, the first thing hit on each side is the shell's own wall
	var space := level.get_world_3d().direct_space_state
	var hidden := PackedStringArray()
	for d in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0)]:
		var from := g + Vector3(0.6, 3.2, 0.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d * 9.0, 1))
		if hit.is_empty() or not (String(hit.collider.name).contains("GarageM01")):
			hidden.append("%s: %s" % [d, "nothing" if hit.is_empty() else String(hit.collider.name)])
	check(hidden.is_empty(), "the room is as big as it looks from outside %s" % hidden)
	var pkg := level.find_child("Pickup_Package", true, false) as Node3D
	var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(pkg.global_position + Vector3(0, 0.3, 0), pkg.global_position + Vector3(0, -0.3, 0), 1))
	check(not under.is_empty() and absf(under.position.y - pkg.global_position.y) < 0.06, "the package stands on the workbench, not in the air")
	# B-LVL-06: the last gunman stood where nobody in the garage could ever see him
	var man := level.find_child("Enemy_Wave2_2", true, false) as Node3D
	for i in 120:
		await physics_frame
	check(man.global_position.y > 7.0, "the gunman across the lane stands on his roof (%.1f m)" % man.global_position.y)
	var seen := 0
	for x in range(-5, 3):
		for z in [-1.5, 0.0, 1.5]:
			var eye := g + Vector3(x, 1.7, z)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, man.global_position + Vector3(0, 1.3, 0), 1))
			seen += int(hit.is_empty())
	check(seen >= 12, "and is in view from the front of the garage (%d of 24 places)" % seen)
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)
