# UNDERWORLD - ambient pedestrians (T-OW-01, M3 P0 "Fussgaenger"). Civilians walk the sidewalk
# loop of their block (WorldLayout.sidewalk_loop) on the cell navmesh with the T-AI-02 civilian
# brain (flee from gunshots / damage, calm down), up to 110 m from the player on loaded cells,
# despawn beyond 140 m. Bodies vary over the civilian/gang character set.
# T-OW-11: street life where the camera looks (StreetView). 80 % of the spawns go to the sidewalk spot
# whose next ROUTE_LOOKAHEAD metres of walk lie best in the view (of 14 candidates), and walk that way:
# round the corner into the street the camera looks down, toward the lens from ahead, into the view
# from behind (the spot alone was not enough: with seed 99 most walked away down the cross streets,
# 1.3 pedestrians in view). Out of sight (round a corner, beside or behind the lens) a pedestrian may
# appear from 15 m, in plain view only from 70 m; pedestrians off the view axis (a parallel street,
# far behind) and out of sight (> 40 m) are recycled. Same budget (max_peds).
# T-OW-11 fix (14.12.): the first version spawned on the 24 discrete loop points only - the best one
# for the view won again and again, so people were put on top of each other (stacks at 2.0 and 3.8 m),
# and a loop point next to a subway entrance or a bus stop put the body into its collider, where it
# stuck. Now a spawn spot lies anywhere along the loop, is moved onto the navmesh (baked from the static
# colliders, 0.45 m agent radius), keeps CLEARANCE from every pedestrian and touches nothing; the route
# points are moved onto the navmesh the same way, so every one of them can be reached. Walking now
# worked - and showed two more gaps (seed 99: 1.7 people in the turned view, 18 alive but 8 beside the
# frame and 7 behind it): two people meeting head-on on the one loop line blocked each other for good
# (the NPC agent has no avoidance), and the recycler kept people behind the lens walking away. So the
# route keeps LANE to the right of the walking direction, the recycler judges by the heading, and a
# pedestrian who has not moved for STUCK_TIME on its walk is recycled once nobody sees it (from 15 m).
class_name PedestrianSystem
extends Node

signal npc_spawned(npc: NPCController)
signal npc_died(npc: NPCController)

@export var max_peds := 18
@export var spawn_min := 35.0          # pre-T-OW-11 even spread: only for UW_PEDS_SABOTAGE=uniform
@export var spawn_max := 110.0
@export var despawn_distance := 140.0
@export var hidden_spawn_min := 15.0   # T-OW-11: nobody sees the spot (corner, beside / behind the lens)
@export var seen_spawn_min := 70.0     # T-OW-11: the camera sees the spot - appear far down the street
@export var view_share := 0.8          # T-OW-11: share of spawns placed by StreetView.affinity
@export var recycle_distance := 40.0   # T-OW-11: farther, off the view axis and unseen - recycle
@export var recycle_grace := 10.0      # T-OW-11: a new pedestrian is never recycled in its first seconds
const KEEP_AFFINITY := 0.1             # T-OW-11: below this (StreetView.affinity) far + unseen = recycle
const ROUTE_LOOKAHEAD := 36.0          # T-OW-11: metres of the sidewalk loop a spawn is judged by (~30 s)
const CLEARANCE := 1.5                 # T-OW-11 fix: no spawn closer than this to another pedestrian
const SNAP_MAX := 2.5                  # T-OW-11 fix: a spot moves at most this far onto the navmesh
const LANE := 0.6                      # T-OW-11 fix: keep right - route points this far right of the walk
const STUCK_TIME := 6.0                # T-OW-11 fix: no metre walked for this long (waits are 2 s) = stuck
@export var seed_value := 777

