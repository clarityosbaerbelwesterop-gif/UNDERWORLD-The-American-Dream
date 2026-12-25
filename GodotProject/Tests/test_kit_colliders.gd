extends SceneTree
## T-QA-28 - the three pieces whose collision once failed the export: the chain-link fence, the newspaper box
## and the wall sign. Jason runs into them with the keys, the sedan drives into fence and box with the keys.
##   fence: stops a man and a car over its whole width; box: solid, and free air half a metre beside it;
##   sign: not wider than its picture, one walks along the wall under it.
## T-VEH-09, the rule for street things: solid for people and bullets, all of them. A car at 95 km/h knocks the
## light ones away (GIVES), loses at most 5 % of its speed and no health; the anchored or heavy ones (HOLDS) stop
## it dead. What it knocks away does not go through a wall. Nothing up to step height holds a man for good.
## Negative control: UW_KITCOL_SABOTAGE=ghost (the pieces lose their collision), wall (a box 1 m wider),
## UW_VEHDMG_SABOTAGE=solid (nothing gives way), =through (what is crushed against a wall comes out behind it), UW_STEP_SABOTAGE=corner (he stops at the corner of a toolbox).
const HZ := 60
const DIR := "res://Assets/Environment/LA/"
const BIG := "res://Assets/Props/"
## Must be exactly LooseProps.KINDS: whoever adds a class there decides it here too.
const GIVES := ["SM_LA_LawnChair", "SM_LA_TrashCan", "SM_Prop_Barrel", "SM_LA_Grill", "SM_LA_NewspaperBox", "SM_LA_TirePile",
	"SM_LA_PicnicTable", "SM_LA_Bush"]
const HOLDS := ["SM_LA_Hydrant", "SM_LA_ParkingMeter", "SM_LA_PowerPole", "SM_LA_Streetlight", "SM_LA_TrafficLight",
	"SM_LA_StreetSign", "SM_LA_Sign_Pole", "SM_LA_Dumpster", "SM_LA_ACUnit", "SM_LA_PhoneBooth", "SM_LA_BusStop", "SM_LA_PalmTree",
	"SM_LA_Hoop", "SM_LA_Fence_Chainlink", "SM_LA_WoodFence", "SM_LA_Clothesline", "SM_LA_RaisedBed", "SM_LA_Shed",
	"SM_LA_Container", "SM_LA_ContainerOpen", "SM_Prop_Workbench"]
## Neither: ground, or hung above a car. Buildings and interiors are not street things.
const OTHER := ["SM_LA_Road_Crosswalk", "SM_LA_Road_Intersection", "SM_LA_Road_Straight", "SM_LA_Sidewalk_Curb", "SM_LA_Pool",
	"SM_LA_Awning", "SM_LA_Billboard", "SM_LA_Sign_Projecting", "SM_LA_Sign_Wall"]
const FAST := 95.0 / 3.6
var failures: PackedStringArray = []
var p: PlayerController

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	_run.call_deferred()

func _piece(id: String, at: Vector3) -> Node3D:
	var n := (load((BIG if id.begins_with("SM_Prop_") else DIR) + id + "/" + id + ".glb") as PackedScene).instantiate() as Node3D
	n.position = at
	root.add_child(n)
	var mode := OS.get_environment("UW_KITCOL_SABOTAGE") if OS.is_debug_build() else ""
	if mode == "ghost":
		for b in n.find_children("*", "StaticBody3D", true, false):
			b.free()
	elif mode == "wall":
		var b := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		(cs.shape as BoxShape3D).size = Vector3(5.0, 2.0, 0.3)
		cs.position.y = 1.0
		b.add_child(cs)
		n.add_child(b)
	return n

## Jason runs north -> south (+Z) from `from` for two seconds; how far did he get?
func _run_at(from: Vector3) -> float:
	p.global_position = from
	p.velocity = Vector3.ZERO
	p.facing_yaw = 0.0
	p.camera_rig.set_yaw(PI)
	await ticks(20)
	Input.action_press(&"move_forward")
	await ticks(2 * HZ)
	Input.action_release(&"move_forward")
	var z := p.global_position.z
	await ticks(20)
	return z

