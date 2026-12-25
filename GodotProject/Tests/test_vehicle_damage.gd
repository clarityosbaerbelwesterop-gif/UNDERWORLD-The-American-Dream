extends SceneTree
## T-VEH-09 - a car is not thrown or destroyed by small contacts, and its damage can be read (live findings
## F-1-13, F-1-19, F-2-1, F-2-5). The real sedan, first on a plain floor, then in the streets of Los Angeles
## with the real poles, passers-by and Jason.
##   A  what a crash costs: nothing below 25 km/h, never more than a share, the same at 30 / 60 / 120 ticks
##   B  a clumsy city drive leaves the car whole; teleports, restores and drops cost nothing
##   C  the stages: light smoke, dark smoke and a weak rough engine, fire, blast; crashes and bullets alike; repair
##   D  people pressed against the car, a pole at its nose, Jason in the way: nothing throws it
##      the dead car is not offered and its driver is told; a car held by a pole strains and says so (F-4-2, F-3-5)
##   E  no input = no movement; light street furniture does not stop it; people are hit, not walls
## Negative controls: UW_VEHDMG_SABOTAGE=raw (the old speed-difference damage), =shove (people push cars again),
## =silent (no smoke, fire or weak engine), =solid (street furniture is built into the ground again),
## =wreck (a dead car can be entered again), =design (a car broken by design blows up after a scratch).
const SEDAN := "res://Scenes/Vehicles/VH_Sedan_01.tscn"
var failures: PackedStringArray = []
var stage: Node3D
var world: WorldRoot
var car: Vehicle
var top_dv := 0.0
var top_spin := 0.0
var jolts := 0

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

## Runs n ticks and keeps the hardest speed jump and spin of the car.
func watch(n: int) -> void:
	var was := car.linear_velocity
	for i in n:
		await physics_frame
		top_dv = maxf(top_dv, (car.linear_velocity - was).length())
		top_spin = maxf(top_spin, car.angular_velocity.length())
		was = car.linear_velocity

func _box(size: Vector3, xf: Transform3D, parent: Node) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	b.add_child(cs)
	b.transform = xf
	parent.add_child(b)
	return b

## A fresh sedan on the floor of part A-C, standing still, wheels settled.
func _fresh(z := 0.0) -> Vehicle:
	if is_instance_valid(car):
		jolts += car.damage.jolts
		car.queue_free()
		await frames(2)
	car = (load(SEDAN) as PackedScene).instantiate() as Vehicle
	stage.add_child(car)
	car.global_position = Vector3(0, 0.05, z)
	car.set_controls(0, 0, 0)
	await frames(30)
	return car

## Health lost when the sedan meets a wall at `speed`.
func _wall(speed: float) -> float:
	await _fresh()
	var wall := _box(Vector3(8, 3, 1), Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 6.5)), stage)
	car.roll_on(Vector3(0, 0, speed))
	await frames(int(Engine.physics_ticks_per_second * (4.5 / speed + 1.0)))
	var lost := car.data.max_health - car.health
	wall.free()
	return lost

func _run() -> void:
	stage = Node3D.new()
	root.add_child(stage)
	_box(Vector3(400, 1, 400), Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0)), stage)
	await _costs()
	await _clumsy()
	await _stages()
	if is_instance_valid(car):
		jolts += car.damage.jolts
	check(jolts == 0, "no speed jump that no contact explains (%d)" % jolts)
	stage.queue_free()
	await frames(3)
	await _streets()
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	await AudioDirector.quit_game(self, 0 if failures.is_empty() else 1)

# --- A -------------------------------------------------------------------------

