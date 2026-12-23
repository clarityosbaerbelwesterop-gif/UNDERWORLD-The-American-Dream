## T-OW-15 / T-MIS-06. Only successful hand-offs move inventory. Actors and
## props belong to this attempt; SideJobManager clears them even on arrest.
extends RefCounted

const DUFFEL := "res://Assets/Props/SM_Prop_Duffel/SM_Prop_Duffel.glb"
const CRATE := "res://Assets/Props/SM_Prop_PackageCrate/SM_Prop_PackageCrate.glb"
const CIVILIAN := "res://Scenes/NPC/PT_NPC_Civilian.tscn"
var _jobs: SideJobManager
var _world: WorldRoot
var _job: Dictionary
var _guards: Array[MissionEnemy] = []
var _runner: NPCController
var _package: Node3D
var _choices: Array[Label3D] = []
var _choice_pos := Vector3.ZERO
var change := {}

func begin(jobs: SideJobManager) -> void:
	_jobs = jobs
	_world = jobs._world
	_job = jobs.active
	_jobs.time_left = float(_job.limit)
	match _job.type:
		"recover", "consignment":
			_aim("pickup", _job.pickup, "Find the missing ledger." if _job.type == "recover" else "Pick up the consignment.")
		"rescue":
			_aim("approach", _job.target, "Find the runner by the pier.")
		"operation":
			var left := int(_world.trade.get(_job.id, 0))
			if left > 0:
				_choose(WorldLayout.v3(_job.start), left)
			else:
				_aim("approach", _job.target, "Defend the next shipment." if _world.trade.has(_job.id) else "Take the lab from the rival crew.")
	if _job.has("line"):
		_jobs.subtitle("Dealer", _job.line)

func _aim(stage: String, pos: Array, text: String) -> void:
	_jobs.stage = stage
	_jobs._set_target(WorldLayout.v3(pos), text)

func nearby_hint(pos: Vector3) -> Dictionary:
	if pos.distance_squared_to(_jobs.target) > 22.0 * 22.0:
		return {}
	match _jobs.stage:
		"pickup":
			if is_instance_valid(_package):
				return {"at": _jobs.target, "text": "Bag", "reach": 2.3}
		"claim":
			return {"at": _jobs.target, "text": "Runner" if _job.type == "rescue" else "Stock", "reach": 2.3}
		"deliver", "return":
			return {"at": _jobs.target, "text": "Hand over", "reach": 2.3}
	return {}

func _spawn(path: String, at: Vector3) -> Node3D:
	return _place((load(path) as PackedScene).instantiate() as Node3D, at)

func _place(n: Node3D, at: Vector3) -> Node3D:
	n.position = at
	if n is MissionEnemy:
		n.active = false
	_world.add_child(n)
	_jobs._spawned.append(n)
	return n

func _encounter() -> void:
	var point := _jobs.target
	if _job.type == "rescue":
		_runner = _spawn(CIVILIAN, point) as NPCController
		_runner.set_physics_process(false)
		_jobs.subtitle("Runner", "Over here! Get them away from me!")
	else:
		_package = _spawn(CRATE, point)
	for side in [-1.0, 1.0]:
		var guard := (load(SideJobManager.GUNMAN) as PackedScene).instantiate() as MissionEnemy
		CombatDB.cast(guard, CombatDB.crew(CombatDB.local_gang(), 2)[0 if side < 0.0 else 1], 0)
		_place(guard, point + Vector3(0, 0.2, side * 6.0))
		guard.add_to_group(&"job_targets")
		guard.activate()
		_guards.append(guard)
	_jobs.stage = "fight"
	_jobs._set_target(point, "Protect the runner from both gunmen." if _job.type == "rescue" else "Drive out the rival crew.")

func _price(buyer: String) -> int:
	var price := int(_job.get("price", _job.reward))
	if buyer == "port":
		price += int(_job.bonus)
	if _job.type == "operation" and _world.trade.get("buyer") == buyer:
		price += 100
	return price

func _choose(at: Vector3, stock: int) -> void:
	_choice_pos = at
	_jobs.stage = "choose"
	for buyer in ["local", "port"]:
		var label := Label3D.new()
		label.position = at + Vector3(0, 1.7, -3 if buyer == "local" else 3)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 44
		label.outline_size = 10
		label.visibility_range_end = 28.0
		label.text = "%s  $%d  [%s]" % ["Local" if buyer == "local" else "Waterfront • Wanted", _price(buyer), _jobs.interact_hint()]
		_world.add_child(label)
		_choices.append(label)
		_jobs._spawned.append(label)
	_jobs._set_target(at, "Stock: %d. Walk to a buyer's sign and confirm. The waterfront draws police." % stock)

func buyer_at(pos: Vector3) -> String:
	for i in _choices.size():
		if pos.distance_to(_choices[i].global_position - Vector3.UP * 1.7) < 1.8:
			return "local" if i == 0 else "port"
	return ""

func interact(pos: Vector3) -> bool:
	if _jobs.stage == "choose":
		var buyer := buyer_at(pos)
		if buyer.is_empty():
			return false
		for label in _choices:
			label.queue_free()
		_job.reward = _price(buyer)
		if _job.type == "operation":
			change.stock = int(_world.trade[_job.id]) - 1
		else:
			change.buyer = buyer
		if buyer == "port":
			_jobs._wanted.set_level(maxi(1, _jobs._wanted.stars), "consignment")
		_aim("deliver", _job[buyer], "Lose any pursuit. Hand over the shipment on foot [%s]." % _jobs.interact_hint())
		return true
	if pos.distance_to(_jobs.target) > 2.3:
		return false
	match _jobs.stage:
		"pickup":
			if not is_instance_valid(_package):
				return false
			_package.queue_free()
			if _job.type == "recover":
				_jobs.subtitle("Jason", _job.found)
				_aim("return", _job.start, "Return the ledger to the dealer [%s]." % _jobs.interact_hint())
			else:
				_choose(_jobs.target, 1)
		"claim":
			if _job.type == "operation":
				change.stock = CampaignSlots.LAB_CAPACITY
			elif not is_instance_valid(_runner) or _runner.is_dead():
				return false
			_jobs.complete()
		"return", "deliver":
			if _jobs._wanted.stars > 0:
				_world.show_notice("Lose the police first.")
				return true
			_jobs.complete()
		_:
			return false
	return true

func tick(focus: Vector3, delta: float) -> void:
	_jobs.time_left -= delta
	if _jobs.time_left <= 0.0:
		_jobs.fail("The contact has gone.")
		return
	var distance := focus.distance_to(_jobs.target)
	match _jobs.stage:
		"pickup":
			if distance < 45.0 and not is_instance_valid(_package):
				_package = _spawn(DUFFEL, _jobs.target)
				_jobs._set_target(_jobs.target, "Collect the bag [%s]." % _jobs.interact_hint())
		"approach":
			if distance < 44.0:
				_encounter()
		"fight", "claim":
			if distance > 90.0:
				_jobs.fail("You left the crew behind.")
			elif _job.type == "rescue" and (not is_instance_valid(_runner) or _runner.is_dead()):
				_jobs.fail("The runner died.")
			elif _jobs.stage == "fight" and _guards.all(func(g): return is_instance_valid(g) and g.is_dead()):
				var prompt := "Help the runner" if _job.type == "rescue" else "Secure the lab stock"
				_aim("claim", _job.target, "%s [%s]." % [prompt, _jobs.interact_hint()])
		"choose":
			if focus.distance_to(_choice_pos) > 20.0:
				_jobs.fail("You left the shipment behind.")
