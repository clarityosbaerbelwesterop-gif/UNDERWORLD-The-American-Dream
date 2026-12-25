# UNDERWORLD - story missions in the open world. Data: Data/Missions/CH*_World_*.json
# (DRAFT - owner review). The next unfinished mission shows a red marker; walking
# or driving into it builds the mission set at its place in the world (areas, cast, cars, the
# stash crate, enemies) and runs the SAME MissionManager as M01 on generated MissionData.
# Extras per objective (JSON): "wanted" (set the wanted level when it starts),
# "require_wanted_clear" (completes when the stars are gone), "consume_package" (the buyer keeps
# the crate). A "level" mission (M01 Dead Drop) switches to its own scene and comes back here.
class_name StoryMissions
extends Node

signal story_mission_started(id: String)
signal story_mission_completed(id: String)
signal game_finished

const DATA := "res://Data/Missions/CH1_World_LA.json"
const DATA_BY_CITY := {"LA": "res://Data/Missions/CH1_World_LA.json", "NY": "res://Data/Missions/CH2_World_NY.json"}
const NYManager := preload("res://Scripts/mission/ny_story_manager.gd")
const NYCheckpoint := preload("res://Scripts/mission/ny_story_checkpoint.gd")
const BankLobby := preload("res://Scripts/mission/ny_bank_lobby.gd")
const BankCrew := preload("res://Scripts/mission/ny_bank_crew.gd")
const DepotGuard := preload("res://Scripts/mission/ny_depot_guard.gd")
const Credits := preload("res://Scripts/mission/ny_credits.gd")
const NY_STATIONS := ["M08_Production", "M09_BankJob", "M10_TheFarm", "M11_Revenge", "M12_Taken",
	"M13_GoldDepot", "M14_Revelation", "M15_Finale", "M16_Epilogue"]
## The base list owns progression and legacy save IDs. Each optional file may replace
## whole stations in its own range, never append, reorder or remove a station.
const NY_PACKS := {
	"res://Data/Missions/CH2_Missions_M11_M13.json": ["M11_Revenge", "M12_Taken", "M13_GoldDepot"],
	"res://Data/Missions/CH2_Missions_M14_M16.json": ["M14_Revelation", "M15_Finale", "M16_Epilogue"],
}
const CIV := "res://Scenes/NPC/PT_NPC_Civilian.tscn"
const GUNMAN := "res://Scenes/NPC/PT_NPC_Gunman.tscn"
const ALLY := "res://Scenes/NPC/Ally_Marco.tscn"
const CRATE := "res://Assets/Props/SM_Prop_PackageCrate/SM_Prop_PackageCrate.glb"

var missions: Array = []
var marker: Node3D
var current: Dictionary = {}
var manager: MissionManager
var set_root: Node3D
var _world: WorldRoot
var _done_handled := false
var _md_next_scene := ""
var _checkpoint := {}
var credits: Credits
## Tests switch this off: a chapter end would otherwise change the scene under them.
var auto_chapter_switch := true

static func sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_STORY_SABOTAGE").strip_edges() == "1"

