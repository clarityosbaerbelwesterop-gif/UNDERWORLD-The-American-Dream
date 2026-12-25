# UNDERWORLD - T-GP-06: a gunfight the player can read and survive (live QA F-4-7, F-5-1, F-4-8, F-5-3).
#   1 the Dead Drop ambush (men, guns and places read from the level) against a Jason who stands, walks sideways, uses cover
#   2 a hit is readable: direction edge, kick, sound, low-health state, and all of it ends
#   3 aim help for the gamepad only
# Numbers only: UW_GUNFIGHT_MEASURE=1 stops after part 1 and checks nothing.
# Negative controls (debug builds): UW_GUNFIGHT_SABOTAGE=nowarn|nocap|nomove|crowd|nofeedback|noend|noassist|nocurve|hang
extends SceneTree

const LEVEL := "res://Scenes/Levels/LA_CallowayAve.tscn"
const SEEDS := 8
const LIMIT := 25.0
const WALL_H := 1.25

var failures: Array[String] = []
var _frames := 0
var crew: Array = []          ## [{pos, profile}] relative to Jason's place on the forecourt
var world: Node3D

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run.call_deferred()

func _process(_d: float) -> bool:
	_frames += 1
	if _frames > 60 * 1800:
		print("[GPTEST][FAIL] watchdog")
		quit(1)
	return false

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _run() -> void:
	world = Node3D.new()
	root.add_child(world)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	body.add_child(cs)
	world.add_child(body)
	_read_crew()
	if OS.get_environment("UW_GUNFIGHT_PART") != "2":
		await test_ambush()
	if OS.get_environment("UW_GUNFIGHT_MEASURE") != "1":
		await test_rules()
		await test_feedback()
		await test_aim_help()
		await test_dropped_gun()
		test_debris()
	print("[GPTEST] RESULT: %s (%d)" % ["PASS" if failures.is_empty() else "FAIL", failures.size()])
	quit(0 if failures.is_empty() else 1)

# --- 1: the ambush ------------------------------------------------------------------

## The first wave as the level has it. Jason stands on the forecourt, 5 m before the garage door.
func _read_crew() -> void:
	var st := (load(LEVEL) as PackedScene).get_state()
	var door := Vector3.INF
	var men := {}
	for i in st.get_node_count():
		var nm := String(st.get_node_name(i))
		if not (nm.begins_with("Enemy_Wave1") or nm == "Marker_GarageDoor"):
			continue
		var at := Vector3.ZERO
		for p in st.get_node_property_count(i):
			if st.get_node_property_name(i, p) == &"transform":
				at = (st.get_node_property_value(i, p) as Transform3D).origin
		if nm == "Marker_GarageDoor":
			door = at
		else:
			men[nm] = at
	var here := door + Vector3(-5.0, 0, 0)
	for nm in men:
		var off: Vector3 = men[nm] - here
		off.y = 0.02
		crew.append(off)
	print("[GPTEST] ambush crew: %d men at %s m" % [crew.size(), crew.map(func(o: Vector3) -> String: return "%.0f" % o.length())])
	check(crew.size() == 3 and door != Vector3.INF, "the first wave of the ambush is read from the level")

func _player() -> PlayerController:
	var p := (load("res://Scenes/Player/Player.tscn") as PackedScene).instantiate() as PlayerController
	world.add_child(p)
	p.global_position = Vector3(0, 0.03, 0)
	return p

func _gunman(at: Vector3, seed_n: int, post := false) -> MissionEnemy:
	var g := (load("res://Scenes/NPC/PT_NPC_Gunman.tscn") as PackedScene).instantiate() as MissionEnemy
	g.rng_seed = seed_n
	g.active = false
	if post:
		g.profile = g.profile.duplicate()
		g.profile.run_speed = 0.0
		g.profile.walk_speed = 0.0
	g.position = at
	world.add_child(g)
	g.look_at_from_position(at, Vector3(0, at.y, 0), Vector3.UP, true)
	return g

func _release_input() -> void:
	for a in ["move_left", "move_right", "move_forward", "crouch", "aim", "fire", "look_left", "look_right"]:
		Input.action_release(a)

