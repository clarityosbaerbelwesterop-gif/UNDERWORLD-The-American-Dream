extends SceneTree
## T-OW-19 - walk-in shops and garages.
##   * data: every type has a building, every tape site exists once, scenes and models exist
##   * the real LA world: one liquor store, one cleaners, one garage are furnished when the player comes near
##     and cleared behind him; the shop windows turn clear and get their fake room back
##   * a body of the player's size reaches every till, counter, safe and find through the front door, and
##     the player really walks in with the stick held forward
##   * buying, holding up the clerk, till, safe, finds; loot does not refill at once; tapes are saved
## Negative controls: UW_INTERIOR_SABOTAGE=nostream | free | noalarm | regrow.
const SLOT := "campaign3_world_la"
const HZ := 60.0
const STEP := 0.2
const RADIUS := 0.35
const KEYS := ["liquor", "cleaners", "garage"]

var failures: PackedStringArray = []
var w: WorldRoot
var it: InteriorSystem

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func until(cond: Callable, max_s: float) -> bool:
	for i in int(max_s * HZ):
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _initialize() -> void:
	_run.call_deferred()

func _put(p: Vector3) -> void:
	w.player.global_position = p + Vector3.UP * 0.08
	w.player.velocity = Vector3.ZERO

func _run() -> void:
	print("[GPTEST] == walk-in buildings (T-OW-19)")
	if OS.get_environment("UW_SAVE_DIR").strip_edges().is_empty():
		push_error("interior test needs UW_SAVE_DIR")
		quit(2)
		return
	CampaignSlots.active = 3
	SaveGame.delete(SLOT)
	w = (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	root.add_child(w)
	await frames(60)
	it = w.get_node("Interiors") as InteriorSystem
	_data()
	for key: String in KEYS:
		await _place(key)
	await _shop()
	await _tapes()
	w.queue_free()
	await frames(3)
	SaveGame.delete(SLOT)
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)

func _data() -> void:
	var count := {}
	for id: String in it.index:
		var k: String = it.index[id].type.key
		count[k] = int(count.get(k, 0)) + 1
	check(int(count.get("liquor", 0)) >= 40 and int(count.get("cleaners", 0)) >= 80 and int(count.get("garage", 0)) >= 60,
		"walk-in buildings in LA: %s" % count)
	var files := 0
	for path in it._paths():
		files += 0 if ResourceLoader.exists(path) else 1
	check(files == 0, "every fitting, clerk and find exists (%d missing)" % files)
	var sites: Array = it.config.tapes.sites
	var seen := {}
	var lost := 0
	for s: String in sites:
		seen[s] = true
		lost += 0 if it.index.has(s) else 1
	check(sites.size() == 24 and seen.size() == 24 and lost == 0, "24 mixtapes in 24 real buildings (%d lost)" % lost)
	var kinds := {}
	for id: String in it.index:
		for p in ["find_a", "find_b", "find_c"]:
			kinds[it.find_at(id, p)] = true
	check(kinds.has("cash") and kinds.has("medkit") and kinds.has("ammo") and kinds.has("tape_1"), "different things to find")

func _first(key: String) -> Dictionary:
	for s: String in it.config.tapes.sites:
		if it.index[s].type.key == key:
			return it.index[s]
	return {}

func _door(site: Dictionary) -> Vector3:
	# front = +Z in the building's frame; the garage's roller door is there too
	return site.xform * Vector3(0, 0.16, float(site.type.room[1]) + 3.0)

func _panes(building: Node3D) -> Array:
	var out := []
	for n in building.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m != null and m.resource_name.ends_with("_StoreGlass"):
				out.append(mi.get_surface_override_material(i))
	return out

func _place(key: String) -> void:
	var entry := _first(key)
	var id: String = entry.id
	_put(_door(entry))
	w.player.input_enabled = false
	var ok := await until(func(): return it.open_sites.has(id), 15.0)
	check(ok, "%s (%s) is furnished when the player comes near" % [key, id])
	if not ok:
		return
	await frames(30)
	var site: Dictionary = it.open_sites[id]
	var building: Node3D = site.building
	if key != "garage":
		var clear := true
		for m in _panes(building):
			clear = clear and m == it._clear_glass
		check(clear and not _panes(building).is_empty(), "%s: one looks through the shop window into the real room" % key)
		check(await until(func(): return is_instance_valid(site.clerk), 5.0), "%s: a clerk is behind the counter" % key)
	_reach(key, site)
	await _walk_in(key, site)
	# and gone again
	var node: Node3D = site.node
	_put(_door(entry) + Vector3(0, 0, 0) + (Vector3.ZERO - _door(entry)).normalized() * 75.0 + Vector3.UP * 0.5)
	await until(func(): return not it.open_sites.has(id), 6.0)
	await frames(3)
	check(not it.open_sites.has(id) and not is_instance_valid(node), "%s: cleared behind the player" % key)
	if key != "garage" and is_instance_valid(building):
		var fake := true
		for m in _panes(building):
			fake = fake and m is ShaderMaterial
		check(fake, "%s: the window shows its fake room again" % key)
	w.player.input_enabled = true

