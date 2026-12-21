extends SceneTree
## T-OW-11 (C6) - street life where the camera looks. Ambient cars and pedestrians must be in the
## picture, not only "somewhere around Jason". Counted like Tests/tools/capture_street_life.gd with
## StreetView.count_seen: inside the view frustum, closer than 150 m, no world geometry between lens
## and body (four sight lines, StreetView.sees). The world runs in a 1920x1080 SubViewport.
## Before T-OW-11 (the even spread, = UW_*_SABOTAGE=uniform, this test, 2026-12-14): 10 cars and 18
## pedestrians alive, in view LA street 0.0 cars / 1.2 pedestrians, turned round 0.6 / 2.0, NY
## brownstones 0.0 / 1.9; pedestrians popped up 38 m in front of the lens. Fourth view (14.12.): a
## 220 m move to Flatbush, filled 10 s later (the lavapipe capture had shown 1.5 pedestrians there).
## After the stacking/jam fix (14.12., seven seeds: default, UW_STREET_SEED 1 2 3 5 42 99): LA
## 2.6-4.6 / 5.2-10.6, turned 4.8-7.7 / 5.1-10.9, NY 3.9-7.0 / 5.1-9.5, Flatbush after the move
## 2.8-6.0 / 4.0-8.9; nobody above the street; at most 31 cars / 16 people spawned a minute. Same budgets.
## Tenth check (14.12.): nobody stands on another pedestrian's head or on street furniture - the first
## T-OW-11 spawns put people on top of each other (seed 5: 3 on one loop point beside a subway entrance,
## at 0.2 / 2.0 / 3.8 m) and one on a projecting sign's collision hull (seed 1, 1.3 m).
## Negative controls (debug builds only):
##   UW_TRAFFIC_SABOTAGE=uniform UW_PEDS_SABOTAGE=uniform  -> the old even spread   -> FAIL (in view)
##   UW_TRAFFIC_SABOTAGE=popin   UW_PEDS_SABOTAGE=popin    -> appear close in view  -> FAIL (pop-in)
##   UW_PEDS_SABOTAGE=stack UW_STREET_SEED=5   -> the first T-OW-11 spawns (discrete loop points, no
##       clearance, route points off the navmesh) -> FAIL (48 sightings above 1.2 m, up to 3.8 m)
##   UW_PEDS_SABOTAGE=jam UW_STREET_SEED=99    -> spawns fixed, but one walking line, the old recycler
##       and no turning round (head-on blocks, 7 people kept behind the lens) -> FAIL (turned 1.6)
##   UW_PEDS_SABOTAGE=spot (the spawn spot alone decides, the walk goes either way) is a comparison
##       mode now, NOT a control: with the walking fixed it fails only on some seeds (99: NY 2.7, 42:
##       Flatbush 2.5) and passes on the default seed - the route direction adds people, not always 3.

const SAMPLES := 24                       # one every 0.5 s
const MIN_CARS := 2.0                     # per view, on average (worst of 7 new seeds 2.6, best old 1.2)
const MIN_PEDS := 3.0                     # per view, on average (worst of 7 seeds 4.0 after the fix, best old 2.4)
const CAR_POPIN := 100.0                  # no car may appear in plain view closer than this
const PED_POPIN := 60.0
const EVEN_FLATBUSH := "0.0 / 1.9"        # the UW_*_SABOTAGE=uniform run, 2026-12-14
## feet on the sidewalk are at 0.16 m (spawn 0.25 m); 1.2 m and up = standing on another person's head or on
## street furniture (the first T-OW-11 spawns put several people on one sidewalk point: stacks at 2.0
## and 3.8 m, seeds 5 and 42; seed 1: on a projecting sign's hull at 1.3 m)
const ABOVE_STREET := 1.2

var fails := 0
var seen_car_spawn := INF                 # closest car / pedestrian that appeared in plain view
var seen_ped_spawn := INF
var car_spawns := 0                       # instancing churn while sampling
var ped_spawns := 0
var ped_above := 0                        # sightings of a pedestrian standing above the street
var ped_above_max := 0.0
var sampling := false
var cam: Camera3D
var screen: SubViewport                   # the game screen: 1920x1080 (headless windows are 64x64)

func check(cond: bool, msg: String) -> void:
	if cond:
		print("[GPTEST][PASS] ", msg)
	else:
		fails += 1
		print("[GPTEST][FAIL] ", msg)