static func _read_missions(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary \
			or not json.data.get("missions") is Array:
		push_warning("StoryMissions: invalid mission file: " + path)
		return []
	return json.data.missions

static func _position_valid(pos: Variant) -> bool:
	return pos is Array and pos.size() == 3 and pos.all(func(n): return (n is float or n is int) and is_finite(n))

static func _add_target(e: Variant, targets: Dictionary, groups: Dictionary) -> bool:
	if not e is Dictionary or not e.get("name") is String or e.name.is_empty() or targets.has(e.name) \
			or e.name.validate_node_name() != e.name or not _position_valid(e.get("pos")):
		return false
	match e.get("type"):
		"area":
			if not _positive(e.get("radius", 4)):
				return false
		"npc":
			if not e.get("body") is String or e.body.is_empty():
				return false
			if e.get("hostile", false) and e.get("group") is String:
				groups[e.group] = true
		"action", "prop":
			if not e.get("kit") is String or e.kit.is_empty():
				return false
		"car", "package", "bank_lobby":
			pass
		_:
			return false
	targets[e.name] = e.type
	return true

static func _positive(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value > 0

static func _station_valid(entry: Dictionary) -> bool:
	if not entry.get("title") is String or entry.title.is_empty() or not _position_valid(entry.get("start")):
		return false
	if not entry.get("set") is Array or not entry.get("objectives") is Array or entry.objectives.is_empty():
		return false
	if not entry.get("score", "") is String:
		return false
	if entry.get("game_end", false) != (entry.get("id") == "M16_Epilogue") or entry.has("next_scene"):
		return false
	var targets := {}
	var groups := {}
	for e in entry.set:
		if not _add_target(e, targets, groups):
			return false
	for o in entry.objectives:
		if not o is Dictionary or o.get("kind") not in ObjectiveData.Kind or not o.get("spawn", []) is Array \
				or not o.get("subtitles", []) is Array or not o.get("target", "") is String:
			return false
		for e in o.get("spawn", []):
			if not e is Dictionary or e.get("type") != "npc" or not _add_target(e, targets, groups):
				return false
		for line in o.get("subtitles", []):
			if not line is Array or line.size() != 3 or not _positive(line[0]) or not line[1] is String or not line[2] is String:
				return false
		if o.has("cam_on") and targets.get(o.cam_on) != "npc":
			return false
		if o.has("teleport") and not _position_valid(o.teleport):
			return false
		var target: String = o.get("target", "")
		match o.kind:
			"INTERACT":
				if not target.ends_with("/Interact") or targets.get(target.trim_suffix("/Interact")) not in ["action", "package"]:
					return false
			"REACH", "ENTER_AREA", "DELIVER":
				if targets.get(target) not in ["area", "car"]:
					return false
			"SURVIVE":
				if not groups.has(o.get("group")) or (target != "" and not targets.has(target)):
					return false
			"NONE":
				if not _positive(o.get("auto")) and not o.get("require_wanted_clear", false):
					return false
		if o.has("credits") and (not entry.get("game_end", false) or not o.credits is Array or o.credits.is_empty() \
				or not o.credits.all(func(c): return c is Array and c.size() == 2 and c[0] is String and c[1] is String)):
			return false
	return true

static func load_chain(city: String, packs: Dictionary = NY_PACKS) -> Array:
	var chain := _read_missions(DATA_BY_CITY.get(city, DATA))
	if city != "NY" or (OS.is_debug_build() and OS.get_environment("UW_CH2_SABOTAGE") == "packs"):
		return chain
	for path in packs:
		var replacements := {}
		for entry in _read_missions(path):
			if not entry is Dictionary or entry.get("id") not in packs[path]:
				continue
			# Ambiguous or incomplete replacements keep this station's base definition.
			if replacements.has(entry.id) or not _station_valid(entry):
				replacements[entry.id] = null
			else:
				replacements[entry.id] = entry
		for i in chain.size():
			var replacement: Variant = replacements.get(chain[i].id)
			if replacement != null:
				chain[i] = replacement
	return chain

func _ready() -> void:
	_world = WorldRoot.of(self)
	missions = load_chain(WorldLayout.city)
	if _world == null:
		return
	await get_tree().process_frame
	var station := next_mission()
	if _world.save_slot != "" and _resumes(station) and not _world._save_blocked:
		var saved: Variant = SaveGame.read(_world.save_slot).get("story_checkpoint")
		if NYCheckpoint.valid(saved, station) and not NYManager.broken("resume"):
			await start(station, saved)
			return
	_refresh_marker()

## T-MIS-10: a running mission is saved in Los Angeles and in New York. Dead Drop plays in its own level and
## keeps its own checkpoint (GameBoot).
static func _resumes(station: Dictionary) -> bool:
	if station.is_empty() or station.get("type", "") == "level":
		return false
	return station.id in NY_STATIONS or not broken("no_la_save")

## Negative controls of T-MIS-10 (debug builds): UW_CHECKPOINT_SABOTAGE = first_step | no_la_save | hot_input |
## runaway | double_pay
static func broken(mode: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_CHECKPOINT_SABOTAGE") == mode

func done_ids() -> PackedStringArray:
	return _world.story_done if _world != null else PackedStringArray()

func next_mission() -> Dictionary:
	for m in missions:
		if not done_ids().has(String(m["id"])):
			return m
	return {}

func is_active() -> bool:
	return not current.is_empty()

## T-MIS-07: between missions he is told once what comes next and where to look for it.
const NEXT_AFTER := 7.0                # seconds, the result of the last mission is read first
var _next_in := -1.0

func _tell_next(delta: float) -> void:
	if _next_in < 0.0:
		return
	_next_in -= delta
	var hud := _world.get_node_or_null("WorldHUD") as WorldHUD
	if _next_in < 0.0 and hud != null and (hud.letterbox_on() or hud.fade_alpha() > 0.05 or not _world.player.input_enabled):
		_next_in = 0.5                     # not into a scene or a black screen
	elif _next_in < 0.0 and not (OS.is_debug_build() and OS.get_environment("UW_FIRSTDAY_SABOTAGE") == "mute"):
		_world.show_notice(UWSettings.text("story_next") % [String(next_mission().title), UWSettings.label_of(UWSettings.current("city_map", false))], 6.0)

func _refresh_marker() -> void:
	if marker != null and is_instance_valid(marker):
		marker.queue_free()
	marker = null
	var m := next_mission()
	if m.is_empty() or not current.is_empty():
		return
	marker = WorldMarker.make(Color(1.0, 0.24, 0.16), 1.3, 1.9, String(m["title"]))
	marker.name = "StoryMarker_" + String(m["id"])
	marker.position = WorldLayout.v3(m["start"])
	_world.add_child(marker)
	_next_in = NEXT_AFTER

## T-MIS-09: the ring of light of the story, on the vehicle or the goal of the thing he has to bring. A ring on a
## vehicle follows it; the one at the goal is there only while he is on the way with the load.
const RING_CAR := 2.9
var _ring: WorldMarker
var _ring_at: Node3D

func _guide_ring() -> void:
	var obj := manager.current_objective()
	var pkg := manager.package
	var to: Node3D = null
	if obj != null and obj.requires_package and manager.state == MissionManager.State.RUNNING and is_instance_valid(pkg) and pkg.is_held() \
			and not MissionGuide.muted():
		to = manager.guide_target()
	if to == null or to != _ring_at or not is_instance_valid(_ring):
		if is_instance_valid(_ring):
			_ring.queue_free()
		_ring = null
		_ring_at = to
		if to != null:
			_ring = WorldMarker.make(Color(1.0, 0.24, 0.16), RING_CAR if to is Vehicle else 3.0, 0.9 if to is Vehicle else 1.9)
			_ring.name = "GuideRing"
			set_root.add_child(_ring)
	if _ring != null:
		_ring.global_position = to.global_position

func _physics_process(_delta: float) -> void:
	if LoadingScreen.covers():
		return                                       # nobody talks behind the curtain
	if _world == null or _world.player == null:
		return
	if current.is_empty():
		if marker == null or not is_instance_valid(marker):
			return
		var respawn := _world.get_node_or_null("Respawn") as RespawnSystem
		if _world.player.is_dead() or (respawn != null and respawn.busy):
			return
		var jobs := _world.get_node_or_null("SideJobs") as SideJobManager
		if jobs != null and jobs.is_active():
			return
		var f := _world.focus_position()
		var r := 4.5 if _world.player.vehicle != null else 2.4
		if Vector2(f.x - marker.global_position.x, f.z - marker.global_position.z).length() < r:
			start(next_mission())
		else:
			_tell_next(_delta)
		return
	if manager == null:
		return
	_guide_ring()
	if credits != null and Input.is_action_just_pressed("interact"):
		(manager as NYManager).finish_credits()
		return
	if _world.player.vehicle is Vehicle:
		_last_car = _world.player.vehicle
	_watch_partners()
	if manager.state != MissionManager.State.RUNNING:
		return
	_keep_the_mark()
	var obj := manager.current_objective()
	if obj != null and manager.state == MissionManager.State.RUNNING and float(obj.get_meta(&"uw_started", 0.0)) > 0.0:
		var v := _world.player.vehicle
		if obj.has_meta(&"uw_near") and v == null and not manager.current_index in _filmed:      # filmed when he gets there on foot
			var there := set_root.get_node_or_null(String(obj.get_meta(&"uw_near")[0])) as Node3D
			if there != null and there.global_position.distance_to(_world.player.global_position) < float(obj.get_meta(&"uw_near")[1]):
				_open_shots(obj)
		if obj.has_meta(&"uw_require_in") and v != null and String(v.name) == String(obj.get_meta(&"uw_require_in")):
			manager.debug_complete_current()
			return
		if obj.has_meta(&"uw_require_alt") and v is Aircraft and (v as Aircraft).altitude() > float(obj.get_meta(&"uw_require_alt")):
			manager.debug_complete_current()
			return
		if obj.has_meta(&"uw_require_beyond_x") and _world.focus_position().x > float(obj.get_meta(&"uw_require_beyond_x")):
			manager.debug_complete_current()
			return
	if obj != null and obj.has_meta(&"uw_wanted_clear") and manager.state == MissionManager.State.RUNNING:
		var wanted := _world.get_node_or_null("Wanted") as WantedSystem
		if wanted != null and wanted.stars == 0 and float(obj.get_meta(&"uw_started", 0.0)) > 0.0:
			manager.debug_complete_current()

static func city_name() -> String:
	return "NEW YORK" if WorldLayout.city == "NY" else "LOS ANGELES"

static func _control_hint(action: String) -> String:
	var key := UWSettings.label_of(UWSettings.current(action, false))
	var pad := UWSettings.label_of(UWSettings.current(action, true))
	return "%s / %s" % [key, pad]

static func production_split(m: Dictionary) -> Dictionary:
	var gross := int(m.production.gross)
	var kings := int(gross * int(m.production.kings_percent) / 100.0)
	if NYManager.broken("share"):
		kings = 0
	return {"gross": gross, "kings": kings, "share": gross - kings}

func start(m: Dictionary, saved := {}) -> bool:
	if m.is_empty() or not current.is_empty() or sabotage():
		return false
	if m.get("id") in NY_STATIONS and (m.id != next_mission().get("id") or _world._save_blocked):
		return false
	if String(m.get("type", "")) == "level":
		if _world.save_slot != "" and _world.save() != OK:
			return false
		GameBoot.return_scene = "res://Scenes/World/LA_World.tscn"
		GameBoot.return_flag = String(m["id"])
		LoadingScreen.travel.call_deferred(get_tree(), String(m["scene"]))
		current = m
		return true
	current = m
	_filmed.clear()
	_guns.clear()
	if marker != null:
		marker.queue_free()
		marker = null
	var traffic := _world.get_node_or_null("Traffic") as TrafficSystem
	if traffic != null:
		traffic.suspended = bool(m.get("no_traffic", false))
	set_root = Node3D.new()
	set_root.name = "MissionSet_" + String(m["id"])
	_world.add_child(set_root)
	for e in m.get("set", []):
		_build(e)
	for e in film_beats().get(m["id"], {}).get("set", []):       # T-MIS-08: cars that only dress the scene
		_build(e)
	var md := MissionData.new()
	md.id = String(m["id"])
	md.title = String(m["title"])
	md.logline = String(m.get("logline", ""))
	md.reward_cash = int(m.get("reward", 0))
	var split := production_split(m) if m.has("production") else {}
	if not split.is_empty():
		md.reward_cash = split.share
	md.fail_restart_seconds = 3.0
	var objs: Array[ObjectiveData] = []
	var beats: Dictionary = film_beats().get(md.id, {})
	for o in m.get("objectives", []):
		var od := ObjectiveData.new()
		od.kind = ObjectiveData.Kind.get(String(o.get("kind", "NONE")), ObjectiveData.Kind.NONE)
		od.text = String(o.get("text", ""))
		if od.text.contains("{"):
			od.text = od.text.format({
				"interact": _control_hint("interact"),
				"board": _control_hint("enter_vehicle"),
				"throttle": _control_hint("sprint"),
				"pull_up": _control_hint("move_back"),
			})
			for key in split:
				od.text = od.text.replace("{" + key + "}", "$%d" % split[key])
		od.target_path = NodePath(String(o.get("target", "")))
		od.checkpoint = NYCheckpoint.resumable(m, objs.size())
		od.auto_seconds = float(o.get("auto", 0.0))
		od.requires_package = bool(o.get("package", false))
		if o.has("group"):
			od.target_group = StringName(String(o["group"]))
		var subs: Array[Dictionary] = []
		for line in o.get("subtitles", []):
			subs.append({"seconds": float(line[0]), "speaker": String(line[1]), "text": String(line[2])})
		od.subtitles = subs
		for k in ["wanted", "consume_package", "spawn", "kill", "notice", "teleport", "player_health", "fx", "cam_on", "on_foot", "in_car", "credits"]:
			if o.has(k):
				od.set_meta(StringName("uw_" + k), o[k])
		var beat: Dictionary = beats.get(str(objs.size()), {})
		if beat.has("shots"):
			od.set_meta(&"uw_shots", beat.shots)
		if beat.has("hour"):
			od.set_meta(&"uw_hour", float(beat.hour))
		if beat.has("near"):
			od.set_meta(&"uw_near", beat.near)
		if beat.has("spawn"):
			od.set_meta(&"uw_spawn", (o.get("spawn", []) as Array) + (beat.spawn as Array))
		if bool(o.get("require_wanted_clear", false)):
			od.set_meta(&"uw_wanted_clear", true)
		for k in ["require_in", "require_alt", "require_beyond_x"]:
			if o.has(k):
				od.set_meta(StringName("uw_" + k), o[k])
		objs.append(od)
	md.objectives = objs
	manager = NYManager.new()
	manager.name = "MissionManager"
	manager.mission = md
	manager.save_slot = ""
	for child in set_root.get_children():
		if child is Aircraft:
			manager.mission_aircraft = child
			child.wrecked.connect(manager.fail.bind("Plane destroyed"))
			break
	set_root.add_child(manager)
	manager.ask_after_fail = true
	var nm := manager as NYManager
	nm.wanted = _world.get_node_or_null("Wanted") as WantedSystem
	nm.rewinding.connect(_rewind_set)
	nm.line_gate = func(o: ObjectiveData) -> bool: return o.has_meta(&"uw_cam_on") or o.has_meta(&"uw_shots") and not o.has_meta(&"uw_near") and _dark()
	nm.commit_result = _commit_station
	nm.world_snapshot = func() -> Dictionary: return CheckpointWorld.snapshot(self, _last_car if is_instance_valid(_last_car) else null)
	nm.world_restore = func(data: Dictionary) -> void: CheckpointWorld.restore(self, data, not _resuming)
	nm.checkpoint_saved.connect(_store_checkpoint)
	_last_car = null
	if not _world.cash_changed.is_connected(_on_cash):
		_world.cash_changed.connect(_on_cash)
	_learn_partners(m)
	manager.objective_started.connect(_on_objective_started)
	manager.objective_completed.connect(_on_story_objective_completed)
	manager.subtitle.connect(_on_line)
	# Clear an interrupted cutscene before checkpoint retry can hand control back.
	manager.mission_failed.connect(_cut)
	manager.mission_completed.connect(_on_completed)
	if m.has("player_health"):
		var hp := _world.player.get_node_or_null("Health") as DamageReceiver
		if hp != null:
			hp.health = hp.max_health * float(m["player_health"])
			hp.health_changed.emit(hp.health, hp.max_health)
	_done_handled = false
	if AudioDirector.instance != null:
		AudioDirector.instance.mission_score = String(m.get("score", ""))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var hud := _world.get_node_or_null("WorldHUD") as WorldHUD
	if hud != null:
		hud.bind_mission(manager)
	manager.mission_failed.connect(_ask)
	if not saved.is_empty():
		_checkpoint = saved
		_resuming = true
		manager.resume_from_save(saved)
		_resuming = false
	else:
		manager.start()
		_store_checkpoint(-1)
	MissionOpening.card(_world, String(m["title"]), city_name())
	story_mission_started.emit(String(m["id"]))
	return true

## WorldRoot can include this snapshot in a manual save without replacing the
## checkpoint with Jason's current position, spent ammunition or a failed run.
func checkpoint_for_save() -> Dictionary:
	if current.is_empty() or current.get("id") in done_ids() or not _resumes(current):
		return {}
	return _checkpoint.duplicate(true)

func _store_checkpoint(index: int) -> void:
	_checkpoint = manager.export_checkpoint()
	_checkpoint.layout = NYCheckpoint.layout(current)
	if _world.save_slot.is_empty():
		return
	var world_data := _world._world_data()
	world_data.story_checkpoint = checkpoint_for_save()
	if _world._write_world(world_data) == OK:
		manager.checkpoint_persisted.emit(index, SaveGame.path(_world.save_slot))

## T-MIS-10: the failure is a screen with a reason and two answers, not a line of text and a silent restart.
func _ask(reason: String) -> void:
	_end_credits()
	manager.objective_text_changed.emit("")
	InputGate.seal(get_tree())
	InputGate.stop_car(_world.player)
	FailScreen.raise(_world, reason, _retry, _give_up, _stands_again)

func _retry() -> void:
	if manager != null and manager.state == MissionManager.State.FAILED:
		manager.restart_from_checkpoint()

func _give_up() -> void:
	if not _leave_failed_station():                # the disk refuses: nothing is lost, he goes on at the checkpoint
		_retry()

## Behind the black after an answer: the streets around him are there. Until then he is held over the place.
func _stands_again() -> bool:
	var streamer := _world.get_node_or_null("WorldStreamer") as WorldStreamer
	if streamer == null or streamer.settled():
		return true
	_world.player.velocity = Vector3.ZERO
	return false

var _last_car: Vehicle
var _resuming := false
var checkpoint_car: Vehicle               # the car he came in, brought back by CheckpointWorld

func _on_cash(_cash: int, delta: int, _reason: String) -> void:
	if delta <= 0 or manager == null or current.is_empty() or current.id in done_ids():
		return
	(manager as NYManager).earned(delta)
	if _checkpoint.get("world", {}).has("cash"):
		_checkpoint.world.cash = int(_checkpoint.world.cash) + delta

# --- the people a mission still has to talk to (T-MIS-10) ---------------------------------------
const AWAY := 8.0                         # m from his place: he is gone
const UNSEEN := 70.0                      # m from the player: he is simply put back
var _partners := {}                       # name -> {"until": last step that needs him, "post": Vector3, "rot": float}

func _learn_partners(m: Dictionary) -> void:
	_partners.clear()
	for i in m.objectives.size():
		var who := String(m.objectives[i].get("cam_on", ""))
		if who != "":
			_partners[who] = {"until": i}
	for e in m.get("set", []):
		if _partners.has(e.name):
			_partners[e.name].post = WorldLayout.v3(e.pos)
			_partners[e.name].rot = float(e.get("rot", 0.0))
			_partners[e.name].ally = bool(e.get("ally", false))
			_partners[e.name].entry = e

## He stays where he is while he is needed. If he is dead or gone all the same, the mission says so.
func _watch_partners() -> void:
	if manager.state != MissionManager.State.RUNNING or broken("runaway"):
		return
	for who: String in _partners:
		var p: Dictionary = _partners[who]
		if not p.has("post"):
			continue
		var npc := set_root.get_node_or_null(who) as NPCController
		var needed: bool = manager.current_index <= p.until
		if npc != null and not p.ally:
			npc.steady = needed
		if not needed or _partner_there(who):
			continue
		if npc != null and not npc.is_dead() and _world.focus_position().distance_to(npc.global_position) > UNSEEN \
				and _world.focus_position().distance_to(p.post) > UNSEEN:
			_bring_back(who)
			continue
		manager.fail("gone:" + who)
		return

func _partner_there(who: String) -> bool:
	var npc := set_root.get_node_or_null(who) as NPCController
	if npc == null or npc.is_queued_for_deletion() or npc.is_dead():
		return false
	var p: Dictionary = _partners.get(who, {})
	return not p.has("post") or p.ally or npc.global_position.distance_to(p.post) < AWAY

func _bring_back(who: String) -> void:
	var p: Dictionary = _partners[who]
	var npc := set_root.get_node_or_null(who) as NPCController
	if npc == null or npc.is_queued_for_deletion():
		if npc != null:
			set_root.remove_child(npc)
		_build(p.entry)
		return
	if npc.is_dead():
		npc.revive()
	elif npc.get_state() != npc.profile.initial_state:
		npc.fsm.force(npc.profile.initial_state, "rewind")
	npc.health.invulnerable = true
	npc.global_position = p.post
	npc.rotation.y = p.rot
	npc.velocity = Vector3.ZERO

## "Quit mission" on the failure screen: back on the street by the marker. The last safe inventory, health and money
## are restored; no flags or money are awarded.
const LEAVE_AT := Vector3(0, 0.2, -5)     # beside the marker, not on it
func _leave_failed_station() -> bool:
	if manager == null or manager.state != MissionManager.State.FAILED or _checkpoint.is_empty():
		return false
	var pos := WorldLayout.v3(current.start) + (WorldLayout.v3(current.return_offset) if current.has("return_offset") else LEAVE_AT)
	var data := _world._world_data()
	data.erase("story_checkpoint")
	data.player = SaveGame.vec3_to_json(pos)
	data.weapons = _checkpoint.inventory
	data.cash = int(_checkpoint.get("world", {}).get("cash", _world.cash))
	if _world.save_slot != "" and _world._write_world(data) != OK:
		return false
	var player := _world.player
	if player.vehicle is Aircraft:
		(player.vehicle as Aircraft).reset_on_runway(player.vehicle.global_transform)
	elif player.vehicle != null and player.vehicle.has_method("eject_driver"):
		player.vehicle.eject_driver()
	(manager as NYManager).consume_cargo()
	_world.cash = data.cash
	_world.cash_changed.emit(_world.cash, 0, "story_exit")
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.health.reset(_checkpoint.player.health)
	player.revive()
	(player.get_node("WeaponController") as PlayerWeaponController).from_save(_checkpoint.inventory)
	(_world.get_node("Wanted") as WantedSystem).set_level(0, "story_exit")
	(_world.get_node("Traffic") as TrafficSystem).suspended = false
	manager.objective_text_changed.emit("")
	manager.state = MissionManager.State.IDLE
	set_root.queue_free()
	manager = null
	set_root = null
	current = {}
	_checkpoint = {}
	_refresh_marker()
	_world.show_notice(UWSettings.text("mission_left"), 5.0)
	return true

## Persist the flag, payout and removal of the checkpoint atomically. A write
## error keeps the previous checkpoint and the normal retry path available.
func _commit_station(md: MissionData) -> bool:
	if md.id in done_ids() or _world.cash > 2147483647 - md.reward_cash:
		return false
	if broken("double_pay"):
		_world.add_cash(md.reward_cash, md.id)          # paid before anybody knows whether the mission counts as done
	var data := _world._world_data()
	data.erase("story_checkpoint")
	data.story.append(md.id)
	if not broken("double_pay"):
		data.cash += md.reward_cash
	if md.reward_cash > 0 and NYManager.broken("commit"):
		data.cash -= md.reward_cash
	if _world.save_slot != "" and _world._write_world(data) != OK:
		return false
	_checkpoint.clear()
	_world.story_done.append(md.id)
	_world.cash = data.cash
	if md.reward_cash > 0:
		_world.cash_changed.emit(_world.cash, md.reward_cash, md.id)
	return true

## Rebuild only lasting effects, never replay dialogue, time jumps or rewards.
func _rewind_set(index: int) -> void:
	for node in set_root.get_children():
		if int(node.get_meta(&"uw_spawn_at", -1)) > index and not NYManager.broken("replay"):
			set_root.remove_child(node)
			node.queue_free()
	CheckpointWorld.renew_cars(self)
	for i in range(index + 1):
		_apply_set_changes(i, manager.mission.objectives[i])
	for who: String in _partners:
		if _partners[who].has("post") and not _partners[who].ally and not broken("runaway") and index < _partners[who].until:
			_bring_back(who)
	for e in current.set:
		if e.get("ally", false):
			var crew := set_root.get_node(e.name) as AllyCompanion
			var was_alive := not crew.is_dead()
			if not was_alive and not _was_killed(e.name, index):
				crew.revive()
				crew.health.invulnerable = true
			crew.global_position = WorldLayout.v3(e.pos)

func _was_killed(who: String, index: int) -> bool:
	for i in range(index + 1):
		if who in current.objectives[i].get("kill", []):
			return true
	return false

func _open_dialogue(obj: ObjectiveData) -> void:
	if not _still(obj):
		return
	_watch_partners()                              # a talk never plays without the other one
	if not _still(obj):
		return
	var who := String(obj.get_meta(&"uw_cam_on"))
	if not await _stage_set(obj, who):
		return
	_take_marks(who)
	start_dialogue_cam(who)
	manager.say_now()

func _still(obj: ObjectiveData) -> bool:
	return manager != null and manager.state == MissionManager.State.RUNNING and manager.current_objective() == obj

# --- a clear stage before the first line (T-CINE-01) ----------------------------------------------
const NEAR_MARK := 30.0                   # m; he is on his way to somebody: passers-by leave the mark
const STAGE_WAIT := 4.0                   # s at most for those who still walk off
const LOAD_WAIT := 6.0                    # s at most for the streets after a jump to another place
const TALK_FAR := 4.5                     # m between two who talk on foot

## The picture is black: Retry, a loading curtain, WASTED or BUSTED.
func _dark() -> bool:
	if TalkStage.sabotage("curtain"):
		return false
	var respawn := _world.get_node_or_null("Respawn") as RespawnSystem
	return LoadingScreen.covers() or FailScreen.up() or respawn != null and respawn.busy

func _loading() -> bool:
	var streamer := _world.get_node_or_null("WorldStreamer") as WorldStreamer
	return streamer != null and not streamer.settled() and not streamer.loaded.has(WorldLayout.cell_of(_world.focus_position())) and not TalkStage.sabotage("curtain")

func _keep_the_mark() -> void:
	if TalkStage.filming():
		return
	var next := manager.current_index + 1
	var who: Node3D = null
	if next < manager.mission.objectives.size() and not manager.mission.objectives[next].has_meta(&"uw_teleport"):
		who = set_root.get_node_or_null(String(manager.mission.objectives[next].get_meta(&"uw_cam_on", "-"))) as Node3D
	if who != null and who.global_position.distance_to(_world.focus_position()) < NEAR_MARK:
		TalkStage.keep_free(_world, who.global_position)
	elif TalkStage.on():
		TalkStage.open()

## Waits until the picture is there, the streets are loaded and nobody walks between the two. False = the step is over.
func _stage_set(obj: ObjectiveData, who: String) -> bool:
	while _dark():
		_close_stage(who)
		if TalkStage.on():
			TalkStage.current.clear_now()          # nobody sees it
		await get_tree().physics_frame
		if not _still(obj):
			return false
	_close_stage(who)
	if not _loading() and not (TalkStage.on() and TalkStage.current.busy()):
		return true
	var p := _world.player
	var had_keys := p.input_enabled
	var car := p.vehicle as Vehicle
	if car != null:
		car.hold_for(&"stage", true)
	var hud := _world.get_node_or_null("WorldHUD") as WorldHUD
	if hud != null:
		hud.set_letterbox(true)
	var t := 0.0
	while t < LOAD_WAIT and _loading() or t < STAGE_WAIT and TalkStage.on() and TalkStage.current.busy():
		p.input_enabled = false
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if not _still(obj):
			break
	if is_instance_valid(car):
		car.hold_for(&"stage", false)
	if not p.is_dead():
		p.input_enabled = had_keys or p.vehicle == null
	if not _still(obj):
		TalkStage.open()
		if hud != null:
			hud.set_letterbox(false)
		return false
	if TalkStage.on():
		TalkStage.current.clear_now()              # the few who found no way out in time, in the frame of the cut
	return true

func _close_stage(who: String) -> void:
	var npc := set_root.get_node_or_null(who) as Node3D
	if npc == null:
		return
	var up := Vector3(0, 1.62, 0)
	var marks := _marks(npc)
	var a: Vector3 = marks[0] + up
	var b: Vector3 = marks[1] + up
	var skip := DialogueDirector.bodies([_world.player, npc])
	var on := DialogueDirector.pick_side(_world.get_world_3d(), LensGuard.new(), a, b, skip)
	var lenses := DialogueDirector.places(a, b, on)
	if _world.player.vehicle != null:
		lenses = [_two_shot(marks[0], marks[1], skip)]
	TalkStage.close_talk(_world, a, b, lenses)

## Where the two stand for the talk: [Jason, the other one]. The other one at his place of the data, a companion where
## he is; Jason where he is as long as that is a distance to talk over with nothing in between.
func _marks(npc: Node3D) -> Array:
	var p := _world.player
	var jason := _world.focus_position()
	var his := npc.global_position
	if TalkStage.sabotage("mark"):
		return [jason, his]
	var plan: Dictionary = _partners.get(String(npc.name), {})
	if plan.has("post") and not plan.ally and _flat(his - plan.post).length() > 0.7:
		his = plan.post
	if p.vehicle != null:
		return [jason, his]
	var way := _flat(jason - his)
	if plan.get("ally", false):
		return [jason, his if _can_talk(jason, his, npc) else _beside(jason, _flat(his - jason), npc)]
	return [jason if _can_talk(jason, his, npc) else _beside(his, way, npc), his]

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _can_talk(a: Vector3, b: Vector3, npc: Node3D) -> bool:
	var far := _flat(a - b).length()
	return far > 0.9 and far < TALK_FAR and _free_line(a, b, npc)

func _free_line(a: Vector3, b: Vector3, npc: Node3D) -> bool:
	var up := Vector3(0, 1.4, 0)
	return _world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a + up, b + up, 1 | 8,
		DialogueDirector.bodies([_world.player, npc]))).is_empty()

## A free place to stand 2.2 m from `at`, as near as possible to the side he comes from.
func _beside(at: Vector3, way: Vector3, npc: Node3D) -> Vector3:
	var dir := way.normalized() if way.length() > 0.2 else Vector3.BACK
	var body := CapsuleShape3D.new()
	body.radius = 0.3
	body.height = 1.4
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.collision_mask = 1 | 8
	q.exclude = DialogueDirector.bodies([_world.player, npc])
	for turn: float in [0.0, 30.0, -30.0, 60.0, -60.0, 90.0, -90.0, 130.0, -130.0, 180.0]:
		var to := at + dir.rotated(Vector3.UP, deg_to_rad(turn)) * CheckpointWorld.TALK
		q.transform = Transform3D(Basis.IDENTITY, to + Vector3(0, 1.1, 0))
		if _free_line(to, at, npc) and _world.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			return to
	return at + dir * CheckpointWorld.TALK

## At the cut: whoever is not at his place is there when the first picture comes.
func _take_marks(who: String) -> void:
	var npc := set_root.get_node_or_null(who) as NPCController
	if npc == null:
		return
	var marks := _marks(npc)
	var p := _world.player
	if _flat(npc.global_position - marks[1]).length() > 0.05:
		npc.global_position = marks[1] + Vector3(0, 0.05, 0)
		npc.velocity = Vector3.ZERO
	if p.vehicle == null and _flat(p.global_position - marks[0]).length() > 0.05:
		p.global_position = marks[0] + Vector3(0, 0.1, 0)
		p.velocity = Vector3.ZERO

## T-MIS-08: film moments, {mission: {number of the objective: {"shots": [...], "hour": 19.5, "spawn": [...]}}}.
const BEATS := "res://Data/Missions/film_beats.json"
static func film_beats() -> Dictionary:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(BEATS)) if FileAccess.file_exists(BEATS) else null
	return d.get("beats", {}) if d is Dictionary else {}

