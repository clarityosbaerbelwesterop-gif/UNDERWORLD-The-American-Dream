extends SceneTree
## T-OW-03 - the small aircraft (M05 "Wings"): take-off roll, rotation, climb, banked turn, stall,
## crash detection, enter/exit on the ground. Negative control (manual): UW_AIR_SABOTAGE=1 makes
## the stick inert (pitch ignored) -> the plane never leaves the ground -> FAIL.
const HZ := 60.0
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func seconds(s: float) -> void:
	for i in int(s * HZ):
		await physics_frame

func _initialize() -> void:
	_run()

func _floor(size: Vector3, pos: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	b.add_child(cs)
	b.position = pos
	root.add_child(b)
	return b

func _run() -> void:
	print("[GPTEST] == aircraft (T-OW-03)")
	_floor(Vector3(3000, 1, 60), Vector3(0, -0.5, 0))
	var a := Aircraft.new()
	a.position = Vector3(-1400, 0.2, 0)
	a.rotation.y = PI * 0.5                    # nose +X
	root.add_child(a)
	await seconds(1.0)
	check(a.on_ground and absf(a.global_position.y) < 0.08, "parked on its wheels on the strip (y %.2f)" % a.global_position.y)
	check(a.get_socket(&"SOCKET_Seat_Driver") != null and a.get_socket(&"SOCKET_Exit_Left") != null, "seat + exit sockets from the model")
	a.set_controls(1.0, 0.0, 0.0)
	await seconds(6.0)
	check(a.on_ground and a.speed > 25.0, "take-off roll: %.1f m/s after 6 s, still on the ground without stick" % a.speed)
	a.set_controls(1.0, 0.7, 0.0)
	await seconds(4.0)
	a.set_controls(1.0, 0.25, 0.0)
	await seconds(6.0)
	check(not a.on_ground and a.altitude() > 40.0, "rotate + climb: altitude %.0f m" % a.altitude())
	var h0 := a.yaw
	a.set_controls(1.0, 0.15, 1.0)
	await seconds(5.0)
	check(a.bank > 0.5 and a.yaw < h0 - 0.4, "banked right turn: bank %.2f rad, heading %.2f -> %.2f" % [a.bank, h0, a.yaw])
	check(not a.is_wrecked and a.altitude() > 30.0, "holds altitude in the turn (%.0f m)" % a.altitude())
	a.set_controls(0.0, 0.3, 0.0)
	await seconds(12.0)
	check(a.speed < 30.0, "throttle closed: speed bleeds off (%.1f m/s)" % a.speed)
	# crash: a wall in the way of a fast low pass
	var b := Aircraft.new()
	b.position = Vector3(500, 0.2, 20)
	b.rotation.y = PI * 0.5
	root.add_child(b)
	_floor(Vector3(2, 30, 40), Vector3(620, 15, 20))
	b.set_controls(1.0, 0.0, 0.0)
	await seconds(14.0)
	check(b.is_wrecked, "running into a wall wrecks the plane")
	a.queue_free()
	b.queue_free()
	await seconds(0.3)
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)
