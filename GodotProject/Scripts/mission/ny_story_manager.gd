## Every station of the open world, Los Angeles and New York, uses the standard objective, health, inventory and
## checkpoint machinery. Only the current mission's set may supply its cars, crew, fights and pickups.
## (T-MIS-10: until then only M08-M16; the name of the file is older than that.)
extends MissionManager

signal rewinding(index: int)

const REACH := 2.5
var wanted: WantedSystem
var consumed := false
var commit_result: Callable
## T-MIS-10: the world around the mission (CheckpointWorld), kept and put back by StoryMissions.
var world_snapshot: Callable
var world_restore: Callable
const LOW_HEALTH := 0.4                 # of his maximum; every step is a checkpoint now, none may be a dying man's

static func broken(mode: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_CH2_SABOTAGE") == mode

func _resolve_cast() -> void:
	super._resolve_cast()
	mission_car = null
	for child in level.get_children():
		if child is Vehicle and child.is_in_group(&"mission_car"):
			mission_car = child
			break

func _resolve_ally() -> AllyCompanion:
	# All three members of the bank crew meet Jason on foot.
	return null

func _find_package() -> CarriedItem:
	for n in level.get_children():
		if n is CarriedItem and not n.is_queued_for_deletion():
			return n
	return null

func _group_dead(group: StringName) -> bool:
	var found := false
	for n in level.get_children():
		if n is MissionEnemy and n.is_in_group(group):
			found = true
			if not n.is_dead():
				return false
	return found

## "in_car" of an objective: it counts only in that car of the mission (T-CINE-01). Without it the player reads the
## step that told him to take the car, and the marker leads there.
func _car_missing(obj: ObjectiveData) -> bool:
	if obj == null or not obj.has_meta(&"uw_in_car") or TalkStage.sabotage("foot"):
		return false
	var ride: Node = player.get("vehicle")
	return ride == null or ride != _node(NodePath(String(obj.get_meta(&"uw_in_car"))))

func objective_line() -> String:
	var obj := current_objective()
	if state == State.RUNNING and _car_missing(obj):
		for o in mission.objectives:
			if String(o.target_path) == String(obj.get_meta(&"uw_in_car")):
				return o.text
	return super.objective_line()

func guide_target() -> Node3D:
	var obj := current_objective()
	if state == State.RUNNING and _car_missing(obj):
		return _node(NodePath(String(obj.get_meta(&"uw_in_car")))) as Node3D
	return super.guide_target()

func _area_occupied(obj: ObjectiveData) -> bool:
	var ride: Node3D = player.get("vehicle")
	if obj.has_meta(&"uw_on_foot") and ride != null:
		return false
	if _car_missing(obj):
		return false
	if obj.requires_package:
		if not is_instance_valid(package) or not package.is_loaded() or not is_instance_valid(ride) or package.vehicle != ride:
			return false
	var target := _node(obj.target_path)
	if target is Vehicle and (ride != target or target.driver != player):
		return false
	return super._area_occupied(obj)

func try_interact(by: Node3D) -> bool:
	var obj := current_objective()
	if state != State.RUNNING or obj == null or obj.kind != ObjectiveData.Kind.INTERACT:
		return false
	var it := _node(obj.target_path) as Interactable
	if by != player or player.get("vehicle") != null or it == null or not player.get("input_enabled"):
		return false
	if by.global_position.distance_to(it.global_position) > REACH and not broken("reach"):
		return false
	if not it.try_interact(by):
		return false
	# Other interactables (a phone, evidence) must never grab a nearby crate.
	if it.get_parent() is CarriedItem and (it.get_parent() != package or not package.pick_up(by)):
		it.reset()
		return false
	_complete_current()
	return true

func _reach() -> float:
	return REACH

func consume_cargo() -> void:
	consumed = true
	if is_instance_valid(package):
		if package.is_carried():
			package.drop()
		package.queue_free()
		package = null

func _check_failure_conditions() -> void:
	# The M11/M13 delivery van no longer carries anything after handoff.
	# A later wreck must not cancel an escape with the cargo already secured.
	if consumed:
		if player_health != null and player_health.is_dead:
			fail("Jason died")
		return
	super._check_failure_conditions()
	if state != State.RUNNING:
		return
	if is_instance_valid(mission_car) and mission_car.is_wrecked():
		fail("Mission vehicle wrecked")
	if package != null and package.is_loaded():
		var car := package.vehicle as Vehicle
		if not is_instance_valid(car) or car.is_wrecked():
			fail("Cargo vehicle lost")
		elif mission.id == "M09_BankJob" and car != mission_car:
			fail("Take the cash in the getaway car")
		elif player.get("vehicle") != car and player.global_position.distance_to(car.global_position) > package_stray_distance:
			fail("Cargo left behind")

func finish_credits() -> void:
	var obj := current_objective()
	if obj != null and obj.has_meta(&"uw_credits"):
		_complete_current()

func _snapshot_initial() -> void:
	super._snapshot_initial()
	# Never respawn inside a vehicle: from the step he picked it up until it is handed over the cargo is in his
	# hands at a checkpoint, whether it lay in the car or he had put it down.
	if is_instance_valid(package) and not consumed and _cargo_taken():
		_saved.pkg_state = CarriedItem.State.CARRIED
		_saved.pkg_vehicle = null
		_saved.pkg_parent = player
	_saved.consumed = consumed
	_saved.wanted = 0                     # T-MIS-10: a checkpoint is no hunt; the step itself sets the stars it needs
	if player_health != null:
		_saved.player_health = maxf(player_health.health, player_health.max_health * LOW_HEALTH)
	if world_snapshot.is_valid():
		_saved.world = world_snapshot.call()
	var ride := player.get("vehicle") as Vehicle
	if ride != null:
		for socket in [&"SOCKET_Exit_Left", &"SOCKET_Exit_Right"]:
			if ride.is_exit_free(socket):
				_saved.player_pos = ride.get_socket(socket).global_position + Vector3.UP * 0.12
				break

func _cargo_taken() -> bool:
	for i in range(checkpoint_index + 1):
		var obj := mission.objectives[i]
		if obj.kind == ObjectiveData.Kind.INTERACT and obj.target_path == NodePath(String(package.name) + "/Interact"):
			return true
	return false

## Money he makes on the way is his, whatever happens to the mission; what he spent comes back with what he bought.
func earned(amount: int) -> void:
	if _saved.get("world", {}).has("cash"):
		_saved.world.cash = int(_saved.world.cash) + amount

func export_checkpoint() -> Dictionary:
	var data := super.export_checkpoint()
	if _saved.has("world"):
		data["world"] = _saved.world.duplicate(true)
	data["inventory"] = _saved.get("inventory", {}).duplicate(true)
	data["wanted"] = _saved.wanted
	data["consumed"] = _saved.consumed
	return data

func _import_checkpoint(data: Dictionary) -> void:
	super._import_checkpoint(data)
	_saved.inventory = data.inventory.duplicate(true)
	_saved.wanted = int(data.wanted)
	_saved.consumed = data.consumed
	_saved.world = data.get("world", {}).duplicate(true)

func _restore_checkpoint() -> void:
	var ride: Node = player.get("vehicle")
	if is_instance_valid(ride) and ride.has_method("eject_driver"):
		ride.eject_driver()
	rewinding.emit(checkpoint_index)
	_resolve_cast()                      # a wreck was replaced by a whole car (CheckpointWorld)
	spawn_groups.clear()
	_prepare_waves()
	if wanted != null:
		wanted.set_level(_saved.wanted, mission.id)
	if _saved.consumed:
		consume_cargo()
	elif package != null and package.is_carried():
		package.drop()
	super._restore_checkpoint()
	if world_restore.is_valid():
		world_restore.call(_saved.get("world", {}))
	# Only the current mission's interactions are one-shot. Rewind those used
	# after the checkpoint (e.g. reading the evidence just before a death).
	for i in mission.objectives.size():
		var obj := mission.objectives[i]
		if obj.kind != ObjectiveData.Kind.INTERACT:
			continue
		var action := _node(obj.target_path) as Interactable
		if action != null and not action.get_parent() is CarriedItem:
			action.used = i <= checkpoint_index

func _reset_enemy(n: Node) -> void:
	if not is_instance_valid(n):
		return
	super._reset_enemy(n)
	if n is MissionEnemy:
		n.health.reset()
		if is_instance_valid(n.dropped):
			n.dropped.queue_free()
			n.dropped = null
		if n.weapon != null:
			n.weapon.visible = true

func _restore_package() -> void:
	if not consumed:
		super._restore_package()

func _finish_mission() -> void:
	if commit_result.is_valid() and not commit_result.call(mission):
		fail("Progress could not be saved. Check storage.")
		return
	objective_text_changed.emit("")
	subtitle.emit("", "")
	super._finish_mission()