var film: StoryShots
var _filmed: Array[int] = []
var _guns := {}                             # group -> how many of it are there (CombatDB.cast)
func _open_shots(obj: ObjectiveData) -> void:
	if manager == null or manager.state != MissionManager.State.RUNNING or manager.current_objective() != obj:
		return
	end_shots()
	while _dark():                               # nobody sees a film behind the black (T-CINE-01)
		await get_tree().physics_frame
		if not _still(obj):
			return
	manager.say_now()
	if manager.current_index in _filmed:         # a second try at the fight does not wait for the film again
		return
	_filmed.append(manager.current_index)
	film = StoryShots.roll(_world, set_root, obj.get_meta(&"uw_shots"))

func end_shots() -> void:
	if is_instance_valid(film) and not film.is_queued_for_deletion():
		film.finish()
	film = null

func _cut(_reason: String) -> void:
	end_shots()
	end_dialogue_cam()

func _on_objective_started(_i: int, obj: ObjectiveData) -> void:
	obj.set_meta(&"uw_started", 1.0)
	end_shots()                                    # what was filmed is over: hands back on the keys
	if obj.has_meta(&"uw_credits") and not NYManager.broken("credits"):
		_world.player.input_enabled = false
		credits = Credits.new()
		credits.name = "Credits"
		add_child(credits)
		credits.begin(obj.get_meta(&"uw_credits"), obj.auto_seconds, _control_hint("interact"))
	if obj.has_meta(&"uw_cam_on"):
		_open_dialogue.call_deferred(obj)
	elif obj.has_meta(&"uw_shots") and not obj.has_meta(&"uw_near"):
		_open_shots.call_deferred(obj)
	if obj.has_meta(&"uw_wanted"):
		var wanted := _world.get_node_or_null("Wanted") as WantedSystem
		if wanted != null:
			wanted.set_level(int(obj.get_meta(&"uw_wanted")), String(current.get("id", "story")))
	if obj.has_meta(&"uw_hour"):       # the raid comes at dusk, whatever the time was when he got there
		var tod := _world.get_node_or_null("TimeOfDay") as TimeOfDay
		if tod != null:
			tod.set_hour(float(obj.get_meta(&"uw_hour")))
	if obj.has_meta(&"uw_notice") and not (_i == 0 and String(obj.get_meta(&"uw_notice")).to_upper() == String(current.get("title", "")).to_upper()):
		_world.show_notice(String(obj.get_meta(&"uw_notice")), 4.0)
	if obj.has_meta(&"uw_teleport"):
		var p := _world.player
		if p.vehicle != null and p.vehicle.has_method("eject_driver"):
			p.vehicle.eject_driver()
		p.global_position = WorldLayout.v3(obj.get_meta(&"uw_teleport"))
		p.velocity = Vector3.ZERO
	if obj.has_meta(&"uw_player_health"):
		var hp0 := _world.player.get_node_or_null("Health") as DamageReceiver
		if hp0 != null and not NYManager.broken("captors"):
			hp0.health = hp0.max_health * float(obj.get_meta(&"uw_player_health"))
			hp0.health_changed.emit(hp0.health, hp0.max_health)
	_apply_set_changes(_i, obj)
	if obj.has_meta(&"uw_consume_package") and manager.package != null:
		(manager as NYManager).consume_cargo()