const SCENE := "res://Scenes/NPC/PT_NPC_Civilian.tscn"
const BODIES := ["SK_NPC_Civilian_Female", "SK_NPC_Civ_Kit", "SK_NPC_Civilian_C", "SK_NPC_Civilian_Female", "SK_NPC_Civ_Kit", "SK_NPC_Civilian_C"]
var peds: Array = []          # Array[NPCController]
var rng := RandomNumberGenerator.new()
var _world: WorldRoot
var _streamer: WorldStreamer
var _bodies: Dictionary = {}
var _cool := 0.0
var _clock := 0.0
var _routes: Node3D
var _body_probe := CapsuleShape3D.new()   # a pedestrian's capsule (r 0.35, h 1.8) plus 5 cm

## Negative controls (debug builds only): UW_PEDS_SABOTAGE=1 (nobody spawns), =uniform (the pre-T-OW-11
## even spread; test_street_life sees too few people in view), =popin (people may appear close in
## plain view; test_street_life catches it), =spot (the first T-OW-11 version: the spawn spot alone
## decides, the walk goes either way; since the fix only a comparison mode - fails on seeds 99 and 42,
## passes on the default seed),
## =stack (the first T-OW-11 version: spawns on the discrete loop points, no clearance, route points
## off the navmesh; test_street_life with UW_STREET_SEED=5 sees people standing on each other),
## =jam (spawns fixed, but one walking line for both directions and the old recycler: head-on blocks;
## test_street_life with UW_STREET_SEED=99 sees too few people after turning round).
static func sabotage() -> bool:
	return sabotage_mode() == "1"

static func sabotage_mode() -> String:
	return OS.get_environment("UW_PEDS_SABOTAGE").strip_edges() if OS.is_debug_build() else ""

func _ready() -> void:
	rng.seed = seed_value
	_body_probe.radius = 0.4
	_body_probe.height = 1.6
	_world = WorldRoot.of(self)
	if _world != null:
		_streamer = _world.get_node_or_null("WorldStreamer") as WorldStreamer
		_routes = Node3D.new()
		_routes.name = "PedRoutes"
		_world.add_child.call_deferred(_routes)

func alive() -> Array:
	return peds.filter(func(n): return is_instance_valid(n) and not (n as NPCController).is_dead())

func _physics_process(delta: float) -> void:
	if _world == null or _streamer == null or _routes == null or not _routes.is_inside_tree():
		return
	_clock += delta
	var focus := _world.focus_position()
	var mode := sabotage_mode()
	var cam := StreetView.camera_of(self) if mode != "uniform" else null
	var fixed := mode != "stack" and mode != "jam"
	for n in peds.duplicate():
		if not is_instance_valid(n):
			peds.erase(n)
			continue
		var npc := n as NPCController
		var d := npc.global_position.distance_to(focus)
		var heading := Vector3.ZERO
		var stuck := false
		if fixed:
			heading = Vector3(npc.velocity.x, 0.0, npc.velocity.z)
			heading = heading if heading.length() > 0.3 else Vector3.ZERO
			var last := npc.get_meta(&"uw_walked_from", npc.global_position) as Vector3
			if npc.global_position.distance_to(last) > 1.0 or npc.get_state() != "idle":
				npc.set_meta(&"uw_walked_from", npc.global_position)    # walked a metre (or not walking
				npc.set_meta(&"uw_walked_at", _clock)                   # its route): not stuck
			stuck = not npc.is_dead() and _clock - float(npc.get_meta(&"uw_walked_at", _clock)) > STUCK_TIME
		var stale := cam != null and _clock - float(npc.get_meta(&"uw_born", 0.0)) > recycle_grace \
			and (d > recycle_distance and StreetView.affinity(cam, npc.global_position, heading) < KEEP_AFFINITY \
				or stuck and d > hidden_spawn_min) \
			and not StreetView.sees(cam, npc.global_position + Vector3(0, 1.0, 0))
		var far := d > despawn_distance or stale
		if far or not _streamer.loaded.has(WorldLayout.cell_of(npc.global_position)):
			peds.erase(npc)
			var r := npc.get_meta(&"uw_route", null) as Node
			npc.queue_free()
			if r != null and is_instance_valid(r):
				r.queue_free()
	_cool -= delta
	if peds.size() < max_peds and _cool <= 0.0 and not sabotage():
		_cool = 0.25
		_try_spawn(focus)

