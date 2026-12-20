# T-OW-16: optional, short-lived street encounters in the ordinary campaign world.
# Events use sidewalk points from the active district, never take over the camera or GPS,
# and settle their reward through WorldRoot's atomic activity save.
class_name StreetEncounterSystem
extends Node

const DATA_PATH := "res://Data/World/random_encounters.json"
const CHECK_INTERVAL := 2.0
const INTERACT_DISTANCE := 2.4
const DELIVERY_DISTANCE := 7.0
const MIN_TTL := 10.0
const MAX_TTL := 180.0
const MAX_REWARD := 5000
const MAX_COOLDOWN := 1800.0
const MAX_CANDIDATES := 512

var _world: WorldRoot
var _events: Array[Dictionary] = []
var _event: Dictionary = {}
var _pickup: Node3D
var _dropoff: Node3D
var _pickup_cell := Vector2i(-1, -1)
var _dropoff_cell := Vector2i(-1, -1)
var _remaining := 0.0
var _check_left := CHECK_INTERVAL
var _run := 0
var _accepted := false
var _cooldowns: Dictionary = {}
var _saved_cooldowns: Dictionary = {}

static func sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_ENCOUNTER_SABOTAGE").strip_edges() == "spawn"

static func event_matches(event: Dictionary, city: String, district: String, hour: float) -> bool:
	if event.get("city", "") != city or district not in event.get("districts", []):
		return false
	var first := float(event.get("start_hour", -1.0))
	var last := float(event.get("end_hour", -1.0))
	if first < 0.0 or first >= 24.0 or last < 0.0 or last >= 24.0:
		return false
	var h := fposmod(hour, 24.0)
	return h >= first and h <= last if first <= last else h >= first or h <= last

## Seeded index selection is shared by spawn placement and the deterministic regression test.
static func deterministic_index(count: int, seed: int) -> int:
	if count <= 0:
		return -1
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return rng.randi_range(0, count - 1)

func _ready() -> void:
	_world = WorldRoot.of(self)
	if _world == null:
		return
	add_to_group(&"interaction_handlers")
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if parsed is Dictionary and parsed.get("events", []) is Array:
		for row in parsed.events:
			if row is Dictionary and not String(row.get("id", "")).is_empty():
				_events.append(row.duplicate(true))
	await get_tree().process_frame
	for event in _events:
		var id := String(event.id)
		var left := maxf(float(_world.job_cooldowns.get(id, 0.0)), 0.0)
		if left > 0.0:
			_cooldowns[id] = left
			_saved_cooldowns[id] = left
	var streamer := _streamer()
	if streamer != null and not streamer.cell_unloaded.is_connected(_on_cell_unloaded):
		streamer.cell_unloaded.connect(_on_cell_unloaded)

func _process(delta: float) -> void:
	if _world == null or _world.player == null:
		return
	_tick_cooldowns(delta)
	if not _event.is_empty():
		_remaining -= delta
		if _remaining <= 0.0:
			_world.show_notice("The street delivery has expired.", 3.0)
			_clear_event()
			return
		if not _can_offer():
			_clear_event()
			return
		if _accepted and _dropoff != null and is_instance_valid(_dropoff) \
				and _near(_world.focus_position(), _dropoff.global_position, DELIVERY_DISTANCE):
			_complete()
		return
	_check_left -= delta
	if _check_left <= 0.0:
		_check_left = CHECK_INTERVAL
		attempt_spawn()

func _streamer() -> WorldStreamer:
	return _world.get_node_or_null("WorldStreamer") as WorldStreamer if _world != null else null

func _time_of_day() -> TimeOfDay:
	return _world.get_node_or_null("TimeOfDay") as TimeOfDay if _world != null else null

func _can_offer() -> bool:
	if _world == null or _world.player == null or _world.player.is_dead() or not _world.player.input_enabled:
		return false
	var story := _world.get_node_or_null("Story") as StoryMissions
	if story != null and story.is_active():
		return false
	var jobs := _world.get_node_or_null("SideJobs") as SideJobManager
	if jobs != null and jobs.is_active():
		return false
	var respawn := _world.get_node_or_null("Respawn") as RespawnSystem
	return respawn == null or not respawn.busy