func _apply_set_changes(index: int, obj: ObjectiveData) -> void:
	if obj.has_meta(&"uw_fx"):
		var number := 0
		for f in obj.get_meta(&"uw_fx"):
			var label := "StoryFX_%d_%d" % [index, number]
			number += 1
			if not set_root.has_node(label) and ResourceLoader.exists(String(f["scene"])):
				var fx := (load(String(f["scene"])) as PackedScene).instantiate() as Node3D
				fx.name = label
				fx.set_meta(&"uw_spawn_at", index)
				set_root.add_child(fx)
				fx.global_position = WorldLayout.v3(f["pos"])
	if obj.has_meta(&"uw_spawn"):
		for e in obj.get_meta(&"uw_spawn"):
			if set_root.has_node(e.name) and not NYManager.broken("replay"):
				continue
			_build(e)
			set_root.get_node(e.name).set_meta(&"uw_spawn_at", index)
	if obj.has_meta(&"uw_kill"):
		for n in obj.get_meta(&"uw_kill"):
			var who := set_root.get_node_or_null(String(n))
			var hp := who.get_node_or_null("Health") as DamageReceiver if who != null else null
			if hp != null:
				hp.invulnerable = false
				var info := DamageInfo.new()
				info.amount = 999.0
				info.base_damage = 999.0
				hp.apply_damage(info)

