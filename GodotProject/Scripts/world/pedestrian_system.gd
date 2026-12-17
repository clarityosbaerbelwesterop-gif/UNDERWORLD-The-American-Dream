# UNDERWORLD - ambient pedestrians (T-OW-01, M3 P0 "Fussgaenger"). Civilians walk the sidewalk
# loop of their block (WorldLayout.sidewalk_loop) on the cell navmesh with the T-AI-02 civilian
# brain (flee from gunshots / damage, calm down), spawn 35-110 m from the player on loaded cells,
# despawn beyond 140 m. Bodies vary over the civilian/gang character set.
class_name PedestrianSystem
extends Node

signal npc_spawned(npc: NPCController)
signal npc_died(npc: NPCController)

@export var max_peds := 18
@export var spawn_min := 35.0
@export var spawn_max := 110.0
@export var despawn_distance := 140.0
@export var seed_value := 777

const SCENE := "res://Scenes/NPC/PT_NPC_Civilian.tscn"
const BODIES := ["SK_NPC_Civilian_Female", "SK_NPC_Civ_Kit", "SK_NPC_Civilian_C", "SK_NPC_Civilian_Female", "SK_NPC_Civ_Kit", "SK_NPC_Civilian_C"]
var peds: Array = []          # Array[NPCController]
var rng := RandomNumberGenerator.new()
var _world: WorldRoot
var _streamer: WorldStreamer
var _bodies: Dictionary = {}
var _cool := 0.0
var _routes: Node3D

static func sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_PEDS_SABOTAGE").strip_edges() == "1"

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
	var focus := _world.focus_position()
	for n in peds.duplicate():
		if not is_instance_valid(n):
			peds.erase(n)
			continue
		var npc := n as NPCController
		var far := npc.global_position.distance_to(focus) > despawn_distance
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
	var fb := Vector2i(int(floor((focus.x - WorldLayout.ORIGIN) / WorldLayout.PITCH)), int(floor((focus.z - WorldLayout.ORIGIN) / WorldLayout.PITCH)))
	for attempt in 6:
		var b := fb + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
		if b.x < 0 or b.y < 0 or b.x >= WorldLayout.BLOCKS or b.y >= WorldLayout.BLOCKS:
			continue
		var loop := WorldLayout.sidewalk_loop(b.x, b.y)
		var i := rng.randi() % loop.size()
		var p := loop[i] + Vector3(0, 0.25, 0)
		var d := p.distance_to(focus)
		if d < spawn_min or d > spawn_max or not _streamer.loaded.has(WorldLayout.cell_of(p)):
			continue
		spawn_at(b, i, p)
		return

func _on_died(id: int) -> void:
	var o := instance_from_id(id)
	if o != null:
		npc_died.emit(o as NPCController)

## Spawns one civilian on block `b`'s sidewalk loop at point index `i`. Public for tests.
func spawn_at(b: Vector2i, i: int, p: Vector3) -> NPCController:
	var route := NPCRoute.new()
	route.name = "PedRoute_%d_%d_%d" % [b.x, b.y, rng.randi() % 100000]
	route.loop = true
	_routes.add_child(route)
	var loop := WorldLayout.sidewalk_loop(b.x, b.y)
	if rng.randf() < 0.5:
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
	npc.died.connect(_on_died.bind(npc.get_instance_id()))
	npc_spawned.emit(npc)
	return npc
