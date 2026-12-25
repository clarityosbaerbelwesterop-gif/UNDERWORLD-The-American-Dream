# UNDERWORLD - side jobs in the open world (T-OW-01; designs DRAFT - owner review,
# Docs/Design/SIDE_JOBS_LA.md). Data: the "side_jobs" list in Data/World/LA_EastHollow.json.
# Types:
#   courier - reach the pickup, then the drop-off before the timer runs out
#   bounty  - a Los Cuervos crew (gunman brain) at the target; take all of them down
#   repo    - a specific parked car: get in, bring it to the yard with >= min_health
# Start: walk / drive into the yellow marker. If he was beside it already when it could not start (a mission or a
# job ended there, the cool-down ran out), it waits for the interact press or until he has left and comes back.
# While a job runs, an interact press on the story marker drops the job and starts the mission (T-MIS-11). Fail: timer, player death, wrecked repo car.
# Reward: cash on the WorldRoot (saved), repeatable after a cool-down.
class_name SideJobManager
extends Node

signal job_started(job: Dictionary)
signal job_completed(job: Dictionary, reward: int)
signal job_failed(job: Dictionary, reason: String)
signal objective(text: String, target: Vector3)

const GUNMAN := "res://Scenes/NPC/PT_NPC_Gunman.tscn"
const NEIGHBORHOOD := "res://Data/World/neighborhood_jobs.json"
const BANK_JOB := preload("res://Scripts/world/bank_job.gd")
const OFFER_REACH := 2.2
const STORY_HINT := 12.0       # metres: while a job runs, the prompt of the story marker shows from here
const LEFT_AT := 9.0          # metres from a marker he was beside: from here on he has left it
const DEALER_JOB := preload("res://Scripts/world/dealer_job.gd")
const GARAGE_JOB := preload("res://Scripts/world/garage_job.gd")
const RACE_JOB := preload("res://Scripts/world/race_job.gd")
const ROSA_JOB := preload("res://Scripts/world/rosa_job.gd")
var _race: RACE_JOB
var _rosa: ROSA_JOB
var _garage: GARAGE_JOB
var _dealer: DEALER_JOB
var _bank: BANK_JOB
var _offers: Array = []
var _story: StoryMissions
var _wanted: WantedSystem
var jobs: Array = []
var active: Dictionary = {}
var stage := ""
var time_left := 0.0
var target := Vector3.ZERO
var markers: Dictionary = {}      # id -> Node3D
var cooldown: Dictionary = {}     # id -> seconds
var _waits: Dictionary = {}       # id -> true: starts by itself only after he has left it
var _spawned: Array = []
var _world: WorldRoot
var _run_number := 0
var _settling := false

static func sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_JOBS_SABOTAGE").strip_edges() == "1"

## Negative controls of T-MIS-11 (debug builds): UW_JOBS_SABOTAGE = self_start | blocks_story
static func broken(mode: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_JOBS_SABOTAGE") == mode

func _ready() -> void:
	_world = WorldRoot.of(self)
	jobs = WorldLayout.data().get("side_jobs", []).duplicate(true)
	if _world == null:
		return
	_story = _world.get_node_or_null("Story") as StoryMissions
	_wanted = _world.get_node_or_null("Wanted") as WantedSystem
	add_to_group(&"interaction_handlers")
	await get_tree().process_frame
	cooldown = _world.job_cooldowns
	for j in jobs:
		_make_marker(j)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(NEIGHBORHOOD))
	_offers = data.get(_world.city, [])
	for offer in _offers:
		offer.manual = offer.get("manual", true)      # false: roll into the marker (races)
		jobs.append(offer)
	if _story != null:
		_story.story_mission_completed.connect(_refresh_offers)
	_refresh_offers()

func _available(j: Dictionary) -> bool:
	if j.type == "operation" and OS.is_debug_build() and OS.get_environment("UW_TRADE_SABOTAGE") == "early":
		return true
	if j.has("after") and not _world.story_done.has(j.after):
		return false
	if j.get("once", false) and _world.completed_jobs.has(j.id):
		return false
	for required in j.get("requires", []):
		if not _world.completed_jobs.has(required):
			return false
	return not cooldown.has(j.id) and active.get("id") != j.id