# --- dialogue cameras (T-OW-08): a two-shot of Jason and the speaker, letterbox, input paused ---
var dialogue_cam: Camera3D
var _saved_input := true
var _dialogue_return: Tween
var director: DialogueDirector          # T-MIS-07: cuts between the two, null while Jason sits in a car
var _line := ["", "", 0.0]              # speaker, text, seconds of the line on screen

const BANK_CAMERA_RETURN_SECONDS := 0.32

func _end_credits() -> void:
	if credits != null:
		credits.queue_free()
		credits = null
		_world.player.input_enabled = not _world.player.is_dead()

func _on_story_objective_completed(_index: int, _objective: ObjectiveData) -> void:
	_end_credits()
	if _objective.kind == ObjectiveData.Kind.DELIVER:
		(manager as NYManager).consume_cargo()
	if String(current.get("id", "")) == "M09_BankJob":
		_blend_dialogue_return()
	else:
		end_dialogue_cam()

## Ease out of the Bank Job two-shot from the live camera to the live gameplay rig.
## _on_completed and a new dialogue still own immediate cleanup during transitions.
func _blend_dialogue_return() -> void:
	if not is_instance_valid(dialogue_cam) or _dialogue_return != null:
		return
	var p := _world.player
	var target := p.camera_rig.camera if p != null and p.camera_rig != null and p.vehicle == null else null
	if not is_instance_valid(target):
		end_dialogue_cam()
		return
	var shot := dialogue_cam
	var start := shot.global_transform
	var start_fov := shot.fov
	if director != null:
		director.set_process(false)
	_dialogue_return = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_dialogue_return.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_dialogue_return.tween_method(func(weight: float) -> void:
		if not is_instance_valid(shot) or not is_instance_valid(target):
			end_dialogue_cam()
			return
		shot.global_transform = start.interpolate_with(target.global_transform, weight)
		shot.fov = lerpf(start_fov, target.fov, weight),
		0.0, 1.0, BANK_CAMERA_RETURN_SECONDS)
	_dialogue_return.finished.connect(func() -> void:
		_dialogue_return = null
		end_dialogue_cam())