## One fight. how: "stand", "walk" (real input, side to side), "cover" (behind a wall, up for a moment now and then).
func fight(places: Array, how: String, seed_n: int) -> Dictionary:
	var p := _player()
	var men: Array = []
	for i in places.size():
		men.append(_gunman(places[i], seed_n * 101 + i * 7 + 1, how == "cover"))
	var walls: Array = []
	if how == "cover":
		for i in 4:                       # a low wall round him: the crew comes from both ends of the lane
			var w := StaticBody3D.new()
			w.collision_layer = 1
			var cs := CollisionShape3D.new()
			var b := BoxShape3D.new()
			b.size = Vector3(4.0, WALL_H, 0.3)
			cs.shape = b
			w.add_child(cs)
			w.position = Vector3(0, WALL_H * 0.5, 0) + Vector3(0, 0, 1.6).rotated(Vector3.UP, i * PI * 0.5)
			w.rotation.y = i * PI * 0.5
			world.add_child(w)
			walls.append(w)
	await frames(3)
	var d := {"hits": [], "shots": 0, "dead": -1.0, "first_shot": -1.0, "behind": 0, "first_hit": -1.0, "by": {}}
	var clock := [0]
	var low := [true]
	p.health.damaged.connect(func(i: DamageInfo) -> void:
		var t: float = clock[0] / 60.0
		(d["hits"] as Array).append([t, i.amount, i.source])
		if d["first_hit"] < 0.0:
			d["first_hit"] = t
		if low[0]:
			d["behind"] += 1)
	for g: MissionEnemy in men:
		g.shot_fired.connect(func(_s) -> void:
			d["shots"] += 1
			if d["first_shot"] < 0.0:
				d["first_shot"] = clock[0] / 60.0)
		g.activate()
	low[0] = how == "cover"
	if how == "cover":
		p._set_crouching(true)
	for i in int(LIMIT * 60.0):
		clock[0] = i
		if how == "walk":
			var right := int(i / 90.0) % 2 == 0
			Input.action_press("move_right" if right else "move_left")
			Input.action_release("move_left" if right else "move_right")
		elif how == "cover":
			var up := i % 240 >= 180          # three seconds down, one second up
			if up == p.is_crouching:
				p._set_crouching(not up)
			low[0] = p.is_crouching and i % 240 > 3
		await physics_frame
		if p.health.is_dead:
			d["dead"] = i / 60.0
			break
	_release_input()
	var worst := 0.0
	var worst_one := 0.0
	for h in d["hits"]:
		var sum := 0.0
		var one := 0.0
		for k in d["hits"]:
			if k[0] >= h[0] and k[0] < h[0] + 1.0 - 0.001:
				sum += k[1]
				if k[2] == h[2]:
					one += k[1]
		worst = maxf(worst, sum)
		worst_one = maxf(worst_one, one)
	d["worst"] = worst
	d["worst_one"] = worst_one
	for n in men + walls + [p]:
		n.queue_free()
	await frames(2)
	return d

func series(name: String, places: Array, how: String) -> Dictionary:
	var deaths: Array = []
	var out := {"worst": 0.0, "worst_one": 0.0, "shots": 0, "hits": 0, "died": 0, "behind": 0, "early": INF}
	for s in SEEDS:
		var d: Dictionary = await fight(places, how, s + 1)
		deaths.append(d["dead"] if d["dead"] >= 0.0 else LIMIT)
		out["died"] += 1 if d["dead"] >= 0.0 else 0
		out["worst"] = maxf(out["worst"], d["worst"])
		out["worst_one"] = maxf(out["worst_one"], d["worst_one"])
		out["shots"] += d["shots"]
		out["hits"] += (d["hits"] as Array).size()
		out["behind"] += d["behind"]
		if d["first_hit"] >= 0.0:
			out["early"] = minf(out["early"], d["first_hit"] - d["first_shot"])
	deaths.sort()
	out["min"] = deaths[0]
	out["median"] = deaths[deaths.size() / 2]
	print("[GPTEST] %-22s dead %d/%d, 100 to 0 in min %.1f s, median %.1f s | worst second: %.0f all, %.0f one man | %d shots, %d hits (%.0f%%) | first hit %.2f s after the first shot | behind cover %d" % [name,
		out["died"], SEEDS, out["min"], out["median"], out["worst"], out["worst_one"], out["shots"], out["hits"],
		100.0 * out["hits"] / maxf(out["shots"], 1), out["early"], out["behind"]])
	return out