## Flood fill with the player's capsule from the pavement: what can he walk up to?
func _reach(key: String, site: Dictionary) -> void:
	var space := w.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = 1.75
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = 1
	var start := Vector2i(0, roundi((float(site.type.room[1]) + 2.0) / STEP))
	var open: Array[Vector2i] = [start]
	var seen := {start: true}
	var lim := Vector2(float(site.type.room[0]) + 0.6, float(site.type.room[1]) + 2.6) / STEP
	while not open.is_empty():
		var c: Vector2i = open.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if seen.has(n) or absf(n.x) > lim.x or absf(n.y) > lim.y:
				continue
			q.transform = Transform3D(Basis.IDENTITY, site.xform * Vector3(n.x * STEP, 0.16 + 0.10 + cap.height * 0.5, n.y * STEP))
			if space.intersect_shape(q, 1).is_empty():
				seen[n] = true
				open.append(n)
	for point: String in site.points:
		if point in ["clerk", "counter", "snack"]:
			continue
		var p: Vector3 = site.points[point]
		var best := INF
		for c: Vector2i in seen:
			if absf(c.x * STEP) <= float(site.type.room[0]) and absf(c.y * STEP) <= float(site.type.room[1]):
				best = minf(best, Vector2(c.x * STEP - p.x, c.y * STEP - p.z).length())
		check(best < InteriorSystem.REACH - 0.1, "%s: %s can be reached on foot (%.2f m)" % [key, point, best])
	if site.points.has("clerk"):
		var c: Vector3 = site.points.clerk
		var behind := INF
		for s: Vector2i in seen:
			behind = minf(behind, Vector2(s.x * STEP - c.x, s.y * STEP - c.z).length())
		check(behind < 0.9, "%s: one gets behind the counter (%.2f m)" % [key, behind])

func _walk_in(key: String, site: Dictionary) -> void:
	_put(_door(site))
	w.player.input_enabled = true
	var inward: Vector3 = -(site.xform.basis as Basis).z
	w.player.camera_rig.yaw = atan2(-inward.x, -inward.z)
	await frames(5)
	Input.action_press("move_forward")
	var inside := await until(func():
		var l: Vector3 = (site.xform as Transform3D).affine_inverse() * w.player.global_position
		return l.z < float(site.type.room[1]) - 0.8, 6.0)
	Input.action_release("move_forward")
	var stopped: Vector3 = (site.xform as Transform3D).affine_inverse() * w.player.global_position
	var touch := w.player.get_last_slide_collision()
	check(inside, "%s: the player walks in through the door (reached %.2f / %.2f / %.2f%s)" % [key, stopped.x, stopped.y, stopped.z,
		"" if inside or touch == null else ", against %s at %.2f m" % [touch.get_collider().name, touch.get_position().y]])
	w.player.input_enabled = false

func _use(site: Dictionary, local: Vector3) -> bool:
	_put(site.xform * Vector3(local.x, 0.16, local.z))
	await frames(4)
	return it.try_interact(w.player)

