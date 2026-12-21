## T-OW-17 / T-MIS-06, DRAFT. Loan cars belong to one attempt. The last
## receipt in the normal world slot gives access to both collection bays.
extends RefCounted

const TOOLBOX := "res://Assets/Props/SM_Prop_Toolbox/SM_Prop_Toolbox.glb"
const REACH := 2.65
const DELIVERY := 5.0
const SPECIALS := {
	"VH_Muscle_01": {"paint": "75182b", "drive": 0, "mass": 1390.0, "power": 8850.0, "speed": 47.0, "hp": 1050.0},
	"VH_Pickup_01": {"paint": "245856", "drive": 2, "mass": 1910.0, "power": 7750.0, "speed": 34.0, "hp": 1700.0},
}

var _jobs: SideJobManager
var _job: Dictionary
var _car: Vehicle
var _tools: Node3D
var _checkpoint := 0
var _away := 0.0
var _indicator: Label3D

static func _sabotage(mode: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_GARAGE_SABOTAGE") == mode

## Only override the instance. The same imported mesh and paint also appear in traffic.
static func _paint(car: Vehicle, tint: Color) -> void:
	var finishes := {}
	for mesh: MeshInstance3D in car.model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(i) as StandardMaterial3D
			if material == null or not (material.resource_name.ends_with("_Paint") or material.resource_name.ends_with("_DoorPaint")):
				continue
			if not finishes.has(material):
				var finish := material.duplicate() as StandardMaterial3D
				finish.albedo_color = tint
				finish.metallic = 0.48
				finish.clearcoat_enabled = true
				finish.clearcoat = 0.95
				finish.clearcoat_roughness = 0.09
				finishes[material] = finish
			mesh.set_surface_override_material(i, finishes[material])

static func _make(world: WorldRoot, job: Dictionary) -> Vehicle:
	var streamer := world.get_node_or_null("WorldStreamer") as WorldStreamer
	var pos := WorldLayout.v3(job.car_pos)
	if streamer == null or not streamer.loaded.has(WorldLayout.cell_of(pos)):
		return null
	var xf := Transform3D(Basis(Vector3.UP, PI), pos)
	var box := BoxShape3D.new()
	box.size = Vector3(2.12, 2.0, 5.9)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = xf.translated(Vector3.UP * 1.1)
	query.collision_mask = 1 | 2 | 4 | 8
	if not world.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return null
	var car := streamer.make_car(job.car, xf)
	if car == null:
		return null
	var tuning: Dictionary = SPECIALS.get(job.car, {})
	if not tuning.is_empty() and not _sabotage("stock"):
		car.data = car.data.duplicate() as VehicleData
		car.data.mass = tuning.mass
		car.data.engine_force = tuning.power
		car.data.top_speed = tuning.speed
		car.data.drive = tuning.drive
		car.data.max_health = tuning.hp
	world.vehicles_root.add_child(car)
	if not tuning.is_empty():
		_paint(car, Color(tuning.paint))
	return car

## Return the existing car in place when nearby. A distant abandoned car or
## wreck is recovered only once a clear bay is available. Never evict a driver.
static func collect(world: WorldRoot, job: Dictionary) -> void:
	var group := StringName(job.id)
	var old := world.get_tree().get_first_node_in_group(group) as Vehicle
	if old != null and not _sabotage("duplicate"):
		if old.driver != null or old.passenger != null:
			world.show_notice("That car is in use.")
			return
		if old.global_position.distance_to(WorldLayout.v3(job.car_pos)) < 8.0:
			old.health = old.data.max_health
			world.show_notice("Your car is ready in the bay.")
			return
	var car := _make(world, job)
	if car == null:
		world.show_notice("Clear the parking bay and try again.")
		return
	if old != null and not _sabotage("duplicate"):
		old.remove_from_group(group)
		old.queue_free()
	car.add_to_group(group)
	car.add_to_group(&"player_owned")
	world.show_notice("%s • Ready at the curb" % job.title)

func begin(jobs: SideJobManager) -> bool:
	_jobs = jobs
	_job = jobs.active
	_car = _make(jobs._world, _job)
	if _car == null:
		return false
	_jobs._spawned.append(_car)
	_jobs.time_left = _job.limit
	_jobs.subtitle("Mechanic", _job.line)
	_indicator = Label3D.new()
	_indicator.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_indicator.font_size = 46
	_indicator.outline_size = 9
	_indicator.modulate = Color(1, 0.85, 0.35)
	_indicator.visibility_range_end = 100.0
	_jobs._world.add_child(_indicator)
	_jobs._spawned.append(_indicator)
	if _job.has("tools"):
		_car.health = _car.data.max_health * 0.24
		_car.data.wreck_health_fraction = 0.24 # no power until repaired
		_car.entered.connect(_on_boarded)
		_tools = (load(TOOLBOX) as PackedScene).instantiate() as Node3D
		_tools.position = WorldLayout.v3(_job.tools)
		_jobs._world.add_child(_tools)
		_jobs._spawned.append(_tools)
		_aim("tools", _tools.global_position, "TOOLS", "Fetch tools (+$%d) or patch the pickup at the curb [%s]." % [_job.bonus, jobs.interact_hint()])
	else:
		_board()
	return true

func _on_boarded(_driver: Node3D) -> void:
	if _jobs.stage in ["tools", "fix"]:
		_jobs._world.show_notice("Get out to repair the pickup.")

func _aim(stage: String, at: Vector3, label: String, text: String) -> void:
	_jobs.stage = stage
	_indicator.text = label
	_indicator.global_position = at + Vector3.UP * 2.65
	_jobs._set_target(at, text)

func _board() -> void:
	_aim("board", _car.global_position, "RECOVER", "Get in the marked vehicle.")

func _next_leg() -> void:
	var route: Array = _job.get("route", [])
	if _checkpoint < route.size():
		var point := "%d / %d" % [_checkpoint + 1, route.size()]
		_aim("trial", WorldLayout.v3(route[_checkpoint]), point, "Road test • Pass checkpoint %s." % point)
	else:
		_aim("park", WorldLayout.v3(_job.dropoff), "PARK", "Park in the bay with at least %d%% health and get out." % roundi(_job.min_health * 100))

func nearby_hint(at: Vector3) -> Dictionary:
	if not is_instance_valid(_car):
		return {}
	var point := _car.global_position
	var text := ""
	match _jobs.stage:
		"tools":
			if at.distance_to(point) < 7.0:
				text = "Patch • 60%"
			else:
				point = _tools.global_position
				text = "Collect tools"
		"fix": text = "Repair • 100%"
		"handover": text = "Hand over the keys"
	if text.is_empty() or at.distance_to(point) > 22.0:
		return {}
	return {"at": point, "text": text, "reach": REACH}

func _parked() -> bool:
	return _car.global_position.distance_to(WorldLayout.v3(_job.dropoff)) < DELIVERY and _car.linear_velocity.length() < 1.0

func interact(at: Vector3) -> bool:
	if not is_instance_valid(_car) or _car.driver != null or _car.health <= 0:
		return false
	if _jobs.stage == "tools" and at.distance_to(_tools.global_position) < REACH:
		_tools.queue_free()
		_aim("fix", _car.global_position, "PICKUP", "Install the new parts [%s]." % _jobs.interact_hint())
		return true
	if at.distance_to(_car.global_position) > REACH:
		return false
	if _jobs.stage in ["fix", "tools"]:
		var full := _jobs.stage == "fix"
		if full:
			_job.reward += _job.bonus
		else:
			_tools.queue_free()
		if not _sabotage("repair"):
			_car.data.wreck_health_fraction = 0.0
			_car.health = _car.data.max_health * (1.0 if full else 0.6)
		_board()
		return true
	if _jobs.stage == "handover" and _parked() and _car.health >= _car.data.max_health * _job.min_health:
		if _jobs._wanted.stars > 0:
			_jobs._world.show_notice("Lose the police before handing over the keys.")
		else:
			_jobs.complete()
		return true
	return false

func tick(focus: Vector3, delta: float) -> void:
	_jobs.time_left -= delta
	if _jobs.time_left <= 0:
		_jobs.fail("The workshop closed.")
		return
	var damaged := _jobs.stage in ["tools", "fix"]
	if not is_instance_valid(_car) or _car.health <= 0 or (not damaged and _car.is_wrecked()):
		_jobs.fail("The vehicle was destroyed.")
		return
	var seated := _car.driver == _jobs._world.player and _car.state == Vehicle.State.DRIVING
	if damaged:
		return
	if _car.health < _car.data.max_health * _job.min_health:
		_jobs.fail("Too much damage for the workshop.")
		return
	if _jobs.stage == "board":
		if seated:
			_next_leg()
		return
	_away = _away + delta if focus.distance_to(_car.global_position) > 35.0 else 0.0
	if _away > 10.0:
		_jobs.fail("You left the vehicle behind.")
	elif _jobs.stage == "trial" and seated and focus.distance_to(_jobs.target) < 5.5:
		_checkpoint += 1
		_next_leg()
	elif _jobs.stage == "park" and _car.driver == null and _parked():
		_aim("handover", _car.global_position, "KEYS", "Hand over the keys [%s]." % _jobs.interact_hint())
	elif _jobs.stage == "handover" and not _parked():
		_next_leg()
