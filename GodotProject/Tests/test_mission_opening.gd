extends SceneTree
## T-MIS-07 - Dead Drop begins with pictures: street, Marco, Jason, each with a free view, the name of the
## mission on screen, the read-outs out of the way. It ends by itself or with the first key of the player,
## and leaves the game exactly as it was. The mission's own clock does not change.
## Negative control: UW_OPENING_SABOTAGE=stay (keys do not end it, the camera is not given back)
const HZ := 60
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame

func _initialize() -> void:
	_run.call_deferred()

func _level() -> Node:
	var level := (load("res://Scenes/Levels/LA_CallowayAve.tscn") as PackedScene).instantiate()
	root.add_child(level)
	await ticks(20)
	return level

func _run() -> void:
	print("[GPTEST] == left alone")
	var level := await _level()
	var m := level.find_children("*", "MissionManager", true, false)[0] as MissionManager
	m.save_slot = ""
	m.start()
	var player := level.get_node("Player") as PlayerController
	var o := MissionOpening.dead_drop(m)
	check(o != null and root.get_camera_3d() == o.cam, "the opening has the picture")
	check(level.get_node_or_null("MissionCard") != null, "the title card is up")
	var hud := level.find_children("*", "HUD", true, false)
	await ticks(5)
	if not hud.is_empty():
		check((hud[0] as HUD).ammo_label.modulate.a == 0.0 and (hud[0] as HUD).subtitle_label.is_visible_in_tree(), "read-outs away, the line stays")
	var seen := {}
	var blocked := 0
	var mouth := 0.0
	var marco_off := 0.0
	for i in 12 * HZ:
		await process_frame
		if not is_instance_valid(o) or o.is_queued_for_deletion():
			break
		seen[o.shot] = true
		var to: Vector3 = o.shots[o.shot].aim
		var q := PhysicsRayQueryParameters3D.create(to + (o.cam.global_position - to).normalized() * 0.3, o.cam.global_position, 1)
		if o.shots[o.shot].what == "friend":
			marco_off = maxf(marco_off, to.distance_to(DialogueDirector.head_of(m.ally)))
		blocked += int(not o.cam.get_world_3d().direct_space_state.intersect_ray(q).is_empty())
		if is_instance_valid(o._speaker):
			for e: Array in o._speaker._meshes:
				if e[1].has("viseme_aa"):
					mouth = maxf(mouth, (e[0] as MeshInstance3D).get_blend_shape_value(e[1]["viseme_aa"]))
	check(seen.size() == 3, "three pictures (%d)" % seen.size())
	check(blocked == 0, "no wall in front of the lens (%d frames)" % blocked)
	check(marco_off < 0.25, "the lens finds Marco in his seat (%.2f m off)" % marco_off)
	check(mouth > 0.2, "Marco talks (%.2f)" % mouth)
	await ticks(3)
	check(not is_instance_valid(o) and player.camera_rig.camera.current, "it ends and gives the camera back")
	var ahead := -player.camera_rig.camera.global_basis.z
	check(ahead.dot(player.visual.global_basis.z) > 0.5, "the game starts behind Jason")
	check(player.input_enabled and (hud.is_empty() or (hud[0] as HUD).ammo_label.modulate.a == 1.0), "controls and read-outs are back")
	level.free()
	await ticks(3)

	print("[GPTEST] == the player wants to go")
	level = await _level()
	m = level.find_children("*", "MissionManager", true, false)[0] as MissionManager
	m.save_slot = ""
	Input.action_press("ui_accept")          # still held from the menu
	m.start()
	o = MissionOpening.dead_drop(m)
	await ticks(20)
	check(is_instance_valid(o) and not o.is_queued_for_deletion(), "the key that left the menu does not skip it")
	Input.action_release("ui_accept")
	await ticks(3)
	Input.action_press("move_forward")
	await ticks(4)
	player = level.get_node("Player")
	check((not is_instance_valid(o)) and player.camera_rig.camera.current, "the first step ends it")
	check(m.current_index == 0 and m.state == MissionManager.State.RUNNING, "the call goes on")
	Input.action_release("move_forward")
	level.free()
	await ticks(2)
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)