func test_ambush() -> void:
	print("[GPTEST] == the Dead Drop ambush, %d runs each" % SEEDS)
	var stand: Dictionary = await series("stands in the open", crew, "stand")
	var walk: Dictionary = await series("walks sideways", crew, "walk")
	var cover: Dictionary = await series("behind cover", crew, "cover")
	var street: Dictionary = await series("one man at 22 m", [Vector3(0, 0.02, 22)], "stand")
	if OS.get_environment("UW_GUNFIGHT_MEASURE") == "1":
		return
	var many: Array = crew + [crew[1] + Vector3(2, 0, -3), crew[2] + Vector3(-2, 0, 3)]
	var five: Dictionary = await series("five men at once", many, "stand")
	check(five["min"] >= 4.5 and five["died"] == SEEDS, "five men are no firing squad: he lives at least 4.5 s (%.1f s)" % five["min"])
	# still dangerous
	check(stand["died"] == SEEDS and stand["median"] <= 12.0, "who stands still in the open dies, every time (median %.1f s)" % stand["median"])
	check(street["hits"] >= SEEDS, "a man across the street does hit (%d times)" % street["hits"])
	# but he can read it and act
	check(stand["min"] >= 5.0, "standing in the open he lives at least 5 s (%.1f s)" % stand["min"])
	check(walk["min"] >= 10.0 and walk["median"] >= stand["median"] * 2.0, "walking sideways at least 10 s and twice as long as standing (%.1f s, median %.1f s)" % [walk["min"], walk["median"]])
	check(cover["behind"] == 0 and cover["shots"] > 0, "down behind cover nothing hits him (%d of %d rounds)" % [cover["behind"], cover["shots"]])
	check(cover["died"] == 0, "with cover used well he outlives %.0f s" % LIMIT)
	for d: Dictionary in [stand, walk, street]:
		check(d["early"] >= 1.0, "the first burst goes past him: first hit %.2f s after the first shot" % d["early"])
	var one := maxf(stand["worst_one"], maxf(walk["worst_one"], street["worst_one"]))
	var all := maxf(stand["worst"], walk["worst"])
	check(one <= 25.01, "one man beyond 8 m takes at most 25 in a second (%.0f)" % one)
	check(all <= 40.01, "the whole crew takes at most 40 in a second (%.0f)" % all)

## The rules one by one: who they are for, and that near, blades and grenades are not in them.
func test_rules() -> void:
	print("[GPTEST] == the rules")
	var p := _player()
	var g := _gunman(Vector3(0, 0.02, 14), 5)
	await frames(120)
	check(FairFire.holds_for(g, p), "the rules are for gunmen who aim at the player")
	g.set_meta(&"archetype", "police_patrol")
	check(not FairFire.holds_for(g, p), "the police keep their own way of shooting")
	g.remove_meta(&"archetype")
	check(not FairFire.holds_for(g, g), "nobody but the player is spared")
	var prof := g.profile
	check(FairFire.extra_error(prof, 10.0, 0.0, 9.0) == 0.0 and FairFire.extra_error(prof, 30.0, 0.0, 9.0) > 1.0
		and FairFire.extra_error(prof, 10.0, 3.5, 9.0) > 1.0, "distance and movement still spoil the aim after he has taken his time")
	var other := [Node.new(), Node.new(), Node.new()]
	var turns := other.map(func(n: Node) -> bool: return FairFire.take_turn(n, 0.5))
	await frames(40)
	check(turns == [true, true, false] and FairFire.take_turn(other[2], 0.1), "two aim to hit at once, the third has his turn when one is done %s" % [turns])
	other.map(func(n: Node) -> void: n.free())
	for row in [["a far gun", 14.0, "gun", 25.0], ["a near gun", 5.0, "gun", 60.0], ["an explosion", 14.0, "WPN_Grenade_01", 60.0]]:
		p.health.reset()
		var i := DamageInfo.new()
		i.amount = 60.0
		i.distance = row[1]
		i.source = g
		i.weapon_id = g.weapon.data.id if row[2] == "gun" else row[2]
		p.health.apply_damage(i)
		check(absf(i.amount - float(row[3])) < 0.01, "60 damage from %s: %.0f arrive" % [row[0], i.amount])
	g.queue_free()
	p.queue_free()
	await frames(2)


# --- 2: a hit is readable -------------------------------------------------------------

func _hit(p: PlayerController, from: Vector3, amount: float, by: Node) -> void:
	var i := DamageInfo.new()
	i.amount = amount
	i.source = by
	i.direction = (p.global_position - from).normalized()
	i.distance = 5.0
	i.weapon_id = "WPN_Pistol_01"
	p.health.apply_damage(i)