func _costs() -> void:
	var full := (load(SEDAN) as PackedScene).instantiate() as Vehicle
	var most := full.data.max_health
	full.free()
	var lost := {}
	for v: float in [3.0, 5.0, 6.8, 10.0, 14.0, 20.0, 30.0]:
		lost[v] = await _wall(v)
	print("[GPTEST] wall at km/h -> health lost: ", ", ".join(lost.keys().map(func(v): return "%.0f -> %.0f" % [v * 3.6, lost[v]])))
	check(lost[3.0] == 0.0 and lost[5.0] == 0.0 and lost[6.8] == 0.0, "a wall below 25 km/h costs nothing (%s)" % [lost.values().slice(0, 3)])
	check(lost[10.0] > 0.0 and lost[10.0] < most * 0.12, "36 km/h is a dent (%.0f of %.0f)" % [lost[10.0], most])
	check(lost[14.0] > most * 0.1 and lost[14.0] < most * 0.25, "50 km/h hurts (%.0f)" % lost[14.0])
	check(lost[20.0] > lost[14.0] and lost[30.0] >= lost[20.0] and lost[30.0] <= most * 0.36, "a full crash costs more, but never more than about a third (%.0f, %.0f)" % [lost[20.0], lost[30.0]])
	var by_rate := {}
	for hz in [30, 60, 120]:
		Engine.physics_ticks_per_second = hz
		by_rate[hz] = await _wall(16.0)
	Engine.physics_ticks_per_second = 60
	var lo: float = by_rate.values().min()
	var hi: float = by_rate.values().max()
	check(lo > 0.0 and hi < lo * 1.12, "the same crash costs the same at 30, 60 and 120 ticks (%s)" % by_rate)

# --- B -------------------------------------------------------------------------

func _clumsy() -> void:
	# walls and a pole, nose and tail, 14 times at 12 to 21 km/h: an awkward trip through the city
	await _fresh()
	var heard := []
	car.crashed.connect(func(speed: float, _dmg: float) -> void: heard.append(speed))
	var ahead := _box(Vector3(8, 3, 1), Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 8)), stage)
	var pole := _box(Vector3(0.3, 6, 0.3), Transform3D(Basis.IDENTITY, Vector3(0.5, 3, -6)), stage)
	for i in 14:
		var v := 3.4 + 0.2 * (i / 2)
		car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, car.global_position.y, 1.0))
		car.angular_velocity = Vector3.ZERO
		await frames(3)
		car.roll_on(Vector3(0, 0, v if i % 2 == 0 else -v))
		await frames(120)
	check(car.health == car.data.max_health, "14 parking bumps leave the car whole (%.0f of %.0f)" % [car.health, car.data.max_health])
	check(heard.size() >= 14 or VehicleDamage.sabotage() == "raw", "but every one of them is heard (%d)" % heard.size())
	ahead.free()
	pole.free()
	# another car, nose to nose at 18 km/h, and at 65 km/h
	for v: float in [5.0, 18.0]:
		await _fresh()
		var other := (load(SEDAN) as PackedScene).instantiate() as Vehicle
		stage.add_child(other)
		other.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0.6, 0.05, 8))
		other.set_controls(0, 0, 0)
		await frames(20)
		car.roll_on(Vector3(0, 0, v))
		await frames(90)
		var a := car.data.max_health - car.health
		var b := other.data.max_health - other.health
		if v < 7.0:
			check(a == 0.0 and b == 0.0, "touching another car at %.0f km/h costs neither anything (%.0f, %.0f)" % [v * 3.6, a, b])
		else:
			check(a > 50.0 and b > 50.0 and a < 360.0 and b < 360.0, "at %.0f km/h both have it (%.0f, %.0f)" % [v * 3.6, a, b])
		other.queue_free()
	# not collisions
	await _fresh()
	car.roll_on(Vector3(0, 0, 18))
	await frames(10)
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(60, 0.3, 60))   # what a retry does
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	await frames(60)
	car.global_position = Vector3(-40, 0.6, 0)                                  # set down half a metre up
	await frames(60)
	car.roll_on(Vector3(0, 0, 14))
	await frames(5)
	car.roll_on(Vector3.ZERO)
	await frames(30)
	var box := _box(Vector3(2, 2, 2), Transform3D(Basis.IDENTITY, car.global_position + Vector3(0, 1, 2.9)), stage)  # stuck in it by 0.6 m
	await frames(120)
	check(car.health == car.data.max_health, "teleport, restore, being set down, pushed out of a wall: no damage (%.0f)" % car.health)
	check(car.linear_velocity.length() < 1.0 and car.global_basis.y.y > 0.95, "and it stands on its wheels (%.2f m/s)" % car.linear_velocity.length())
	box.free()

# --- C -------------------------------------------------------------------------

