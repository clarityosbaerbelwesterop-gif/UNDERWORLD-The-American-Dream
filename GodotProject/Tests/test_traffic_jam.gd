extends SceneTree
## T-MIS-07 - ambient cars get out of a jam. Measured before the fix (4 minutes, seed 56, Los Angeles): two cars
## met in a junction, each waited for the other, six more stood behind them for up to 116 s, and the way to the
## buyer in M07 was shut. Three set scenes: the meeting in the junction, a car nobody drives in the lane, and a
## person in the lane, for whom everybody keeps waiting.
## Negative control: UW_TRAFFIC_SABOTAGE=jam (the old behaviour) -> the first two FAIL.
var failures: PackedStringArray = []
var w: WorldRoot
var tr: TrafficSystem

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run.call_deferred()

func car(a: Vector2i, b: Vector2i, next: Vector2i, at: Vector3, yaw: float) -> Dictionary:
	tr._spawn_car(a, b, at, Vector3(sin(yaw), 0, cos(yaw)))
	var d: Dictionary = tr.drivers[tr.drivers.size() - 1]
	d["next"] = next
	d["car"].linear_velocity = Vector3.ZERO
	return d

func clear_street() -> void:
	tr.suspended = true
	tr.max_cars = 0
	for i in 5:
		await physics_frame
	tr.suspended = false

## Seconds until `done`, or -1.
func until(done: Callable, limit: float) -> float:
	for i in int(limit * 60.0):
		await physics_frame
		if done.call():
			return i / 60.0
	return -1.0

func _run() -> void:
	w = (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	tr = w.get_node("Traffic") as TrafficSystem
	tr.max_cars = 0
	(w.get_node("Pedestrians") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	(w.player.get_node("Health") as DamageReceiver).invulnerable = true
	w.player.global_position = Vector3(-72, 0.5, 72)
	var streamer := w.get_node("WorldStreamer") as WorldStreamer
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 30000:
		await physics_frame
		if streamer.pending.is_empty() and streamer.loaded.has(WorldLayout.cell_of(Vector3(-100, 0, 100))) and streamer.loaded.has(WorldLayout.cell_of(Vector3(-160, 0, 80))):
			break
	print("[GPTEST] == two cars meet in a junction, a third stands behind one of them")
	var n := Vector2i(3, 5)
	await clear_street()
	var p0 := WorldLayout.node_pos(n.x, n.y)
	var west := car(n, n + Vector2i(-1, 0), n + Vector2i(-2, 0), p0 + Vector3(-2.6, 0.1, -1.6), -1.5)
	var left := car(n + Vector2i(-1, 0), n, n + Vector2i(0, -1), p0 + Vector3(-11.6, 0.1, 1.0), 2.1)
	var behind := car(n + Vector2i(-1, 0), n, n + Vector2i(1, 0), p0 + Vector3(-24.0, 0.1, 2.0), PI / 2.0)
	var home := [west["car"].global_position, left["car"].global_position, behind["car"].global_position]
	var free := await until(func():
		var all := true
		for i in 3:
			var c = [west, left, behind][i]["car"]
			all = all and (not is_instance_valid(c) or c.global_position.distance_to(home[i]) > 28.0)
		return all, 60.0)
	check(free >= 0.0, "all three are gone from the junction (%.1f s)" % free)
	var health := 1.0
	for d in [west, left, behind]:
		if is_instance_valid(d["car"]):
			health = minf(health, d["car"].health / d["car"].data.max_health)
	check(health > 0.8, "and nobody was rammed (worst car at %.0f %%)" % (health * 100.0))

	print("[GPTEST] == a car without a driver stands in the lane")
	await clear_street()
	var a := Vector2i(3, 5)
	var b := Vector2i(3, 6)
	var dead := w.get_node("WorldStreamer").make_car("VH_Sedan_01", Transform3D(Basis.IDENTITY, WorldLayout.lane_point(a, b, 0.5) + Vector3.UP * 0.1)) as Vehicle
	w.vehicles_root.add_child(dead)
	for i in 30:
		await physics_frame
	w.player.global_position = Vector3(-74, 0.5, 112)     # near enough that nobody is taken off the road
	var by := car(a, b, Vector2i(3, 7), WorldLayout.lane_point(a, b, 0.25) + Vector3.UP * 0.1, 0.0)
	var passed := await until(func(): return is_instance_valid(by["car"]) and by["car"].global_position.z > dead.global_position.z + 7.0, 40.0)
	check(passed >= 0.0, "the driver goes round it (%.1f s)" % passed)
	var back := await until(func(): return not is_instance_valid(by["car"]) or absf(by["car"].global_position.x - WorldLayout.lane_point(a, b, 0.5).x) < 1.0, 12.0)
	check(passed >= 0.0 and back >= 0.0, "and is back in his lane")
	check(dead.health > dead.data.max_health * 0.95, "without a scratch on the standing one")
	dead.queue_free()

	print("[GPTEST] == Jason stands in the lane")
	await clear_street()
	w.player.global_position = WorldLayout.lane_point(a, b, 0.5) + Vector3.UP * 0.3
	w.player.velocity = Vector3.ZERO
	var waits := car(a, b, Vector2i(3, 7), WorldLayout.lane_point(a, b, 0.25) + Vector3.UP * 0.1, 0.0)
	var over := await until(func(): return is_instance_valid(waits["car"]) and waits["car"].global_position.distance_to(w.player.global_position) < 3.2 or waits["car"].global_position.z > w.player.global_position.z, 25.0)
	check(over < 0.0, "the driver waits for him")
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)
