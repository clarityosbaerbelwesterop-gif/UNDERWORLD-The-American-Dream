extends SceneTree
## T-QA-28 - the three pieces whose collision once failed the export: the chain-link fence, the newspaper box
## and the wall sign. Jason runs into them with the keys, the sedan drives into fence and box with the keys.
##   fence: stops a man and a car over its whole width; box: solid, and free air half a metre beside it;
##   sign: not wider than its picture, one walks along the wall under it.
## Negative control: UW_KITCOL_SABOTAGE=ghost (the pieces lose their collision), wall (a box 1 m wider).
const HZ := 60
const DIR := "res://Assets/Environment/LA/"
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
	var n := (load(DIR + id + "/" + id + ".glb") as PackedScene).instantiate() as Node3D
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
	for test: Array in [["SM_LA_Fence_Chainlink", 60.0, 40.0], ["SM_LA_Fence_Chainlink", 80.0, 100.0], ["SM_LA_NewspaperBox", 100.0, 40.0]]:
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
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)