func _district_at(pos: Vector3) -> String:
	var bx := clampi(int(floor((pos.x - WorldLayout.ORIGIN) / WorldLayout.PITCH)), 0, WorldLayout.BLOCKS - 1)
	var bz := clampi(int(floor((pos.z - WorldLayout.ORIGIN) / WorldLayout.PITCH)), 0, WorldLayout.BLOCKS - 1)
	return WorldLayout.zone(bx, bz)

func matching_events(city: String, district: String, hour: float) -> Array[Dictionary]:
	var matches: Array[Dictionary] = []
	for event in _events:
		if event_matches(event, city, district, hour):
			matches.append(event)
	return matches

func attempt_spawn() -> bool:
	if sabotage() or not _event.is_empty() or not _can_offer():
		return false
	var tod := _time_of_day()
	var streamer := _streamer()
	if tod == null or streamer == null or streamer.loaded.is_empty():
		return false
	var focus := _world.focus_position()
	var matches := matching_events(WorldLayout.city, _district_at(focus), tod.hour)
	for event in matches:
		var id := String(event.id)
		if float(_cooldowns.get(id, 0.0)) > 0.0:
			continue
		var district_list: Array = event.get("districts", [])
		var pickups := _sidewalk_candidates(district_list, streamer, focus,
			float(event.get("spawn_min", 25.0)), float(event.get("spawn_max", 105.0)))
		if pickups.is_empty():
			continue
		var run := int(_world.job_runs.get(id, 0)) + 1
		var seed := int(event.get("seed", 1)) + run * 104729
		var pickup_pos: Vector3 = pickups[deterministic_index(pickups.size(), seed)]
		var drop_districts: Array = event.get("dropoff_districts", district_list)
		var dropoffs := _sidewalk_candidates(drop_districts, streamer, pickup_pos,
			float(event.get("dropoff_min", 45.0)), float(event.get("dropoff_max", 160.0)))
		if dropoffs.is_empty():
			continue
		var dropoff_pos: Vector3 = dropoffs[deterministic_index(dropoffs.size(), seed ^ 1597334677)]
		_start_event(event, run, pickup_pos, dropoff_pos)
		return true
	return false

func _sidewalk_candidates(districts: Array, streamer: WorldStreamer, around: Vector3,
		min_distance: float, max_distance: float) -> Array[Vector3]:
	var candidates: Array[Vector3] = []
	var min_m := maxf(min_distance, 0.0)
	var max_m := maxf(min_m, max_distance)
	for bx in WorldLayout.BLOCKS:
		for bz in WorldLayout.BLOCKS:
			if WorldLayout.zone(bx, bz) not in districts:
				continue
			for p in WorldLayout.sidewalk_loop(bx, bz):
				var spot := p + Vector3.UP * 0.16
				if not streamer.loaded.has(WorldLayout.cell_of(spot)):
					continue
				var distance := Vector2(spot.x - around.x, spot.z - around.z).length()
				if distance >= min_m and distance <= max_m:
					candidates.append(spot)
					if candidates.size() >= MAX_CANDIDATES:
						return candidates
	return candidates

func _start_event(event: Dictionary, run: int, pickup_pos: Vector3, dropoff_pos: Vector3) -> void:
	_event = event.duplicate(true)
	_event["_pickup_pos"] = pickup_pos
	_event["_dropoff_pos"] = dropoff_pos
	_run = run
	_accepted = false
	_remaining = clampf(float(event.get("ttl", 90.0)), MIN_TTL, MAX_TTL)
	_pickup_cell = WorldLayout.cell_of(pickup_pos)
	_dropoff_cell = WorldLayout.cell_of(dropoff_pos)
	_pickup = _make_marker(pickup_pos, "QUICK DELIVERY\n[%s]" % _interact_label(), Color(1.0, 0.68, 0.16))
	_world.add_child(_pickup)