func _body(id: String) -> PackedScene:
	if not _bodies.has(id):
		var p := "res://Assets/Characters/%s/%s.glb" % [id, id]
		_bodies[id] = load(p) if ResourceLoader.exists(p) else null
	return _bodies[id]

func _try_spawn(focus: Vector3) -> void:
	var mode := sabotage_mode()
	var uniform := mode == "uniform"        # pre-T-OW-11: first sidewalk spot 35-110 m away
	var stack := mode == "stack"            # pre-fix: discrete loop points, no clearance
	if not stack and NavigationServer3D.map_get_iteration_id(_world.get_world_3d().navigation_map) == 0:
		return                                  # no navmesh yet to put the spot and the route on
	var cam := StreetView.camera_of(self) if not uniform else null
	var any_spot := uniform or rng.randf() >= view_share
	var fb := Vector2i(int(floor((focus.x - WorldLayout.ORIGIN) / WorldLayout.PITCH)), int(floor((focus.z - WorldLayout.ORIGIN) / WorldLayout.PITCH)))
	var best := {}
	var best_w := -1.0
	for attempt in (6 if uniform else 14):
		var b := fb + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
		if b.x < 0 or b.y < 0 or b.x >= WorldLayout.BLOCKS or b.y >= WorldLayout.BLOCKS:
			continue
		var loop := WorldLayout.sidewalk_loop(b.x, b.y)
		var i := rng.randi() % loop.size()
		var p := loop[i] + Vector3(0, 0.25, 0)
		if not stack:                            # anywhere on the way from point i to i + 1, on the navmesh
			p = walkable(loop[i].lerp(loop[(i + 1) % loop.size()], rng.randf())) + Vector3(0, 0.25, 0)
		var d := p.distance_to(focus)
		if d > spawn_max or not _streamer.loaded.has(WorldLayout.cell_of(p)):
			continue
		if uniform:
			if d < spawn_min:
				continue
		elif d < (seen_spawn_min if StreetView.sees(cam, p + Vector3(0, 1.0, 0)) and mode != "popin" else hidden_spawn_min):
			continue
		var aff := StreetView.affinity(cam, p)
		if not uniform and d > recycle_distance and aff < KEEP_AFFINITY:
			continue                                 # the recycler would take it straight back
		var way := 0
		if not any_spot:                             # judged by where the walk goes, not by the spot
			var fwd := route_view(cam, loop, i, 1)
			var back := route_view(cam, loop, i, -1)
			way = 1 if fwd >= back else -1
			aff = maxf(fwd, back)
			if mode == "spot":                       # pre-fix negative control: the spot decides
				aff = StreetView.affinity(cam, p)
				way = 0
		var w := rng.randf_range(0.8, 1.0) * (1.0 if any_spot else aff)
		if w > best_w and (stack or is_free(p)):
			best_w = w
			best = {"b": b, "i": i, "p": p, "way": way}
			if any_spot:
				break
	if not best.is_empty():
		var walk := StreetView.walk_dir(cam, best["p"]) if not any_spot and best["way"] == 0 else Vector3.ZERO
		spawn_at(best["b"], best["i"], best["p"], walk, best["way"])