func _pull() -> float:
	car.roll_on(Vector3.ZERO)
	car.set_controls(1, 0, 0)
	await frames(180)
	var v := car.forward_speed
	car.set_controls(0, 0, 0)
	car.roll_on(Vector3.ZERO)
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0))
	await frames(40)
	return v

func _stages() -> void:
	await _fresh()
	var seen := []
	var dead := [0]
	car.condition_changed.connect(func(s: VehicleDamage.Stage) -> void: seen.append(s))
	car.wrecked.connect(func() -> void: dead[0] += 1)
	var sound := await _pull()
	var wall := _box(Vector3(8, 3, 1), Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 90)), stage)
	# crash after crash into the wall at 70 km/h until it smokes
	var crashes := 0
	while car.condition() == VehicleDamage.Stage.SOUND and crashes < 8:
		crashes += 1
		car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 80))
		await frames(30)
		car.roll_on(Vector3(0, 0, 19.5))
		await frames(60)
	wall.free()
	var fire := CarFire.of(car)
	check(crashes >= 2 and car.condition() == VehicleDamage.Stage.SMOKING, "it takes more than one 70 km/h crash until it smokes (%d)" % crashes)
	check(fire != null and fire._smoke != null and fire._fire == null and not fire._dark, "light smoke from the bonnet after crashes, no fire")
	var smoky := await _pull()
	car.take_damage(car.health - car.data.max_health * 0.38, null, 12.0)
	fire = CarFire.of(car)
	check(fire != null and fire._dark and car.condition() == VehicleDamage.Stage.FAILING, "then dark smoke")
	var weak := await _pull()
	check(absf(smoky - sound) < 0.5 and weak < sound * 0.75 and weak > sound * 0.3, "and a weak engine that still drives (%.1f, %.1f, %.1f m/s after 3 s)" % [sound, smoky, weak])
	car.take_damage(car.health - car.data.max_health * 0.24, null, 12.0)
	fire = CarFire.of(car)
	check(fire != null and fire._fire != null and car.condition() == VehicleDamage.Stage.BURNING and not car.is_wrecked(), "then the engine burns, and the car still runs")
	var ticks := 0
	while not car.is_wrecked() and ticks < 1200:
		await physics_frame
		ticks += 1
	check(ticks > 500 and ticks < 800, "the fire takes %.1f s to kill the car" % (ticks / 60.0))
	var after := 0
	while fire != null and not fire.burnt and after < 600:
		await physics_frame
		after += 1
	check(after > 180 and after < 300, "and %.1f s more until it blows up" % (after / 60.0))
	check(seen == [1, 2, 3, 4] and dead[0] == 1, "every stage is announced once, dead once (%s, %d)" % [seen, dead[0]])
	# whoever puts its health back gets a clean car
	await frames(120)
	var body: MeshInstance3D = null
	for m: MeshInstance3D in car.model.find_children("*", "MeshInstance3D", true, false):
		if m.mesh != null and (m.get_surface_override_material(0) == CarFire._char and CarFire._char != null):
			body = m
			break
	car.health = car.data.max_health                    # the way MissionManager does it
	await frames(5)
	check(body != null and body.get_surface_override_material(0) != CarFire._char and CarFire.of(car) == null and car.condition() == VehicleDamage.Stage.SOUND,
		"with its health back nothing smokes, burns or is black")
	# bullets take the same road
	await _fresh()
	car.apply_hit_damage(450.0, car.global_position + Vector3(0, 0.5, 2.0), null)
	var one := CarFire.of(car) != null and car.condition() == VehicleDamage.Stage.SMOKING
	car.apply_hit_damage(320.0, car.global_position + Vector3(0, 0.5, 2.0), null)
	check(one and CarFire.of(car) != null and CarFire.of(car)._fire != null and car.condition() == VehicleDamage.Stage.BURNING, "bullets: smoke, then fire")
	car.repair(0.5)
	await frames(3)
	check(car.condition() == VehicleDamage.Stage.SMOKING and CarFire.of(car) != null and CarFire.of(car)._fire == null, "half repaired: it smokes and does not burn")
	# broken by design (the workshop's pickup): it does not drive, but a scratch is no fuse
	await _fresh()
	car.data = car.data.duplicate() as VehicleData
	car.data.wreck_health_fraction = 0.24
	car.repair(0.24)
	car.take_damage(5.0, null, 3.0)
	car.apply_hit_damage(20.0, car.global_position + Vector3(0, 0.5, 2.0), null)
	await frames(420)
	fire = CarFire.of(car)
	check(car.is_wrecked() and car.condition() == VehicleDamage.Stage.FAILING and car.health > 200.0 and fire != null and fire.fuse < 0.0 and fire._fire == null and not fire.burnt,
		"a car broken by design is scratched and shot at: 7 s later it still stands there (%.0f health)" % car.health)
	car.data.wreck_health_fraction = 0.0
	car.repair()
	await frames(5)
	check(CarFire.of(car) == null and car.condition() == VehicleDamage.Stage.SOUND, "repaired: no smoke, no soot")
	car.data.wreck_health_fraction = 0.24
	car.repair(0.24)
	car.take_damage(car.health, null, 12.0)
	await frames(260)
	check(CarFire.of(car) != null and CarFire.of(car).burnt, "shot to pieces it does blow up")