func _refresh_offers(_mission_id := "") -> void:
	for offer in _offers:
		var available := _available(offer)
		if available and not markers.has(offer.id):
			_make_marker(offer)
		elif markers.has(offer.id):
			markers[offer.id].visible = available

func subtitle(speaker: String, text: String) -> void:
	if VoiceOver.instance != null:
		VoiceOver.instance.line(speaker, text, self)
	var hud := _world.get_node_or_null("WorldHUD") as WorldHUD
	if hud != null:
		hud.show_subtitle(speaker, text)

func interact_hint() -> String:
	return "%s / %s" % [UWSettings.label_of(UWSettings.current("interact", false)), UWSettings.label_of(UWSettings.current("interact", true))]

func bonus_seconds() -> int:
	return _bank.bonus_seconds() if _bank != null else 0

func _can_interact() -> bool:
	var p := _world.player
	return p != null and p.vehicle == null and p.input_enabled and not p.is_dead() and (_story == null or not _story.is_active())

func _closest_offer(radius: float) -> Dictionary:
	var best := radius * radius
	var result := {}
	for j in jobs:
		if not j.get("manual", false) and (not _waits.has(j.id) or j.type == "race"):
			continue                                      # starts by itself, or needs him in a car
		var marker := markers.get(j.id) as Node3D
		if marker != null and marker.visible:
			var d := marker.global_position.distance_squared_to(_world.player.global_position)
			if d <= best:
				best = d
				result = j
	return result

## A nearby interaction can be in a different direction from the escape GPS.
func nearby_hint() -> Dictionary:
	var own := _job_hint()
	if own.is_empty() or _world.focus_position().distance_to(own.at) > float(own.reach):
		var story := _story_hint()
		if not story.is_empty():
			return story
	return own

## The story marker while a job runs: never by itself, always with a press.
func _story_hint() -> Dictionary:
	var p := _world.player
	if not is_active() or p == null or p.is_dead() or (p.vehicle == null and not p.input_enabled) or broken("blocks_story") \
			or _story == null or _story.is_active() or not is_instance_valid(_story.marker):
		return {}
	var at := _story.marker.global_position
	if at.distance_to(_world.focus_position()) > STORY_HINT:
		return {}
	var on_foot := p.vehicle == null
	return {"at": at, "text": "%s\n%s" % [_story.next_mission().title, UWSettings.text("story_over_job" if on_foot else "story_get_out")],
		"reach": OFFER_REACH if on_foot else 0.0, "height": 2.55}

func _start_story(from: Vector3) -> bool:
	if _world._save_blocked or _settling:
		return false
	var hint := _story_hint()
	if hint.is_empty() or from.distance_to(hint.at) > float(hint.reach):
		return false
	_end(active, 20.0)                    # his own choice: the job is dropped, not lost
	_story.start(_story.next_mission())
	return true

func _job_hint() -> Dictionary:
	if not _can_interact():
		return {}
	if _bank != null:
		return _bank.bag_hint()
	if _dealer != null:
		return _dealer.nearby_hint(_world.player.global_position)
	if _garage != null:
		return _garage.nearby_hint(_world.player.global_position)
	if _rosa != null:
		return _rosa.nearby_hint(_world.player.global_position)
	if is_active():
		return {}
	var j := _closest_offer(22.0)
	if j.is_empty():
		return {}
	var action := String(j.giver)
	if j.type == "operation" and _world.trade.has(j.id):
		var count := int(_world.trade[j.id])
		action = "Sell stock (%d/3)" % count if count > 0 else "Defend shipment"
	return {"at": markers[j.id].global_position, "text": "%s\n%s" % [j.title, action], "reach": OFFER_REACH, "height": 2.55}

func try_interact(by: Node3D) -> bool:
	if by != _world.player or not _can_interact():
		return false
	if is_active():
		return _use_in_job(by.global_position) or _start_story(by.global_position)
	var offer := _closest_offer(OFFER_REACH)
	if offer.is_empty():
		return false
	if offer.type == "collection" and _available(offer):
		GARAGE_JOB.collect(_world, offer)
		return true
	start(offer)
	return is_active()