## T-OW-11: how much of the picture the next ROUTE_LOOKAHEAD metres of the sidewalk loop give, walked
## from point `i` in direction `way` (+1 = loop order, -1 = reverse): mean StreetView.affinity (with the
## walking direction) over a sample every 4 m. Round a corner into the view street scores high, away
## down a cross street or out of the view behind the lens low. No raycasts (cheap enough per spawn).
static func route_view(cam: Camera3D, loop: Array, i: int, way: int) -> float:
	var n := loop.size()
	var at: Vector3 = loop[i]
	var k := i
	var walked := 0.0
	var next_sample := 0.0
	var total := 0.0
	var samples := 0
	while walked < ROUTE_LOOKAHEAD and samples < 32:
		var nk := posmod(k + way, n)
		var seg: Vector3 = (loop[nk] as Vector3) - at
		var seg_len := seg.length()
		if seg_len < 0.001:
			k = nk
			continue
		var dir := seg / seg_len
		while next_sample <= walked + seg_len and next_sample <= ROUTE_LOOKAHEAD:
			total += StreetView.affinity(cam, at + dir * (next_sample - walked), dir)
			samples += 1
			next_sample += 4.0
		walked += seg_len
		at = loop[nk]
		k = nk
	return total / maxf(samples, 1)

## T-OW-11 fix: the loop `pts` (in walking order) with every point along a straight side moved `lane`
## metres to the right of the walking direction - keep right, like people do: two pedestrians walking
## the loop in opposite directions pass each other 2 x `lane` apart instead of blocking each other on
## one line (the NPC agent has no avoidance). Corner points stay where they are: moved outward they
## landed on the traffic light poles at the block corners and three people jammed there (test_world).
static func lane_points(pts: Array[Vector3], lane: float) -> Array[Vector3]:
	var n := pts.size()
	var out: Array[Vector3] = []
	for k in n:
		var b: Vector3 = pts[k]
		var d_in: Vector3 = b - pts[posmod(k - 1, n)]
		var d_out: Vector3 = pts[(k + 1) % n] - b
		d_in.y = 0.0
		d_out.y = 0.0
		if d_in.length_squared() < 0.0001 or d_out.length_squared() < 0.0001 \
				or d_in.normalized().dot(d_out.normalized()) < 0.94:   # a corner (> ~20 degrees)
			out.append(b)
			continue
		out.append(b + (d_in.normalized() + d_out.normalized()).normalized().cross(Vector3.UP) * lane)
	return out

## T-OW-11 fix: the closest navmesh point to sidewalk point `q` (the navmesh is baked from the static
## colliders with a 0.45 m agent radius, so a point inside or against a subway entrance, a bus stop or a
## sign moves next to it). Height and a far or missing navmesh (cell not synced yet) keep `q` as it is.
func walkable(q: Vector3) -> Vector3:
	var map := _world.get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:    # not synchronised yet (first frames)
		return q
	var c := NavigationServer3D.map_get_closest_point(map, q)
	if absf(c.y - q.y) > 0.5 or Vector2(c.x - q.x, c.z - q.z).length() > SNAP_MAX:
		return q
	return Vector3(c.x, q.y, c.z)

## T-OW-11 fix: a spawn spot (feet at `p`) is free when no pedestrian, alive or dead, stands within
## CLEARANCE and a body there touches nothing (world, player, people, cars - mask 1-4).
func is_free(p: Vector3) -> bool:
	for n in peds:
		if is_instance_valid(n):
			var o := (n as Node3D).global_position
			if Vector2(o.x - p.x, o.z - p.z).length() < CLEARANCE:
				return false
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _body_probe
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.95, 0))
	q.collision_mask = 15
	return _world.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _on_died(id: int) -> void:
	var o := instance_from_id(id)
	if o != null:
		npc_died.emit(o as NPCController)

