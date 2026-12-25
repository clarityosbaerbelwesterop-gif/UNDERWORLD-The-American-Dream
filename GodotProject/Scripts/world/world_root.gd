# UNDERWORLD - open-world root (T-OW-01): the player's cash, the world save slot and access to
# the systems (streamer, traffic, pedestrians, wanted, side jobs, barks) for each other and the HUD.
class_name WorldRoot
extends Node3D

signal cash_changed(cash: int, delta: int, reason: String)
signal notice(text: String, seconds: float)

const SAVE_SLOT := CampaignSlots.LA
const GARAGE_STEPS := ["garage_01", "garage_02", "garage_03"]
@export var save_slot := SAVE_SLOT
var profile := 1
var _save_blocked := false
var _fresh_campaign := false
var _startup_data: Dictionary = {}
## T-OW-04: "LA" or "NY" - selects the WorldLayout city (paths, zones, data).
@export var city := "LA"
var cash := 0
var completed_jobs: PackedStringArray = []
## One paid run count per activity, independent of play time and number of repeats.
var job_runs: Dictionary = {}
var job_cooldowns: Dictionary = {}
## A lab key records ownership even when its last crate has been sold.
var trade: Dictionary = {}
## Story missions finished in the world (T-OW-02) - also written by GameBoot after a level mission.
var story_done: PackedStringArray = []
var player: PlayerController
var vehicles_root: Node3D

static func of(n: Node) -> WorldRoot:
	return n.get_tree().get_first_node_in_group(&"world_root") as WorldRoot if n != null and n.is_inside_tree() else null

func _enter_tree() -> void:
	profile = CampaignSlots.active
	if save_slot in [CampaignSlots.LA, CampaignSlots.NY]:
		save_slot = CampaignSlots.key(profile, save_slot)
	add_to_group(&"world_root")
	WorldLayout.set_city(city)
	# children (streamer, traffic, ...) run _ready before this node: everything they reach for
	# through WorldRoot must exist from _enter_tree on
	player = get_node_or_null("Player") as PlayerController
	# Restore the validated position before child _ready callbacks. In particular, the
	# WorldStreamer builds its first ring and PlayerController attaches its camera there.
	_fresh_campaign = profile == 1 and save_slot == SAVE_SLOT and SaveGame.consume_new_game()
	if _fresh_campaign:
		SaveGame.delete(GameBoot.CAMPAIGN_SLOT)
	_startup_data = SaveGame.read(save_slot) if save_slot != "" and not _fresh_campaign else {}
	if not _fresh_campaign and SaveGame.exists(save_slot) \
		and not CampaignSlots.valid_world(_startup_data, "world_" + city.to_lower()):
		_save_blocked = true
	elif not _startup_data.is_empty() and player != null and _startup_data.has("player") \
		and not (OS.is_debug_build() and OS.get_environment("UW_STREAM_SABOTAGE") == "resume"):
		player.position = SaveGame.vec3_from_json(_startup_data["player"], player.position) + Vector3(0, 0.3, 0)
	if vehicles_root == null:
		vehicles_root = Node3D.new()
		vehicles_root.name = "Vehicles"
		add_child(vehicles_root)
	# T-OW-09: Wasted / Busted - created here so the built world roots need no rebuild for it
	if get_node_or_null("Respawn") == null:
		var rs := RespawnSystem.new()
		rs.name = "Respawn"
		add_child(rs)
	# T-AUD-02: street bed, rain layer, sirens, chase score, UI cues - same pattern, no rebuild
	if get_node_or_null("WorldAudio") == null:
		var wa := WorldAudio.new()
		wa.name = "WorldAudio"
		add_child(wa)
	# T-WPN-07: weapon pickups on the sidewalks (Data/Weapons/pickups.json) - same pattern
	if get_node_or_null("Pickups") == null:
		var ps := PickupSystem.new()
		ps.name = "Pickups"
		add_child(ps)
	# T-OW-16: optional roadside encounters live in the ordinary streamed campaign world.
	if get_node_or_null("StreetEncounters") == null:
		var encounters := StreetEncounterSystem.new()
		encounters.name = "StreetEncounters"
		add_child(encounters)

func _ready() -> void:
	var car := get_node_or_null("PlayerCar")
	if car != null:
		car.add_to_group(&"player_owned")
	# Brooklyn is a separate slot; new campaign startup must not reset it.
	if _save_blocked:
		show_notice.call_deferred("Save unreadable. Saving disabled to protect your progress.", 6.0)
		return
	var d := _startup_data
	if not d.is_empty():
		cash = int(d.get("cash", 0))
		completed_jobs = PackedStringArray(d.get("jobs", []))
		story_done = PackedStringArray(d.get("story", []))
		job_runs = d.get("job_runs", {})
		job_cooldowns = d.get("job_cooldowns", {})
		trade = d.get("trade", {})
		# T-WPN-06: owned weapons and their rounds
		var wc := player.get_node_or_null("WeaponController") if player != null else null
		if wc != null and wc.has_method("from_save") and d.get("weapons") is Dictionary:
			wc.from_save(d["weapons"])

