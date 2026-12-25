# UNDERWORLD - ambient pedestrians (T-OW-01, M3 P0 "Fussgaenger"). Civilians walk the sidewalk
# loop of their block (WorldLayout.sidewalk_loop) on the cell navmesh with the T-AI-02 civilian
# brain (flee from gunshots / damage, calm down), up to 110 m from the player on loaded cells,
# despawn beyond 140 m. Bodies vary over the civilian/gang character set.
# T-OW-11: street life where the camera looks (StreetView). 80 % of the spawns go to the sidewalk spot
# whose next ROUTE_LOOKAHEAD metres of walk lie best in the view (of 14 candidates), and walk that way:
# a street-aligned view includes both pavements ahead in that shortlist.
# round the corner into the street the camera looks down, toward the lens from ahead, into the view
# from behind (the spot alone was not enough: with seed 99 most walked away down the cross streets,
# 1.3 pedestrians in view). Out of sight (round a corner, beside or behind the lens) a pedestrian may
# appear from 15 m, in plain view only from 70 m; pedestrians off the view axis (a parallel street,
# far behind) and out of sight (> 40 m) are recycled. Same budget (max_peds).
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
const SPAWN_GAP := 2.0                 # metres, includes room for a walker approaching the spawn
const PASS_OFFSET := 0.45              # two 0.7 m capsules can pass on a straight sidewalk
const KEEP_AFFINITY := 0.1             # T-OW-11: below this (StreetView.affinity) far + unseen = recycle
const ROUTE_LOOKAHEAD := 36.0          # T-OW-11: metres of the sidewalk loop a spawn is judged by (~30 s)
@export var seed_value := 777

const SCENE := "res://Scenes/NPC/PT_NPC_Civilian.tscn"
var peds: Array = []          # Array[NPCController]
var rng := RandomNumberGenerator.new()
var _world: WorldRoot
var _streamer: WorldStreamer
var _civilian: PackedScene
var _locomotion: PackedScene
var _bodies: Dictionary = {}
var looks := PedLooks.new()   # T-CHAR-02: bodies and clothing colours (Data/World/ped_looks.json)
var _cool := 0.0
var _clock := 0.0
var _routes: Node3D
## A streamed navigation map revision invalidates every agent's path at once.
## Spread routine route refreshes over at most six ticks with the default 18 walkers.
const REPATH_BATCH := 3
var _nav_iteration := -1
var _burst_repath := false

## Negative controls (debug builds only): UW_PEDS_SABOTAGE=1 (nobody spawns), =uniform (the pre-T-OW-11
## even spread; test_street_life sees too few people in view), =popin (people may appear close in
## plain view; test_street_life catches it), =spot (the first T-OW-11 version: the spawn spot alone
## decides, the walk goes either way; test_street_life compares both directions at the same spot).
static func sabotage() -> bool:
	return sabotage_mode() == "1"

static func sabotage_mode() -> String:
	return OS.get_environment("UW_PEDS_SABOTAGE").strip_edges() if OS.is_debug_build() else ""

func _ready() -> void:
	rng.seed = seed_value
	_burst_repath = OS.is_debug_build() and OS.get_environment("UW_PED_REPATH_SABOTAGE") == "burst"
	_world = WorldRoot.of(self)
	if _world != null:
		_streamer = _world.get_node_or_null("WorldStreamer") as WorldStreamer
		if max_peds > 0 and sabotage_mode() != "cold":
			_warm_models()
		_routes = Node3D.new()
		_routes.name = "PedRoutes"
		_world.add_child.call_deferred(_routes)

## Load alongside the initial cells. Hold the scenes for this world only; ResourceLoader's
## cache alone releases the civilian and shared clip library between spawns.
func _warm_models() -> void:
	_civilian = load(SCENE) as PackedScene
	_locomotion = load(CharacterVisual.SHARED_LIBRARY) as PackedScene
	for id: String in looks.bodies:
		if not _bodies.has(id):
			_body(id)

func alive() -> Array:
	return peds.filter(func(n): return is_instance_valid(n) and not (n as NPCController).is_dead())