func _shop() -> void:
	var entry := _first("liquor")
	var id: String = entry.id
	var hp := w.player.health
	hp.invulnerable = true
	_put(_door(entry))
	w.player.input_enabled = true
	if not await until(func(): return it.open_sites.has(id) and is_instance_valid(it.open_sites[id].clerk), 15.0):
		check(false, "shop open for business")
		return
	var site: Dictionary = it.open_sites[id]
	var wanted := w.get_node("Wanted") as WantedSystem
	wanted.clear()
	var counter: Vector3 = site.points.counter
	# buy
	w.add_cash(100 - w.cash, "test")
	hp.health = 40.0
	_put(site.xform * Vector3(counter.x, 0.16, counter.z))
	await frames(4)
	var hint := it.nearby_hint()
	check(String(hint.get("text", "")).contains("$12"), "the counter offers food with its price (%s)" % hint.get("text", ""))
	check(it.try_interact(w.player) and w.cash == 88 and is_equal_approx(hp.health, 85.0), "bought: cash %d, health %.0f" % [w.cash, hp.health])
	w.add_cash(-w.cash, "test")
	it.try_interact(w.player)
	check(w.cash == 0 and is_equal_approx(hp.health, 85.0), "no money, no food")
	check(wanted.stars == 0, "shopping is not a crime")
	# hold-up: aim at the clerk
	var clerk: NPCController = site.clerk
	var to := clerk.global_position + Vector3.UP * 1.1
	var cam := root.get_camera_3d()
	for i in int(4.0 * HZ):
		w.player.is_aiming = true
		cam.look_at(to)
		it._update_hold_up(1.0 / HZ)
		if w.cash > 0:
			break
	w.player.is_aiming = false
	var till: Array = site.type.register
	check(w.cash >= int(till[0]) and w.cash <= int(till[1]), "the clerk hands over the till ($%d)" % w.cash)
	check(wanted.stars >= 2, "a robbery brings the police (%d stars)" % wanted.stars)
	await frames(3)
	check(clerk.fsm.state == "flee", "the clerk ducks instead of serving")
	var had := w.cash
	var c: Vector3 = site.points.clerk
	await _use(site, c)
	check(w.cash == had, "the till is empty for now")
	# safe
	var s: Vector3 = site.points.safe
	await _use(site, s)
	check(not it.cracking.is_empty() and w.cash == had, "the safe takes time")
	await until(func(): return it.cracking.is_empty(), 6.0)
	var box: Array = site.type.safe
	check(w.cash - had >= int(box[0]) and w.cash - had <= int(box[1]), "the safe opens ($%d)" % (w.cash - had))
	had = w.cash
	it.cracking = {}
	it._taken.erase(id + "/safe")
	await _use(site, s)
	_put(site.xform * Vector3(0, 0.16, 0))
	await frames(10)
	check(it.cracking.is_empty() and w.cash == had, "walking away stops the work on the safe")
	it._mark(id, "safe")
	# restock
	var stocked := it._stocked(id, "register")
	it.clock += float(it.config.stream.restock_seconds) + 1.0
	check(not stocked and it._stocked(id, "register"), "the shop restocks after a while, not at once")
	wanted.clear()
	hp.invulnerable = false

func _tapes() -> void:
	var entry := _first("liquor")
	var id: String = entry.id
	var number: int = (it.config.tapes.sites as Array).find(id) + 1
	var point: String = "find_" + "abc"[(number - 1) % 3]
	var site: Dictionary = it.open_sites.get(id, {})
	if site.is_empty():
		check(false, "tape shop is open")
		return
	check(site.finds.has(point) and String(site.finds[point].what) == "tape_%d" % number, "the mixtape lies in its shop")
	if not site.finds.has(point):
		return
	var had := w.cash
	await _use(site, _stand(site, point))
	check(w.completed_jobs.has("tape_%d" % number) and it.tapes_found() == 1 and w.cash == had + 100, "tape picked up (%d of 24, $%d)" % [it.tapes_found(), w.cash - had])
	var saved := SaveGame.read(SLOT)
	check((saved.get("jobs", []) as Array).has("tape_%d" % number), "the tape is in the saved game")
	it.clock += 5000.0
	it._close(id)
	await until(func(): return it.open_sites.has(id), 5.0)
	check(not it.open_sites[id].finds.has(point), "a found tape never comes back")
	# the sixth tape pays its bonus
	for i in range(1, 25):
		if it.tapes_found() < 5 and not w.completed_jobs.has("tape_%d" % i):
			w.completed_jobs.append("tape_%d" % i)
	var other := _first("cleaners")
	var cid: String = other.id
	var n2: int = (it.config.tapes.sites as Array).find(cid) + 1
	w.completed_jobs.erase("tape_%d" % n2)
	if it.tapes_found() < 5:
		w.completed_jobs.append("tape_24")
	_put(_door(other))
	await until(func(): return it.open_sites.has(cid), 15.0)
	var p2: String = "find_" + "abc"[(n2 - 1) % 3]
	had = w.cash
	await _use(it.open_sites[cid], _stand(it.open_sites[cid], p2))
	check(it.tapes_found() == 6 and w.cash == had + 850, "six tapes pay a bonus (%d, $%d)" % [it.tapes_found(), w.cash - had])

## A spot next to a find, towards the middle of the room.
func _stand(site: Dictionary, point: String) -> Vector3:
	var p: Vector3 = site.points[point]
	var mid := Vector3(-p.x, 0, -p.z).normalized() * 0.8
	return p + mid
