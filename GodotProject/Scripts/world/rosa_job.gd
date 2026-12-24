## T-OW-18, DRAFT (names and story PROPOSED, Docs/Design/ROSA_AND_RACES.md). Three jobs around a corner shop:
##   defend - vans bring Los Cuervos to Rosa's door, the shop must stand
##   tail   - follow the collector's van unseen to his drop, take the ledger
##   ledger - give it to Rosa or sell it to Marco; the shops of the city remember
## UW_ROSA_SABOTAGE=brick|blind|noforget
extends RefCounted

const DUFFEL := "res://Assets/Props/SM_Prop_Duffel/SM_Prop_Duffel.glb"
const GIFT := "rosa_gift"
const SOLD := "rosa_sold"
const NEAR := 14.0           # tail: closer than this he watches his mirrors
const FAR := 95.0            # ... farther than this he is gone soon
const LOSE_AFTER := 9.0

var _jobs: SideJobManager
var _world: WorldRoot
var _job: Dictionary
var _van: Vehicle
var _drive: RoadDriver
var _crew: Array[MissionEnemy] = []
var _bag: Node3D
var _marks: Array[Label3D] = []
var wave := 0
var shop := 100.0
var suspicion := 0.0
var _pause := 0.0
var _lost := 0.0
var _text := ""
var _said := {}