func test_feedback() -> void:
	print("[GPTEST] == a hit is seen, felt and heard, and it ends")
	UWSettings.values = UWSettings.DEFAULTS.duplicate(true)
	var p := _player()
	var hud := (load("res://Scripts/ui/hud.gd") as GDScript).new() as CanvasLayer
	world.add_child(hud)
	var by := Node3D.new()
	world.add_child(by)
	await frames(40)
	var rig := p.camera_rig
	rig.camera.current = true
	p.health.max_health = 1000.0
	p.health.reset()
	var fb: HitFeedback = hud.hit_feedback
	var on := Vector2(1920, 1080)
	var audio: AudioDirector = root.get_node_or_null("Audio") as AudioDirector
	check(audio != null, "the audio director listens")
	for row in [["ahead", 0.0, Vector2(0, -1)], ["right", 90.0, Vector2(1, 0)], ["behind", 180.0, Vector2(0, 1)], ["left", -90.0, Vector2(-1, 0)]]:
		var from := p.global_position + rig.get_flat_forward().rotated(Vector3.UP, -deg_to_rad(row[1])) * 12.0
		var heard: int = audio.history.count("SFX_IMP_Flesh") if audio != null else -1
		_hit(p, from, 25.0, by)
		await process_frame
		var ok := fb.marks.size() == 1
		var place := Vector2.ZERO
		var nearest := INF
		if ok:
			for c in fb.shape(fb.marks[0], on):
				place += (c - on * 0.5) / (on * 0.5) / 42.0
				nearest = minf(nearest, ((c - on * 0.5) / (on * 0.5)).length())
		check(ok and place.normalized().dot(row[2]) > 0.98 and nearest > HitFeedback.FREE, "shot from %s: one edge there, %.0f %% of the way out, middle clear" % [row[0], place.length() * 100.0])
		check(rig.recoil_offset.length() > deg_to_rad(0.3), "shot from %s: the view is knocked %.2f degrees" % [row[0], rad_to_deg(rig.recoil_offset.length())])
		if audio != null:
			check(audio.history.count("SFX_IMP_Flesh") == heard + 1, "shot from %s: he hears it once" % row[0])
		await frames(int(HitFeedback.LIFE * 60.0) + 6)
		check(fb.marks.is_empty() and rig.recoil_offset.length() < deg_to_rad(0.02), "after %.1f s nothing of it is left" % HitFeedback.LIFE)
	# the edge stays on the shooter while the view turns
	_hit(p, p.global_position + rig.get_flat_forward() * 12.0, 25.0, by)
	rig.apply_look(Vector2(deg_to_rad(90.0), 0))
	await frames(2)
	check(fb.marks.size() == 1 and absf(fb.bearing(fb.marks[0]["from"]) + 90.0) < 5.0, "turned right, the shooter's edge is on the left")
	# harder hit, larger edge
	var weak := fb.shape({"from": Vector3(0, 0, 9), "strength": 0.25}, on)
	var hard := fb.shape({"from": Vector3(0, 0, 9), "strength": 1.0}, on)
	check(_area(hard) > _area(weak) * 2.0, "a hard hit draws a larger edge (x %.1f)" % (_area(hard) / _area(weak)))
	# settings
	await frames(90)
	UWSettings.values["hit_kick"] = false
	UWSettings.apply_to_rig(rig)
	_hit(p, p.global_position + Vector3(9, 0, 0), 25.0, by)
	check(rig.recoil_offset == Vector2.ZERO, "setting off: the view stays still")
	# low health
	check(fb.low == 0.0, "healthy: no border")
	p.health.health = 260.0
	_hit(p, p.global_position + Vector3(9, 0, 0), 1.0, by)
	var early := fb.low
	p.health.health = 60.0
	_hit(p, p.global_position + Vector3(9, 0, 0), 1.0, by)
	check(early > 0.0 and fb.low > early, "below 30 %% the border shows and grows (%.2f, %.2f)" % [early, fb.low])
	p.health.heal(800.0)
	check(fb.low == 0.0, "patched up: the border is gone")
	hud.queue_free()
	p.queue_free()
	by.queue_free()
	await frames(2)

func _area(s: PackedVector2Array) -> float:
	var a := 0.0
	for i in s.size():
		a += s[i].cross(s[(i + 1) % s.size()])
	return absf(a) * 0.5

# --- 3: aim help for the gamepad --------------------------------------------------------