func _make_marker(pos: Vector3, text: String, color: Color) -> Node3D:
	var marker := Node3D.new()
	marker.position = pos
	marker.add_to_group(&"street_encounter_markers")
	var mesh_instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.78
	mesh.bottom_radius = 0.78
	mesh.height = 0.06
	mesh_instance.mesh = mesh
	mesh_instance.position.y = 0.04
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color.r, color.g, color.b, 0.48)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 0.7
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	marker.add_child(mesh_instance)
	var label := Label3D.new()
	label.name = "EncounterLabel"
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.0
	label.font_size = 42
	label.pixel_size = 0.006
	label.outline_size = 8
	label.modulate = color.lightened(0.25)
	marker.add_child(label)
	return marker

func _interact_label() -> String:
	return UWSettings.label_of(UWSettings.current("interact", false))

func try_interact(by: Node3D) -> bool:
	if by != _world.player or _event.is_empty() or _accepted or not _can_offer() \
			or _pickup == null or not is_instance_valid(_pickup):
		return false
	if by.global_position.distance_to(_pickup.global_position) > INTERACT_DISTANCE:
		return false
	_accepted = true
	_pickup.queue_free()
	_pickup = null
	var dropoff_pos: Vector3 = _event["_dropoff_pos"]
	_dropoff = _make_marker(dropoff_pos, "DELIVER THE PARCEL", Color(0.26, 0.85, 1.0))
	_world.add_child(_dropoff)
	_world.show_notice("Quick delivery. Reach the marked drop-off.", 4.0)
	return true

func _near(a: Vector3, b: Vector3, radius: float) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length() <= radius

func _complete() -> void:
	if _event.is_empty() or not _accepted:
		return
	var id := String(_event.id)
	var reward := clampi(int(_event.get("reward", 0)), 0, MAX_REWARD)
	if OS.is_debug_build() and OS.get_environment("UW_ENCOUNTER_SABOTAGE").strip_edges() == "reward":
		reward = 0
	var delay := clampf(float(_event.get("cooldown", 300.0)), MIN_TTL, MAX_COOLDOWN)
	var result := _world.settle_activity(id, _run, reward, delay, true)
	if result == OK:
		_cooldowns[id] = delay
		_saved_cooldowns[id] = delay
		_world.job_cooldowns[id] = delay
		_world.show_notice("DELIVERY COMPLETE  +$%d" % reward, 4.0)
	else:
		_world.show_notice("Delivery could not be saved.", 4.0)
	_clear_event()

func _tick_cooldowns(delta: float) -> void:
	if _cooldowns.is_empty():
		return
	var expired := false
	for id in _cooldowns.keys():
		var left := maxf(float(_cooldowns[id]) - delta, 0.0)
		if left <= 0.0:
			_cooldowns.erase(id)
			_world.job_cooldowns.erase(id)
			_saved_cooldowns.erase(id)
			expired = true
		else:
			_cooldowns[id] = left
			_world.job_cooldowns[id] = left
			_saved_cooldowns[id] = left
	if expired and _world.save_slot != "":
		_world.save()

func _on_cell_unloaded(cell: Vector2i) -> void:
	if not _event.is_empty() and (cell == _pickup_cell or cell == _dropoff_cell):
		_clear_event()

func _clear_event() -> void:
	for marker in [_pickup, _dropoff]:
		if marker != null and is_instance_valid(marker):
			marker.queue_free()
	_pickup = null
	_dropoff = null
	_event.clear()
	_pickup_cell = Vector2i(-1, -1)
	_dropoff_cell = Vector2i(-1, -1)
	_remaining = 0.0
	_run = 0
	_accepted = false

func is_active() -> bool:
	return not _event.is_empty()

func is_accepted() -> bool:
	return _accepted

func event_id() -> String:
	return String(_event.get("id", ""))

func pickup_position() -> Vector3:
	return _event.get("_pickup_pos", Vector3.ZERO)

func dropoff_position() -> Vector3:
	return _event.get("_dropoff_pos", Vector3.ZERO)

func pickup_cell() -> Vector2i:
	return _pickup_cell