func _physics_process(delta: float) -> void:
	if _world == null or _streamer == null or _routes == null or not _routes.is_inside_tree():
		return
	_clock += delta
	var focus := _world.focus_position()
	var cam := StreetView.camera_of(self) if sabotage_mode() != "uniform" else null
	for n in peds.duplicate():
		if not is_instance_valid(n):
			peds.erase(n)
			continue
		var npc := n as NPCController
		var d := npc.global_position.distance_to(focus)
		var stale := cam != null and d > recycle_distance and _clock - float(npc.get_meta(&"uw_born", 0.0)) > recycle_grace \
			and StreetView.affinity(cam, npc.global_position) < KEEP_AFFINITY \
			and not StreetView.sees(cam, npc.global_position + Vector3(0, 1.0, 0))
		var far := d > despawn_distance or stale
		if far or not _streamer.loaded.has(WorldLayout.cell_of(npc.global_position)):
			peds.erase(npc)
			var r := npc.get_meta(&"uw_route", null) as Node
			npc.queue_free()
			if r != null and is_instance_valid(r):
				r.queue_free()
	_schedule_repaths()
	_cool -= delta
	if peds.size() < max_peds and _cool <= 0.0 and not sabotage():
		_cool = 0.25
		_try_spawn(focus)

func _schedule_repaths() -> void:
	var iteration := NavigationServer3D.map_get_iteration_id(_world.get_world_3d().navigation_map)
	if iteration == _nav_iteration:
		return
	_nav_iteration = iteration
	if _burst_repath:
		return
	var tick := Engine.get_physics_frames()
	for i in peds.size():
		var npc := peds[i] as NPCController
		npc.schedule_sidewalk_refresh(tick, i / REPATH_BATCH)

func _body(id: String) -> PackedScene:
	if not _bodies.has(id):
		var p := "res://Assets/Characters/%s/%s.glb" % [id, id]
		_bodies[id] = load(p) if ResourceLoader.exists(p) else null
	return _bodies[id]

func _occupied(p: Vector3) -> bool:
	if TalkStage.off_limits(p):
		return true
	for npc in peds:
		if is_instance_valid(npc):
			var delta := (npc as Node3D).global_position - p
			if delta.x * delta.x + delta.z * delta.z < SPAWN_GAP * SPAWN_GAP:
				return true
	return false

## One candidate per pavement near the far end of the visible street. Random
## draws alone can miss both, especially near a junction. The same occupancy,
## streaming and pop-in tests apply as for all other spawn attempts.
static func approaching_sidewalk(focus: Vector3, axis: Vector2i, side: int) -> Vector2i:
	var ahead := Vector2(focus.x, focus.z) + Vector2(axis) * 90.0
	var grid := (ahead - Vector2.ONE * WorldLayout.ORIGIN) / WorldLayout.PITCH
	if axis.x == 0:
		return Vector2i(roundi(grid.x) - side, floori(grid.y))
	return Vector2i(floori(grid.x), roundi(grid.y) - side)

func _try_spawn(focus: Vector3) -> void:
	var mode := sabotage_mode()
	var uniform := mode == "uniform"        # pre-T-OW-11: first sidewalk spot 35-110 m away
	var cam := StreetView.camera_of(self) if not uniform else null
	var any_spot := uniform or rng.randf() >= view_share
	var axis := Vector2i.ZERO
	if not any_spot and cam != null and mode != "crossroads":
		axis = TrafficSystem.approach_axis(-cam.global_basis.z)
	var fb := Vector2i(int(floor((focus.x - WorldLayout.ORIGIN) / WorldLayout.PITCH)), int(floor((focus.z - WorldLayout.ORIGIN) / WorldLayout.PITCH)))
	var best := {}
	var best_w := -1.0
	for attempt in (6 if uniform else 14):
		var b := fb + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
		var approach := axis != Vector2i.ZERO and attempt < 2
		if approach:
			b = approaching_sidewalk(focus, axis, attempt)
		if b.x < 0 or b.y < 0 or b.x >= WorldLayout.BLOCKS or b.y >= WorldLayout.BLOCKS:
			continue
		var loop := WorldLayout.sidewalk_loop(b.x, b.y)
		var i := rng.randi() % loop.size()
		if approach:
			var goal := focus + Vector3(axis.x, 0, axis.y) * rng.randf_range(78.0, 103.0)
			for k in loop.size():
				if loop[k].distance_squared_to(goal) < loop[i].distance_squared_to(goal):
					i = k
		var p := loop[i] + Vector3(0, 0.25, 0)
		var d := p.distance_to(focus)
		if d > spawn_max or not _streamer.loaded.has(WorldLayout.cell_of(p)) or _occupied(p):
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
		if not any_spot:
			var scores := route_scores(cam, loop, i)
			way = 1 if scores.x >= scores.y else -1
			aff = maxf(scores.x, scores.y)
			if mode == "spot":
				way = 0
		var w := rng.randf_range(0.8, 1.0) * (1.0 if any_spot else aff)
		if w > best_w:
			best_w = w
			best = {"b": b, "i": i, "p": p, "way": way}
		if any_spot:
			break
	if not best.is_empty():
		var walk := StreetView.walk_dir(cam, best["p"]) if not any_spot and best["way"] == 0 else Vector3.ZERO
		spawn_at(best["b"], best["i"], best["p"], walk, best["way"])

