extends SceneTree
## T-MIS-07 - conversations: the camera cuts with the lines, stays on one side, keeps walls and signs out
## of the way, and the people move their mouths, heads and hands. Everything is back to normal afterwards.
## Negative control: UW_TALK_SABOTAGE=mute (faces still) | stiff (bodies still) | still (no cuts) |
## blind (camera positions untested)
const HZ := 60
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_words()
	_cast()
	await _wall()
	await _scene()
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)

func _words() -> void:
	print("[GPTEST] == words to mouth shapes")
	var keys := FaceTalk.sounds("Bob, move!").map(func(s): return s[0])
	check(keys[0] == "mm" and keys.has("oh") and keys.has("ff") and keys[-1] == "", "lips close on B, round on O, bite on V, rest at the end %s" % str(keys))

func _cast() -> void:
	print("[GPTEST] == everybody with lines has a face")
	var bodies := {}
	for file in DirAccess.get_files_at("res://Data/Missions"):
		if file.get_extension() != "json":
			continue
		for m: Dictionary in (JSON.parse_string(FileAccess.get_file_as_string("res://Data/Missions/" + file)) as Dictionary).get("missions", []):   # film_beats.json has none
			var speakers := {}
			var people: Array = m.get("set", []).duplicate()
			for o: Dictionary in m.get("objectives", []):
				if o.has("cam_on"):
					speakers[o.cam_on] = true
				people.append_array(o.get("spawn", []))
			for e: Dictionary in people:
				if speakers.has(e.get("name")) and e.has("body"):
					bodies[e.body] = true
	bodies["SK_Jason"] = true
	for body: String in bodies:
		var model := (load("res://Assets/Characters/%s/%s.glb" % [body, body]) as PackedScene).instantiate()
		root.add_child(model)
		var talk := FaceTalk.of(model)
		var missing := PackedStringArray()
		for sound: String in FaceTalk.SHAPES:
			for shape: String in FaceTalk.SHAPES[sound]:
				if not talk._meshes.any(func(m): return m[1].has(shape)):
					missing.append(shape)
		check(missing.is_empty() and talk._meshes.any(func(m): return m[1].has("eyeBlinkLeft")), "%s: %d meshes with shapes, missing %s" % [body, talk._meshes.size(), str(missing)])
		model.free()

func _person(at: Vector3, yaw: float) -> Node3D:
	var n := (load("res://Assets/Characters/SK_NPC_Sam/SK_NPC_Sam.glb") as PackedScene).instantiate() as Node3D
	root.add_child(n)
	n.global_position = at
	n.rotation.y = yaw
	return n

func _wall() -> void:
	print("[GPTEST] == a sign and a wall in the way")
	var a := _person(Vector3.ZERO, 0.0)
	var b := _person(Vector3(0, 0, 2.2), PI)
	var body := StaticBody3D.new()
	for spot: Array in [[Vector3(-1.1, 1.5, 1.1), Vector3(0.1, 3.0, 6.0)], [Vector3(0.6, 1.6, -0.25), Vector3(1.0, 0.8, 0.1)]]:
		var c := CollisionShape3D.new()
		c.shape = BoxShape3D.new()
		(c.shape as BoxShape3D).size = spot[1]
		c.position = spot[0]
		body.add_child(c)
	root.add_child(body)
	var cam := Camera3D.new()
	root.add_child(cam)
	await ticks(3)
	var d := DialogueDirector.roll(cam, a, b, 4)
	var blocked := 0
	for i in 4:
		d.line(i % 2 == 0, "A line of ordinary length for this shot.", 3.0)
		for k in 20:
			await physics_frame
		var subject := DialogueDirector.head_of(a if d.on_hero else b)
		if d.shot == DialogueDirector.Shot.BOTH:
			subject = DialogueDirector.head_of(b)
		var ray := PhysicsRayQueryParameters3D.create(subject, cam.global_position, 1)
		if not cam.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			blocked += 1
	check(blocked == 0, "%d of 4 shots have something between lens and face" % blocked)
	for n: Node in [cam, a, b, body]:
		n.free()

func _scene() -> void:
	print("[GPTEST] == Sam at the hangar")
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await ticks(10)
	var st := w.get_node("Story") as StoryMissions
	w.player.global_position = st.marker.global_position + Vector3(0, 0.3, 0)
	for i in 400:
		await physics_frame
		if st.manager != null and st.manager.state == MissionManager.State.RUNNING:
			break
	var sam := st.set_root.get_node("Sam") as Node3D
	w.player.global_position = sam.global_position + Vector3(1.8, 0.3, 0.6)
	for i in 600:
		await physics_frame
		if is_instance_valid(st.director):
			break
	check(is_instance_valid(st.director), "the conversation is directed")
	if not is_instance_valid(st.director):
		return
	var d := st.director
	var mouth := {true: 0.0, false: 0.0}
	var wrong := 0.0
	var turned := 0.0
	var hand := 0.0
	var sides := {}
	var shots := {}
	var talks := {true: FaceTalk.of(w.player), false: FaceTalk.of(sam)}
	var spent := 0
	while spent < 40 * HZ and is_instance_valid(d) and is_instance_valid(st.dialogue_cam) and st._dialogue_return == null:
		spent += 1
		await physics_frame
		await process_frame
		if not is_instance_valid(d):
			break
		var jason_speaks: bool = st._line[0] == "Jason"
		for hero: bool in talks:
			var t: FaceTalk = talks[hero]
			var open := 0.0
			for m: Array in t._meshes:
				if m[1].has("viseme_aa"):
					for s in ["viseme_aa", "viseme_O", "viseme_E", "viseme_PP"]:
						open = maxf(open, (m[0] as MeshInstance3D).get_blend_shape_value(m[1][s]))
			mouth[hero] = maxf(mouth[hero], open)
			if st._line[1] != "" and hero != jason_speaks and not t.speaking and d._since > 1.0:
				wrong = maxf(wrong, open)
			turned = maxf(turned, absf(t._turn.x))
			hand = maxf(hand, t._hand)
		shots[d.shot] = true
		var a := DialogueDirector.head_of(w.player)
		var b := DialogueDirector.head_of(sam)
		var line := Vector2(b.x - a.x, b.z - a.z)
		var eye := Vector2(st.dialogue_cam.global_position.x - a.x, st.dialogue_cam.global_position.z - a.z)
		sides[signf(line.cross(eye))] = true
	check(spent > 4 * HZ and spent < 40 * HZ, "it lasts as long as its lines and ends (%.1f s)" % (float(spent) / HZ))
	check(mouth[true] > 0.3 and mouth[false] > 0.3, "both mouths move (Jason %.2f, Sam %.2f)" % [mouth[true], mouth[false]])
	check(wrong < 0.12, "the listener keeps quiet (%.2f)" % wrong)
	check(turned > 0.02 or hand > 0.2, "heads turn and a hand comes up (%.2f rad, %.2f)" % [turned, hand])
	check(shots.size() >= 2, "%d kinds of shot" % shots.size())
	check(sides.size() == 1, "the camera never crosses the line")
	await ticks(120)
	check(st.dialogue_cam == null and w.player.input_enabled, "the game goes on")
	check(w.player.find_children("*", "FaceTalk", true, false).is_empty() and sam.find_children("*", "FaceTalk", true, false).is_empty(), "nobody keeps a talker")
	w.queue_free()
	await ticks(3)