func _run() -> void:
	print("[GPTEST] == Fence, newspaper box, wall sign (T-QA-28)")
	var ground := StaticBody3D.new()
	var gs := CollisionShape3D.new()
	gs.shape = BoxShape3D.new()
	(gs.shape as BoxShape3D).size = Vector3(400, 2, 400)
	gs.position.y = -1.0
	ground.add_child(gs)
	root.add_child(ground)
	p = (load("res://Scenes/Player/Player.tscn") as PackedScene).instantiate() as PlayerController
	root.add_child(p)
	await ticks(10)
	# --- fence, z = 0 at x = 0 ---
	_piece("SM_LA_Fence_Chainlink", Vector3.ZERO)
	for x: float in [-1.3, 0.0, 1.3]:
		var z: float = await _run_at(Vector3(x, 0.05, -3.0))
		check(z < 0.0 and z > -1.0, "fence stops a running man at x %.1f (he stands at z %.2f)" % [x, z])
	# --- newspaper box, x = 20 ---
	_piece("SM_LA_NewspaperBox", Vector3(20, 0, 0))
	var hit: float = await _run_at(Vector3(20, 0.05, -3.0))
	check(hit < 0.0 and hit > -1.2, "newspaper box stops a running man (z %.2f)" % hit)
	for x: float in [19.2, 20.8]:
		var past: float = await _run_at(Vector3(x, 0.05, -3.0))
		check(past > 2.0, "0.8 m beside the box he runs past it (x %.1f, z %.2f)" % [x, past])
	# --- wall sign, hung 2.6 m up in the kit, x = 40 ---
	_piece("SM_LA_Sign_Wall", Vector3(40, 2.6, 0))
	var under: float = await _run_at(Vector3(40, 0.05, -3.0))
	check(under > 2.0, "one walks under the wall sign (z %.2f)" % under)
	var space := p.get_world_3d().direct_space_state
	var at := func(x: float, y: float) -> bool:
		return not space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(40 + x, 2.6 + y, 3), Vector3(40 + x, 2.6 + y, -1), 1)).is_empty()
	check(at.call(0.0, 0.3) and at.call(1.4, 0.3) and at.call(-1.4, 0.3), "the sign itself is solid from edge to edge")
	check(not at.call(1.7, 0.3) and not at.call(-1.7, 0.3) and not at.call(0.0, 0.9) and not at.call(0.0, -0.3), "and nothing solid is around it")
	# --- the sedan ---
	for test: Array in [["SM_LA_Fence_Chainlink", 60.0, 40.0], ["SM_LA_Fence_Chainlink", 80.0, 100.0]]:
		_piece(test[0], Vector3(test[1], 0, 0))
		var car := (load("res://Scenes/Vehicles/VH_Sedan_01.tscn") as PackedScene).instantiate() as Vehicle
		car.position = Vector3(test[1], 0.6, -float(test[2]))
		root.add_child(car)
		p.global_position = Vector3(test[1] + 2.0, 0.1, -float(test[2]))
		await ticks(HZ)
		car.enter(p)
		for i in 6 * HZ:
			if car.state == Vehicle.State.DRIVING:
				break
			await physics_frame
		var top := 0.0
		var far := -1000.0
		Input.action_press(&"vehicle_accelerate")
		for i in 10 * HZ:
			await physics_frame
			top = maxf(top, car.linear_velocity.length())
			far = maxf(far, car.global_position.z)
		Input.action_release(&"vehicle_accelerate")
		check(top > 8.0 and far < 0.0, "%s stops the sedan at %.0f km/h (it got to z %.2f)" % [test[0], top * 3.6, far])
		car.eject_driver()
		await ticks(5)
		car.queue_free()
	await _box_on_foot()
	await _box_by_car("SM_LA_NewspaperBox", 95.0)
	await _box_by_car("SM_LA_TrashCan", 95.0)
	await _box_by_car("SM_LA_LawnChair", 95.0)
	await _classes()
	await _small_things()
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)

## A walking and a sprinting man from all four sides, and bullets.
func _box_on_foot() -> void:
	var at := Vector3(110, 0, 0)
	for turn: int in 4:
		var box := _piece("SM_LA_NewspaperBox", at)
		box.rotation.y = turn * PI * 0.5
		await ticks(3)
		for how: String in ["walk", "sprint"]:
			Input.action_press(how)
			var z := await _run_at(at + Vector3(0, 0.05, -3.0))
			Input.action_release(how)
			check(z < 0.0 and z > -1.2, "newspaper box stops him at %s from side %d (z %.2f)" % [how, turn + 1, z])
		var shot := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.6, -5), at + Vector3(0, 0.6, 5), Weapon.SHOT_MASK)
		var hit := p.get_world_3d().direct_space_state.intersect_ray(shot)
		check(not hit.is_empty() and box.is_ancestor_of(hit.collider) and hit.position.z < 0.0, "and a bullet from side %d" % (turn + 1))
		box.free()

func _sedan(at: Vector3) -> Vehicle:
	var car := (load("res://Scenes/Vehicles/VH_Sedan_01.tscn") as PackedScene).instantiate() as Vehicle
	car.position = at
	root.add_child(car)
	car.set_controls(0, 0, 0)
	return car

