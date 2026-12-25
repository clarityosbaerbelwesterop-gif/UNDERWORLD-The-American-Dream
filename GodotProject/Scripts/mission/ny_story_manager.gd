## M08–M16 use the standard objective, health, inventory and checkpoint machinery.
## Only the current mission's set may supply its cars, crew, fights and pickups.
extends MissionManager

signal rewinding(index: int)

const REACH := 2.5
var wanted: WantedSystem
var consumed := false
var commit_result: Callable
var allow_return: Callable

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

func _area_occupied(obj: ObjectiveData) -> bool:
	var ride: Node3D = player.get("vehicle")
	if obj.has_meta(&"uw_on_foot") and ride != null:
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

func _physics_process(delta: float) -> void:
	if state == State.FAILED and Input.is_action_just_pressed("interact") and allow_return.is_valid():
		if allow_return.call():
			return
	super._physics_process(delta)

func finish_credits() -> void:
	var obj := current_objective()
	if obj != null and obj.has_meta(&"uw_credits"):
		_complete_current()

func _snapshot_initial() -> void:
	super._snapshot_initial()
	# The crew can finish the fight after Jason has already entered the car.
	# Rewind that checkpoint to the exit socket with the bag in his hands,
	# just like the normal on-foot route; never respawn inside a vehicle.
	if mission.id == "M09_BankJob" and is_instance_valid(package) and package.is_loaded():
		_saved.pkg_state = CarriedItem.State.CARRIED
		_saved.pkg_vehicle = null
		_saved.pkg_parent = player
	_saved.consumed = consumed
	_saved.wanted = wanted.stars if wanted != null else 0
	var ride := player.get("vehicle") as Vehicle
	if ride != null:
		for socket in [&"SOCKET_Exit_Left", &"SOCKET_Exit_Right"]:
			if ride.is_exit_free(socket):
				_saved.player_pos = ride.get_socket(socket).global_position + Vector3.UP * 0.12
				break

func export_checkpoint() -> Dictionary:
	var data := super.export_checkpoint()
	data["inventory"] = _saved.get("inventory", {}).duplicate(true)
	data["wanted"] = _saved.wanted
	data["consumed"] = _saved.consumed
	return data

func _import_checkpoint(data: Dictionary) -> void:
	super._import_checkpoint(data)
	_saved.inventory = data.inventory.duplicate(true)
	_saved.wanted = int(data.wanted)
	_saved.consumed = data.consumed

func _restore_checkpoint() -> void:
	var ride: Node = player.get("vehicle")
	if is_instance_valid(ride) and ride.has_method("eject_driver"):
		ride.eject_driver()
	rewinding.emit(checkpoint_index)
	spawn_groups.clear()
	_prepare_waves()
	if wanted != null:
		wanted.set_level(_saved.wanted, mission.id)
	if _saved.consumed:
		consume_cargo()
	elif package != null and package.is_carried():
		package.drop()
	super._restore_checkpoint()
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

func fail(reason: String) -> void:
	if state == State.RUNNING:
		_subtitle_queue.clear()
		_subtitle_left = 0.0
		subtitle.emit("", "")
	super.fail(reason)

func _finish_mission() -> void:
	if commit_result.is_valid() and not commit_result.call(mission):
		fail("Progress could not be saved. Check storage.")
		return
	objective_text_changed.emit("")
	subtitle.emit("", "")
	super._finish_mission()