func add_cash(amount: int, reason: String) -> void:
	cash = maxi(0, cash + amount)
	cash_changed.emit(cash, amount, reason)
	save()

## Commit the whole result before notifying the HUD or making another job available.
## A fare can pay independently; only the last one completes a taxi shift.
func settle_activity(id: String, run: int, amount: int, delay: float, finished := true, trade_change := {}) -> Error:
	var previous := int(job_runs.get(id, 0))
	var duplicate := OS.is_debug_build() and OS.get_environment("UW_ACTIVITY_SABOTAGE") == "duplicate"
	if run <= previous and not duplicate:
		return ERR_ALREADY_EXISTS
	if run > previous + 1 or amount < 0 or amount > 2147483647 - cash:
		return ERR_INVALID_PARAMETER
	if id in CampaignSlots.DEALER_STEPS and (not finished or id in completed_jobs):
		return ERR_INVALID_DATA
	if id in GARAGE_STEPS:
		if not finished or city != "NY" or not story_done.has("M06_NewYork") or id in completed_jobs:
			return ERR_INVALID_DATA
		for i in GARAGE_STEPS.find(id):
			if not completed_jobs.has(GARAGE_STEPS[i]):
				return ERR_INVALID_DATA
	if id in CampaignSlots.LABS:
		if not finished or trade_change.size() != 1 or not CampaignSlots.valid_stock(trade_change.get("stock")):
			return ERR_INVALID_DATA
		var before := int(trade.get(id, 0))
		if before == 0:
			if trade_change.stock != CampaignSlots.LAB_CAPACITY or amount != 0:
				return ERR_INVALID_DATA
		elif trade_change.stock != before - 1 or amount <= 0:
			return ERR_INVALID_DATA
	elif id == "dealer_03":
		if trade_change.size() != 1 or trade_change.get("buyer") not in ["local", "port"]:
			return ERR_INVALID_DATA
	elif not trade_change.is_empty():
		return ERR_INVALID_DATA
	var next := _world_data()
	next.cash = cash + amount
	next.job_runs[id] = run
	if finished:
		if id not in next.jobs:
			next.jobs.append(id)
		next.job_cooldowns[id] = delay
		if id == "dealer_03":
			next.trade.buyer = trade_change.buyer
		elif id in CampaignSlots.LABS:
			if not (OS.is_debug_build() and OS.get_environment("UW_TRADE_SABOTAGE") == "stock" and amount > 0):
				next.trade[id] = int(trade_change.stock)
	if not CampaignSlots.valid_activity_state(next):
		return ERR_INVALID_DATA
	if save_slot != "":
		var result := _write_world(next)
		if result != OK:
			return result
	job_runs[id] = run
	if finished:
		completed_jobs = PackedStringArray(next.jobs)
		job_cooldowns[id] = delay
		trade = next.trade
	cash += amount
	cash_changed.emit(cash, amount, id)
	return OK

func focus_position() -> Vector3:
	if player == null:
		return Vector3.ZERO
	return player.vehicle.global_position if player.vehicle != null else player.global_position

func show_notice(text: String, seconds := 3.0) -> void:
	notice.emit(text, seconds)

func save() -> Error:
	return _write_world(_world_data())

func _world_data() -> Dictionary:
	var data := {"kind": "world_" + city.to_lower(), "cash": cash, "jobs": Array(completed_jobs), "story": Array(story_done),
		"player": SaveGame.vec3_to_json(focus_position()), "weapons": _weapons_save(),
		"job_runs": job_runs.duplicate(), "job_cooldowns": job_cooldowns.duplicate(), "trade": trade.duplicate()}
	var story := get_node_or_null("Story")
	var omit := OS.is_debug_build() and OS.get_environment("UW_ACTIVITY_SABOTAGE") == "checkpoint"
	if not omit and story != null and story.has_method("checkpoint_for_save"):
		var checkpoint: Variant = story.call("checkpoint_for_save")
		if checkpoint is Dictionary and not checkpoint.is_empty():
			data.story_checkpoint = checkpoint.duplicate(true)
	return data

func _write_world(data: Dictionary) -> Error:
	if save_slot == "" or player == null:
		return ERR_UNAVAILABLE
	if _save_blocked:
		return ERR_FILE_CORRUPT
	var result := SaveGame.write(save_slot, data)
	if result != OK:
		show_notice("Save failed. Check available storage.", 5.0)
	return result

func _weapons_save() -> Dictionary:
	var wc := player.get_node_or_null("WeaponController") if player != null else null
	return wc.to_save() if wc != null and wc.has_method("to_save") else {}

func system(name: String) -> Node:
	return get_node_or_null(name)