# --- D, E: the real streets ------------------------------------------------------

func _person(at: Vector3, to: Vector3, speed := 1.5) -> NPCController:
	var peds := world.get_node("Pedestrians") as PedestrianSystem
	var n := peds.spawn_at(Vector2i(2, 2), 0, at)
	peds.peds.erase(n)
	n.route = null
	if speed > 0.0:
		n._move_to(to, speed)
	return n

func _free_all(list: Array) -> void:
	for n in list:
		if is_instance_valid(n):
			n.queue_free()

## A sedan at `xf` with Jason at the wheel (nothing pressed).
func _with_jason(xf: Transform3D) -> void:
	if is_instance_valid(car):
		if car.driver != null:
			car.eject_driver()
			await frames(4)
		car.queue_free()
	await frames(3)
	car = (world.get_node("WorldStreamer") as WorldStreamer).make_car("VH_Sedan_01", xf)
	world.vehicles_root.add_child(car)
	await frames(40)
	world.player.global_position = car.global_transform * Vector3(2.0, 0.1, 0.4)
	await frames(4)
	car.enter(world.player)
	var t := 0
	while car.state != Vehicle.State.DRIVING and t < 400:
		await physics_frame
		t += 1
	top_dv = 0.0
	top_spin = 0.0

func _streets() -> void:
	world = (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	world.save_slot = ""
	root.add_child(world)
	current_scene = world
	var streamer := world.get_node("WorldStreamer") as WorldStreamer
	(world.get_node("Traffic") as TrafficSystem).suspended = true
	(world.get_node("Pedestrians") as PedestrianSystem).max_peds = 0
	await frames(5)
	world.player.global_position = Vector3(-120, 0.3, 165)
	(world.player.get_node("Health") as DamageReceiver).invulnerable = true
	var map := world.get_world_3d().navigation_map
	var until := Time.get_ticks_msec() + 300000
	await frames(60)
	while Time.get_ticks_msec() < until and not (streamer.settled() and NavigationServer3D.map_get_closest_point(map, world.player.global_position).distance_to(world.player.global_position) < 3.0):
		await physics_frame
	var pole: Node3D = null
	for n: Node3D in world.find_children("*", "Node3D", true, false):
		if n.scene_file_path.contains("SM_LA_PowerPole") and (pole == null or n.global_position.distance_to(world.player.global_position) < pole.global_position.distance_to(world.player.global_position)):
			pole = n
	check(pole != null and pole.global_position.distance_to(world.player.global_position) < 30.0, "a street pole at the kerb")
	var out := Vector3(0, 0, -1)                              # from this pole to the road
	var along := Vector3(1, 0, 0)

	# D1 the picture of 17:54: nose at the pole, people at its side, then reverse on the trigger
	var worst := 0.0
	var spin := 0.0
	var lost := 0.0
	var pressed := 0
	for off: float in [0.0, 0.6, 0.85]:
		var fwd := (-out).rotated(Vector3.UP, deg_to_rad(25.0))
		var at := pole.global_position - fwd * 6.0 + fwd.cross(Vector3.UP) * off
		at.y = 0.3
		await _with_jason(Transform3D(Basis.looking_at(-fwd, Vector3.UP), at))
		Input.action_press("vehicle_accelerate", 0.4)
		await frames(200)
		Input.action_release("vehicle_accelerate")
		var people := []
		for k: float in [-1.0, 0.5, 1.2]:
			people.append(_person(car.global_transform * Vector3(-2.2, 0.3, k), car.global_transform * Vector3(6.0, 0.1, k)))
		top_dv = 0.0
		top_spin = 0.0
		await watch(300)
		pressed += people.filter(func(n): return absf((car.global_transform.affine_inverse() * n.global_position).x) < 1.6).size()
		Input.action_press("vehicle_brake")
		await watch(150)
		Input.action_release("vehicle_brake")
		worst = maxf(worst, top_dv)
		spin = maxf(spin, top_spin)
		lost += car.data.max_health - car.health
		_free_all(people)
	check(pressed >= 3, "passers-by really stood against the car (%d)" % pressed)
	check(worst < 1.5 and spin < 1.2, "nose at a pole, people at the side, reverse: nothing throws the car (hardest jump %.2f m/s, spin %.2f)" % [worst, spin])
	check(lost == 0.0, "and it is not damaged (%.0f)" % lost)

	# D4 F-3-5: under gas against the pole
	var hints := (world.get_node("HUD") as HUD).control_hints
	var front := -out
	var stand := pole.global_position - front * 4.5
	stand.y = 0.3
	await _with_jason(Transform3D(Basis.looking_at(-front, Vector3.UP), stand))
	var idle := car.engine_pitch
	check(not hints.text.contains("blocking") and not car.damage.held, "nothing is blocked yet")
	Input.action_press("vehicle_accelerate")
	await frames(240)
	check(car.linear_velocity.length() < 0.4 and car.damage.held and hints.text.contains("blocking") and car.engine_pitch > idle * 1.2,
		"full gas at the pole: the engine strains (%.2f, idle %.2f) and the hint says why" % [car.engine_pitch, idle])
	check(car.health == car.data.max_health, "and it costs nothing (%.0f)" % car.health)
	Input.action_release("vehicle_accelerate")
	Input.action_press("vehicle_brake")
	await frames(90)
	check(not car.damage.held and not hints.text.contains("blocking") and car.forward_speed < -0.5, "reverse gets it off the pole and the hint goes")
	Input.action_release("vehicle_brake")
	await frames(120)
	# D5 F-4-2: it dies with Jason in it
	car.take_damage(car.health - car.data.max_health * 0.2, null, 12.0)
	check(hints.text.contains("on fire") and hints.text.contains("Accelerate"), "on fire: the driver is told to get out, and it still drives")
	car.take_damage(car.health, null, 12.0)
	check(hints.text.contains("Engine dead") and hints.text.contains("Get out") and not hints.text.contains("Accelerate"), "dead: it says so, no driving controls (%s)" % hints.text.replace("\n", " / "))
	car.request_exit()
	var wait := 0
	while car.driver != null and wait < 200:
		await physics_frame
		wait += 1
	check(car.driver == null and world.player.global_position.distance_to(car.global_position) < 3.5 and car.get_enter_distance(world.player) == INF
		and not world.player.try_enter_vehicle() and world.player.vehicle == null, "he gets out; the dead car is not offered again")
	car.repair()
	check(car.get_enter_distance(world.player) < 3.0, "repaired it is")
	await frames(3)

	# D2 Jason on foot between two cars
	var spot := pole.global_position + out * 8.0 + along * 9.0
	spot.y = 0.3
	var lane := Transform3D(Basis.looking_at(-along, Vector3.UP), spot)
	await _with_jason(lane)
	car.eject_driver()
	await frames(6)
	car.control_override = true
	world.player.input_enabled = false
	world.player.global_position = car.global_transform * Vector3(-0.3, 0.1, -3.0)
	var pusher := streamer.make_car("VH_Sedan_01", lane * Transform3D(Basis(Vector3.UP, PI), Vector3(0.7, 0.1, 9)))
	world.vehicles_root.add_child(pusher)
	top_dv = 0.0
	top_spin = 0.0
	var was := car.linear_velocity
	for i in 480:
		pusher.set_controls(clampf((1.5 - pusher.forward_speed) * 0.5, 0.0, 1.0), 0, 0)
		await physics_frame
		top_dv = maxf(top_dv, (car.linear_velocity - was).length())
		was = car.linear_velocity
	check(top_dv < 2.0 and car.health == car.data.max_health, "a car creeping into this one, Jason behind it: no throw (%.2f m/s), no damage" % top_dv)
	pusher.queue_free()
	world.player.input_enabled = true

	# D3 / E1 a crowd against a standing car, nobody presses anything
	await _with_jason(lane)
	var crowd := []
	for k: float in [-1.4, -0.2, 1.1]:
		crowd.append(_person(car.global_transform * Vector3(3.4, 0.1, k), car.global_transform * Vector3(-6.0, 0.1, k)))
	await frames(10)
	var from := car.global_position
	top_dv = 0.0
	await watch(900)
	check(car.global_position.distance_to(from) < 0.05 and top_dv < 0.3, "15 s without input, three people against it: it stays (%.3f m)" % car.global_position.distance_to(from))
	_free_all(crowd)
	car.roll_on(car.global_basis.z * 3.0)
	await frames(720)
	from = car.global_position
	await frames(900)
	check(car.global_position.distance_to(from) < 0.05, "a rolling car comes to rest and stays there (%.3f m in 15 s)" % car.global_position.distance_to(from))

	# E2 street furniture
	var bins := {}
	for n: Node3D in world.find_children("*", "Node3D", true, false):
		var id := n.scene_file_path.get_file().get_basename()
		if LooseProps.KINDS.has(id) or id == "SM_LA_Hydrant":
			bins[id] = n
	check(bins.size() >= 7, "the streets have loose things in them (%s)" % [bins.keys()])
	var stuck := []
	var hydrant := -1.0
	for id: String in bins:
		await _with_jason(lane)
		var thing := (load((bins[id] as Node3D).scene_file_path) as PackedScene).instantiate() as Node3D
		(bins[id] as Node3D).get_parent().add_child(thing)
		thing.global_transform = Transform3D(car.global_basis, car.global_transform * Vector3(0, 0, 3.5))
		await frames(4)
		from = car.global_position
		Input.action_press("vehicle_accelerate")
		await frames(110)
		Input.action_release("vehicle_accelerate")
		var gone := car.global_position.distance_to(from)
		if id == "SM_LA_Hydrant":
			hydrant = gone
		elif gone < 5.0 or car.health < car.data.max_health:
			stuck.append("%s %.1f m" % [id, gone])
		var holder := thing.get_parent()
		(holder if holder is RigidBody3D else thing).queue_free()
	check(stuck.is_empty(), "none of them stops a car at full gas %s" % [stuck])
	check(hydrant >= 0.0 and hydrant < 2.0, "a hydrant does (%.1f m)" % hydrant)

	# E3 people are people, not walls
	for v: float in [3.0, 14.0]:
		await _with_jason(lane)
		var who := _person(car.global_transform * Vector3(0.3, 0.1, 9.0), Vector3.ZERO, 0.0)
		await frames(20)
		car.roll_on(car.global_basis.z * v)
		top_dv = 0.0
		from = car.global_position
		if v < 5.0:
			Input.action_press("vehicle_accelerate", 0.25)     # he must be reached, not nearly
		await watch(int(60 * 14.0 / v))
		Input.action_release("vehicle_accelerate")
		check(car.global_position.distance_to(from) > 12.0, "the car went on past him (%.1f m)" % car.global_position.distance_to(from))
		var local := car.global_transform.affine_inverse() * who.global_position
		check(top_dv < 1.0 and car.health == car.data.max_health, "a person does not stop the car at %.0f km/h (%.2f m/s)" % [v * 3.6, top_dv])
		if v < 5.0:
			check(not who.is_dead() and (absf(local.x) > 1.1 or absf(local.z) > 2.5), "pushed aside, unhurt (%s)" % local)
		else:
			check(who.is_dead() and local.z < -2.0, "run over, and lies behind the car (%s)" % local)
		who.queue_free()
	car.eject_driver()
	await frames(5)
