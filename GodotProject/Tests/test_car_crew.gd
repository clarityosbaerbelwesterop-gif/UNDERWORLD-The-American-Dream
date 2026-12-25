extends SceneTree
## T-OW-20 - there are people in the cars, and cars can be shot at.
##   1. every ambient car has a driver: a posed mesh on the seat, head under the roof, no skeleton
##   2. taking such a car puts him on the street, alive and running, and earns a star
##   3. a round through his window kills him and the car rolls out
##   4. the player's pistol damages a car: smoke, fire, a blast after the fuse, a black shell
##   5. a car wrecked by a crash takes the same road (T-VEH-09): dead engine, fuse, blast
## Negative controls: UW_CREW_SABOTAGE=empty (1-3 fail), =bulletproof (4 fails); UW_VEHDMG_SABOTAGE=silent (4 and 5 fail).
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

## What a bullet from his shoulder would meet first on the way to `to`.
func _line_hits(player: PlayerController, to: Vector3) -> Object:
	var from := player.global_position + Vector3(0, 1.4, 0)
	var q := PhysicsRayQueryParameters3D.create(from, to + (to - from) * 0.1, 1 | 4 | 8, player.get_self_rids())
	return player.get_world_3d().direct_space_state.intersect_ray(q).get("collider")

## A free place for him, `far` metres from `car`.
func _clear_spot(car: Vehicle, far: float) -> Vector3:
	var box := BoxShape3D.new()
	box.size = Vector3(0.9, 1.4, 0.9)
	for i in 24:
		var at := car.global_position + Vector3(0, 0, far).rotated(Vector3.UP, TAU * i / 24.0)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = box
		q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 1.1, 0))
		q.collision_mask = 1 | 4 | 8
		if car.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			return at + Vector3(0, 0.2, 0)
	return car.global_position + Vector3(0, 0.2, far)

## A place for a car `far` metres away with nothing on it or in front of it.
func _open_ground(player: PlayerController, far: float) -> Vector3:
	var box := BoxShape3D.new()
	box.size = Vector3(4.6, 1.2, 5.2)
	for i in 24:
		var at := player.global_position + Vector3(0, 0.3, far).rotated(Vector3.UP, TAU * i / 24.0)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = box
		q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 0.7, 0))
		q.collision_mask = 1 | 4 | 8
		if player.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty() and _line_hits(player, at + Vector3(0, 0.3, 0)) == null:
			return at
	return player.global_position + Vector3(0, 0.3, far)