## The stick sweeps the crosshair across a man `d` metres away. Seconds on him, and the whole turn in degrees.
func sweep(d: float, push: float) -> Dictionary:
	var p := _player()
	UWSettings.apply_to_rig(p.camera_rig)
	var g := _gunman(Vector3(0, 0.02, -d), 3)
	g.set_physics_process(false)
	g.visible = true
	g.collision_layer = 4
	(g.get_node("Pose/Hitboxes") as HumanoidHitboxes).set_enabled(true)
	await frames(5)
	Input.action_press("aim")
	await frames(60)
	var rig := p.camera_rig
	var to := g.global_position + Vector3.UP * 1.2 - (rig.get_aim_ray()[0] as Vector3)
	rig.pitch = asin(to.normalized().y)
	rig.set_yaw(atan2(-to.x, -to.z) + deg_to_rad(9.0))
	await frames(2)
	var from := rig.yaw
	var on := 0
	var n := 0
	Input.action_press("look_right", push)
	while n < 1200 and rad_to_deg(from - rig.yaw) < 18.0:
		await physics_frame
		n += 1
		var who := rig.aim_collider as Node
		if who == g or (who is Hitbox and g.is_ancestor_of(who)):
			on += 1
	var deg := rad_to_deg(from - rig.yaw)
	var eff := Input.get_vector("look_left", "look_right", "look_down", "look_up").x
	_release_input()
	p.queue_free()
	g.queue_free()
	await frames(3)
	return {"on": on / 60.0, "rate": deg / (n / 60.0), "stick": eff}

func test_aim_help() -> void:
	print("[GPTEST] == aim help for the gamepad")
	for d: float in [15.0, 30.0]:
		for push: float in [0.4, 0.7]:
			UWSettings.values = UWSettings.DEFAULTS.duplicate(true)
			var with: Dictionary = await sweep(d, push)
			UWSettings.values["aim_help"] = 0
			var without: Dictionary = await sweep(d, push)
			check(without["on"] > 0.0 and with["on"] >= without["on"] * 1.6, "%.0f m, stick %.0f %%: %.2f s on him with help, %.2f s without" % [d, push * 100.0, with["on"], without["on"]])
			var old := rad_to_deg(3.0 * 0.6 * without["stick"])
			check(absf(without["rate"] - old) < 0.01, "help off: the old turn rate, %.2f degrees per second (%.2f)" % [without["rate"], old])
	UWSettings.values = UWSettings.DEFAULTS.duplicate(true)
	# curve, nobody near: a small push is finer, a full one as fast as ever
	var p := _player()
	UWSettings.apply_to_rig(p.camera_rig)
	var rig := p.camera_rig
	await frames(5)
	Input.action_press("aim")
	await frames(60)
	check(rig.aim_help.stick(rig, Vector2(0.3, 0)).x < 0.2 and is_equal_approx(rig.aim_help.stick(rig, Vector2(1, 0)).x, 1.0), "aiming: a third of the stick turns at %.2f, all of it at 1" % rig.aim_help.stick(rig, Vector2(0.3, 0)).x)
	Input.action_release("aim")
	await frames(40)
	check(is_equal_approx(rig.aim_help.stick(rig, Vector2(0.3, 0)).x, 0.3), "not aiming: the stick is as it was")
	# raising the gun beside a man
	var g := _gunman(Vector3(0, 0.02, -15), 3)
	g.set_physics_process(false)
	g.visible = true
	Input.action_press("aim")
	await frames(60)
	var to := g.global_position + Vector3.UP * 1.2 - (rig.get_aim_ray()[0] as Vector3)
	rig.pitch = asin(to.normalized().y)
	rig.set_yaw(atan2(-to.x, -to.z))
	var slowed: float = rig.aim_help.stick(rig, Vector2(1, 0)).x
	rig.set_yaw(rig.yaw + deg_to_rad(8.0))
	check(is_equal_approx(slowed, AimHelp.SLOW) and is_equal_approx(rig.aim_help.stick(rig, Vector2(1, 0)).x, 1.0), "on him the stick turns at %.2f of its rate, 8 degrees beside him at 1" % slowed)
	Input.action_release("aim")
	await frames(60)
	for mode in ["pad", "mouse", "off"]:
		rig.aim_help.on = mode != "off"
		rig.pitch = 0.0
		rig.set_yaw(deg_to_rad(-1.0))
		await frames(30)
		rig.aim_help.pad = mode != "mouse"
		var was := rig.yaw
		Input.action_press("aim")
		await frames(40)
		var moved := absf(rad_to_deg(rig.yaw - was))
		check(moved > 0.3 and moved < 4.0 if mode == "pad" else moved == 0.0, "raising the gun beside a man, %s: the view turns %.2f degrees" % [mode, moved])
		Input.action_release("aim")
		await frames(40)
	# the mouse on top of a man turns exactly as far as anywhere else
	rig.aim_help.on = true
	rig.require_mouse_capture = false
	Input.action_press("aim")
	await frames(60)
	var before := rig.yaw
	var ev := InputEventMouseMotion.new()
	ev.relative = Vector2(20, 0)
	rig._input(ev)
	rig._unhandled_input(ev)
	await frames(2)
	check(absf(before - rig.yaw - 20 * 0.0025 * 0.6) < 1e-5, "the mouse is not helped and not slowed")
	_release_input()
	p.queue_free()
	g.queue_free()
	await frames(2)

