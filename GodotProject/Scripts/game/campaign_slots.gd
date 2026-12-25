# T-SAVE-03. Keep the original v1 files in place. A profile owns both cities and
# its Dead Drop checkpoint. The standalone mission always owns 'autosave'.
class_name CampaignSlots
extends RefCounted

const COUNT := 3
const LA := "world_la"
const NY := "world_ny"
const M01 := "campaign_m01"
const LA_SCENE := "res://Scenes/World/LA_World.tscn"
const NY_SCENE := "res://Scenes/World/NY_World.tscn"
const M01_SCENE := "res://Scenes/Game_M01.tscn"
const DEALER_STEPS := ["dealer_01", "dealer_02", "dealer_03"]
const LABS := ["lab_west", "lab_east"]
const LAB_CAPACITY := 3

static var active := 1
## Set for an empty slot: the story begins where Jason lands, not at the flat he has not seen yet.
static var first_day := false

static func key(profile: int, slot: String) -> String:
	if profile < 1 or profile > COUNT or slot not in [LA, NY, M01]:
		return ""
	if profile == 1 or (OS.is_debug_build() and OS.get_environment("UW_SLOTS_SABOTAGE") == "alias"):
		return slot
	return "campaign%d_%s" % [profile, slot]

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

static func valid_inventory(data: Variant) -> bool:
	if not data is Dictionary or not data.get("owned", {}) is Dictionary or not data.get("current", "") is String:
		return false
	var owned: Dictionary = data.get("owned", {})
	for id in owned:
		var rounds: Variant = owned[id]
		if not rounds is Dictionary:
			return false
		for field in ["ammo", "reserve"]:
			if not _number(rounds.get(field)) or rounds[field] < 0 or rounds[field] > 2147483647:
				return false
	return true

## JSON decodes even whole numbers as floats. Reject fractional run counts,
## non-finite timers and malformed saves before the profile can be overwritten.
static func valid_stock(value: Variant) -> bool:
	return _number(value) and value >= 0 and value <= LAB_CAPACITY and value == floor(value)

static func valid_activity_state(data: Dictionary) -> bool:
	var trade: Variant = data.get("trade", {})
	var jobs: Variant = data.get("jobs", [])
	var story: Variant = data.get("story", [])
	if not trade is Dictionary or not jobs is Array or not story is Array:
		return false
	var unlocked: bool = "M08_Production" in story
	for step in DEALER_STEPS:
		if step in jobs and not unlocked:
			return false
		unlocked = step in jobs
	if unlocked != trade.has("buyer") or (unlocked and trade.buyer not in ["local", "port"]):
		return false
	for key in trade:
		if key != "buyer" and key not in LABS:
			return false
	for lab in LABS:
		if trade.has(lab) != (lab in jobs) or (lab in jobs and (not unlocked or not valid_stock(trade[lab]))):
			return false
	for field in ["job_runs", "job_cooldowns"]:
		var entries: Variant = data.get(field, {})
		if not entries is Dictionary or entries.size() > 256:
			return false
		for id in entries:
			var value: Variant = entries[id]
			if not id is String or id.is_empty() or id.length() > 96 or not _number(value):
				return false
			if value < 0 or value > 2147483647 or (field == "job_runs" and value != floor(value)):
				return false
	return true

static func valid_world(data: Dictionary, kind: String) -> bool:
	if data.get("kind") != kind or not _number(data.get("cash", 0)):
		return false
	for field in ["story", "jobs"]:
		if not data.get(field, []) is Array:
			return false
		for item in data.get(field, []):
			if not item is String:
				return false
	if data.has("player"):
		var pos: Variant = data["player"]
		if not pos is Array or pos.size() != 3 or not pos.all(_number):
			return false
	return valid_inventory(data.get("weapons", {})) and valid_activity_state(data)

## No writes while browsing. In particular an unreadable file still occupies a slot.
static func inspect(profile: int) -> Dictionary:
	if profile < 1 or profile > COUNT:
		return {"state": "invalid"}
	var la := key(profile, LA)
	var ny := key(profile, NY)
	var cp := key(profile, M01)
	var has_la := SaveGame.exists(la)
	var has_ny := SaveGame.exists(ny)
	if not has_la and not has_ny:
		return {"state": "invalid" if SaveGame.exists(cp) else "empty"}
	var data := SaveGame.read(la) if has_la else {}
	if has_la and not valid_world(data, LA):
		return {"state": "invalid"}
	var brooklyn: bool = not has_la or data.get("story", []).has("M05_Wings")
	if brooklyn and has_ny:
		data = SaveGame.read(ny)
		if not valid_world(data, NY):
			return {"state": "invalid"}
	var flags: Array = data.get("story", [])
	var checkpoint := false
	if not brooklyn and flags.has("M02_TheRoute") and not flags.has("M01_DeadDrop") and SaveGame.exists(cp):
		var saved := SaveGame.read(cp)
		if saved.get("mission_id") != "M01_DeadDrop" or not saved.get("player") is Dictionary:
			return {"state": "invalid"}
		checkpoint = true
	return {"state": "ready", "city": NY if brooklyn else LA, "cash": int(data.get("cash", 0)),
		"checkpoint": checkpoint, "story": flags, "mission": _running(data, "NY" if brooklyn else "LA")}

## T-MIS-10: title of the story mission this save stops in the middle of ("" = none).
static func _running(data: Dictionary, city: String) -> String:
	var saved: Variant = data.get("story_checkpoint")
	if saved is Dictionary:
		for m: Dictionary in StoryMissions.load_chain(city):
			if m.id == saved.get("mission_id") and not data.get("story", []).has(m.id):
				return String(m.title)
	return ""

## The LA save may have reached disk just before interruption of the chapter change.
## Never transfer LA coordinates, or replace a pre-existing Brooklyn save.
static func arrive_in_ny(profile: int, cash: int, story: Array) -> Error:
	var ny := key(profile, NY)
	if ny.is_empty() or not story.has("M05_Wings"):
		return ERR_INVALID_PARAMETER
	if SaveGame.exists(ny):
		return OK if valid_world(SaveGame.read(ny), NY) else ERR_FILE_CORRUPT
	var arrival := {"kind": NY, "cash": cash, "story": story}
	var la := key(profile, LA)
	if SaveGame.exists(la):
		var source := SaveGame.read(la)
		if not valid_world(source, LA):
			return ERR_FILE_CORRUPT
		for field in ["jobs", "job_runs", "job_cooldowns", "trade"]:
			if source.has(field):
				arrival[field] = source[field]
	return SaveGame.write(ny, arrival)

static func launch(tree: SceneTree, profile: int) -> Error:
	var info := inspect(profile)
	if info.state == "invalid":
		return ERR_FILE_CORRUPT
	var destination := LA_SCENE
	if info.get("city") == NY:
		if not SaveGame.exists(key(profile, NY)):
			var err := arrive_in_ny(profile, info.cash, info.story)
			if err != OK:
				return err
		if not (OS.is_debug_build() and OS.get_environment("UW_SLOTS_SABOTAGE") == "city"):
			destination = NY_SCENE
	elif info.get("checkpoint", false):
		destination = M01_SCENE
		GameBoot.return_scene = LA_SCENE
		GameBoot.return_flag = "M01_DeadDrop"
	var previous := active
	active = profile
	first_day = info.state == "empty" and destination == LA_SCENE
	var result := LoadingScreen.travel(tree, destination)
	if result != OK:
		active = previous
		first_day = false
		GameBoot.return_scene = ""
		GameBoot.return_flag = ""
	return result