static func _sabotage(mode: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_ROSA_SABOTAGE") == mode

func begin(jobs: SideJobManager) -> void:
	_jobs = jobs
	_world = jobs._world
	_job = jobs.active
	jobs.time_left = 0.0
	match String(_job.type):
		"defend":
			jobs.stage = "wait"
			_pause = 6.0
			_aim(_job.shop, "Los Cuervos are coming. Stay close to the shop.")
		"tail":
			jobs.stage = "find"
			_send_van(_job.nodes, 0.0, 10.5)
			_van.freeze = true
			_aim(_job.van_at, "Get in a car and find the collector's van.")
		"ledger":
			jobs.stage = "choose"
			for option: Array in [[_job.start, "Give Rosa the ledger"], [_job.marco, "Sell the ledger to Marco  $%d" % int(_job.price)]]:
				var mark := Label3D.new()
				mark.position = WorldLayout.v3(option[0]) + Vector3.UP * 1.9
				mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				mark.font_size = 44
				mark.outline_size = 10
				mark.pixel_size = 0.005
				mark.visibility_range_end = 40.0
				mark.text = "%s  [%s]" % [option[1], jobs.interact_hint()]
				_world.add_child(mark)
				_marks.append(mark)
				jobs._spawned.append(mark)
			_aim(_job.marco, "Give the ledger to Rosa, or drive to Marco in the Harbor and sell it.")
	if _job.has("line"):
		jobs.subtitle("Tía Rosa", _job.line)

func _aim(pos: Array, text: String) -> void:
	_text = text
	_jobs._set_target(WorldLayout.v3(pos), text)

func _say(text: String) -> void:
	if text != _text:
		_text = text
		_jobs._set_target(_jobs.target, text)

func _once(key: String, speaker: String) -> void:
	if not _said.has(key) and _job.has(key):
		_said[key] = true
		_jobs.subtitle(speaker, _job[key])

## A van with a driver on a street route; it stops at `stop` metres (0 = drives to the end).
func _send_van(nodes: Array, stop: float, speed: float) -> void:
	var streamer := _world.get_node_or_null("WorldStreamer") as WorldStreamer
	_drive = RoadDriver.new()
	var probe := RoadDriver.new()
	probe.setup(null, streamer, nodes)
	_van = streamer.make_car(String(_job.get("van", "VH_Van_01")), probe.transform_at(6.0))
	_van.add_to_group(&"job_van")
	_world.vehicles_root.add_child(_van)
	CarCrew.seat(_van, {"body": "SK_NPC_Civ_Tank_M", "tints": {}, "key": "van"}, null)
	_jobs._spawned.append(_van)
	SideJobManager.GARAGE_JOB._paint(_van, Color(String(_job.get("paint", "26282c"))))
	_drive.setup(_van, streamer, nodes)
	_drive.travelled = 6.0
	_drive.cruise = speed
	if stop > 0.0:
		_drive.stop_at = stop

func _unload(count: int) -> void:
	for i in count:
		var side := 1.0 if i % 2 == 0 else -1.0
		var man := (load(SideJobManager.GUNMAN) as PackedScene).instantiate() as MissionEnemy
		man.position = _van.global_transform * Vector3(side * 1.9, 0.3, 1.2 - 1.7 * (i / 2))
		CombatDB.cast(man, CombatDB.crew(CombatDB.local_gang(), count)[i], (wave + i) / 2)
		man.active = false
		man.rng_seed = 700 + wave * 10 + i
		man.add_to_group(&"job_targets")
		_world.add_child(man)
		_jobs._spawned.append(man)
		man.activate()
		_crew.append(man)

func alive() -> int:
	var n := 0
	for man in _crew:
		if is_instance_valid(man) and not man.is_dead():
			n += 1
	return n

func tick(focus: Vector3, delta: float) -> void:
	match String(_job.type):
		"defend":
			_defend(focus, delta)
		"tail":
			_tail(focus, delta)

# --- 1: hold the shop ----------------------------------------------------------------------------

func _defend(focus: Vector3, delta: float) -> void:
	var door := WorldLayout.v3(_job.shop)
	if focus.distance_to(door) > 80.0:
		_jobs.fail("You left Rosa alone.")
		return
	match _jobs.stage:
		"wait":
			_pause -= delta
			if _pause <= 0.0:
				wave += 1
				_crew.clear()
				_drive_off()
				_send_van(_job.route, float(_job.stop), 15.0)
				_jobs.stage = "arrive"
				_say("A van is coming down the street.")
		"arrive":
			_drive.tick(delta)
			if (_drive.finished() and absf(_van.forward_speed) < 1.5) or _van.is_wrecked() or _van.driver_out:
				_van.set_controls(0, 1, 0, 1)
				_unload(int(_job.waves[wave - 1]))
				_jobs.stage = "fight"
		"fight":
			var men := alive()
			for man in _crew:
				if is_instance_valid(man) and not man.is_dead() and man.global_position.distance_to(door) < 24.0:
					shop -= float(_job.damage) * delta
			if _sabotage("brick"):
				shop = 100.0
			if shop <= 0.0:
				_jobs.fail("They took the shop apart.")
				return
			if shop < 50.0:
				_once("half", "Tía Rosa")
			if men > 0:
				_say("Hold the shop • Crew %d / %d • %d left • Shop %d%%" % [wave, (_job.waves as Array).size(), men, ceili(shop)])
			elif wave >= (_job.waves as Array).size():
				_jobs.complete()
			else:
				_jobs.stage = "wait"
				_pause = float(_job.get("pause", 7.0))
				_say("Quiet. Reload. More are on the way.")

## The empty van of the crew before must not block the kerb.
func _drive_off() -> void:
	if is_instance_valid(_van) and _van != _world.player.vehicle and not _van.driver_out:
		_van.queue_free()

# --- 2: follow the collector ---------------------------------------------------------------------

func _tail(focus: Vector3, delta: float) -> void:
	if _jobs.stage in ["find", "follow"] and (not is_instance_valid(_van) or _van.is_wrecked()):
		_jobs.fail("The van is wrecked. No drop, no ledger.")
		return
	match _jobs.stage:
		"find":
			var streamer := _world.get_node_or_null("WorldStreamer") as WorldStreamer
			if focus.distance_to(_van.global_position) < 48.0 and streamer.loaded.has(WorldLayout.cell_of(_van.global_position)):
				if _world.player.vehicle == null:
					_say("You need a car for this.")
					return
				_van.freeze = false
				_jobs.stage = "follow"
				_say("Follow the van. Keep your distance.")
				_once("spotted", "Jason")
		"follow":
			_drive.tick(delta)
			_jobs.target = _van.global_position
			var d := focus.distance_to(_van.global_position)
			var state := "Follow the van • %d m" % roundi(d)
			if d < NEAR and not _sabotage("blind"):
				suspicion += delta * lerpf(0.34, 0.10, d / NEAR)
				state = "Too close! • Back off"
			elif not _sabotage("noforget"):
				suspicion = maxf(0.0, suspicion - delta * 0.06)
			if d > FAR:
				_lost += delta
				state = "You are losing him • %d m" % roundi(d)
			else:
				_lost = maxf(0.0, _lost - delta)
			if suspicion > 0.02:
				state += " • Suspicion %d%%" % roundi(minf(suspicion, 1.0) * 100.0)
			_hud(state, delta)
			if suspicion >= 1.0:
				_jobs.fail("He made you.")
			elif _lost > LOSE_AFTER:
				_jobs.fail("You lost the van.")
			elif _drive.finished() and absf(_van.forward_speed) < 1.5:
				_van.set_controls(0, 1, 0, 1)
				_jobs.stage = "drop"
				_jobs._set_target(_van.global_position, "That's the drop. Take the ledger from them.")
				_text = ""
				_once("drop", "Jason")
				_unload(int(_job.guards))
		"drop":
			if focus.distance_to(_van.global_position) > 110.0:
				_jobs.fail("You let them go.")
			elif alive() == 0:
				_bag = (load(DUFFEL) as PackedScene).instantiate() as Node3D
				_bag.position = _van.global_transform * Vector3(0, 0, -3.6)
				_bag.position.y = 0.05
				_world.add_child(_bag)
				_jobs._spawned.append(_bag)
				_jobs.stage = "bag"
				_jobs._set_target(_bag.global_position, "Take the ledger [%s]." % _jobs.interact_hint())

var _hud_t := 0.0
func _hud(text: String, delta: float) -> void:
	_hud_t -= delta
	if _hud_t <= 0.0:
		_hud_t = 0.3
		_text = text
		_jobs.objective.emit(text, _jobs.target)

# --- 3: whose block is it ------------------------------------------------------------------------

func nearby_hint(pos: Vector3) -> Dictionary:
	if _jobs.stage == "bag" and is_instance_valid(_bag) and pos.distance_to(_bag.global_position) < 22.0:
		return {"at": _bag.global_position, "text": "Ledger", "reach": 2.3}
	return {}

func interact(pos: Vector3) -> bool:
	if _jobs.stage == "bag" and pos.distance_to(_bag.global_position) < 2.3:
		_jobs.complete()
		return true
	if _jobs.stage != "choose":
		return false
	for i in 2:
		if pos.distance_to(WorldLayout.v3(_job.start if i == 0 else _job.marco)) > 2.4:
			continue
		if _jobs._wanted.stars > 0:
			_world.show_notice("Lose the police first.")
			return true
		var flag := GIFT if i == 0 else SOLD
		_job.reward = 0 if i == 0 else int(_job.price)
		_job.finish = _job.gift if i == 0 else _job.sold
		_job.speaker = "Tía Rosa" if i == 0 else "Marco"
		_job.result = "Rosa's friends • every Vega shop feeds you for free" if i == 0 else "Ledger sold • +$%d • Vega shops remember" % int(_job.price)
		_world.completed_jobs.append(flag)      # saved together with the job itself
		_jobs.complete()
		if not _world.completed_jobs.has("rosa_03"):
			var kept := _world.completed_jobs
			kept.remove_at(kept.find(flag))
			_world.completed_jobs = kept
		return true
	return false