# --- 5: a dead man's gun ------------------------------------------------------------------

func test_dropped_gun() -> void:
	print("[GPTEST] == a dead man's gun")
	for roof: float in [0.0, 4.0]:
		if roof > 0.0:
			var b := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(6, roof, 6)
			cs.shape = box
			b.add_child(cs)
			b.position = Vector3(30, roof * 0.5, 0)
			world.add_child(b)
		var g := _gunman(Vector3(30.0 if roof > 0.0 else 1.0, roof + 0.02, 0), 3)
		g.activate()
		await frames(20)
		var i := DamageInfo.new()
		i.amount = 500.0
		i.source = world
		g.health.apply_damage(i)
		check(g.dropped != null, "he drops it")
		await frames(4)
		var high: float = g.dropped._model.global_position.y - roof
		await frames(56)
		var box2 := AABB()
		var first := true
		for m: MeshInstance3D in g.dropped._model.find_children("*", "MeshInstance3D", true, false):
			box2 = m.global_transform * m.get_aabb() if first else box2.merge(m.global_transform * m.get_aabb())
			first = false
		var low: float = box2.position.y - roof
		check(high > 0.4 and absf(low) < 0.03 and box2.size.y < 0.12, "height %.0f m: it falls out of his hand (%.2f m up) and lies flat, %.3f m above the ground, %.2f m high" % [roof, high, low, box2.size.y])
		check(g.dropped._model.find_children("*", "CollisionObject3D", true, false).is_empty(), "it is no obstacle: his body and Jason go over it")
		var was: Transform3D = g.dropped._model.global_transform
		await frames(30)
		check(g.dropped._model.global_transform.is_equal_approx(was), "and stays there, still")
		var p := _player()
		p.global_position = g.dropped.global_position + Vector3(0.3, 0.05, 0)
		var pick := g.dropped
		await frames(10)
		check(not is_instance_valid(pick), "he can still pick it up by walking over it")
		p.queue_free()
		g.queue_free()
		await frames(2)

# --- 5b: the grey disc ----------------------------------------------------------------------

## A chip drawn as sectors round its middle has the same light and dark along the whole radius: a wheel.
func test_debris() -> void:
	print("[GPTEST] == flying debris")
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://Assets/FX/Textures/T_FX_Chips_4x4.png"))
	var cell := img.get_width() / 4
	var worst := 0.0
	for c in 16:
		var mid := Vector2(c % 4 + 0.5, c / 4 + 0.5) * cell
		var a: Array[float] = []
		var b: Array[float] = []
		for k in 72:
			var way := Vector2.from_angle(k * TAU / 72.0) * cell * 0.5
			a.append(img.get_pixelv(Vector2i(mid + way * 0.12)).r)
			b.append(img.get_pixelv(Vector2i(mid + way * 0.28)).r)
		worst += _alike(a, b) / 16.0
	check(worst < 0.6, "a chip of debris looks like a broken piece, not like a wheel (likeness %.2f)" % worst)

func _alike(a: Array[float], b: Array[float]) -> float:
	var ma: float = a.reduce(func(s: float, x: float) -> float: return s + x, 0.0) / a.size()
	var mb: float = b.reduce(func(s: float, x: float) -> float: return s + x, 0.0) / b.size()
	var ab := 0.0
	var aa := 1e-9
	var bb := 1e-9
	for i in a.size():
		ab += (a[i] - ma) * (b[i] - mb)
		aa += (a[i] - ma) ** 2
		bb += (b[i] - mb) ** 2
	return ab / sqrt(aa * bb)