func _use_in_job(from: Vector3) -> bool:
	if _garage != null:
		return _garage.interact(from)
	if _dealer != null:
		return _dealer.interact(from)
	if _rosa != null:
		return _rosa.interact(from)
	return _bank != null and _bank.interact(from)

func _make_marker(j: Dictionary) -> void:
	var quiet_offer: bool = j.get("manual", false)          # a find: only a glow at its feet
	var m := WorldMarker.make(Color(1.0, 0.70, 0.18), 1.1, 0.0 if quiet_offer else 1.5,
		"" if quiet_offer else "%s\n%s" % [String(j["title"]), String(j.get("giver", ""))])
	m.name = "JobMarker_" + String(j["id"])
	m.position = WorldLayout.v3(j["start"])
	m.visible = not cooldown.has(j.id)
	_world.add_child(m)
	markers[j["id"]] = m

func is_active() -> bool:
	return not active.is_empty()

## Only an accepted encounter owns the GPS, timer and payout. The offer itself
## never competes with a story objective. StreetEncounters owns the props.
func accept_encounter(event: Dictionary, seconds: float, point: Vector3, text: String) -> bool:
	if sabotage() or _settling or is_active() or cooldown.has(event.id) or not _can_interact():
		return false
	active = event.duplicate()
	active.type = "street"
	active.manual = true
	_run_number = int(_world.job_runs.get(event.id, 0)) + 1
	stage = "errand"
	time_left = seconds
	_set_target(point, text)
	job_started.emit(active)
	return true

func _physics_process(delta: float) -> void:
	if _world == null or _world.player == null:
		return
	var refresh := false
	for id in cooldown.keys():
		cooldown[id] = float(cooldown[id]) - delta
		if cooldown[id] <= 0.0:
			cooldown.erase(id)
			refresh = true
			if markers.has(id):
				(markers[id] as Node3D).visible = true
	if refresh:
		_refresh_offers()
	var focus := _world.focus_position()
	var respawn := _world.get_node_or_null("Respawn") as RespawnSystem
	var down := _world.player.is_dead() or (respawn != null and respawn.busy)
	_watch_markers(focus, down or is_active() or (_story != null and _story.is_active()) or LoadingScreen.covers())
	if down:
		if is_active():
			fail("You died." if _world.player.is_dead() else "Busted.")
		return
	if active.is_empty():
		var story := _world.get_node_or_null("Story") as StoryMissions
		if story != null and story.is_active():
			return
		for j in jobs:
			if j.get("manual", false):
				continue
			var m: Node3D = markers.get(j["id"])
			if m == null or not m.visible or _waits.has(j.id):
				continue
			if _near(focus, m.global_position, _ring()):
				if j.type == "race" and not _on_the_grid():
					continue
				start(j)
				break
		return
	match String(active["type"]):
		"race":
			_race.tick(focus, delta)
		"defend", "tail", "ledger":
			_rosa.tick(focus, delta)
		"garage":
			_garage.tick(focus, delta)
		"recover", "rescue", "consignment", "operation":
			_dealer.tick(focus, delta)
		"bank":
			_bank.tick(focus, delta)
		"courier":
			_tick_courier(focus, delta)
		"bounty":
			_tick_bounty()
		"repo":
			_tick_repo(focus)
		"taxi":
			_tick_taxi(focus, delta)

func _ring() -> float:
	return 4.5 if _world.player.vehicle != null else 2.2

## He is beside a marker while nothing may start there, or in the ring of one that is not on offer yet: what ends or
## comes back under his feet is not his choice, so that job waits. He has left it at LEFT_AT.
func _watch_markers(focus: Vector3, held_up: bool) -> void:
	for j in jobs:
		var m: Node3D = markers.get(j.id)
		if j.get("manual", false) or m == null or broken("self_start"):
			continue
		var d := Vector2(focus.x - m.global_position.x, focus.z - m.global_position.z).length()
		if d > LEFT_AT:
			_waits.erase(j.id)
		elif held_up or (not m.visible and d < _ring()):
			_waits[j.id] = true

