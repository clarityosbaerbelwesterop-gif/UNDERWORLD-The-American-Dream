# UNDERWORLD - open-world root (T-OW-01): the player's cash, the world save slot and access to
# the systems (streamer, traffic, pedestrians, wanted, side jobs, barks) for each other and the HUD.
class_name WorldRoot
extends Node3D

signal cash_changed(cash: int, delta: int, reason: String)
signal notice(text: String, seconds: float)

const SAVE_SLOT := CampaignSlots.LA
@export var save_slot := SAVE_SLOT
var profile := 1
var _save_blocked := false
## T-OW-04: "LA" or "NY" - selects the WorldLayout city (paths, zones, data).
@export var city := "LA"
var cash := 0
var completed_jobs: PackedStringArray = []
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

func _ready() -> void:
	var car := get_node_or_null("PlayerCar")
	if car != null:
		car.add_to_group(&"player_owned")
	# Brooklyn is a separate slot; new campaign startup must not reset it.
	var fresh_campaign := profile == 1 and save_slot == SAVE_SLOT and SaveGame.consume_new_game()
	if fresh_campaign:
		SaveGame.delete(GameBoot.CAMPAIGN_SLOT)
	var d := SaveGame.read(save_slot) if save_slot != "" and not fresh_campaign else {}
	if not fresh_campaign and SaveGame.exists(save_slot) and not CampaignSlots.valid_world(d, "world_" + city.to_lower()):
		_save_blocked = true
		show_notice.call_deferred("Save unreadable. Saving disabled to protect your progress.", 6.0)
		return
	if not d.is_empty():
		cash = int(d.get("cash", 0))
		completed_jobs = PackedStringArray(d.get("jobs", []))
		story_done = PackedStringArray(d.get("story", []))
		# T-WPN-06: owned weapons and their rounds
		var wc := player.get_node_or_null("WeaponController") if player != null else null
		if wc != null and wc.has_method("from_save") and d.get("weapons") is Dictionary:
			wc.from_save(d["weapons"])
		if player != null and d.has("player"):
			player.global_position = SaveGame.vec3_from_json(d["player"], player.global_position) + Vector3(0, 0.3, 0)

func add_cash(amount: int, reason: String) -> void:
	cash = maxi(0, cash + amount)
	cash_changed.emit(cash, amount, reason)
	save()

func focus_position() -> Vector3:
	if player == null:
		return Vector3.ZERO
	return player.vehicle.global_position if player.vehicle != null else player.global_position

func show_notice(text: String, seconds := 3.0) -> void:
	notice.emit(text, seconds)

func save() -> Error:
	if save_slot == "" or player == null:
		return ERR_UNAVAILABLE
	if _save_blocked:
		return ERR_FILE_CORRUPT
	var result := SaveGame.write(save_slot, {"kind": "world_" + city.to_lower(), "cash": cash, "jobs": Array(completed_jobs), "story": Array(story_done),
		"player": SaveGame.vec3_to_json(focus_position()), "weapons": _weapons_save()})
	if result != OK:
		show_notice("Save failed. Check available storage.", 5.0)
	return result

func _weapons_save() -> Dictionary:
	var wc := player.get_node_or_null("WeaponController") if player != null else null
	return wc.to_save() if wc != null and wc.has_method("to_save") else {}

func system(name: String) -> Node:
	return get_node_or_null(name)