func start_dialogue_cam(npc_name: String) -> void:
	end_shots()
	end_dialogue_cam()
	var npc := set_root.get_node_or_null(npc_name) as Node3D if set_root != null else null
	var p := _world.player
	if npc == null or p == null:
		return
	_hold_car(p)
	var a := _world.focus_position()
	var b := npc.global_position
	var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
	if flat.length() < 0.5:
		flat = Vector3(0, 0, 1)
	var dir := flat.normalized()
	var mid := (a + b) * 0.5 + Vector3(0, 1.55, 0)
	# The two face each other for the shot: Jason snaps on the cut, the speaker turns to him.
	if p.vehicle == null:
		p.facing_yaw = atan2(dir.x, dir.z)
		if p.visual != null:
			p.visual.rotation.y = p.facing_yaw
	if npc is NPCController:
		(npc as NPCController).face_toward(a)
	dialogue_cam = Camera3D.new()
	dialogue_cam.name = "DialogueCam"
	dialogue_cam.fov = 45.0
	_world.add_child(dialogue_cam)
	dialogue_cam.global_position = _two_shot(a, b, DialogueDirector.bodies([p, npc]))
	dialogue_cam.look_at(mid, Vector3.UP)
	if p.vehicle == null:
		director = DialogueDirector.roll(dialogue_cam, p, npc, _lines_now())
		if AudioDirector.instance != null and String(current.get("score", "")) != "finale":
			AudioDirector.instance.talk_music(true)
		if _line[1] != "":
			director.line(_line[0] == "Jason", _line[1], _line[2])
			_talk(_line[0], npc)
	dialogue_cam.make_current()
	_saved_input = p.input_enabled
	p.input_enabled = false
	WorldMarker.quiet = true
	_stow(true)
	var hud := _world.get_node_or_null("WorldHUD") as WorldHUD
	if hud != null:
		hud.set_letterbox(true)
	DialogueSkip.roll(dialogue_cam, manager, hud)

