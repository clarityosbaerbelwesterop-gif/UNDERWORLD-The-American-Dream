# T-OW-16: optional, short-lived street encounters in the ordinary campaign world.
# Offers leave the camera and GPS alone. Accepted jobs use the ordinary SideJobs channel.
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
const TOOLBOX := "res://Assets/Props/SM_Prop_Toolbox/SM_Prop_Toolbox.glb"

var _world: WorldRoot
var _jobs: SideJobManager
var _car: Vehicle
var _events: Array[Dictionary] = []
var _event: Dictionary = {}
var _pickup: Node3D
var _dropoff: Node3D
var _pickup_cell := Vector2i(-1, -1)
var _dropoff_cell := Vector2i(-1, -1)
var _remaining := 0.0
var _check_left := CHECK_INTERVAL
var _accepted := false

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
	_jobs = _world.get_node_or_null("SideJobs") as SideJobManager
	add_to_group(&"interaction_handlers")
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if parsed is Dictionary and parsed.get("events", []) is Array:
		for row in parsed.events:
			if row is Dictionary and not String(row.get("id", "")).is_empty():
				_events.append(row.duplicate(true))
	await get_tree().process_frame
	var streamer := _streamer()
	if streamer != null and not streamer.cell_unloaded.is_connected(_on_cell_unloaded):
		streamer.cell_unloaded.connect(_on_cell_unloaded)

func _process(delta: float) -> void:
	if _world == null or _world.player == null:
		return
	if not _event.is_empty():
		_remaining -= delta
		if _remaining <= 0.0 or not _can_offer():
			_cancel("Time ran out." if _remaining <= 0 else "Street job interrupted.")
			return
		if _is_breakdown() and (not is_instance_valid(_car) or _car.driver != null or _car.is_wrecked() \
				or _car.global_position.distance_to(pickup_position()) > 5.0):
			_cancel("The car is gone.")
			return
		if not _accepted:
			if _world.focus_position().distance_to(pickup_position()) > float(_event.spawn_max) + 30.0:
				_cancel("Left the area.")
			return
		_jobs.time_left = _remaining
		if not _is_breakdown() and _world.focus_position().distance_to(dropoff_position()) <= DELIVERY_DISTANCE:
			_jobs.complete()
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
	if _jobs == null or _world.player == null or _world.player.is_dead():
		return false
	if not _accepted and not _world.player.input_enabled and _world.player.vehicle == null:
		return false
	var wanted := _world.get_node_or_null("Wanted") as WantedSystem
	if wanted != null and wanted.stars > 0:
		return false
	var story := _world.get_node_or_null("Story") as StoryMissions
	if story != null and story.is_active():
		return false
	if _jobs.is_active() and not (_accepted and _jobs.active.id == event_id()):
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
		if _world.job_cooldowns.has(id):
			continue
		var run := int(_world.job_runs.get(id, 0)) + 1
		var seed := int(event.get("seed", 1)) + run * 104729
		if event.get("kind") == "breakdown":
			if _offer_breakdown(event, focus, seed, streamer):
				return true
			continue
		var district_list: Array = event.get("districts", [])
		var pickups := _sidewalk_candidates(district_list, streamer, focus,
			float(event.get("spawn_min", 25.0)), float(event.get("spawn_max", 105.0)))
		if pickups.is_empty():
			continue
		var pickup_pos: Vector3 = pickups[deterministic_index(pickups.size(), seed)]
		var drop_districts: Array = event.get("dropoff_districts", district_list)
		var dropoffs := _sidewalk_candidates(drop_districts, streamer, pickup_pos,
			float(event.get("dropoff_min", 45.0)), float(event.get("dropoff_max", 160.0)))
		if dropoffs.is_empty():
			continue
		var dropoff_pos: Vector3 = dropoffs[deterministic_index(dropoffs.size(), seed ^ 1597334677)]
		_start_event(event, pickup_pos, dropoff_pos)
		return true
	return false

func _is_breakdown() -> bool:
	return _event.get("kind") == "breakdown"

## Borrow an existing parked car. Passing by never changes vehicle health, owner or controls.
func _offer_breakdown(event: Dictionary, focus: Vector3, seed: int, streamer: WorldStreamer) -> bool:
	var parked: Array[Vehicle] = []
	for car: Vehicle in get_tree().get_nodes_in_group(&"parked_cars"):
		if car.driver != null or car.is_wrecked() or car.is_queued_for_deletion() or car.linear_velocity.length() > 0.5:
			continue
		var d := focus.distance_to(car.global_position)
		if d >= event.spawn_min and d <= event.spawn_max and _district_at(car.global_position) in event.districts:
			parked.append(car)
	if parked.is_empty():
		return false
	var car := parked[deterministic_index(parked.size(), seed)]
	var curb := car.global_position - car.global_basis.x * 2.7
	curb.y = 0.16
	var spots := _sidewalk_candidates(event.districts, streamer, curb, 10.0, 25.0)
	if spots.is_empty() or not streamer.loaded.has(WorldLayout.cell_of(curb)):
		return false
	_car = car
	_start_event(event, curb, spots[deterministic_index(spots.size(), seed + 1)])
	return true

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