## A race starts for a driver who stops on the marker, never for one who only passes.
func _on_the_grid() -> bool:
	var car := _world.player.vehicle as Vehicle
	return car != null and car.state == Vehicle.State.DRIVING and absf(car.forward_speed) < 3.0 and not car.is_wrecked()

func start(j: Dictionary) -> void:
	if sabotage() or is_active() or _settling or j.type == "collection" or not markers.has(j.id) or not _available(j):
		return
	var respawn := _world.get_node_or_null("Respawn") as RespawnSystem
	if (_story != null and _story.is_active()) or (respawn != null and respawn.busy) or _world.player.is_dead():
		return
	if j.get("manual", false) and (_world.player.vehicle != null or not _world.player.input_enabled \
			or _world.player.global_position.distance_to(WorldLayout.v3(j.start)) > OFFER_REACH or _wanted == null):
		return
	_run_number = int(_world.job_runs.get(j.id, 0)) + 1
	active = j.duplicate()
	(markers[j["id"]] as Node3D).visible = false
	match String(j["type"]):
		"race":
			_race = RACE_JOB.new()
			_race.begin(self)
		"defend", "tail", "ledger":
			_rosa = ROSA_JOB.new()
			_rosa.begin(self)
		"garage":
			_garage = GARAGE_JOB.new()
			if not _garage.begin(self):
				_world.show_notice("The bay is blocked. Try again when it's clear.")
				_end(j, 0.0)
				return
		"recover", "rescue", "consignment", "operation":
			_dealer = DEALER_JOB.new()
			_dealer.begin(self)
		"bank":
			_bank = BANK_JOB.new()
			_bank.begin(self, _wanted)
		"courier":
			stage = "pickup"
			time_left = float(j.get("time_limit", 90.0))
			_set_target(WorldLayout.v3(j["pickup"]), "Pick up the parcel.")
		"bounty":
			stage = "fight"
			var t := WorldLayout.v3(j["target"])
			for i in int(j.get("count", 3)):
				var g := (load(GUNMAN) as PackedScene).instantiate() as NPCController
				CombatDB.cast(g, CombatDB.crew("los_cuervos", int(j.get("count", 3)))[i], i / 2)
				g.position = t + Vector3(cos(i * 2.1) * 4.0, 0.3, sin(i * 2.1) * 4.0)
				g.rng_seed = 100 + i
				g.add_to_group(&"job_targets")
				_world.add_child(g)
				_spawned.append(g)
			_set_target(t, "Take down the Los Cuervos lookouts (%d)." % int(j.get("count", 3)))
		"repo":
			stage = "steal"
			var st := _world.get_node_or_null("WorldStreamer") as WorldStreamer
			var car: Vehicle = null
			if st != null:
				car = st.make_car(String(j.get("car", "VH_Muscle_01")), Transform3D(Basis.IDENTITY, WorldLayout.v3(j["car_pos"]) + Vector3(0, 0.2, 0)))
			if car != null:
				car.add_to_group(&"repo_target")
				_world.vehicles_root.add_child(car)
				_spawned.append(car)
				active = j.duplicate()
				active["_car"] = car
			_set_target(WorldLayout.v3(j["car_pos"]), "Find the car and take it.")
		"taxi":
			stage = "get_in"
			fares_done = 0
			_out_of_cab = 0.0
			var st2 := _world.get_node_or_null("WorldStreamer") as WorldStreamer
			var cab: Vehicle = null
			if st2 != null:
				cab = st2.make_car(String(j.get("car", "VH_Taxi_NY_01")), Transform3D(Basis.IDENTITY, WorldLayout.v3(j["car_pos"]) + Vector3(0, 0.2, 0)))
			if cab != null:
				cab.add_to_group(&"taxi_cab")
				_world.vehicles_root.add_child(cab)
				_spawned.append(cab)
				active = j.duplicate()
				active["_car"] = cab
			_set_target(WorldLayout.v3(j["car_pos"]), "Get in your cab.")
	job_started.emit(j)
	_world.show_notice(String(j["title"]).to_upper(), 3.0)
	var barks := _world.get_node_or_null("Barks")
	if barks != null and barks.has_method("say_line") and not j.has("line"):
		barks.say_line("Jason", "job_start")