## Both in one picture, he sits in his car: the first place of a small set from where the lens sees the two.
var _last_two := [Vector3.INF, Vector3.INF, Vector3.ZERO]
func _two_shot(a: Vector3, b: Vector3, skip: Array[RID]) -> Vector3:
	var flat := _flat(b - a)
	var dir := flat.normalized() if flat.length() > 0.5 else Vector3.BACK
	var side := dir.cross(Vector3.UP).normalized()
	var mid := (a + b) * 0.5 + Vector3(0, 1.55, 0)
	var span := clampf(flat.length(), 1.5, 12.0)
	var car := _world.player.vehicle as Vehicle
	if car != null:
		skip.append(car.get_rid())
	var guard := LensGuard.new()
	guard.begin(_world.get_world_3d(), skip)
	if _last_two[0].distance_to(a) < 1.0 and _last_two[1].distance_to(b) < 1.0 and guard.clear(b + Vector3(0, 1.6, 0), _last_two[2]):
		return _last_two[2]                            # the talk goes on: the lens stays where it is
	var first := mid + side * (2.4 + span * 0.55) + Vector3(0, 0.25, 0) - dir * 0.4
	for up: float in [0.25, 0.9, 1.8]:
		for on: float in [1.0, -1.0]:
			for near: float in [1.0, 0.75]:
				for along: float in [-0.4, 0.3 * span, -0.4 * span]:
					var eye := mid + side * on * (2.4 + span * 0.55) * near + Vector3(0, up, 0) + dir * along
					if guard.clear(b + Vector3(0, 1.6, 0), eye) and guard.clear(a + Vector3(0, 1.3, 0), eye):
						_last_two = [a, b, eye]
						return eye
	return first

## He came by car: it brakes and waits for as long as the talk is filmed, and he stays in it. Half out of the door
## already, he stands beside it from the first picture on.
var _talk_car: Vehicle
func _hold_car(p: PlayerController) -> void:
	var car := p.vehicle as Vehicle
	if car == null:
		return
	if car.state == Vehicle.State.EXITING and not CarTakeover.sabotage("talk_drives"):
		car.eject_driver()
		_quiet_after_exit()
		return
	_talk_car = car
	car.hold_for(&"talk", true)

## PlayerController.leave_vehicle() gives the keys back two ticks after he is out; not while the talk goes on.
func _quiet_after_exit() -> void:
	for i in 3:
		await get_tree().physics_frame
	if is_instance_valid(dialogue_cam) and _dialogue_return == null and _world.player.vehicle == null:
		_world.player.input_enabled = false

func _lines_now() -> int:
	var o := manager.current_objective() if manager != null else null
	return o.subtitles.size() if o != null else 1

## The manager shows a line: the speaker's face moves, and in a scene the camera reacts.
func _on_line(speaker: String, text: String) -> void:
	_line = [speaker, text, manager._subtitle_left if manager != null else 2.5]
	var partner: Node3D = director.other if is_instance_valid(director) else null
	if text != "" and is_instance_valid(director):
		director.line(speaker == "Jason", text, _line[2])
	_talk(speaker, partner)

func _talk(speaker: String, partner: Node3D) -> void:
	var p := _world.player
	for who: Array in [[p, speaker == "Jason"], [partner, speaker != "Jason"]]:
		if who[0] == null or not is_instance_valid(who[0]) or (who[0] == p and partner == null and not who[1]):
			continue
		var talk := FaceTalk.of(who[0])
		if talk == null:
			continue
		if who[1] and _line[1] != "":
			talk.speak(_line[1], _line[2], VoiceOver.seconds(_line[0], _line[1]))
		elif partner != null:
			talk.hush()
		else:
			talk.leave()

## A conversation is no hold-up: his gun is put away for as long as it is filmed.
func _stow(on: bool) -> void:
	var wc := _world.player.get_node_or_null("WeaponController") as PlayerWeaponController if _world != null and _world.player != null else null
	if wc != null:
		wc.stow(on)

func end_dialogue_cam() -> void:
	director = null
	if is_instance_valid(_talk_car):
		_talk_car.hold_for(&"talk", false)
	_talk_car = null
	WorldMarker.quiet = false
	if is_instance_valid(dialogue_cam):
		TalkStage.open()
	if AudioDirector.instance != null:
		AudioDirector.instance.talk_music(false)
	if _dialogue_return != null:
		_dialogue_return.kill()
		_dialogue_return = null
	if dialogue_cam == null or not is_instance_valid(dialogue_cam):
		dialogue_cam = null
		return
	dialogue_cam.queue_free()
	dialogue_cam = null
	_stow(false)
	var p := _world.player
	if p != null:
		p.input_enabled = _saved_input or p.vehicle == null
		var v := p.vehicle
		var vc: Camera3D = v.get("chase_camera") if v != null and "chase_camera" in v else null
		if vc == null and v != null:
			vc = v.get_node_or_null("ChaseCamera") as Camera3D
		if vc != null:
			vc.make_current()
		elif p.camera_rig != null and p.camera_rig.camera != null:
			p.camera_rig.camera.make_current()
	var hud := _world.get_node_or_null("WorldHUD") as WorldHUD
	if hud != null:
		hud.set_letterbox(false)