func _initialize() -> void:
	_run()

func seconds(t: float) -> void:
	var n := int(t * 60.0)
	for i in n:
		await physics_frame

func _wait_until(cond: Callable, max_s: float) -> bool:
	var n := int(max_s * 60.0)
	for i in n:
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _on_car(car: Node3D) -> void:
	if sampling:
		car_spawns += 1
	var p := car.global_position + Vector3(0, 1.0, 0)
	if StreetView.sees(cam, p):
		seen_car_spawn = minf(seen_car_spawn, cam.global_position.distance_to(p))

func _on_ped(npc: Node3D) -> void:
	if sampling:
		ped_spawns += 1
	var p := npc.global_position + Vector3(0, 1.0, 0)
	if StreetView.sees(cam, p):
		seen_ped_spawn = minf(seen_ped_spawn, cam.global_position.distance_to(p))

func _world(scene: String) -> WorldRoot:
	var w := (load(scene) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	screen.add_child(w)
	await seconds(1.0)
	(w.get_node("Weather") as Weather).set_rain(0.0)           # dry spell: rain thins the pedestrians
	(w.get_node("TimeOfDay") as TimeOfDay).day_minutes = 1.0e6  # hold the city's start hour
	var hp := w.player.get_node_or_null("Health") as DamageReceiver
	if hp != null:
		hp.invulnerable = true
	cam = Camera3D.new()
	cam.fov = 62.0
	w.add_child(cam)
	cam.make_current()
	(w.get_node("Traffic") as TrafficSystem).car_spawned.connect(_on_car)
	(w.get_node("Pedestrians") as PedestrianSystem).npc_spawned.connect(_on_ped)
	var reseed := OS.get_environment("UW_STREET_SEED")     # flakiness runs: other random streets
	if reseed.is_valid_int():
		(w.get_node("Traffic") as TrafficSystem).rng.seed = int(reseed)
		(w.get_node("Pedestrians") as PedestrianSystem).rng.seed = int(reseed) + 1
	return w

## Looks from `at` (a lane centre, 1.6 m up) toward `look`, lets the street fill, then averages what the
## camera sees over 12 s. Jason waits on the sidewalk 5 m to the side: standing in the lane he holds up
## every car behind him (they brake for people), and those are the cars that would drive into the view.
## Returns [avg cars, avg pedestrians, most cars alive, most pedestrians alive].
func _view(w: WorldRoot, at: Vector3, look: Vector3, settle_s: float) -> Array:
	var tr := w.get_node("Traffic") as TrafficSystem
	var pd := w.get_node("Pedestrians") as PedestrianSystem
	var streamer := w.get_node("WorldStreamer") as WorldStreamer
	w.player.global_position = Vector3(at.x + 5.0, 0.5, at.z)
	cam.global_position = at
	cam.look_at(look, Vector3.UP)
	await _wait_until(func(): return streamer.pending.is_empty(), 10.0)
	await seconds(settle_s)
	var cars := 0
	var peds := 0
	var most_cars := 0
	var most_peds := 0
	sampling = true
	for k in SAMPLES:
		await seconds(0.5)
		cars += int(StreetView.count_seen(cam, tr.active_cars())["n"])
		peds += int(StreetView.count_seen(cam, pd.alive())["n"])
		most_cars = maxi(most_cars, tr.drivers.size())
		for n in pd.alive():
			var h := (n as Node3D).global_position.y
			if h > ABOVE_STREET:
				ped_above += 1
				ped_above_max = maxf(ped_above_max, h)
				print("[GPTEST][INFO] pedestrian above the street at %s" % str((n as Node3D).global_position.snapped(Vector3.ONE * 0.1)))
		most_peds = maxi(most_peds, pd.peds.size())
	sampling = false
	print("[GPTEST][INFO] view %s -> %s: in view %.1f cars / %.1f pedestrians, alive at most %d / %d" % [
		str(at), str(look), float(cars) / SAMPLES, float(peds) / SAMPLES, most_cars, most_peds])
	return [float(cars) / SAMPLES, float(peds) / SAMPLES, most_cars, most_peds]

func _run() -> void:
	print("[GPTEST] == street life in view (T-OW-11)")
	# headless windows are 64x64: a square view sees far less of the street than a 16:9 screen, so
	# the world runs inside a 1920x1080 screen (traffic and pedestrians ask their viewport's camera)
	screen = SubViewport.new()
	screen.size = Vector2i(1920, 1080)
	root.add_child(screen)
	await process_frame
	var vs := screen.get_visible_rect().size
	check(absf(vs.x / vs.y - 16.0 / 9.0) < 0.01, "the test camera sees a 16:9 frame like the game screen (%dx%d)" % [int(vs.x), int(vs.y)])
	var la := await _world("res://Scenes/World/LA_World.tscn")
	var tr := la.get_node("Traffic") as TrafficSystem
	var pd := la.get_node("Pedestrians") as PedestrianSystem
	var a := await _view(la, Vector3(-82.0, 1.6, 70.0), Vector3(-84.0, 4.0, -90.0), 15.0)
	check(a[0] >= MIN_CARS and a[1] >= MIN_PEDS,
		"LA street: %.1f cars and %.1f pedestrians in view on average (>= %.0f / %.0f; even spread 0.0 / 1.2)" % [a[0], a[1], MIN_CARS, MIN_PEDS])
	check(a[2] <= tr.max_cars and a[3] <= pd.max_peds,
		"same budget: at most %d cars (max %d) and %d pedestrians (max %d) alive" % [a[2], tr.max_cars, a[3], pd.max_peds])
	# turn around: the street behind Jason fills, the cars far behind the new view are recycled
	var b := await _view(la, Vector3(-82.0, 1.6, 70.0), Vector3(-80.0, 4.0, 230.0), 12.0)
	check(b[0] >= MIN_CARS and b[1] >= MIN_PEDS,
		"street life follows the camera: turned round %.1f cars and %.1f pedestrians in view (>= %.0f / %.0f; even spread 0.6 / 2.0)" % [b[0], b[1], MIN_CARS, MIN_PEDS])
	la.queue_free()
	await seconds(0.5)
	var ny := await _world("res://Scenes/World/NY_World.tscn")
	var c := await _view(ny, Vector3(-82.0, 1.6, -150.0), Vector3(-84.0, 5.0, -300.0), 15.0)
	check(c[0] >= MIN_CARS and c[1] >= MIN_PEDS,
		"NY brownstone street: %.1f cars and %.1f pedestrians in view (>= %.0f / %.0f; even spread 0.0 / 1.9)" % [c[0], c[1], MIN_CARS, MIN_PEDS])
	# a fast move (a car ride, a cut): 220 m on to Flatbush, the street there must fill within seconds -
	# what Jason left behind is recycled, not kept walking away down the new street
	var e := await _view(ny, Vector3(-82.0, 1.6, 70.0), Vector3(-84.0, 5.0, -90.0), 10.0)
	check(e[0] >= MIN_CARS and e[1] >= MIN_PEDS,
		"street life catches up after a 220 m move: Flatbush %.1f cars and %.1f pedestrians in view 10 s later (>= %.0f / %.0f; even spread %s)" % [e[0], e[1], MIN_CARS, MIN_PEDS, EVEN_FLATBUSH])
	check(seen_car_spawn >= CAR_POPIN,
		"no car appeared in plain view closer than %.0f m (closest: %s)" % [CAR_POPIN, ("%.0f m" % seen_car_spawn) if seen_car_spawn < INF else "none in view"])
	check(seen_ped_spawn >= PED_POPIN,
		"no pedestrian appeared in plain view closer than %.0f m (closest: %s)" % [PED_POPIN, ("%.0f m" % seen_ped_spawn) if seen_ped_spawn < INF else "none in view"])
	check(ped_above == 0,
		"nobody stands on another pedestrian's head or on street furniture: %d sightings above %.1f m in 96 samples (highest %.1f m)" % [ped_above, ABOVE_STREET, ped_above_max])
	# 48 s sampled in all: instancing a car or a person costs a frame, so recycling must not churn
	var per_min := 60.0 / (4.0 * SAMPLES * 0.5)
	check(car_spawns * per_min <= 40.0 and ped_spawns * per_min <= 60.0,
		"recycling does not churn: %.0f cars and %.0f pedestrians spawned per minute (<= 40 / 60)" % [car_spawns * per_min, ped_spawns * per_min])
	ny.queue_free()
	WorldLayout.set_city("LA")
	await seconds(0.3)
	print("[GPTEST] RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