func _set_target(p: Vector3, text: String) -> void:
	target = p
	objective.emit(text, p)

func _near(focus: Vector3, p: Vector3, r: float) -> bool:
	return Vector2(focus.x - p.x, focus.z - p.z).length() < r

func _tick_courier(focus: Vector3, delta: float) -> void:
	time_left -= delta
	if time_left <= 0.0:
		fail("Out of time.")
		return
	if stage == "pickup" and _near(focus, WorldLayout.v3(active["pickup"]), 4.0):
		stage = "deliver"
		_set_target(WorldLayout.v3(active["dropoff"]), "Deliver the parcel.")
	elif stage == "deliver" and _near(focus, WorldLayout.v3(active["dropoff"]), 5.0):
		complete()

func _tick_bounty() -> void:
	for g in _spawned:
		if is_instance_valid(g) and g is NPCController and not (g as NPCController).is_dead():
			return
	complete()

func _tick_repo(focus: Vector3) -> void:
	var car: Vehicle = active.get("_car")
	if car == null or not is_instance_valid(car) or car.is_wrecked():
		fail("The car is wrecked.")
		return
	if stage == "steal" and _world.player.vehicle == car:
		stage = "deliver"
		_set_target(WorldLayout.v3(active["dropoff"]), "Bring it to the recovery yard.")
	elif stage == "deliver" and _world.player.vehicle == car and _near(focus, WorldLayout.v3(active["dropoff"]), 6.0):
		if car.health < car.data.max_health * float(active.get("min_health", 0.5)):
			fail("Too much damage - Eddie won't take it.")
		else:
			complete()

## --- taxi (T-OW-04, canon: Jason drives a cab in New York) -----------------------------------
var fares_done := 0
var fare: NPCController = null
var fare_dest := Vector3.ZERO
var _out_of_cab := 0.0
var _rng := RandomNumberGenerator.new()

func _sidewalk_point(around: Vector3, dmin: float, dmax: float) -> Vector3:
	var st := _world.get_node_or_null("WorldStreamer") as WorldStreamer
	for attempt in 40:
		var b := Vector2i(_rng.randi_range(0, WorldLayout.BLOCKS - 1), _rng.randi_range(0, WorldLayout.BLOCKS - 1))
		var loop := WorldLayout.sidewalk_loop(b.x, b.y)
		var p := loop[_rng.randi() % loop.size()] + Vector3(0, 0.16, 0)
		var d := p.distance_to(around)
		if d >= dmin and d <= dmax and (st == null or st.loaded.has(WorldLayout.cell_of(p))):
			return p
	return around + Vector3(dmin, 0, 0)

func _tick_taxi(focus: Vector3, delta: float) -> void:
	var cab: Vehicle = active.get("_car")
	if cab == null or not is_instance_valid(cab) or cab.is_wrecked():
		fail("The cab is wrecked.")
		return
	var in_cab := _world.player.vehicle == cab
	if stage != "get_in":
		_out_of_cab = 0.0 if in_cab else _out_of_cab + delta
		if _out_of_cab > 20.0:
			fail("You abandoned the cab.")
			return
	match stage:
		"get_in":
			if in_cab:
				_next_fare(focus)
		"pickup":
			if fare == null or not is_instance_valid(fare) or fare.is_dead():
				_next_fare(focus)
				return
			if in_cab and cab.global_position.distance_to(fare.global_position) < 7.0 and absf(cab.forward_speed) < 2.5:
				fare.queue_free()
				fare = null
				stage = "drive"
				time_left = float(active.get("time_per_fare", 75.0))
				fare_dest = _sidewalk_point(cab.global_position, 220.0, 420.0)
				_set_target(fare_dest, "Drive your fare to %s." % (_world.get_node("WorldHUD") as WorldHUD).area_name(fare_dest) if _world.get_node_or_null("WorldHUD") else "Drive your fare.")
				var barks := _world.get_node_or_null("Barks")
				if barks != null and barks.has_method("say_line"):
					barks.say_line("Fare", "fare_in")
		"drive":
			time_left -= delta
			if time_left <= 0.0:
				fail("The fare got out. Too slow.")
				return
			if in_cab and Vector2(cab.global_position.x - fare_dest.x, cab.global_position.z - fare_dest.z).length() < 8.0 and absf(cab.forward_speed) < 3.0:
				var pay := int(active.get("fare_reward", 150))
				var tip := int(pay * 0.3) if time_left > float(active.get("time_per_fare", 75.0)) * 0.5 else 0
				if fares_done + 1 >= int(active.get("fares", 3)):
					active["reward"] = pay + tip
					complete()
					return
				if _world.settle_activity(active.id, _run_number, pay + tip, 0.0, false) != OK:
					fail("Fare could not be saved.")
					return
				_run_number += 1
				fares_done += 1
				_world.show_notice("FARE +$%d%s" % [pay + tip, ("  (tip $%d)" % tip) if tip > 0 else ""], 3.0)
				_next_fare(cab.global_position)