func _start_event(event: Dictionary, pickup_pos: Vector3, dropoff_pos: Vector3) -> void:
	_event = event.duplicate(true)
	_event["_pickup_pos"] = pickup_pos
	_event["_dropoff_pos"] = dropoff_pos
	_accepted = false
	_remaining = clampf(float(event.get("ttl", 90.0)), MIN_TTL, MAX_TTL)
	_pickup_cell = WorldLayout.cell_of(pickup_pos)
	_dropoff_cell = WorldLayout.cell_of(dropoff_pos)
	var title := "ROADSIDE HELP" if _is_breakdown() else "QUICK DELIVERY"
	_pickup = _make_marker(pickup_pos, "%s\n[%s]" % [title, _jobs.interact_hint()], Color(1.0, 0.68, 0.16))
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

func can_use_at(pos: Vector3) -> bool:
	if _event.is_empty() or not _can_offer() or _world.player.vehicle != null:
		return false
	if _accepted:
		return _is_breakdown() and is_instance_valid(_car) and not _car.is_wrecked() and _car.driver == null \
			and pos.distance_to(_jobs.target) <= INTERACT_DISTANCE
	return is_instance_valid(_pickup) and pos.distance_to(pickup_position()) <= INTERACT_DISTANCE

func try_interact(by: Node3D) -> bool:
	if by != _world.player or not can_use_at(by.global_position):
		return false
	if _accepted:
		return _help_driver()
	_event.reward = clampi(int(_event.reward), 0, MAX_REWARD)
	if OS.is_debug_build() and OS.get_environment("UW_ENCOUNTER_SABOTAGE") == "reward":
		_event.reward = 0
	_event.cooldown = clampf(float(_event.cooldown), MIN_TTL, MAX_COOLDOWN)
	var text := "Collect the toolbox [%s]." % _jobs.interact_hint() if _is_breakdown() else "Deliver the parcel before time runs out."
	if not _jobs.accept_encounter(_event, _remaining, dropoff_position(), text):
		return false
	_accepted = true
	_remove_marker(_pickup)
	_pickup = null
	_dropoff = _make_marker(dropoff_position(), "TOOLS" if _is_breakdown() else "DELIVER THE PARCEL", Color(0.26, 0.85, 1.0))
	if _is_breakdown():
		_dropoff.add_child((load(TOOLBOX) as PackedScene).instantiate())
	_world.add_child(_dropoff)
	return true

func _help_driver() -> bool:
	if _jobs.stage == "errand":
		if OS.is_debug_build() and OS.get_environment("UW_ENCOUNTER_SABOTAGE") == "tools":
			_jobs.complete()
			return true
		_remove_marker(_dropoff)
		_dropoff = _make_marker(pickup_position(), "REPAIR", Color(0.4, 1.0, 0.6))
		_world.add_child(_dropoff)
		_jobs.stage = "repair"
		_jobs._set_target(pickup_position(), "Return to the car. Fit the spare [%s]." % _jobs.interact_hint())
	else:
		var car := _car
		var id := event_id()
		var previous := int(_world.job_runs.get(id, 0))
		_jobs.complete()
		if int(_world.job_runs.get(id, 0)) > previous:
			car.health = car.data.max_health
	return true

func _on_cell_unloaded(cell: Vector2i) -> void:
	if not _event.is_empty() and (cell == _dropoff_cell or (cell == _pickup_cell and (not _accepted or _is_breakdown()))):
		_cancel("Left the area.")

func _cancel(reason: String) -> void:
	if _accepted and _jobs.active.get("id") == event_id():
		_jobs.fail(reason)
	else:
		clear_markers()

func _remove_marker(marker: Node3D) -> void:
	marker.hide()
	marker.remove_from_group(&"street_encounter_markers")
	marker.queue_free()

func clear_markers() -> void:
	for marker in [_pickup, _dropoff]:
		if marker != null and is_instance_valid(marker):
			_remove_marker(marker)
	_car = null
	_pickup = null
	_dropoff = null
	_event.clear()
	_pickup_cell = Vector2i(-1, -1)
	_dropoff_cell = Vector2i(-1, -1)
	_remaining = 0.0
	_check_left = 20.0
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
