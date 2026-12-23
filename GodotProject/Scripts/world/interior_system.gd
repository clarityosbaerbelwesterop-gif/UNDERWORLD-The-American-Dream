# UNDERWORLD - walk-in buildings (T-OW-19). The shells of the liquor store, the cleaners and the garage have
# a real open doorway; this node furnishes them near the player (fittings, two lamps, a clerk, clear shop
# windows) and takes everything away again behind him. Inside: buy something, hold up the clerk, empty the
# till, crack the safe, pick up what lies around. 24 Radio Vega mixtapes are hidden across the city.
# Data: Data/World/interiors.json. Loot restocks after `restock_seconds`; tapes are saved for good (`jobs`).
# Negative controls: UW_INTERIOR_SABOTAGE=nostream | free | noalarm | regrow (debug builds only, TD-020).
class_name InteriorSystem
extends Node

signal site_opened(id: String, node: Node3D)
signal site_closed(id: String)
signal taken(id: String, what: String, value: int)

const DATA := "res://Data/World/interiors.json"
const NPC_SCENE := "res://Scenes/NPC/PT_NPC_Civilian.tscn"
const CLERK_PROFILE := "res://Data/AI/AI_Civilian.tres"
const TICK := 0.25
const REACH := 1.55        # horizontal distance at which E works
const NOTICE := 5.0        # ... and at which the prompt shows
const TAPE_KEY := "tape_"

var config: Dictionary = {}
var index: Dictionary = {}       # id -> {"id", "kit", "type", "xform"}
var open_sites: Dictionary = {}  # id -> site (index entry + "node", "finds", "clerk", "glass", "held")
var clock := 0.0
var cracking := {}               # {"id", "left"} while a safe is being opened

var _world: WorldRoot
var _taken := {}                 # "<site>/<point>" -> clock when it restocks
var _tick := 0.0
var _clear_glass: StandardMaterial3D
var _npc_scene: PackedScene
var _profile: AIProfile