## Scores in forward/reverse order. The old spot-only decision cannot tell two
## walkers starting at the same point but heading in opposite directions apart.
static func route_scores(cam: Camera3D, loop: Array, i: int) -> Vector2:
	if sabotage_mode() == "spot":
		return Vector2.ONE * StreetView.affinity(cam, loop[i])
	return Vector2(route_view(cam, loop, i, 1), route_view(cam, loop, i, -1))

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

func _on_died(id: int) -> void:
	var o := instance_from_id(id)
	if o != null:
		npc_died.emit(o as NPCController)

## T-OW-20: somebody who sat in a car is on the street at `at` and runs from `scare`; later he walks on along
## the nearest pavement like everybody else.
func put_out(look: Dictionary, at: Vector3, scare: Vector3) -> NPCController:
	if _routes == null or not _routes.is_inside_tree():
		return null
	var block := Vector2i.ZERO
	var index := 0
	var near := INF
	for bx in WorldLayout.ROADS - 1:
		for bz in WorldLayout.ROADS - 1:
			var loop := WorldLayout.sidewalk_loop(bx, bz)
			for i in loop.size():
				var d := (loop[i] as Vector3).distance_squared_to(at)
				if d < near:
					near = d
					block = Vector2i(bx, bz)
					index = i
	var npc := spawn_at(block, index, at + Vector3(0, 0.1, 0), Vector3.ZERO, 0, look)
	npc.hear_noise.call_deferred(scare, 40.0, _world.player, "gunshot")
	return npc

## Spawns one civilian on block `b`'s sidewalk loop at point index `i`. Public for tests.
## `walk` (T-OW-11): the way the walk should go (StreetView.walk_dir); ZERO = either way at random.
## `way` (T-OW-11): +1 loop order, -1 reverse (route_view picked it); 0 = decide by `walk`.
func spawn_at(b: Vector2i, i: int, p: Vector3, walk := Vector3.ZERO, way := 0, look := {}) -> NPCController:
	var route := NPCRoute.new()
	route.name = "PedRoute_%d_%d_%d" % [b.x, b.y, rng.randi() % 100000]
	route.loop = true
	_routes.add_child(route)
	var loop := WorldLayout.sidewalk_loop(b.x, b.y)
	var flip := rng.randf() < 0.5
	if way != 0 and rng.randf() < 0.85:                   # mostly the way into the picture, never all
		flip = way < 0
	elif walk != Vector3.ZERO and rng.randf() < 0.85:
		var step := loop[(i + 1) % loop.size()] - loop[i]
		flip = step.x * walk.x + step.z * walk.z < 0.0
	if flip:
		loop.reverse()
		i = loop.size() - 1 - i
	for k in loop.size():
		var m := Marker3D.new()
		# Reversing the loop also reverses the side of the sidewalk.
		var tangent := (loop[(k + 1) % loop.size()] - loop[k - 1]).normalized()
		m.position = loop[k] + Vector3(0, 0.16, 0) + tangent.cross(Vector3.UP) * PASS_OFFSET
		route.add_child(m)
	if _civilian == null:
		_civilian = load(SCENE) as PackedScene
	var npc := _civilian.instantiate() as NPCController
	npc.name = "Ped_%d" % (rng.randi() % 1000000)
	var cv := npc.get_node_or_null("Pose/Visual/CharacterVisual")
	if look.is_empty():
		look = looks.pick(rng)
	var body := _body(look["body"])
	if cv != null and body != null:
		cv.set("model_scene", body)
	npc.route_path = route.get_path()
	npc.route_start_index = (i + 1) % loop.size()
	npc.rng_seed = rng.randi()
	npc.position = p
	npc.set_meta(&"uw_route", route)
	npc.add_to_group(&"pedestrians")
	_world.add_child(npc)
	if cv != null and body != null:
		looks.dress(cv.get("model") as Node, look["tints"])
	npc.set_meta(&"uw_look", look["key"])
	peds.append(npc)
	npc.set_meta(&"uw_born", _clock)
	npc.died.connect(_on_died.bind(npc.get_instance_id()))
	npc_spawned.emit(npc)
	return npc