func _next_fare(around: Vector3) -> void:
	stage = "pickup"
	var p := _sidewalk_point(around, 80.0, 220.0)
	var ped := (load("res://Scenes/NPC/PT_NPC_Civilian.tscn") as PackedScene).instantiate() as NPCController
	ped.position = p + Vector3(0, 0.1, 0)
	ped.add_to_group(&"taxi_fare")
	_world.add_child(ped)
	_spawned.append(ped)
	fare = ped
	_set_target(p, "Pick up the fare waving on the sidewalk.")

func complete() -> void:
	if not is_active() or _settling:
		return
	_settling = true
	var reward := int(active.get("reward", 0))
	var j := active
	var delay := float(j.get("cooldown", 45.0))
	var change := _dealer.change if _dealer != null else {}
	if _world.settle_activity(j.id, _run_number, reward, delay, true, change) != OK:
		_settling = false
		fail("Reward could not be saved. Check available storage.")
		return
	if j.type == "taxi":
		fares_done += 1
	var result := "JOB COMPLETE  +$%d" % reward
	if j.type == "operation":
		result = "Lab secured • Stock: 3/3" if reward == 0 else "+$%d • Stock: %d/3" % [reward, change.stock]
	elif j.id == "dealer_03":
		result = "Gang operations unlocked • +$%d" % reward
	elif j.id == "garage_03":
		result = "Garage unlocked • +$%d" % reward
	_world.show_notice(j.get("result", result), 4.0)
	job_completed.emit(j, reward)
	if j.has("finish"):
		subtitle(j.get("speaker", {"rescue": "Runner", "garage": "Mechanic", "defend": "Tía Rosa", "tail": "Jason"}.get(j.type, "Dealer")), j.finish)
	_end(j, delay)

func cancel_offer() -> void:
	if not _settling and stage == "start_bank":
		_end(active, 0.0)

func fail(reason: String) -> void:
	if not is_active() or _settling:
		return
	_settling = true
	var j := active
	if VoiceOver.instance != null:
		VoiceOver.instance.release(get_instance_id())
	_world.show_notice(("RACE OVER - " if j.type == "race" else "JOB FAILED - ") + reason, 4.0)
	job_failed.emit(j, reason)
	_end(j, 20.0)

func _end(j: Dictionary, cd: float) -> void:
	if j.type == "street":
		var encounters := _world.get_node_or_null("StreetEncounters") as StreetEncounterSystem
		if encounters != null:
			encounters.clear_markers()
	_dealer = null
	_garage = null
	_rosa = null
	if _race != null:
		_race.end()
		_race = null
	if _bank != null:
		_bank.end()
		_bank = null
	if cd > 0.0:
		cooldown[j["id"]] = cd
	active = {}
	_settling = false
	_run_number = 0
	stage = ""
	target = Vector3.ZERO
	objective.emit("", Vector3.ZERO)
	for n in _spawned:
		if not is_instance_valid(n):
			continue
		if (n as Node) != _world.player.vehicle:
			(n as Node).queue_free()
		elif j.type == "garage":
			# A failed loan must not strand the driver or leave a second car at retry.
			(n as Vehicle).exited.connect(_retire_loan.bind(n), CONNECT_ONE_SHOT)
	_spawned.clear()
	_refresh_offers()

func _retire_loan(_driver: Node3D, car: Vehicle) -> void:
	car.queue_free()