func _on_completed(_md: MissionData, _cash: int) -> void:
	end_shots()
	end_dialogue_cam()
	if _done_handled:
		return
	_done_handled = true
	var id := String(current["id"])
	_md_next_scene = String(current.get("next_scene", ""))
	var end_text := "MISSION PASSED"
	if bool(current.get("chapter_end", false)):
		end_text = "CHAPTER 1 COMPLETE - NEXT: NEW YORK"
	if bool(current.get("game_end", false)):
		end_text = "THE END - thank you for playing UNDERWORLD"
		game_finished.emit()
	_world.show_notice(end_text, 6.0)
	TalkStage.open()
	var traffic := _world.get_node_or_null("Traffic") as TrafficSystem
	if traffic != null:
		traffic.suspended = false
	story_mission_completed.emit(id)
	var old := set_root
	current = {}
	manager = null
	set_root = null
	var next_scene := String(_md_next_scene)
	await get_tree().create_timer(4.0).timeout
	if next_scene != "" and not OS.get_cmdline_user_args().has("--no-chapter-switch") and auto_chapter_switch:
		if _world.save_slot == CampaignSlots.key(_world.profile, CampaignSlots.LA) and id == "M05_Wings" and next_scene == CampaignSlots.NY_SCENE:
			var result := CampaignSlots.arrive_in_ny(_world.profile, _world.cash, Array(_world.story_done))
			if result != OK:
				_world.show_notice("New York save unavailable. Return to the menu to retry.", 8.0)
				return
		LoadingScreen.travel(get_tree(), next_scene)    # chapter hand-over (M05 Wings -> New York)
		return
	if old != null and is_instance_valid(old):
		for n in old.get_children():
			if n is Vehicle and _world.player != null and _world.player.vehicle == n:
				n.remove_from_group(&"mission_car")   # no longer this mission's car (next mission resolves its own)
				n.reparent(_world.vehicles_root)   # keep the car the player is sitting in
		old.queue_free()
	_refresh_marker()

func _build(e: Dictionary) -> void:
	var t := String(e["type"])
	var pos := WorldLayout.v3(e["pos"])
	match t:
		"bank_lobby":
			var lobby := BankLobby.new()
			lobby.name = e.name
			lobby.position = pos
			set_root.add_child(lobby)
			if not NYManager.broken("lobby"):
				lobby.bind(_world.get_node("WorldStreamer"))
		"area":
			var a := Area3D.new()
			a.name = String(e["name"])
			a.collision_layer = 0
			a.collision_mask = (1 << 1) | (1 << 3)
			a.monitoring = true
			var cs := CollisionShape3D.new()
			var sp := SphereShape3D.new()
			sp.radius = float(e.get("radius", 4.0))
			cs.shape = sp
			a.add_child(cs)
			a.position = pos
			set_root.add_child(a)
		"car":
			var st := _world.get_node_or_null("WorldStreamer") as WorldStreamer
			var car := st.make_car(String(e.get("car", "VH_Sedan_01")), Transform3D(Basis(Vector3.UP, float(e.get("rot", 0.0))), pos)) if st != null else null
			if car != null:
				car.name = String(e["name"])
				if bool(e.get("mission_car", false)):
					car.add_to_group(&"mission_car")
				set_root.add_child(car)
				var lamps := car.get_node_or_null("Lights") as CarLights
				if lamps != null:
					lamps.emergency = bool(e.get("emergency", false))
					lamps.left_on = bool(e.get("lights", false))
				for i in mini((e.get("crew", []) as Array).size(), CarCrew.SEATS.size()):
					CarCrew.seat(car, {"body": String(e.crew[i]), "tints": {}, "key": String(e.crew[i])}, null, CarCrew.SEATS.keys()[i])
				if e.has("drive"):
					CarArrival.drive(car, e.drive)
		"prop", "action":
			var kp := "res://Assets/Environment/%s/%s/%s.glb" % ["NY" if String(e["kit"]).begins_with("SM_NY_") else "LA", String(e["kit"]), String(e["kit"])]
			if String(e.kit).begins_with("SM_Prop_"):
				kp = "res://Assets/Props/%s/%s.glb" % [e.kit, e.kit]
			if ResourceLoader.exists(kp):
				var pr := (load(kp) as PackedScene).instantiate() as Node3D
				pr.name = String(e["name"])
				pr.position = pos
				pr.rotation.y = float(e.get("rot", 0.0))
				if t == "action":
					var interact := Interactable.new()
					interact.name = "Interact"
					pr.add_child(interact)
				set_root.add_child(pr)
		"plane":
			var plane := Aircraft.new()
			plane.name = String(e["name"])
			plane.position = pos
			plane.rotation.y = float(e.get("rot", 0.0))
			set_root.add_child(plane)
		"npc":
			var hostile := bool(e.get("hostile", false))
			var ally := bool(e.get("ally", false))
			var npc := (load(ALLY if ally else (GUNMAN if hostile else CIV)) as PackedScene).instantiate() as NPCController
			if ally and current.id == "M09_BankJob" and not NYManager.broken("crew"):
				var profile := npc.profile
				npc.set_script(BankCrew)
				npc.profile = profile
				npc.drops_weapon = false
			if hostile and current.id == "M13_GoldDepot" and e.get("group") == "depot":
				var profile := npc.profile
				npc.set_script(DepotGuard)
				npc.profile = profile
				var cuervos := String(e.body).contains("Cuervos")
				npc.add_to_group(&"depot_cuervos" if cuervos else &"depot_hermandad")
				(npc as DepotGuard).rival_group = &"depot_hermandad" if cuervos else &"depot_cuervos"
			npc.name = String(e["name"])
			if hostile:
				_guns[e.get("group", "")] = _guns.get(e.get("group", ""), -1) + 1
				CombatDB.cast(npc, String(e["body"]), _guns[e.get("group", "")], String(e.get("archetype", "")))
			else:
				var body := "res://Assets/Characters/%s/%s.glb" % [String(e["body"]), String(e["body"])]
				var cv := npc.get_node_or_null("Pose/Visual/CharacterVisual")
				if cv != null and ResourceLoader.exists(body):
					cv.set("model_scene", load(body))
			npc.position = pos
			npc.rotation.y = float(e.get("rot", 0.0))
			if e.has("group"):
				npc.add_to_group(StringName(str(e["group"])))
			if hostile:
				npc.add_to_group(&"mission_enemies")      # allies (AllyCompanion) only shoot at these
				if "wave" in npc:
					npc.set("wave", 0)    # not an M01 ambush wave: MissionManager must not put it to sleep
			set_root.add_child(npc)
			if bool(e.get("friendly", false)) or ally:
				var hp := npc.get_node_or_null("Health") as DamageReceiver
				if hp != null:
					hp.invulnerable = true
		"package":
			var pkg := Node3D.new()
			pkg.name = String(e["name"])
			pkg.set_script(load("res://Scripts/mission/carried_item.gd"))
			pkg.set("worn", bool(e.get("worn", false)))
			pkg.position = pos
			var dr := Node.new()
			dr.name = "DamageReceiver"
			dr.set_script(load("res://Scripts/combat/damage_receiver.gd"))
			dr.set("max_health", 200.0)
			pkg.add_child(dr)
			var model := "res://Assets/Props/%s/%s.glb" % [e.model, e.model] if e.has("model") else CRATE
			if ResourceLoader.exists(model):
				var crate := (load(model) as PackedScene).instantiate()
				crate.name = "CrateMesh"
				pkg.add_child(crate)
			var inter := Area3D.new()
			inter.name = "Interact"
			inter.set_script(load("res://Scripts/mission/interactable.gd"))
			inter.set("prompt", "Pick up the stash")
			var ics := CollisionShape3D.new()
			var ib := BoxShape3D.new()
			ib.size = Vector3(1.4, 1.4, 1.4)
			ics.shape = ib
			inter.add_child(ics)
			pkg.add_child(inter)
			set_root.add_child(pkg)