static func sabotage(mode: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_INTERIOR_SABOTAGE").strip_edges() == mode

## Stable across world rebuilds that keep a building where it is.
static func site_id(key: String, pos: Array) -> String:
	return "%s@%d,%d" % [key, floori(float(pos[0]) + 0.5), floori(float(pos[2]) + 0.5)]

func _ready() -> void:
	_world = WorldRoot.of(self)
	config = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	for b: Dictionary in WorldLayout.data().get("buildings", []):
		var type: Dictionary = config.types.get(b.kit, {})
		if type.is_empty():
			continue
		var id := site_id(type.key, b.pos)
		index[id] = {"id": id, "kit": b.kit, "type": type,
			"xform": Transform3D(Basis(Vector3.UP, float(b.rot)), Vector3(b.pos[0], b.pos[1], b.pos[2]))}
	# T-OW-21: a yard behind the houses is a site without a shell: things to find, and a neighbour at the grill.
	for y: Dictionary in WorldLayout.data().get("yards", []):
		var type: Dictionary = config.yards.duplicate()
		type.finds = y.finds
		index[y.id] = {"id": y.id, "kit": "", "type": type, "yard": y, "xform": Transform3D(Basis.IDENTITY, WorldLayout.v3(y.pos))}
	if index.is_empty() or _world == null:
		set_physics_process(false)
		return
	add_to_group(&"interaction_handlers")
	_clear_glass = StandardMaterial3D.new()
	_clear_glass.resource_name = "M_City_ShopWindowClear"
	_clear_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_clear_glass.albedo_color = Color(0.72, 0.82, 0.84, 0.13)
	_clear_glass.roughness = 0.06
	_clear_glass.metallic_specular = 0.6
	_profile = (load(CLERK_PROFILE) as AIProfile).duplicate()
	_profile.cower_if_gain_below = 1.0e6   # a clerk ducks behind the counter instead of running
	for path in _paths():
		ResourceLoader.load_threaded_request(path)

func _paths() -> PackedStringArray:
	var out: PackedStringArray = [NPC_SCENE, config.tapes.model]
	for t: Dictionary in config.types.values():
		if t.has("scene"):
			out.append(t.scene)
		for c: String in t.get("clerks", []):
			out.append(_body(c))
	for f: Dictionary in config.finds.values():
		if f.has("model"):
			out.append(f.model)
	return out

static func _body(id: String) -> String:
	return "res://Assets/Characters/%s/%s.glb" % [id, id]

var _cache := {}
## Never blocks a frame: null until the background load has finished.
func _scene(path: String) -> PackedScene:
	if _cache.has(path):
		return _cache[path]
	match ResourceLoader.load_threaded_get_status(path):
		ResourceLoader.THREAD_LOAD_LOADED:
			_cache[path] = ResourceLoader.load_threaded_get(path)
		ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_request(path)
	return _cache.get(path)

# --- streaming ------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	clock += delta
	_update_hold_up(delta)
	_update_crack(delta)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TICK
	refresh()

## At most one site is furnished per call, nearest first.
func refresh() -> void:
	var focus := _world.focus_position()
	var s: Dictionary = config.stream
	for id: String in open_sites.keys():
		var site: Dictionary = open_sites[id]
		if _flat(site.xform.origin, focus) > float(s.free) or not is_instance_valid(site.building):
			_close(id)
	if sabotage("nostream"):
		return
	var best := ""
	var best_d := float(s.load)
	for id: String in index:
		var d := _flat(index[id].xform.origin, focus)
		if d < best_d and not open_sites.has(id):
			best = id
			best_d = d
	if best != "":
		if open_sites.size() >= int(s.max):
			var far := ""
			for id: String in open_sites:
				if far == "" or _flat(open_sites[id].xform.origin, focus) > _flat(open_sites[far].xform.origin, focus):
					far = id
			if _flat(open_sites[far].xform.origin, focus) > best_d + 4.0:
				_close(far)
		if open_sites.size() < int(s.max):
			_open(index[best])
	for site: Dictionary in open_sites.values():
		_update_clerk(site, _flat(site.xform.origin, focus))

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _building(site: Dictionary) -> Node3D:
	var streamer := _world.get_node_or_null("WorldStreamer") as WorldStreamer
	if streamer == null:
		return null
	var cell := streamer.loaded.get(WorldLayout.cell_of(site.xform.origin)) as Node3D
	if cell == null:
		return null
	if site.has("yard"):
		return cell.get_node("Props") as Node3D
	for b: Node3D in cell.get_node("Buildings").get_children():
		if b.scene_file_path.get_file().get_basename() == site.kit and _flat(b.global_position, site.xform.origin) < 0.5:
			return b
	return null

func _open(entry: Dictionary) -> void:
	for f: Dictionary in config.finds.values() + [config.tapes]:
		if f.has("model") and _scene(f.model) == null:
			return   # still loading in the background
	var building := _building(entry)
	if building == null:
		return
	var site := entry.duplicate()
	site.building = building
	site.finds = {}
	site.clerk = null
	site.glass = []
	site.held = 0.0
	var root := Node3D.new()
	root.name = "Interior_" + String(site.id).validate_node_name()
	if not site.has("yard"):
		site.xform = building.global_transform
	root.transform = site.xform
	site.node = root
	var points := {}
	if site.type.has("scene"):
		var ps := _scene(site.type.scene)
		if ps == null:
			root.free()
			return
		var fit := ps.instantiate() as Node3D
		fit.position.y = 0.16
		root.add_child(fit)
		for m in fit.find_children("SOCKET_*", "Node3D", true, false):
			var key := String(m.name).trim_prefix("SOCKET_").to_lower()
			points[key] = _local(m as Node3D, root)
		_open_windows(site)
	for i in (site.type.get("finds", []) as Array).size():
		var f: Array = site.type.finds[i]
		points["find_" + "abc"[i]] = Vector3(f[0], f[1], f[2])
	if site.has("yard") and site.yard.has("grill"):
		points["grill"] = WorldLayout.v3(site.yard.grill)
		points["counter"] = points.grill
		points["clerk"] = WorldLayout.v3(site.yard.cook)
	site.points = points
	for l: Array in site.type.lights:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(l[0], 2.75, l[1])
		lamp.omni_range = 6.5
		lamp.omni_attenuation = 1.2
		lamp.light_energy = 2.0
		lamp.light_color = Color(1.0, 0.94, 0.84)
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 28.0
		lamp.distance_fade_length = 10.0
		root.add_child(lamp)
	_world.add_child(root)
	open_sites[site.id] = site
	_lay_out_finds(site)
	site_opened.emit(site.id, root)

static func _local(n: Node3D, root: Node3D) -> Vector3:
	var t := Transform3D.IDENTITY
	var p: Node = n
	while p != root:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t.origin

## The fake room behind the panes gives way to the real one.
func _open_windows(site: Dictionary) -> void:
	for n in (site.building as Node3D).find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m != null and m.resource_name.ends_with("_StoreGlass"):
				site.glass.append([mi, i, mi.get_surface_override_material(i)])
				mi.set_surface_override_material(i, _clear_glass)

func _close(id: String) -> void:
	var site: Dictionary = open_sites[id]
	open_sites.erase(id)
	if cracking.get("id") == id:
		cracking = {}
	for g: Array in site.glass:
		if is_instance_valid(g[0]):
			(g[0] as MeshInstance3D).set_surface_override_material(g[1], g[2])
	if is_instance_valid(site.clerk):
		(site.clerk as Node).queue_free()
	if is_instance_valid(site.node):
		(site.node as Node).queue_free()
	site_closed.emit(id)

# --- the clerk -------------------------------------------------------------------------------------

func _update_clerk(site: Dictionary, distance: float) -> void:
	if not site.points.has("clerk") or site.has("clerk_dead"):
		return
	if is_instance_valid(site.clerk):
		if (site.clerk as NPCController).is_dead():
			site.clerk_dead = true
		elif distance > float(config.stream.clerk) + 8.0:
			(site.clerk as Node).queue_free()
			site.clerk = null
		return
	if distance > float(config.stream.clerk) or _stocked(site.id, "clerk") == false:
		return
	var bodies: Array = site.type.clerks
	var body := _scene(_body(bodies[absi(hash(site.id)) % bodies.size()]))
	if _npc_scene == null:
		_npc_scene = _scene(NPC_SCENE)
	if body == null or _npc_scene == null:
		return
	var npc := _npc_scene.instantiate() as NPCController
	npc.name = "Clerk_" + String(site.id).validate_node_name()
	npc.profile = _profile
	npc.get_node("Pose/Visual/CharacterVisual").set("model_scene", body)
	npc.rng_seed = absi(hash(site.id)) % 100000 + 1
	npc.position = site.xform * (site.points.clerk as Vector3)
	var to: Vector3 = site.xform.basis * ((site.points.counter as Vector3) - (site.points.clerk as Vector3))
	npc.rotation.y = atan2(to.x, to.z)
	npc.add_to_group(&"clerks")
	site.clerk = npc
	_world.add_child(npc)
	npc.died.connect(_on_clerk_died.bind(site.id))

## Kept as bodies on the street are: the crime counts, and nobody serves here until the shop restocks.
func _on_clerk_died(id: String) -> void:
	_mark(id, "clerk")
	_alarm("civilian_killed")

func _clerk_serves(site: Dictionary) -> bool:
	return is_instance_valid(site.clerk) and not (site.clerk as NPCController).is_dead() \
		and (site.clerk as NPCController).fsm.state == "idle"

func _bark(site: Dictionary, context: String) -> void:
	var barks := _world.get_node_or_null("Barks") as BarkSystem
	if barks != null and is_instance_valid(site.clerk):
		barks.say(site.clerk, context)

## Aim at the clerk for a moment and he hands over the till.
func _update_hold_up(delta: float) -> void:
	var p := _world.player
	for site: Dictionary in open_sites.values():
		if not site.points.has("register") or not _clerk_alive(site) or not _stocked(site.id, "register"):
			continue
		if not _threatens(p, site):
			site.held = maxf(site.held - delta, 0.0)
			continue
		if site.held == 0.0:
			(site.clerk as NPCController).send_event("heard_gunshot")
			_bark(site, "clerk_robbed")
			_alarm("robbery")
		site.held += delta
		if site.held >= float(config.stream.hold_up_seconds):
			site.held = 0.0
			_empty_register(site)

func _clerk_alive(site: Dictionary) -> bool:
	return is_instance_valid(site.clerk) and not (site.clerk as NPCController).is_dead()

func _threatens(p: PlayerController, site: Dictionary) -> bool:
	if p == null or not p.is_aiming or p.is_dead() or not _inside(site, p.global_position):
		return false
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var to := (site.clerk as Node3D).global_position + Vector3.UP * 1.1 - cam.global_position
	return to.length() < 11.0 and (-cam.global_basis.z).angle_to(to) < 0.16

func _alarm(crime: String) -> void:
	var wanted := _world.get_node_or_null("Wanted") as WantedSystem
	if wanted != null and not sabotage("noalarm"):
		wanted.report(crime)

# --- what lies around ------------------------------------------------------------------------------

func _stocked(id: String, point: String) -> bool:
	var key := id + "/" + point
	if _taken.has(key) and clock >= float(_taken[key]):
		_taken.erase(key)
	return not _taken.has(key)

func _mark(id: String, point: String) -> void:
	if not sabotage("free"):
		_taken[id + "/" + point] = clock + float(config.stream.restock_seconds)

## The same shop always has the same things in the same places.
func find_at(id: String, point: String) -> String:
	var tape := (config.tapes.sites as Array).find(id)
	if tape >= 0 and point == "find_" + "abc"[tape % 3]:
		return TAPE_KEY + str(tape + 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id + "/" + point)
	var total := 0.0
	for k: String in config.finds:
		total += float(config.finds[k].weight)
	var roll := rng.randf() * total
	for k: String in config.finds:
		roll -= float(config.finds[k].weight)
		if roll <= 0.0:
			return k
	return "none"

func tapes_found() -> int:
	var n := 0
	for j in _world.completed_jobs:
		n += 1 if String(j).begins_with(TAPE_KEY) else 0
	return n

func _lay_out_finds(site: Dictionary) -> void:
	for point: String in site.points:
		if not point.begins_with("find_") or not _stocked(site.id, point):
			continue
		var what := find_at(site.id, point)
		if what == "none" or (_world.completed_jobs.has(what) and not sabotage("regrow")):
			continue
		var tape := what.begins_with(TAPE_KEY)
		var entry: Dictionary = config.tapes if tape else config.finds[what]
		var model := _scene(entry.model).instantiate() as Node3D
		for body in model.find_children("*", "CollisionObject3D", true, false):
			body.free()
		model.position = site.points[point]
		model.rotation.y = float(absi(hash(site.id + point)) % 628) / 100.0
		(site.node as Node3D).add_child(model)
		site.finds[point] = {"what": what, "node": model}

# --- using things ----------------------------------------------------------------------------------

func _inside(site: Dictionary, pos: Vector3) -> bool:
	var l: Vector3 = site.xform.affine_inverse() * pos
	var room: Array = site.type.room
	return absf(l.x) <= float(room[0]) + 0.1 and absf(l.z) <= float(room[1]) + 0.1 and l.y > -0.5 and l.y < 3.3

func _can_use() -> bool:
	var p := _world.player
	if p == null or p.vehicle != null or not p.input_enabled or p.is_dead():
		return false
	var jobs := _world.get_node_or_null("SideJobs") as SideJobManager
	return jobs == null or jobs.nearby_hint().is_empty()

## Everything the player can use around him: [{"site", "point", "at", "text"}].
func options(site: Dictionary) -> Array:
	var out := []
	var here: Vector3 = _world.player.global_position
	var at := func(point: String) -> Vector3: return site.xform * (site.points[point] as Vector3)
	for point: String in site.finds:
		var what: String = site.finds[point].what
		var entry: Dictionary = config.tapes if what.begins_with(TAPE_KEY) else config.finds[what]
		out.append({"site": site, "point": point, "at": at.call(point), "text": entry.text})
	if site.points.has("register"):
		var behind: bool = _flat(here, at.call("clerk")) < _flat(here, at.call("counter"))
		if (behind or not _clerk_serves(site)) and _stocked(site.id, "register"):
			out.append({"site": site, "point": "register", "at": at.call("register"), "text": "Empty the register"})
		elif not behind and _clerk_serves(site):
			var buy: Dictionary = site.type.buy
			out.append({"site": site, "point": "buy", "at": at.call("register"), "text": "%s  %s" % [buy.text, "on the house" if _price(site) == 0 else "$%d" % _price(site)]})
	if site.points.has("grill") and _clerk_serves(site) and _stocked(site.id, "grill"):
		out.append({"site": site, "point": "grill", "at": at.call("grill"), "text": config.yards.grill.text})
	if site.points.has("safe") and _stocked(site.id, "safe") and cracking.is_empty():
		out.append({"site": site, "point": "safe", "at": at.call("safe"), "text": "Crack the safe"})
	return out

func _nearest(limit: float) -> Dictionary:
	if not _can_use():
		return {}
	var here := _world.player.global_position
	var best := {}
	var best_d := limit
	for site: Dictionary in open_sites.values():
		if not _inside(site, here):
			continue
		for o: Dictionary in options(site):
			var d := _flat(o.at, here)
			if d < best_d and absf((o.at as Vector3).y - here.y) < 2.2:
				best = o
				best_d = d
	return best

func nearby_hint() -> Dictionary:
	if not cracking.is_empty():
		return {"at": cracking.at, "text": "Cracking the safe  %d" % ceili(cracking.left), "reach": REACH, "height": 0.7}
	var o := _nearest(NOTICE)
	if o.is_empty():
		return {}
	# HUD distances are three-dimensional, things lie anywhere between the floor and the counter
	var here := _world.player.global_position
	var reach := (o.at as Vector3).distance_to(here) + 0.01 if _flat(o.at, here) <= REACH else 0.0
	return {"at": o.at, "text": o.text, "reach": reach, "height": 0.35}

func try_interact(by: Node3D) -> bool:
	if by != _world.player:
		return false
	var o := _nearest(REACH)
	if o.is_empty():
		return false
	var site: Dictionary = o.site
	match String(o.point):
		"buy":
			_buy(site)
		"grill":
			var ate := roundi(_world.player.health.heal(float(config.yards.grill.heal)))
			if ate == 0:
				_world.show_notice("You are not hungry", 2.0)
				return true
			_mark(site.id, "grill")
			_bark(site, "cook_serves")
			_world.show_notice("Hot off the grill  +%d" % ate, 2.0)
			taken.emit(site.id, "grill", ate)
		"register":
			if _clerk_alive(site):
				(site.clerk as NPCController).send_event("heard_gunshot")
				_bark(site, "clerk_robbed")
			_alarm("robbery")
			_empty_register(site)
		"safe":
			cracking = {"id": site.id, "left": float(config.stream.crack_seconds), "at": o.at}
			if _clerk_alive(site):
				_alarm("robbery")
		_:
			_take(site, o.point)
	return true

func _roll(site: Dictionary, point: String, span: Array) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/%s/%d" % [site.id, point, int(clock)])
	return rng.randi_range(int(span[0]), int(span[1]))

func _empty_register(site: Dictionary) -> void:
	_mark(site.id, "register")
	var amount := _roll(site, "register", site.type.register)
	_world.add_cash(amount, "register")
	_world.show_notice("Register  +$%d" % amount, 2.5)
	taken.emit(site.id, "register", amount)

func _update_crack(delta: float) -> void:
	if cracking.is_empty():
		return
	var p := _world.player
	if p == null or p.is_dead() or _flat(p.global_position, cracking.at) > REACH + 0.4 or not open_sites.has(cracking.id):
		cracking = {}
		_world.show_notice("You let go of the dial", 2.0)
		return
	cracking.left -= delta
	if cracking.left > 0.0:
		return
	var site: Dictionary = open_sites[cracking.id]
	cracking = {}
	_mark(site.id, "safe")
	var amount := _roll(site, "safe", site.type.safe)
	_world.add_cash(amount, "safe")
	_world.show_notice("Safe  +$%d" % amount, 3.0)
	taken.emit(site.id, "safe", amount)

## Food: free for Rosa's friend, double for whoever sold the street out (T-OW-18).
func _price(site: Dictionary) -> int:
	var buy: Dictionary = site.type.buy
	if buy.has("heal"):
		if _world.completed_jobs.has(SideJobManager.ROSA_JOB.GIFT):
			return 0
		if _world.completed_jobs.has(SideJobManager.ROSA_JOB.SOLD):
			return int(buy.price) * 2
	return int(buy.price)

func _buy(site: Dictionary) -> void:
	var buy: Dictionary = site.type.buy
	var price := _price(site)
	var wanted := _world.get_node_or_null("Wanted") as WantedSystem
	var health := _world.player.health
	if _world.cash < price:
		_world.show_notice("You need $%d" % price, 2.0)
		return
	if buy.has("heal") and health.health >= health.max_health:
		_world.show_notice("You are not hungry", 2.0)
		return
	if buy.has("wanted_max") and (wanted == null or wanted.stars == 0 or wanted.stars > int(buy.wanted_max)):
		_world.show_notice("Nobody is looking for you" if wanted == null or wanted.stars == 0 else "Too hot. New clothes will not fool them", 2.5)
		return
	if price > 0:
		_world.add_cash(-price, "shop")
	if buy.has("heal"):
		health.heal(float(buy.heal))
	if buy.has("wanted_max"):
		wanted.clear()
	_bark(site, "clerk_thanks")
	taken.emit(site.id, "buy", -price)

func _take(site: Dictionary, point: String) -> void:
	var find: Dictionary = site.finds[point]
	var what: String = find.what
	var value := 0
	if what.begins_with(TAPE_KEY):
		if not _world.completed_jobs.has(what):
			_world.completed_jobs.append(what)
		var n := tapes_found()
		value = int(config.tapes.cash) + int(config.tapes.rewards.get(str(n), {}).get("cash", 0))
		_world.add_cash(value, "tape")
		_world.show_notice("Radio Vega mixtape  %d / %d   +$%d" % [n, (config.tapes.sites as Array).size(), value], 4.0)
	else:
		var entry: Dictionary = config.finds[what]
		match what:
			"cash":
				value = _roll(site, point, entry.amount)
				_world.add_cash(value, "found")
				_world.show_notice("+$%d" % value, 2.0)
			"medkit":
				value = roundi(_world.player.health.heal(float(entry.heal)))
				if value == 0:
					_world.show_notice("You are not hurt", 2.0)
					return
				_world.show_notice("Patched up  +%d" % value, 2.0)
			"ammo":
				var wc := _world.player.get_node_or_null("WeaponController") as PlayerWeaponController
				var id := _gun(wc)
				if id == "":
					_world.show_notice("Nothing to load these into", 2.0)
					return
				value = wc.data_for(id).magazine_size
				wc.give(id, value)
				_world.show_notice("%s  +%d" % [wc.data_for(id).display_name, value], 2.0)
		_mark(site.id, point)
	(find.node as Node).queue_free()
	site.finds.erase(point)
	taken.emit(site.id, what, value)

## The gun in hand, else the first one he owns.
static func _gun(wc: PlayerWeaponController) -> String:
	if wc == null:
		return ""
	for id: String in [wc.current_id] + wc.order():
		var wd := wc.data_for(id)
		if wd != null and not wd.is_melee() and not wd.is_thrown():
			return id
	return ""