## Spawns one civilian on block `b`'s sidewalk loop at point index `i` (feet at `p`: on point i, or on
## the way from i to i + 1). Public for tests.
## `walk` (T-OW-11): the way the walk should go (StreetView.walk_dir); ZERO = either way at random.
## `way` (T-OW-11): +1 loop order, -1 reverse (route_view picked it); 0 = decide by `walk`.
func spawn_at(b: Vector2i, i: int, p: Vector3, walk := Vector3.ZERO, way := 0) -> NPCController:
	var route := NPCRoute.new()
	route.name = "PedRoute_%d_%d_%d" % [b.x, b.y, rng.randi() % 100000]
	route.loop = true
	_routes.add_child(route)
	var loop := WorldLayout.sidewalk_loop(b.x, b.y)
	var n := loop.size()
	var past_i := Vector2(p.x - loop[i].x, p.z - loop[i].z).length() > 0.5   # on the way to i + 1
	var flip := rng.randf() < 0.5
	if way != 0 and rng.randf() < 0.85:                   # mostly the way into the picture, never all
		flip = way < 0
	elif walk != Vector3.ZERO and rng.randf() < 0.85:
		var step := loop[(i + 1) % n] - loop[i]
		flip = step.x * walk.x + step.z * walk.z < 0.0
	var start := (i + 1) % n
	if flip:                                              # reversed, original point k is n - 1 - k:
		loop.reverse()                                    # from point i on to i - 1, from between i
		start = n - 1 - i if past_i else (n - i) % n      # and i + 1 back to i first
	var mode := sabotage_mode()
	var base: Array[Vector3] = []                         # the loop in walking order, on the navmesh
	for k in n:
		base.append(walkable(loop[k]) if mode != "stack" else loop[k])
		route.add_child(Marker3D.new())
	route.set_meta(&"uw_base", base)
	var lanes := mode != "stack" and mode != "jam"
	_lay_route(route, 1 if lanes else 0)
	var npc := (load(SCENE) as PackedScene).instantiate() as NPCController
	npc.name = "Ped_%d" % (rng.randi() % 1000000)
	var cv := npc.get_node_or_null("Pose/Visual/CharacterVisual")
	var body := _body(BODIES[rng.randi() % BODIES.size()])
	if cv != null and body != null:
		cv.set("model_scene", body)
	npc.route_path = route.get_path()
	npc.route_start_index = start
	npc.rng_seed = rng.randi()
	npc.position = p
	npc.set_meta(&"uw_route", route)
	npc.add_to_group(&"pedestrians")
	_world.add_child(npc)
	peds.append(npc)
	npc.set_meta(&"uw_born", _clock)
	npc.set_meta(&"uw_walked_from", p)                    # the stuck clock starts at birth
	npc.set_meta(&"uw_walked_at", _clock)
	npc.died.connect(_on_died.bind(npc.get_instance_id()))
	if lanes:                                             # blocked: turns round onto the other lane
		npc.route_blocked.connect(_on_route_blocked.bind(npc.get_instance_id()))
	else:                                                 # pre-fix negative controls: no turning round
		npc.turn_when_blocked = false
	npc_spawned.emit(npc)
	return npc

## T-OW-11 fix: puts the route's markers on the base loop (meta uw_base, walking order) - `dir` +1 keeps
## LANE to the right of the walk in marker order, -1 to the right of the walk in reverse order (after
## NPCController turned round), 0 on the loop itself (negative controls). Snapped onto the navmesh.
func _lay_route(route: NPCRoute, dir: int) -> void:
	var base: Array[Vector3] = route.get_meta(&"uw_base", [] as Array[Vector3])
	var pts: Array[Vector3] = base.duplicate()
	if dir < 0:
		pts.reverse()
	if dir != 0:
		pts = lane_points(pts, LANE)
		for k in pts.size():
			pts[k] = walkable(pts[k])
	if dir < 0:
		pts.reverse()
	var k := 0
	for m in route.get_children():
		if m is Marker3D and k < pts.size():
			(m as Marker3D).position = pts[k] + Vector3(0, 0.16, 0)
			k += 1

func _on_route_blocked(id: int) -> void:
	var npc := instance_from_id(id) as NPCController
	if npc == null:
		return
	var r := npc.get_meta(&"uw_route", null) as NPCRoute
	if r != null and is_instance_valid(r):
		_lay_route(r, npc.route_dir)
