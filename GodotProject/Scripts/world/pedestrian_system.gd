# UNDERWORLD - ambient pedestrians (T-OW-01, M3 P0 "Fussgaenger"). Civilians walk the sidewalk
# loop of their block (WorldLayout.sidewalk_loop) on the cell navmesh with the T-AI-02 civilian
# brain (flee from gunshots / damage, calm down), up to 110 m from the player on loaded cells,
# despawn beyond 140 m. Bodies vary over the civilian/gang character set.
# T-OW-11: street life where the camera looks (StreetView). 80 % of the spawns go to the sidewalk spot
# that lies best on the view axis (of 14 candidates); out of sight (round a corner, beside or behind
# the lens) a pedestrian may appear from 15 m, in plain view only from 70 m; pedestrians off the view
# axis (a parallel street, far behind) and out of sight (> 40 m) are recycled. Same budget (max_peds).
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

## Negative controls (debug builds only): UW_PEDS_SABOTAGE=1 (nobody spawns), =uniform (the pre-T-OW-11
## even spread; test_street_life sees too few people in view), =popin (people may appear close in
## plain view; test_street_life catches it).
static func sabotage() -> bool:
	return sabotage_mode() == "1"

static func sabotage_mode() -> String:
	return OS.get_environment("UW_PEDS_SABOTAGE").strip_edges() if OS.is_debug_build() else ""

func _ready() -> void:
	rng.seed = seed_value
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
		var w := rng.randf_range(0.8, 1.0) * (1.0 if any_spot else aff)
		if w > best_w:
			best_w = w
			best = {"b": b, "i": i, "p": p}
		if any_spot:
			break
	if not best.is_empty():
		spawn_at(best["b"], best["i"], best["p"], StreetView.walk_dir(cam, best["p"]) if not any_spot else Vector3.ZERO)

func _on_died(id: int) -> void:
	var o := instance_from_id(id)
	if o != null:
		npc_died.emit(o as NPCController)

## Spawns one civilian on block `b`'s sidewalk loop at point index `i`. Public for tests.
## `walk` (T-OW-11): the way the walk should go (StreetView.walk_dir); ZERO = either way at random.
func spawn_at(b: Vector2i, i: int, p: Vector3, walk := Vector3.ZERO) -> NPCController:
	var route := NPCRoute.new()
	route.name = "PedRoute_%d_%d_%d" % [b.x, b.y, rng.randi() % 100000]
	route.loop = true
	_routes.add_child(route)
	var loop := WorldLayout.sidewalk_loop(b.x, b.y)
	var flip := rng.randf() < 0.5
	if walk != Vector3.ZERO and rng.randf() < 0.85:      # mostly the way into the picture, never all
		var step := loop[(i + 1) % loop.size()] - loop[i]
		flip = step.x * walk.x + step.z * walk.z < 0.0
	if flip:
		loop.reverse()
		i = loop.size() - 1 - i
	for k in loop.size():
		var m := Marker3D.new()
		m.position = loop[k] + Vector3(0, 0.16, 0)
		route.add_child(m)
	var npc := (load(SCENE) as PackedScene).instantiate() as NPCController
	npc.name = "Ped_%d" % (rng.randi() % 1000000)
	var cv := npc.get_node_or_null("Pose/Visual/CharacterVisual")
	var body := _body(BODIES[rng.randi() % BODIES.size()])
	if cv != null and body != null:
		cv.set("model_scene", body)
	npc.route_path = route.get_path()
	npc.route_start_index = (i + 1) % loop.size()
	npc.rng_seed = rng.randi()
	npc.position = p
	npc.set_meta(&"uw_route", route)
	npc.add_to_group(&"pedestrians")
	_world.add_child(npc)
	peds.append(npc)
	npc.set_meta(&"uw_born", _clock)
	npc.died.connect(_on_died.bind(npc.get_instance_id()))
	npc_spawned.emit(npc)
	return npc
