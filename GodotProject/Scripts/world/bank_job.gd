## T-OW-14. Cash in hand is at risk until delivery. The campaign save only
## receives a reward when SideJobManager commits the completed job.
extends RefCounted

const BAG := "res://Assets/Props/SM_Prop_Duffel/SM_Prop_Duffel.glb"
const REACH := 1.9
const EXTRA_SECONDS := 8.0
const PICKUP_SECONDS := 25.0
const ESCAPE_SECONDS := 180.0

var _jobs: SideJobManager
var _wanted: WantedSystem
var _bag: Node3D
var _extra: Node3D
var _evaded := false
var _extra_time := 0.0

func bonus_seconds() -> int:
	if OS.is_debug_build() and OS.get_environment("UW_BANK_SABOTAGE") == "clock":
		return 0
	return ceili(_extra_time)

func bag_hint() -> Dictionary:
	if _jobs.stage == "collect":
		return {"at": _bag.global_position, "text": "Cash bag", "reach": REACH}
	if _extra_time > 0.0:
		return {"at": _extra.global_position, "text": "+$%d  •  +1 star" % _jobs.active.bonus, "reach": REACH}
	return {}

func begin(jobs: SideJobManager, wanted: WantedSystem) -> void:
	_jobs = jobs
	_wanted = wanted
	_wanted.evaded.connect(_on_evaded)
	var j := jobs.active
	_jobs.stage = "start_bank"
	_jobs.time_left = PICKUP_SECONDS
	_jobs._set_target(WorldLayout.v3(j.start), "[%s] Rob the bank for $%d. Walk away to cancel." % [jobs.interact_hint(), j.reward])

func start_transfer() -> void:
	var j := _jobs.active
	_bag = _place_bag(WorldLayout.v3(j.pickup), "CashTransfer")
	_extra = _place_bag(WorldLayout.v3(j.extra), "ExtraCash")
	_extra.visible = false
	_jobs.stage = "collect"
	_jobs.time_left = PICKUP_SECONDS
	_alarm(int(j.stars))
	_jobs._set_target(_bag.global_position, "Alarm! Take the marked cash bag [%s]." % _jobs.interact_hint())

func _place_bag(pos: Vector3, label: String) -> Node3D:
	var bag := (load(BAG) as PackedScene).instantiate() as Node3D
	bag.name = label
	bag.position = pos
	_jobs._world.add_child(bag)
	if not (OS.is_debug_build() and OS.get_environment("UW_BANK_SABOTAGE") == "unmarked"):
		var locator := Label3D.new()
		locator.name = "CashBagLocator"
		locator.text = "CASH"
		locator.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		locator.font_size = 44
		locator.pixel_size = 0.008
		locator.outline_size = 10
		locator.modulate = Color(1.0, 0.84, 0.42)
		locator.position = Vector3.UP * 1.15
		bag.add_child(locator)
	_jobs._spawned.append(bag)
	return bag

func _alarm(level: int) -> void:
	_evaded = false
	if OS.is_debug_build() and OS.get_environment("UW_BANK_SABOTAGE") == "silent":
		return
	_wanted.set_level(maxi(level, _wanted.stars), "bank_alarm")

func _on_evaded() -> void:
	_evaded = _jobs.stage == "escape"

func interact(position: Vector3) -> bool:
	var j := _jobs.active
	if _jobs.stage == "start_bank" and position.distance_to(WorldLayout.v3(j.start)) <= SideJobManager.OFFER_REACH:
		start_transfer()
		return true
	if _jobs.stage == "collect" and position.distance_to(_bag.global_position) <= REACH:
		_bag.queue_free()
		_extra.visible = true
		_jobs.stage = "escape"
		_jobs.time_left = ESCAPE_SECONDS
		_extra_time = EXTRA_SECONDS
		_alarm(int(j.stars))
		_jobs._set_target(WorldLayout.v3(j.dropoff), "Escape with $%d or take the second bag for +$%d and one more star." % [j.reward, j.bonus])
		return true
	if _extra_time > 0.0 and is_instance_valid(_extra) and position.distance_to(_extra.global_position) <= REACH:
		j.reward = int(j.reward) + int(j.bonus)
		_alarm(int(j.stars) + 1)
		_finish_choice()
		return true
	return false

func _finish_choice() -> void:
	_extra_time = 0.0
	if is_instance_valid(_extra):
		_extra.queue_free()
	_jobs._set_target(_jobs.target, "Lose the police and deliver the $%d haul." % _jobs.active.reward)

func tick(focus: Vector3, delta: float) -> void:
	_jobs.time_left -= delta
	if _jobs.time_left <= 0.0:
		if _jobs.stage == "start_bank":
			_jobs.cancel_offer()
		else:
			_jobs.fail("The transfer window closed.")
		return
	var away := focus.distance_to(WorldLayout.v3(_jobs.active.start))
	if _jobs.stage == "start_bank":
		if away > 5.0:
			_jobs.cancel_offer()
		return
	if _jobs.stage == "collect":
		if away > 35.0:
			_jobs.fail("You left the cash behind.")
		return
	if _extra_time > 0.0:
		_extra_time -= delta
		if _extra_time <= 0.0 or away > 18.0:
			_finish_choice()
	if _evaded and _wanted.stars == 0 and focus.distance_to(_jobs.target) < 6.0:
		_jobs.complete()

func end() -> void:
	if is_instance_valid(_wanted) and _wanted.evaded.is_connected(_on_evaded):
		_wanted.evaded.disconnect(_on_evaded)
