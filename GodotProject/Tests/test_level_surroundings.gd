extends SceneTree
## T-LVL-04 - Dead Drop's block stands in a city: eight pieces of Los Angeles around it, none of them reaching
## into the block, ground under every step, shops shut, and the mission's own navigation untouched.
## Negative control: UW_SURROUND_SABOTAGE=empty
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var level := (load("res://Scenes/Levels/LA_CallowayAve.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(level)
	for i in 20:
		await physics_frame
	var own_maps := level.find_children("*", "NavigationRegion3D", true, false).size()
	var s := LevelSurroundings.around(level)
	var began := Time.get_ticks_msec()
	while not s.done and Time.get_ticks_msec() - began < 60000:
		await process_frame
	for i in 5:
		await physics_frame
	check(s.placed == LevelSurroundings.RING.size(), "%d of %d pieces stand" % [s.placed, LevelSurroundings.RING.size()])
	check(level.find_children("*", "NavigationRegion3D", true, false).size() == own_maps, "the block keeps its own navigation map")
	var space := level.get_world_3d().direct_space_state
	# the block itself: two streets, two cross streets, sidewalks
	var inside := Rect2(-33, -86, 66, 172)
	var reach := PackedStringArray()
	var open := 0
	var shops := 0
	for cell in s.get_children():
		if not cell.has_node("Buildings"):
			continue
		for part in cell.get_node("Buildings").get_children():
			if inside.has_point(Vector2(part.global_position.x, part.global_position.z)):
				reach.append(part.name)
			if LevelSurroundings.DOORS.has(part.scene_file_path.get_file().get_basename()):
				shops += 1
				var door: Vector3 = LevelSurroundings.DOORS[part.scene_file_path.get_file().get_basename()]
				var out: Vector3 = part.global_transform * Vector3(0, 1.3, door.z + 2.0)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(out, part.global_transform * Vector3(0, 1.3, door.z - 2.0), 1))
				open += int(hit.is_empty())
	check(reach.is_empty(), "no city building inside the block %s" % str(reach))
	check(shops > 0 and open == 0, "%d walk-in shops, %d left open" % [shops, open])
	# what you see down each street, 4 m up: a building or a hill, not the end of the world
	var bare := 0
	for i in 24:
		var dir := Vector3(sin(TAU * i / 24.0), 0, cos(TAU * i / 24.0))
		var from := Vector3(0, 40, 0) + dir * 130.0
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 60.0, 1)).is_empty():
			bare += 1
	check(bare == 0, "ground all round, 130 m out (%d gaps)" % bare)
	var walls := 0
	for i in 36:
		var dir := Vector3(sin(TAU * i / 36.0), 0, cos(TAU * i / 36.0))
		var q := PhysicsRayQueryParameters3D.create(Vector3(0, 4, 0) + dir * 100.0, Vector3(0, 4, 0) + dir * 330.0, 1)
		walls += int(not space.intersect_ray(q).is_empty())
	check(walls >= 24, "houses beyond the block in %d of 36 directions" % walls)
	# and the block's inner rows
	var rows := 0
	for n in level.get_node("BlockBuildings").get_children():
		rows += int(String(n.name).begins_with("Bldg_Inner_") and String(n.name).ends_with("_Block"))
	check(rows == 12, "twelve houses between the two streets (%d)" % rows)
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)
