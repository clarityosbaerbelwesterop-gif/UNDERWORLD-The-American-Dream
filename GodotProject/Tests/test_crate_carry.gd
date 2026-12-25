# UNDERWORLD - Jason carries a crate like a person (T-MIS-09): both hands on it, in front of him, no gun, no pop into the car.
# The hands are put on the crate after the animation; a BoneAttachment3D sees that, get_bone_global_pose() does not.
# Sabotage (debug builds only): UW_CARRY_SABOTAGE=side  the crate hangs at a fixed world side of him, no hands (as shipped)
#                               UW_CARRY_SABOTAGE=gun   the gun stays in his hand
#                               UW_CARRY_SABOTAGE=pop   it jumps into his hands and into the car in one frame (as shipped)
extends SceneTree

const TOUCH := 0.05                 ## metres between the middle of a palm and the crate
var failures: Array[String] = []
var stage: Node3D
var p: PlayerController
var wc: PlayerWeaponController
var probes := {}

func check(ok: bool, msg: String) -> void:
	print("[GPTEST][%s] %s" % ["PASS" if ok else "FAIL", msg])
	if not ok:
		failures.append(msg)

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame

func _run() -> void:
	await frames(2)
	stage = Node3D.new()
	root.add_child(stage)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	stage.add_child(ground)
	p = (load("res://Scenes/Player/Player.tscn") as PackedScene).instantiate() as PlayerController
	stage.add_child(p)
	await frames(10)
	wc = p.get_node("WeaponController")
	var sk := p.visual.find_skeleton()
	for bone in ["LeftHand", "RightHand", "Head", "Chest", "Spine", "Hips", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot"]:
		var a := BoneAttachment3D.new()
		sk.add_child(a)
		a.bone_name = bone
		probes[bone] = a
	await _carry("SM_Prop_PackageCrate")
	await _carry("SM_Prop_GoldBar")
	await _bag()
	await _given_back()
	await _into_the_car()
	stage.queue_free()
	await frames(3)
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[GPTEST]   - ", f)
		quit(1)

func _package(model: String) -> CarriedItem:
	var pkg := CarriedItem.new()
	pkg.name = model
	if model == "SM_Prop_Duffel" and "worn" in pkg:
		pkg.set("worn", true)
	var mesh := (load("res://Assets/Props/%s/%s.glb" % [model, model]) as PackedScene).instantiate()
	mesh.name = "CrateMesh"
	pkg.add_child(mesh)
	stage.add_child(pkg)
	pkg.global_position = p.global_position + p.get_facing_direction() * 1.1
	return pkg

## The crate as a box in its own space.
func _box(pkg: Node3D) -> AABB:
	var out := AABB()
	for m: MeshInstance3D in pkg.find_children("*", "MeshInstance3D", true, false):
		var a := pkg.global_transform.affine_inverse() * m.global_transform * m.get_aabb()
		out = a if out.size == Vector3.ZERO else out.merge(a)
	return out

func _gap(pkg: Node3D, box: AABB, at: Vector3) -> float:
	var l := pkg.global_transform.affine_inverse() * at
	var q := l.clamp(box.position, box.end)
	if q.distance_to(l) > 0.0:
		return q.distance_to(l)
	var inside := minf(minf(l.x - box.position.x, box.end.x - l.x), minf(minf(l.y - box.position.y, box.end.y - l.y), minf(l.z - box.position.z, box.end.z - l.z)))
	return -inside

func _palm(side: String) -> Vector3:
	return probes[side + "Hand"].global_transform * LongGunHold.PALM

var _seen := {}
func _watch(pkg: CarriedItem, box: AABB, n: int) -> Dictionary:
	_seen = {"touch": 0.0, "side": 0.0, "front": INF, "torso": INF, "legs": INF, "gun": false, "high": -INF, "low": INF}
	for i in n:
		await frames(1)
		var centre := pkg.global_transform * box.get_center()
		var l := centre - p.global_position
		var ahead := p.get_facing_direction()
		_seen.front = minf(_seen.front, l.dot(ahead))
		_seen.side = maxf(_seen.side, absf(l.dot(ahead.cross(Vector3.UP))))
		_seen.high = maxf(_seen.high, l.y)
		_seen.low = minf(_seen.low, l.y)
		_seen.touch = maxf(_seen.touch, maxf(absf(_gap(pkg, box, _palm("Left"))), absf(_gap(pkg, box, _palm("Right")))))
		for bone in ["Chest", "Spine", "Hips"]:
			_seen.torso = minf(_seen.torso, _gap(pkg, box, probes[bone].global_position))
		for side in ["Left", "Right"]:
			var hip: Vector3 = probes[side + "UpperLeg"].global_position
			var knee: Vector3 = probes[side + "LowerLeg"].global_position
			for k in [0.0, 0.5, 1.0]:
				_seen.legs = minf(_seen.legs, _gap(pkg, box, hip.lerp(knee, k)))
		_seen.gun = _seen.gun or wc.is_drawn()
	return _seen

func _carry(model: String) -> void:
	var what := model.trim_prefix("SM_Prop_")
	var pkg := _package(model)
	var box := _box(pkg)
	wc.draw()
	await frames(3)
	check(wc.is_drawn(), "%s: his gun is out before he picks it up" % what)
	# It comes up into his hands, it does not appear there.
	var hop := 0.0
	var last := pkg.global_position
	pkg.pick_up(p)
	for i in 45:
		await frames(1)
		hop = maxf(hop, pkg.global_position.distance_to(last))
		last = pkg.global_position
	check(hop < 0.12, "%s: lifted, not snapped into his hands (biggest step %.0f mm)" % [what, hop * 1000.0])
	_report(what, "standing", await _watch(pkg, box, 90))
	Input.action_press("move_right", 0.45)
	await frames(30)
	_report(what, "walking", await _watch(pkg, box, 120))
	check(p.get_planar_speed() > 0.8, "%s: he does walk (%.1f m/s)" % [what, p.get_planar_speed()])
	Input.action_release("move_right")
	Input.action_press("move_left")
	_report(what, "turning round", await _watch(pkg, box, 40))
	_report(what, "hurrying", await _watch(pkg, box, 90))
	Input.action_press("sprint")
	await frames(40)
	check(p.get_planar_speed() < 2.8, "%s: nobody runs or sprints with it (%.1f m/s)" % [what, p.get_planar_speed()])
	Input.action_release("sprint")
	Input.action_release("move_left")
	Input.action_press("aim")
	Input.action_press("fire")
	var rounds := wc.weapon.ammo
	var got := await _watch(pkg, box, 30)
	Input.action_release("fire")
	Input.action_release("aim")
	check(not got.gun and not p.is_aiming and wc.weapon.ammo == rounds, "%s: trigger and sights do nothing while his hands are full" % what)
	pkg.drop()
	await frames(20)
	check(wc.is_drawn() and not p.visual.carrying and p.can_sprint, "%s: put down, the gun he had out is back in his hand" % what)
	pkg.queue_free()
	await frames(2)

func _report(what: String, how: String, m: Dictionary) -> void:
	check(m.touch < TOUCH, "%s, %s: both palms on it (worst %.0f mm)" % [what, how, m.touch * 1000.0])
	check(m.front > 0.2 and m.side < 0.12, "%s, %s: in front of him (%.2f m ahead, %.2f m to the side)" % [what, how, m.front, m.side])
	check(m.torso > 0.05 and m.legs > 0.04, "%s, %s: not through his body (spine %.0f mm, legs %.0f mm away)" % [what, how, m.torso * 1000.0, m.legs * 1000.0])
	check(m.low > 0.75 and m.high < 1.35, "%s, %s: between belt and chest (%.2f to %.2f m)" % [what, how, m.low, m.high])
	check(not m.gun, "%s, %s: no gun to be seen" % [what, how])

## The money bag hangs on his back: the fight on the bank steps comes after he took it, he needs his hands.
func _bag() -> void:
	var pkg := _package("SM_Prop_Duffel")
	var box := _box(pkg)
	pkg.pick_up(p)
	await frames(50)
	Input.action_press("move_right")
	await frames(20)
	var m := await _watch(pkg, box, 60)
	Input.action_release("move_right")
	check(m.front < -0.15 and m.side < 0.15, "bag: on his back (%.2f m ahead, %.2f m to the side)" % [m.front, m.side])
	Input.action_press("aim")
	await frames(30)
	check(p.is_aiming and wc.is_drawn(), "bag: he can still aim and shoot")
	Input.action_release("aim")
	pkg.drop()
	pkg.queue_free()
	await frames(5)

## A checkpoint puts the crate into his hands from far away: at once, or it counts as left behind.
func _given_back() -> void:
	for model in ["SM_Prop_PackageCrate", "SM_Prop_Duffel"]:
		var pkg := _package(model)
		pkg.global_position += Vector3(90, 0, 0)
		pkg.pick_up(p)
		check(pkg.global_position.distance_to(p.global_position) < 1.8, "%s: a checkpoint gives it back at once (%.1f m away)" % [model.trim_prefix("SM_Prop_"), pkg.global_position.distance_to(p.global_position)])
		await frames(3)
		pkg.drop()
		pkg.queue_free()
		await frames(3)

func _into_the_car() -> void:
	var car := (load("res://Scenes/Vehicles/VH_Sedan_01.tscn") as PackedScene).instantiate() as Vehicle
	stage.add_child(car)
	car.global_position = p.global_position + Vector3(3.0, 0.3, 0.0)
	await frames(60)
	var door := car.get_enter_pose(&"SOCKET_Exit_Right")
	p.global_position = Vector3(door.origin.x - 0.2, p.global_position.y, door.origin.z)
	var pkg := _package("SM_Prop_PackageCrate")
	wc.draw()
	pkg.pick_up(p)
	await frames(50)
	var last := pkg.global_position
	Input.action_press("enter_vehicle")
	await frames(2)
	Input.action_release("enter_vehicle")
	check(p.vehicle == car and pkg.is_loaded(), "one press loads the crate and gets him in")
	var hop := 0.0
	var held_by_nobody := 0
	var frames_in := 0
	while car.state == Vehicle.State.ENTERING and frames_in < 240:
		await frames(1)
		frames_in += 1
		hop = maxf(hop, pkg.global_position.distance_to(last))
		var in_car := car.to_local(pkg.global_position)
		if not p.visual.is_visible_in_tree() and absf(in_car.x) > 1.0:
			held_by_nobody += 1
		last = pkg.global_position
	check(hop < 0.16, "the crate travels into the car, it does not jump there (biggest step %.0f mm)" % (hop * 1000.0))
	check(held_by_nobody == 0, "he does not vanish while the crate is still outside (%d frames)" % held_by_nobody)
	var rest := car.to_local(pkg.global_position)
	check(absf(rest.x) < 0.3 and rest.z < 0.0 and frames_in > 30, "it lies in the back of the car (%s)" % rest.snapped(Vector3.ONE * 0.01))
	await frames(20)
	check(p.visual.visible and p.visual.is_seated() and p.visual.top_level, "and he sits at the wheel")
	check(not p.visual.carrying and not wc.is_drawn(), "his hands are free for the wheel, no gun")
	check(car.request_exit(), "he gets out again")
	for i in 240:
		await frames(1)
		if p.vehicle == null and p.input_enabled:
			break
	check(p.visual.visible and not p.visual.top_level and p.visual.position.length() < 0.01 and pkg.is_loaded(),
		"on foot: he stands where he got out and the crate stays in the car")
	check(not p.visual.carrying and p.can_sprint, "with free hands")