func _run() -> void:
	var world := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	root.add_child(world)
	current_scene = world
	var streamer := world.get_node("WorldStreamer") as WorldStreamer
	var traffic := world.get_node("Traffic") as TrafficSystem
	var peds := world.get_node("Pedestrians") as PedestrianSystem
	var wanted := world.get_node("Wanted") as WantedSystem
	var player := world.player
	var until := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < until and (traffic.active_cars().size() < 5 or not streamer.pending.is_empty()):
		await physics_frame
	# the walkable map is built on a thread: wait for it by the clock, frames run faster than real time here
	var map := world.get_world_3d().navigation_map
	while Time.get_ticks_msec() < until and NavigationServer3D.map_get_closest_point(map, player.global_position).distance_to(player.global_position) > 5.0:
		await physics_frame
	(player.get_node("Health") as DamageReceiver).invulnerable = true
	var cars: Array = traffic.active_cars()
	check(cars.size() >= 5, "traffic is on the road (%d cars)" % cars.size())
	var without := 0
	var looks := {}
	var wrong := PackedStringArray()
	var heavy := 0
	for car: Vehicle in cars:
		var d := CarCrew.of(car)
		if d == null:
			without += 1
			continue
		looks[(d.get_meta(&"uw_look") as Dictionary)["key"]] = true
		var tris := 0
		for i in d.mesh.get_surface_count():
			tris += (d.mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		heavy = maxi(heavy, tris)
		var box := d.transform * d.mesh.get_aabb()
		var body := _body_box(car)
		if box.end.y > body.end.y or box.position.y < body.position.y - 0.05 or box.size.y < 0.9 or box.size.y > 1.6 \
				or not body.grow(0.02).encloses(box):
			wrong.append("%s %s in %s" % [car.data.model_scene.resource_path.get_file(), box, body])
	check(without == 0, "every one of them has a driver (%d without)" % without)
	check(looks.size() >= mini(4, cars.size() - 1) and looks.size() > 0, "they are different people (%d looks)" % looks.size())
	check(wrong.is_empty() and without == 0, "each sits inside his car, upright, under the roof %s" % wrong)
	check(heavy > 0 and heavy < 6000, "a driver is a light mesh (%d triangles at most)" % heavy)

	# 2. carjacking
	wanted.clear()
	var mine: Vehicle = cars[0]
	mine.linear_velocity = Vector3.ZERO
	player.global_position = mine.global_position + mine.global_basis.x * 2.2 + Vector3(0, 0.2, 0)
	await frames(2)
	var who := String((CarCrew.of(mine).get_meta(&"uw_look") as Dictionary)["key"]) if CarCrew.of(mine) != null else ""
	mine.linear_velocity = Vector3.ZERO
	mine.enter(player)
	await frames(4)
	check(player.vehicle == mine and CarCrew.of(mine) == null, "the seat is free when Jason gets in")
	var out := peds.alive().filter(func(n: Node3D) -> bool: return n.global_position.distance_to(mine.global_position) < 6.0 and n.get_meta(&"uw_look") == who)
	check(out.size() == 1, "the very same driver stands in the street (%s)" % who)
	check(wanted.stars >= 1, "taking a car with somebody in it is noticed (%d stars)" % wanted.stars)
	if not out.is_empty():
		var victim := out[-1] as NPCController
		var from := victim.global_position
		await frames(150)
		check(is_instance_valid(victim) and not victim.is_dead() and victim.global_position.distance_to(from) > 3.0,
			"and runs (%.1f m in 2.5 s)" % (victim.global_position.distance_to(from) if is_instance_valid(victim) else -1.0))
	else:
		check(false, "and runs")
	mine.eject_driver()
	await frames(10)
	wanted.clear()

	# 3. through the window
	var other: Vehicle = null
	for car: Vehicle in traffic.active_cars():
		if car != mine and not car.is_wrecked():
			other = car
			break
	var pts := VehicleTargeting.car_points(other)
	other.apply_hit_damage(25.0, (pts[0] as Vector3) + other.global_basis.x * 0.4, player)
	check(CarCrew.is_dead(other), "a round through the window hits the driver")
	check(wanted.stars >= 2, "that is a killing (%d stars)" % wanted.stars)
	await frames(240)
	check(is_instance_valid(other) and CarCrew.is_dead(other) and absf(other.forward_speed) < 1.5, "the car rolls out (%.1f m/s)" % (other.forward_speed if is_instance_valid(other) else -99.0))
	wanted.clear()

	# 4. the pistol against the bodywork, aimed low so nobody's window is hit
	var target := streamer.make_car("VH_Sedan_01", Transform3D(Basis.IDENTITY, _open_ground(player, 9.0)))
	target.add_to_group(&"traffic")
	world.vehicles_root.add_child(target)
	await frames(40)
	(player.get_node("Health") as DamageReceiver).invulnerable = false
	var gun := (player.get_node("WeaponController") as Node).get("weapon") as Weapon
	var full := target.health
	# a passer-by may walk through the line of fire
	for i in 600:
		if _line_hits(player, target.global_position + Vector3(0, 0.55, 0)) == target:
			break
		await physics_frame
	var aim := (target.global_position + Vector3(0, 0.55, 0) - (player.global_position + Vector3(0, 1.4, 0))).normalized()
	var origin := player.global_position + Vector3(0, 1.4, 0)
	gun.trigger(true, true, origin, aim, {}, player, player.get_self_rids())
	check(target.health < full, "one round from the pistol damages the car (%.0f of %.0f)" % [target.health, full])
	target.apply_hit_damage(target.health - full * 0.4, target.global_position + Vector3(0, 0.3, 1.5), player)
	var fire := CarFire.of(target)
	check(fire != null and fire._smoke != null and fire._fire == null, "below half it smokes")
	target.apply_hit_damage(full * 0.2, target.global_position + Vector3(0, 0.3, 1.5), player)
	check(fire != null and fire._fire != null and fire.fuse < 0.0, "below a quarter it burns, no blast yet")
	target.apply_hit_damage(full, target.global_position + Vector3(0, 0.3, 1.5), player)
	check(fire != null and fire.fuse > 3.0, "shot to pieces: there are seconds to get away (%.1f)" % (fire.fuse if fire else -1.0))
	# 14 m from the car itself. (Before: 14 m north of where he stood, which was 5 m from a car that stood north of him.)
	player.global_position = _clear_spot(target, 14.0)
	player.velocity = Vector3.ZERO
	var by_blast := [0.0]
	(player.get_node("Health") as DamageReceiver).damaged.connect(func(info: DamageInfo) -> void:
		if info.weapon_id == "car_blast":
			by_blast[0] += info.amount)
	var gap := player.global_position.distance_to(target.global_position)
	var rest := target.global_position.y
	var top := rest
	for i in 420:                                   # the fuse is a few seconds long and never the same
		await physics_frame
		if fire == null or fire.burnt:
			break
	for i in 90:
		await physics_frame
		top = maxf(top, target.global_position.y)
	check(fire != null and fire.burnt and top > rest + 0.15, "it blows up and jumps (%.2f m)" % (top - rest))
	check(absf(gap - 14.0) < 0.6 and by_blast[0] == 0.0 and not player.is_dead(), "%.1f m away is far enough (%.0f damage from the blast)" % [gap, by_blast[0]])

	# the police come in pairs, and get out
	for d: Dictionary in wanted.cruisers:
		(d["car"] as Node).queue_free()
	await frames(3)
	wanted.set_level(2, "test")
	var arrive := 0
	while wanted.cruisers.is_empty() and arrive < 900:
		arrive += 1
		await physics_frame
	var cruiser: Vehicle = wanted.cruisers[0]["car"] if not wanted.cruisers.is_empty() else null
	check(cruiser != null and CarCrew.of(cruiser) != null and CarCrew.of(cruiser, CarCrew.PASSENGER) != null, "two officers sit in the cruiser")
	if cruiser != null:
		cruiser.global_position = player.global_position + Vector3(12, 0.3, 0)
		cruiser.linear_velocity = Vector3.ZERO
		await frames(30)
		check(CarCrew.of(cruiser) == null and wanted.cops.size() >= 2, "and get out when they are there (%d)" % wanted.cops.size())
	wanted.clear()

	# 5. crash wreck. Since T-VEH-09 crashes and bullets take the same road (test_vehicle_damage, part C); the old
	#    check here ("just stops") set the health by hand and passed only while nothing touched that car.
	(player.get_node("Health") as DamageReceiver).invulnerable = true
	var crash := streamer.make_car("VH_Sedan_01", Transform3D(Basis.IDENTITY, _open_ground(player, 9.0)))
	world.vehicles_root.add_child(crash)
	await frames(40)
	check(CarFire.of(crash) == null and crash.condition() == VehicleDamage.Stage.SOUND, "a sound car that only stands there does not smoke")
	crash.take_damage(crash.health + 1.0, null, 20.0)          # the crash that kills the engine
	var end := CarFire.of(crash)
	check(end != null and end.fuse > 3.0 and not end.burnt and crash.is_wrecked(),
		"a car wrecked by a crash has a dead engine and seconds to get away (%.1f)" % (end.fuse if end else -1.0))
	for i in 420:
		await physics_frame
		if end == null or end.burnt:
			break
	check(end != null and end.burnt, "and it blows up like a shot one")
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	await AudioDirector.quit_game(self, 0 if failures.is_empty() else 1)

func _body_box(car: Vehicle) -> AABB:
	var out := AABB()
	for m: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		if String(m.name).begins_with("Crew") or m.mesh == null:
			continue
		var b := car.global_transform.affine_inverse() * m.global_transform * m.get_aabb()
		out = b if out.size == Vector3.ZERO else out.merge(b)
	return out