## With the keys, from a standstill 175 m away, a wall 18 m behind the box.
func _box_by_car(id: String, kmh: float) -> void:
	var box := _piece(id, Vector3(130, 0, 0))
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = Vector3(30, 8, 0.3)
	cs.position = Vector3(0, 4, 0.15)
	wall.add_child(cs)
	wall.position = Vector3(130, 0, 18)
	root.add_child(wall)
	var car := _sedan(Vector3(130, 0.6, -175))
	p.global_position = Vector3(132, 0.1, -175)
	await ticks(HZ)
	car.enter(p)
	for i in 6 * HZ:
		if car.state == Vehicle.State.DRIVING:
			break
		await physics_frame
	var before := 0.0
	var after := 0.0
	var whole := 0.0
	var far := -1000.0
	var thrown := -1000.0
	Input.action_press(&"vehicle_accelerate")
	for i in 22 * HZ:
		await physics_frame
		var z := car.global_position.z
		if z < -3.0:
			before = car.forward_speed
		elif z < 6.0:
			after = car.forward_speed
			whole = car.health
		far = maxf(far, z)
		if is_instance_valid(box):
			thrown = maxf(thrown, box.global_position.z)
	Input.action_release(&"vehicle_accelerate")
	check(before * 3.6 > kmh and after > before * 0.95 and whole == car.data.max_health,
		"at %.0f km/h the sedan knocks %s away: %.0f km/h behind it, no damage" % [before * 3.6, id, after * 3.6])
	var middle := box.global_transform * Vector3(0, 0.4, 0) if is_instance_valid(box) else Vector3.INF
	check(thrown > 5.0 and middle.z > 5.0 and middle.z < 18.0 and middle.y > 0.0 and middle.y < 3.0,
		"%s flies ahead of it and does not go through the wall 0.3 m thick (it lies at %s, furthest z %.1f)" % [id, middle, thrown])
	check(far > 10.0 and far < 17.0, "and the wall stops the sedan (z %.1f)" % far)
	car.eject_driver()
	await ticks(5)
	car.queue_free()
	wall.queue_free()
	if is_instance_valid(box):
		box.get_parent().queue_free() if box.get_parent() is RigidBody3D else box.queue_free()
	await ticks(3)

## Every class once at 95 km/h, and no class nobody has decided about.
func _classes() -> void:
	var kinds := LooseProps.KINDS.keys()
	kinds.sort()
	var gives := GIVES.duplicate()
	gives.sort()
	check(kinds == gives, "what gives way is what this test names (%s)" % [kinds])
	var open := []
	for id in DirAccess.get_directories_at(DIR):
		if id.begins_with("SM_") and not id.contains("_Bldg_") and not id.contains("_Int_") and not id in GIVES and not id in HOLDS and not id in OTHER:
			open.append(id)
	check(open.is_empty(), "every street thing is decided: gives way, holds or neither %s" % [open])
	p.global_position = Vector3(150, 0.1, -60)
	for id: String in GIVES + HOLDS:
		_piece(id, Vector3(170, 0, 0))
		var car := _sedan(Vector3(170, 0.05, -12))
		await ticks(HZ / 2)
		car.roll_on(Vector3(0, 0, FAST))
		var before := 0.0
		var far := -1000.0
		for i in HZ:
			await physics_frame
			far = maxf(far, car.global_position.z)
			if car.global_position.z < -4.0:
				before = car.linear_velocity.z
			if car.global_position.z > 5.0:
				break
		var lost := car.data.max_health - car.health
		if id in GIVES:
			check(before > 24.0 and far > 5.0 and car.linear_velocity.z > before * 0.93 and lost == 0.0, "%s gives way at 95 km/h (%.0f km/h after it, %.0f health lost)" % [id, car.linear_velocity.z * 3.6, lost])
		else:
			check(before > 24.0 and far < 0.0 and car.linear_velocity.length() < 2.0 and lost > 0.0, "%s holds at 95 km/h (z %.1f, %.0f health lost)" % [id, far, lost])
		car.queue_free()
		for n in root.get_children():
			if n is Node3D and absf((n as Node3D).global_position.x - 170.0) < 15.0 and n != p:
				n.queue_free()
		await ticks(3)

## He runs over what is lower than a step, wherever he meets it; what is higher stops him.
func _small_things() -> void:
	for id: String in ["SM_Prop_Toolbox", "SM_Prop_AmmoBox", "SM_Prop_Medkit", "SM_Prop_Pallet", "SM_Prop_Duffel"]:
		_piece(id, Vector3(-30, 0, 0))
		var held := []
		for off: float in [0.0, 0.15, 0.2757, 0.35]:
			for how: String in ["walk", "sprint"]:
				Input.action_press(how)
				var z := await _run_at(Vector3(-30 + off, 0.05, -2.0))
				Input.action_release(how)
				if z < 0.5:
					held.append("%s at %.2f: z %.2f" % [how, off, z])
		check(held.is_empty(), "%s never holds him %s" % [id, held])
		root.get_child(-1).free()
	for high: float in [0.45, 1.0]:
		var b := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		(cs.shape as BoxShape3D).size = Vector3(0.5, high, 0.3)
		cs.position.y = high * 0.5
		b.add_child(cs)
		b.position = Vector3(-50, 0, 0)
		root.add_child(b)
		Input.action_press(&"sprint")
		var z := await _run_at(Vector3(-49.95, 0.05, -2.0))
		Input.action_release(&"sprint")
		check(z < 0.0, "a thing %.2f m high still stops him (z %.2f)" % [high, z])
		b.free()
