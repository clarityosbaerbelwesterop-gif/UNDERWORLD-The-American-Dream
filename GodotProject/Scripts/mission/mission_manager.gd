# UNDERWORLD - data-driven mission framework (T-MIS-01).
#
# MissionManager walks an ordered ObjectiveData list (MissionData resource) and completes each
# objective from real gameplay events - never from timers unless the objective asks for one:
#   ENTER_AREA / REACH / DELIVER -> the player (or the car with the package) enters an Area3D
#   SURVIVE                      -> every node in `target_group` is dead
#   INTERACT                     -> Interactable.try_interact(player)
#   NONE                         -> debug_complete_current() or auto_seconds
#
# Fail states (M01): player death, package destroyed / left > 60 m behind, mission car destroyed.
# On fail the manager restores the last checkpoint: player transform + health, car transform +
# health, package state, and rewinds to the checkpoint objective.
# T-SAVE-01 (TD-035): with `save_slot` set every checkpoint is also written to disk (SaveGame) and
# resume_from_save() continues from it after the game was quit; a passed mission deletes it.
#
# Contract: Docs/Missions/M01_DeadDrop.md. Areas are Area3D nodes named exactly as in the design.
# Tests: GodotProject/Tests/test_mission.gd. Headless stepping: debug_complete_current().
class_name MissionManager
extends Node

signal mission_started(mission: MissionData)
signal objective_started(index: int, objective: ObjectiveData)
signal objective_completed(index: int, objective: ObjectiveData)
signal mission_completed(mission: MissionData, cash: int)
signal mission_failed(reason: String)
signal checkpoint_saved(index: int)
## T-SAVE-01: the checkpoint was written to disk (SaveGame slot `save_slot`).
signal checkpoint_persisted(index: int, path: String)
signal completion_save_failed
signal subtitle(speaker: String, text: String)
signal objective_text_changed(text: String)

enum State { IDLE, RUNNING, FAILED, COMPLETED, AWAITING_SAVE }

const PLAYER_GROUP := &"player"
const VEHICLE_GROUP := &"vehicles"
const INTERACT_REACH := 3.0

@export var mission: MissionData
## Root that holds the mission areas / markers (usually the level scene). Defaults to the level.
@export var level_root: NodePath = ^".."
## Fail if the carried/loaded package is farther than this from Jason / the car (M01: 60 m).
@export var package_stray_distance := 60.0
## Seconds the player may stay dead before the fail screen counts as a restart (0 = instant).
@export var fail_delay := 1.2
## T-SAVE-01: SaveGame slot the checkpoints are written to ("" = keep them in memory only).
## GameBoot sets "autosave"; tests that load the level directly leave it empty.
@export var save_slot := ""
## Campaign levels must commit their result before releasing a checkpoint or announcing a reward.
var save_result: Callable

var state: State = State.IDLE
var current_index := -1
## Index of the objective to rewind to on fail (-1 = mission start).
var checkpoint_index := -1
var fail_reason := ""
## T-MIS-10: a failed mission waits for the player's answer (FailScreen) instead of starting over by itself.
## StoryMissions and GameBoot set it; a bare manager in a test still restarts after `fail_delay`.
var ask_after_fail := false
var elapsed := 0.0
var level: Node
var player: Node3D
var player_health: DamageReceiver
var mission_car: Vehicle
var mission_aircraft: Aircraft
## True once the crate was picked up; gates the "left behind" failure.
var _package_ever_held := false
var package: CarriedItem
var spawn_groups: Dictionary = {}       # index -> Array[Node]
## M01 wave bookkeeping (T-MIS-01b). wave_groups maps the wave id ("1", "2") to its enemies.
## The ORDER is data: wave 2 is only released once wave 1 is completely dead.
var wave_groups: Dictionary = {}        # String -> Array[Node]
var waves_released: Array[String] = []  # waves that have been activated, in order
## Marco, the ally companion (seated on entry, fights after the ambush trigger).
var ally: AllyCompanion
var ally_seated := false
## Sabotage hooks for the negative controls (UW_MISSION_SABOTAGE=2/3). They corrupt the real
## data/behaviour under test instead of adding a self-referential check.
var sabotage := 0
var _hold := 0.0
## B-M01-07 (T-BUILD-02): Area3D.overlaps_body() still reports the pre-teleport overlap for a
## physics step after a checkpoint restore - the "Check the garage" objective completed on the
## restart frame and the ambush began with Jason still at the car. Area checks wait this many
## physics frames after a restore.
var _area_grace := 0
var _auto_left := 0.0
var _subtitle_queue: Array[Dictionary] = []
## T-CINE-01: a filmed talk is not spoken before its picture is there. `line_gate(objective)` = true holds the lines and
## the clock of the step until say_now().
var line_gate: Callable
var waiting := false
var _subtitle_left := 0.0
var _fail_timer := 0.0
var _saved := {}
var guide := MissionGuide.new(self)      # T-MIS-09: the step within an objective that needs a vehicle
var _line := ""
var _rng := RandomNumberGenerator.new()
## UW_SAVE_SABOTAGE (debug builds only, TD-020): 1 = checkpoints are never written to disk,
## 2 = restoring a checkpoint ignores the saved package state (the pre-T-SAVE-01 behaviour:
## the crate goes back to the bench although the checkpoint was taken with it in Jason's hands).
var save_sabotage := 0

func _ready() -> void:
	add_to_group(&"mission_manager")
	add_to_group(&"interaction_handlers")   # PlayerController.try_interact() (B-M01-01)
	level = get_node_or_null(level_root)
	if level == null:
		level = get_parent()
	_rng.seed = 0

# --- public API ---------------------------------------------------------------

func start() -> bool:
	if mission == null or mission.objectives.is_empty():
		push_error("MissionManager: no MissionData")
		return false
	# Test-only negative controls: never active in a release export (OS.is_debug_build() == false).
	sabotage = int(OS.get_environment("UW_MISSION_SABOTAGE")) if OS.is_debug_build() and OS.get_environment("UW_MISSION_SABOTAGE") != "" else 0
	save_sabotage = SaveGame.sabotage()
	_resolve_cast()
	ally = _resolve_ally()
	_prepare_waves()
	_snapshot_initial()
	state = State.RUNNING
	elapsed = 0.0
	current_index = -1
	checkpoint_index = -1
	# Marco is on the passenger seat from the first frame of the mission (design: he is already
	# outside / in the car when Sam calls).
	seat_ally()
	mission_started.emit(mission)
	_advance()
	return true

## Debug/test API (mission design contract): complete the current objective now.
func debug_complete_current() -> void:
	if state != State.RUNNING:
		return
	_complete_current()

## Skip straight to an objective index (tests / debugging).
func debug_set_objective(index: int) -> void:
	if state != State.RUNNING and state != State.IDLE:
		return
	while current_index < index - 1 and state != State.COMPLETED:
		if current_index < 0:
			break
		_complete_current(false)
	_finish_current(false)
	current_index = index - 1
	_advance()

func objective_text() -> String:
	if mission == null or current_index < 0 or current_index >= mission.objectives.size():
		return ""
	return mission.objectives[current_index].text

## T-MIS-09: what the HUD shows. The step he is at while he brings something, else the objective itself.
func objective_line() -> String:
	var now := guide.line() if state == State.RUNNING else ""
	return now if now != "" else objective_text()

## The node the marker, the ring and the map lead to right now.
func guide_target() -> Node3D:
	var obj := current_objective()
	if obj == null or state != State.RUNNING or not is_instance_valid(level):
		return null
	if guide.step != MissionGuide.Step.NONE:
		return guide.car if is_instance_valid(guide.car) else null
	var path := obj.marker_path if not obj.marker_path.is_empty() else obj.target_path
	if path.is_empty() and obj.has_meta(&"uw_require_in"):
		path = NodePath(str(obj.get_meta(&"uw_require_in")))
	var n := level.get_node_or_null(path) as Node3D if not path.is_empty() else null
	return n if n != null and not n.is_queued_for_deletion() else null

func _tick_guide(force := false) -> void:
	guide.update()
	var now := objective_line()
	if force or now != _line:
		_line = now
		objective_text_changed.emit(now)

func current_objective() -> ObjectiveData:
	if mission == null or current_index < 0 or current_index >= mission.objectives.size():
		return null
	return mission.objectives[current_index]

## 0..1 progress for the HUD (objectives done / total).
func progress() -> float:
	if mission == null or mission.objectives.is_empty():
		return 0.0
	return clampf(float(current_index) / float(mission.objectives.size()), 0.0, 1.0)

func fail(reason: String) -> void:
	if state != State.RUNNING:
		return
	state = State.FAILED
	waiting = false
	fail_reason = reason
	_fail_timer = fail_delay
	_clear_talk()
	mission_failed.emit(reason)

## T-AUD-04: nothing of a try is said in the next one. Open lines, clocks and the subtitle on screen go together.
func _clear_talk() -> void:
	if VoiceOver.sabotage("leftover"):
		return
	_subtitle_queue.clear()
	_subtitle_left = 0.0
	_auto_left = 0.0
	subtitle.emit("", "")

## Restart from the last checkpoint (or the mission start).
func restart_from_checkpoint() -> void:
	if mission == null:
		return
	var idx := checkpoint_index
	state = State.RUNNING
	fail_reason = ""
	_restore_checkpoint()
	_area_grace = 3
	current_index = idx
	_hold = 0.0
	_clear_talk()
	_advance()

# --- save / load (T-SAVE-01) ----------------------------------------------------

## The current checkpoint as a JSON-compatible Dictionary (what SaveGame writes).
func export_checkpoint() -> Dictionary:
	var d := {
		"mission_id": mission.id if mission != null else "",
		"checkpoint_index": checkpoint_index,
		"elapsed": elapsed,
		"saved_unix": int(Time.get_unix_time_from_system()),
	}
	if _saved.has("player_pos"):
		d["player"] = {"pos": SaveGame.vec3_to_json(_saved["player_pos"]),
			"health": float(_saved.get("player_health", 0.0))}
	if _saved.has("car_pos"):
		d["car"] = {"pos": SaveGame.vec3_to_json(_saved["car_pos"]),
			"basis": SaveGame.basis_to_json(_saved["car_basis"]),
			"health": float(_saved.get("car_health", 0.0))}
	if _saved.has("pkg_state"):
		d["package"] = {"state": CarriedItem.State.keys()[int(_saved["pkg_state"])],
			"pos": SaveGame.vec3_to_json(_saved.get("pkg_pos", Vector3.ZERO))}
	d["dead_enemies"] = Array(_saved.get("dead_enemies", PackedStringArray()))
	return d

## Why `data` cannot be resumed ("" = it can). Checked before anything in the level is touched.
func validate_save(data: Dictionary) -> String:
	if mission == null or mission.objectives.is_empty():
		return "no MissionData"
	if String(data.get("mission_id", "")) != mission.id:
		return "save is for mission '%s', not '%s'" % [str(data.get("mission_id", "")), mission.id]
	var idx := int(data.get("checkpoint_index", -2))
	if idx < -1 or idx >= mission.objectives.size():
		return "checkpoint index %d out of range" % idx
	if idx >= 0 and not mission.objectives[idx].checkpoint:
		return "objective %d is not a checkpoint" % idx
	if not data.get("player") is Dictionary:
		return "no player state"
	var hp = data["player"].get("health", 1.0) # Older saves can omit health.
	if typeof(hp) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(hp)) or float(hp) <= 0.0:
		return "invalid player health"
	var pkg = data.get("package", {})
	if typeof(pkg) == TYPE_DICTIONARY and pkg.has("state") and not CarriedItem.State.keys().has(pkg["state"]):
		return "unknown package state '%s'" % str(pkg["state"])
	return ""

## Continue the mission from a checkpoint loaded from disk (after quitting the game). Same end
## state as restart_from_checkpoint() after a fail: objective after the checkpoint, player and
## car where they were, package where it was, gunmen killed before the checkpoint stay dead.
func resume_from_save(data: Dictionary) -> bool:
	var why := validate_save(data)
	if why != "":
		push_warning("MissionManager: save rejected (%s) - starting a new mission" % why)
		return false
	sabotage = int(OS.get_environment("UW_MISSION_SABOTAGE")) if OS.is_debug_build() and OS.get_environment("UW_MISSION_SABOTAGE") != "" else 0
	save_sabotage = SaveGame.sabotage()
	_resolve_cast()
	ally = _resolve_ally()
	_prepare_waves()
	_snapshot_initial()   # fills any state the file does not carry with the level defaults
	_import_checkpoint(data)
	elapsed = float(data.get("elapsed", 0.0))
	current_index = -1
	checkpoint_index = int(data["checkpoint_index"])
	seat_ally()
	mission_started.emit(mission)
	restart_from_checkpoint()
	return true

func _import_checkpoint(data: Dictionary) -> void:
	var p: Dictionary = data.get("player", {})
	_saved["player_pos"] = SaveGame.vec3_from_json(p.get("pos"), _saved.get("player_pos", Vector3.ZERO))
	_saved["player_health"] = float(p.get("health", player_health.max_health if player_health != null else 0.0))
	var c = data.get("car", null)
	if typeof(c) == TYPE_DICTIONARY:
		_saved["car_pos"] = SaveGame.vec3_from_json(c.get("pos"), _saved.get("car_pos", Vector3.ZERO))
		_saved["car_basis"] = SaveGame.basis_from_json(c.get("basis"), _saved.get("car_basis", Basis.IDENTITY))
		_saved["car_health"] = float(c.get("health", _saved.get("car_health", 0.0)))
	var k = data.get("package", null)
	if typeof(k) == TYPE_DICTIONARY and k.has("state"):
		_saved["pkg_state"] = CarriedItem.State.keys().find(String(k["state"]))
		_saved["pkg_pos"] = SaveGame.vec3_from_json(k.get("pos"), _saved.get("pkg_pos", Vector3.ZERO))
		_saved["pkg_vehicle"] = mission_car if _saved["pkg_state"] == CarriedItem.State.LOADED else null
		_saved["pkg_parent"] = player if _saved["pkg_state"] == CarriedItem.State.CARRIED else null
	_saved["dead_enemies"] = PackedStringArray(data.get("dead_enemies", []))

func _persist_checkpoint() -> void:
	if save_slot == "" or save_sabotage == 1:
		return
	var err := SaveGame.write(save_slot, export_checkpoint())
	if err != OK:
		push_warning("MissionManager: could not write checkpoint to %s (%s)" % [SaveGame.path(save_slot), error_string(err)])
		return
	checkpoint_persisted.emit(checkpoint_index, SaveGame.path(save_slot))

# --- per-frame ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if state == State.FAILED:
		if ask_after_fail:
			return
		_fail_timer -= delta
		if _fail_timer <= 0.0:
			restart_from_checkpoint()
		return
	_tick_subtitles(delta)
	if state != State.RUNNING:
		return
	if _area_grace > 0:
		_area_grace -= 1
	elapsed += delta
	_check_failure_conditions()
	if state != State.RUNNING:
		return
	_tick_wave_release()
	var obj := current_objective()
	if obj == null:
		return
	if waiting:
		return
	if obj.auto_seconds > 0.0:
		_auto_left -= delta
		if _auto_left <= 0.0:
			_complete_current()
			return
	if obj.hold_seconds > 0.0:
		if _requirement_met(obj):
			_hold += delta
			if _hold >= obj.hold_seconds:
				_complete_current()
		else:
			_hold = 0.0
		return
	if _requirement_pollable(obj) and _requirement_met(obj):
		_complete_current()
	if state == State.RUNNING:
		_tick_guide()

# --- objective machinery ------------------------------------------------------

func _advance() -> void:
	current_index += 1
	_hold = 0.0
	if mission == null or current_index >= mission.objectives.size():
		_finish_mission()
		return
	var obj := mission.objectives[current_index]
	_auto_left = _spoken_clock(obj)
	_collect_spawn_group(current_index, obj)
	_apply_wave_gate(obj)
	waiting = line_gate.is_valid() and line_gate.call(obj)
	if not waiting:
		_play_subtitles(obj)
	_tick_guide(true)
	objective_started.emit(current_index, obj)
	if obj.auto_seconds > 0.0 and obj.auto_seconds <= 0.0:
		_complete_current()

func _complete_current(_announce := true) -> void:
	if state != State.RUNNING or current_index < 0:
		return
	var obj := mission.objectives[current_index]
	objective_completed.emit(current_index, obj)
	_release_on_complete(obj)
	if obj.checkpoint:
		checkpoint_index = current_index
		_save_checkpoint()
		checkpoint_saved.emit(current_index)
		_persist_checkpoint()
	_advance()

func _finish_current(_announce := true) -> void:
	pass

func _finish_mission() -> void:
	if save_result.is_valid() and not save_result.call(mission):
		state = State.AWAITING_SAVE
		completion_save_failed.emit()
		return
	state = State.COMPLETED
	# A passed mission has nothing to continue: the next boot starts it fresh (T-SAVE-01).
	if save_slot != "":
		SaveGame.delete(save_slot)
	if mission != null:
		mission_completed.emit(mission, mission.reward_cash)

func retry_completion() -> bool:
	if state != State.AWAITING_SAVE:
		return false
	_finish_mission()
	return state == State.COMPLETED

## Requirement checks that can be evaluated every frame (no events).
func _requirement_pollable(obj: ObjectiveData) -> bool:
	match obj.kind:
		ObjectiveData.Kind.SURVIVE:
			return true
		ObjectiveData.Kind.ENTER_AREA, ObjectiveData.Kind.REACH, ObjectiveData.Kind.DELIVER:
			return true
	return false

func _requirement_met(obj: ObjectiveData) -> bool:
	match obj.kind:
		ObjectiveData.Kind.SURVIVE:
			# "Survive the ambush" is only done when BOTH waves are dead: the target group is
			# mission_enemies (all five), and requires_group_cleared pins the ordering to
			# wave 1 -> wave 2 as data (M01_DeadDrop.tres).
			if not obj.requires_group_cleared.is_empty() and not _group_dead(obj.requires_group_cleared):
				return false
			return _group_dead(obj.target_group)
		ObjectiveData.Kind.ENTER_AREA, ObjectiveData.Kind.REACH, ObjectiveData.Kind.DELIVER:
			return _area_occupied(obj)
		ObjectiveData.Kind.INTERACT:
			var it := _node(obj.target_path) as Interactable
			return it == null or (it.used and it.one_shot)
	return false

func _area_occupied(obj: ObjectiveData) -> bool:
	if _area_grace > 0:
		return false
	var target := _node(obj.target_path)
	# "Get in the car." targets the sedan itself, not an Area3D. Treat a vehicle target as
	# satisfied once it has a driver (design: M01 objective 1 = enter the car).
	if target is Vehicle:
		var car := target as Vehicle
		return car.driver != null
	var area := target as Area3D
	if area == null:
		return false
	if obj.kind == ObjectiveData.Kind.DELIVER and obj.requires_package:
		if package == null or not package.is_loaded():
			return false
		# the car the package is actually loaded in (open world: any car the player takes)
		var carrier_car: Node3D = package.vehicle if package.vehicle != null else mission_car
		if carrier_car != null and area.overlaps_body(carrier_car):
			return true
		return false
	if player != null and area.overlaps_body(player):
		return true
	# T-OW-02: open world - whatever the player is driving (stolen car, plane) counts
	var ride = player.get("vehicle") if player != null else null
	if ride is Node3D and is_instance_valid(ride) and area.overlaps_body(ride):
		return true
	# Player may be riding: accept the car he is driving.
	if mission_car != null and mission_car.driver != null and area.overlaps_body(mission_car):
		return true
	return false

func _group_dead(group: StringName) -> bool:
	var nodes := get_tree().get_nodes_in_group(group)
	for n in nodes:
		if n == null or not is_instance_valid(n):
			continue
		var h := _find_health(n)
		if h != null and not h.is_dead:
			return false
		if h == null and n is Node3D and (n as Node3D).is_inside_tree():
			return false
	return true

func _collect_spawn_group(index: int, obj: ObjectiveData) -> void:
	if obj.kind != ObjectiveData.Kind.SURVIVE:
		return
	var nodes: Array = []
	for n in get_tree().get_nodes_in_group(String(obj.target_group)):
		if is_instance_valid(n):
			nodes.append(n)
	spawn_groups[index] = nodes

# --- waves (T-MIS-01b) ---------------------------------------------------------

## Collect every MissionEnemy by wave at mission start and make sure none of them is live yet
## unless the mission data says so. The enemies in the level are built inactive; this is what
## keeps a *reloaded* scene honest as well.
func _prepare_waves() -> void:
	wave_groups.clear()
	waves_released.clear()
	for n in get_tree().get_nodes_in_group(&"mission_enemy"):
		var e := n as MissionEnemy
		if e == null or not is_instance_valid(e):
			continue
		var key := str(e.wave)
		if not wave_groups.has(key):
			wave_groups[key] = []
		wave_groups[key].append(e)
	if sabotage == 2:
		# Negative control: "wave 2 starts immediately". The ordering rule that wave 2 only
		# comes after wave 1 is *disabled* in the production gate, so both waves are live from
		# the first frame. The ordinary checks ("wave 2 is NOT active while wave 1 fights" and
		# "objective 4 still running after wave 1 died") must then FAIL.
		release_wave("1")
		release_wave("2")
		return
	# Wave 1 is the one that is armed by the ambush trigger; wave 2 stays cold until released.
	_deactivate_wave("1")
	_deactivate_wave("2")

## Wave keys are the bare numbers ("1", "2"); the mission data refers to them by their group
## names ("wave1", "wave2") because that is what it also uses for the node groups.
func _wave_key(id: String) -> String:
	return id.trim_prefix("wave") if id.begins_with("wave") else id


func _deactivate_wave(id: String) -> void:
	id = _wave_key(id)
	for n in wave_groups.get(id, []):
		var e := n as MissionEnemy
		if e != null and not e.is_dead():
			e.deactivate()

## Activate a wave once. Returns true if it was cold before (so callers can tell "first time").
func release_wave(id: String) -> bool:
	id = _wave_key(id)
	if waves_released.has(id):
		return false
	for n in wave_groups.get(id, []):
		var e := n as MissionEnemy
		if e != null and is_instance_valid(e) and not e.is_dead():
			e.activate()
	waves_released.append(id)
	return true

func are_wave_dead(id: String) -> bool:
	var nodes: Array = wave_groups.get(_wave_key(id), [])
	if nodes.is_empty():
		return false
	for n in nodes:
		var e := n as MissionEnemy
		if e != null and is_instance_valid(e) and not e.is_dead():
			return false
	return true

## Wave gate driven purely by the objective data:
##   hold_group    -> that wave is NOT live while this objective runs
##   release_group -> this wave is released when this objective *completes*
func _apply_wave_gate(obj: ObjectiveData) -> void:
	if obj == null:
		return
	# Objective 4 ("Survive the ambush") must not start with wave 2 already walking around:
	# re-assert the hold in case something (a checkpoint restore, a test) revived it.
	if not obj.hold_group.is_empty():
		var hold := String(obj.hold_group)
		if not waves_released.has(hold) and sabotage != 2:
			_deactivate_wave(hold)
	elif obj.kind == ObjectiveData.Kind.SURVIVE:
		# The ambush objective arms wave 1 the moment it starts.
		release_wave("1")
	if not obj.release_group.is_empty():
		release_wave(String(obj.release_group))

## The sequencing BETWEEN waves is also data: the SURVIVE objective holds wave 2 and names
## wave 1 as `requires_group_cleared`, so wave 2 goes live the moment wave 1 is wiped out -
## not when the objective completes (which needs both waves dead).
func _tick_wave_release() -> void:
	var obj := current_objective()
	if obj == null or obj.hold_group.is_empty() or obj.requires_group_cleared.is_empty():
		return
	var hold := String(obj.hold_group)
	if waves_released.has(hold):
		return
	if _group_dead(obj.requires_group_cleared):
		release_wave(hold)


func _release_on_complete(obj: ObjectiveData) -> void:
	if obj == null or obj.release_group.is_empty():
		return
	release_wave(String(obj.release_group))

# --- ally (T-MIS-01b) ----------------------------------------------------------

## Marco starts in the passenger seat. He is invulnerable in M1 and never targets Jason.
func _resolve_ally() -> AllyCompanion:
	for n in get_tree().get_nodes_in_group(&"marco"):
		var a := n as AllyCompanion
		if a != null:
			return a
	return null

func seat_ally() -> bool:
	if ally == null:
		ally = _resolve_ally()
	if ally == null or mission_car == null:
		return false
	if sabotage == 3:
		# Negative control: Marco becomes killable. The real checks look at
		# DamageReceiver.invulnerable / take a shot and expect him to survive.
		if ally.health != null:
			ally.health.invulnerable = false
	else:
		if ally.health != null:
			ally.health.invulnerable = true
	ally_seated = ally.board(mission_car)
	return ally_seated

## Marco gets out with Jason once the car stops at the garage and rejoins after the package is
## picked up. Called by the mission flow (NOT on a timer) at the objectives that say so.
func unseat_ally() -> bool:
	if ally == null or not ally_seated or mission_car == null:
		return false
	var at := mission_car.get_socket(&"SOCKET_Exit_Right")
	var xf := mission_car.global_transform
	if at != null:
		xf = at.global_transform
	mission_car.leave_passenger()
	ally.unboard(mission_car, Transform3D(Basis(Vector3.UP, xf.basis.get_euler().y), xf.origin))
	ally_seated = false
	return true

# --- interaction entry point --------------------------------------------------

## Called by the player (or tests) when the interact action is pressed.
func try_interact(by: Node3D) -> bool:
	if state != State.RUNNING or by == null or by != player:
		return false
	if by is PlayerController and not by.can_use_on_foot():
		return false
	var obj := current_objective()
	if obj == null or obj.kind != ObjectiveData.Kind.INTERACT:
		return _try_nearest_interactable(by)
	var it := _node(obj.target_path) as Interactable
	var remote := OS.is_debug_build() and OS.get_environment("UW_PAD_SABOTAGE") == "range"
	if it != null and (remote or it.global_position.distance_to(by.global_position) <= INTERACT_REACH) and it.try_interact(by):
		_on_interacted(it, by)
		return true
	return _try_nearest_interactable(by)

## What the interact action would use for the objective right now, null without it. The hint asks this (T-MIS-09).
func interactable_in_reach() -> Interactable:
	var obj := current_objective()
	if state != State.RUNNING or obj == null or obj.kind != ObjectiveData.Kind.INTERACT or not is_instance_valid(player):
		return null
	if player is PlayerController and not (player as PlayerController).can_use_on_foot():
		return null
	var it := _node(obj.target_path) as Interactable
	return it if it != null and it.can_interact(player) and it.global_position.distance_to(player.global_position) <= _reach() else null

func _reach() -> float:
	return INTERACT_REACH

func _try_nearest_interactable(by: Node3D) -> bool:
	var best: Interactable = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group(&"interactables"):
		var it := n as Interactable
		if it == null or not it.can_interact(by):
			continue
		var d := it.global_position.distance_to(by.global_position)
		if d < best_d and d <= INTERACT_REACH:
			best_d = d
			best = it
	if best != null and best.try_interact(by):
		_on_interacted(best, by)
		return true
	return false

func _on_interacted(it: Interactable, by: Node3D) -> void:
	# The M01 package: an Interactable on the same node as a CarriedItem.
	var item := it.get_parent() as CarriedItem
	if item == null:
		item = it.get_node_or_null("..") as CarriedItem
	if item == null:
		for n in get_tree().get_nodes_in_group(&"mission_items"):
			var ci := n as CarriedItem
			if ci != null and ci.global_position.distance_to(it.global_position) <= 2.0:
				item = ci
				break
	if item != null:
		item.pick_up(by)
		if item == package or package == null:
			package = item
			_wire_package()
	_check_interact_objective()

func _check_interact_objective() -> void:
	var obj := current_objective()
	if obj != null and obj.kind == ObjectiveData.Kind.INTERACT:
		var it := _node(obj.target_path) as Interactable
		if it == null or it.used:
			_complete_current()

# --- failures -----------------------------------------------------------------

func _check_failure_conditions() -> void:
	if player_health != null and player_health.is_dead:
		fail("Jason died")
		return
	if package != null:
		if package.health != null and package.health.is_dead:
			fail("Package destroyed")
			return
		# "Left > 60 m behind" (Docs/Missions/M01_DeadDrop.md): once the crate has been picked up
		# it has to stay with the player. While carried it is parented to him; while loaded it
		# rides in the car; if he drops it or drives off without it, the mission fails.
		if package.is_held():
			_package_ever_held = true
		if _package_ever_held:
			var ref: Node3D = package.vehicle if package.is_loaded() else player
			if is_instance_valid(ref) and package.global_position.distance_to(ref.global_position) > package_stray_distance:
				fail("Package left behind")
				return
	if mission_car != null and mission_car.health <= 0.0:
		fail("Sedan destroyed")
		return
	# T-MIS-09: any car may carry it. One that is gone or a wreck used to leave the mission without an end.
	if is_instance_valid(package) and package.is_loaded() and package.vehicle != mission_car:
		if not is_instance_valid(package.vehicle) or (package.vehicle is Vehicle and (package.vehicle as Vehicle).is_wrecked()):
			fail("Cargo vehicle lost")
			return
	_check_rolled_over()

const ROLLED_OVER := 4.0                 # s on its roof or side before the try ends
var _lying := 0.0
var _tipped: Variant                     # the car that ended the try, set back on its wheels with the retry

## T-MIS-10: nobody gets into a car on its roof or side again (CarTakeover). With Jason outside the try ends. A step
## that runs by itself (a talk, the outro) needs no car, there the clock waits.
func _check_rolled_over() -> void:
	var cargo_car: Variant = package.vehicle if is_instance_valid(package) and package.is_loaded() else null
	var why := ""
	if _left_lying(mission_car):
		why = "Car rolled over"
	elif _left_lying(cargo_car):
		why = "Cargo car rolled over"
	if why == "" or OS.is_debug_build() and OS.get_environment("UW_CHECKPOINT_SABOTAGE") == "lying":
		_lying = 0.0
		return
	if current_objective() != null and current_objective().auto_seconds <= 0.0:
		_lying += get_physics_process_delta_time()
	if _lying >= ROLLED_OVER:
		_lying = 0.0
		_tipped = mission_car if why == "Car rolled over" else cargo_car
		fail(why)

func _left_lying(car: Variant) -> bool:                  # Variant: it may be freed by now
	return is_instance_valid(car) and car is Vehicle and car.global_basis.y.y < CarTakeover.UPRIGHT and is_instance_valid(player) and player.get("vehicle") != car

# --- checkpoints --------------------------------------------------------------

func _snapshot_initial() -> void:
	_saved.clear()
	if is_instance_valid(mission_aircraft):
		_saved["runway"] = mission_aircraft.global_transform
	_saved["player_pos"] = player.global_position if player != null else Vector3.ZERO
	# Enemies respawn on a retry. Carrying ammunition losses across attempts
	# can leave a mandatory fight with no rounds and no way to reload.
	if player != null:
		var inventory := player.get_node_or_null("WeaponController") as PlayerWeaponController
		if inventory != null:
			_saved["inventory"] = inventory.to_save()
	# B-M01-05 (T-BUILD-02): the garage checkpoint is written while Jason sits in the car. His
	# seat position restored as an on-foot position put his body INSIDE the car body - physics
	# depenetration then launched the sedan ("Sedan destroyed" fail loop). Restore him at the
	# driver's exit socket instead.
	if player != null and mission_car != null and player.get("vehicle") == mission_car:
		var sock := mission_car.get_socket(&"SOCKET_Exit_Left")
		if sock != null:
			_saved["player_pos"] = sock.global_position + Vector3(0, 0.1, 0)
	if player_health != null:
		_saved["player_health"] = player_health.health
	if mission_car != null:
		_saved["car_pos"] = mission_car.global_position
		_saved["car_basis"] = mission_car.global_transform.basis
		_saved["car_health"] = mission_car.health
	if package != null:
		_saved["pkg_state"] = package.state
		_saved["pkg_pos"] = package.global_position
		_saved["pkg_parent"] = package.carrier
		_saved["pkg_vehicle"] = package.vehicle
	# T-SAVE-01: gunmen already dead at the checkpoint stay dead on a restart (the M01 checkpoint
	# after the pickup is taken with the garage cleared). Paths are relative to the level.
	var dead := PackedStringArray()
	for n in get_tree().get_nodes_in_group(&"mission_enemy"):
		var e := n as MissionEnemy
		if e != null and is_instance_valid(e) and e.is_dead() and level != null and level.is_ancestor_of(e):
			dead.append(String(level.get_path_to(e)))
	_saved["dead_enemies"] = dead

func _save_checkpoint() -> void:
	_snapshot_initial()

func _restore_checkpoint() -> void:
	if is_instance_valid(mission_aircraft) and _saved.has("runway"):
		if not (OS.is_debug_build() and OS.get_environment("UW_AIR_SABOTAGE") == "retry"):
			mission_aircraft.reset_on_runway(_saved["runway"])
	# Died behind the wheel: take Jason out of the car first (B-M01-05).
	if mission_car != null and player != null and mission_car.driver == player:
		mission_car.eject_driver()
	if player != null and _saved.has("player_pos"):
		player.global_position = _saved["player_pos"]
		if "velocity" in player:
			player.set("velocity", Vector3.ZERO)
	if player_health != null:
		# Reset once, so the HUD and listeners never see a spurious full heal.
		var refill := OS.is_debug_build() and OS.get_environment("UW_CAMPAIGN_SABOTAGE") == "refill"
		player_health.reset(0.0 if refill else float(_saved.get("player_health", 0.0)))
	if player != null and player.has_method("revive"):
		player.revive()
	if player != null and _saved.has("inventory"):
		var inventory := player.get_node_or_null("WeaponController") as PlayerWeaponController
		var depleted := OS.is_debug_build() and OS.get_environment("UW_CAMPAIGN_SABOTAGE") == "depleted"
		if inventory != null and not depleted:
			inventory.from_save(_saved["inventory"])
	if mission_car != null:
		if _saved.has("car_pos"):
			mission_car.global_transform = _on_wheels(Transform3D(_saved["car_basis"], _saved["car_pos"]))
			# T-QA-28: put back, not stopped by a wall. A fast car took crash damage here and the retry failed at once.
			mission_car.roll_on(Vector3.ZERO)
			mission_car.angular_velocity = Vector3.ZERO
			CheckpointWorld.hold(mission_car)
		_mend(mission_car)
		if WorldEdge.sabotage("crash"):      # a speed jump alone costs nothing since T-VEH-09: the control wrecks it outright
			mission_car.take_damage(mission_car.data.max_health)
	if is_instance_valid(_tipped) and _tipped != mission_car and _tipped.global_basis.y.y < CarTakeover.UPRIGHT:
		_tipped.global_transform = _on_wheels(_tipped.global_transform)
		_tipped.roll_on(Vector3.ZERO)
		_tipped.angular_velocity = Vector3.ZERO
		CheckpointWorld.hold(_tipped)
		_mend(_tipped)
	_tipped = null
	_restore_package()
	# A failed delivery can roll back to before pickup, across town from the
	# package. Distance checks must follow the restored attempt, not the failed one.
	if not (OS.is_debug_build() and OS.get_environment("UW_CAMPAIGN_SABOTAGE") == "stray"):
		_package_ever_held = is_instance_valid(package) and package.is_held()
	_revive_enemies()
	# Waves go back to their pre-ambush state; Marco back into the car.
	_prepare_waves()
	if not ally_seated:
		seat_ally()
	package = _find_package()
	_wire_package()

## The step may have been reached while the car lay on its roof. It comes back on its wheels, there.
func _on_wheels(at: Transform3D) -> Transform3D:
	if at.basis.y.y > 0.8 or OS.is_debug_build() and OS.get_environment("UW_CHECKPOINT_SABOTAGE") == "lying_back":
		return at
	var down := PhysicsRayQueryParameters3D.create(at.origin + Vector3.UP * 0.5, at.origin + Vector3.DOWN * 4.0, 1)
	var ground := player.get_world_3d().direct_space_state.intersect_ray(down)
	return Transform3D(Basis(Vector3.UP, atan2(at.basis.z.x, at.basis.z.z)), ground.get("position", at.origin) + Vector3.UP * 0.15)

func _mend(car: Vehicle) -> void:
	car.repair()                             # T-MIS-10: nobody goes on with a car that is about to give up; T-VEH-09: smoke, fire and soot go too
	var fire := CarFire.of(car)
	if fire != null and not fire.burnt:
		car.remove_child(fire)
		fire.queue_free()

## T-SAVE-01 / B-M01-09: put the package back into the state the checkpoint saw. Before this the crate
## always went back onto the bench with its Interactable already used - after dying with the
## package in his hands Jason could neither pick it up again nor deliver it (soft lock, B-M01-09).
func _restore_package() -> void:
	if package == null:
		package = _find_package()
	if package == null:
		return
	package.reset_item()
	var interact := package.get_node_or_null("Interact") as Interactable
	var st := int(_saved.get("pkg_state", CarriedItem.State.ON_GROUND))
	if save_sabotage == 2:
		return    # negative control: the old "always back on the bench" restore
	match st:
		CarriedItem.State.CARRIED:
			if player != null:
				package.pick_up(player)
			if interact != null:
				interact.used = true
		CarriedItem.State.LOADED:
			if mission_car != null:
				package.load_into(mission_car)
			if interact != null:
				interact.used = true
		_:
			if interact != null:
				interact.reset()

func _revive_enemies() -> void:
	var dead: PackedStringArray = _saved.get("dead_enemies", PackedStringArray())
	var seen := {}
	for idx in spawn_groups.keys():
		for n in spawn_groups[idx]:
			_restore_enemy(n, dead, seen)
	for key in wave_groups.keys():
		for n in wave_groups[key]:
			_restore_enemy(n, dead, seen)

func _restore_enemy(n: Node, dead: PackedStringArray, seen: Dictionary) -> void:
	if not is_instance_valid(n) or seen.has(n):
		return
	seen[n] = true
	if level != null and level.is_ancestor_of(n) and dead.has(String(level.get_path_to(n))):
		var e := n as MissionEnemy
		if e != null and not e.is_dead() and e.health != null:
			# Loaded from disk into a fresh level: this gunman died before the checkpoint.
			e.deactivate()
			var info := DamageInfo.new()
			info.amount = 1.0e6
			e.health.apply_damage(info)
		return
	_reset_enemy(n)

func _reset_enemy(n: Node) -> void:
	if not is_instance_valid(n):
		return
	if n.has_method("reset_to_spawn") and sabotage != 4:
		n.reset_to_spawn()    # UW_MISSION_SABOTAGE=4: the old "revive in place" (B-M01-08)
	elif n.has_method("revive"):
		n.revive()

# --- wiring helpers -----------------------------------------------------------

func _resolve_cast() -> void:
	var players := get_tree().get_nodes_in_group(PLAYER_GROUP)
	if not players.is_empty():
		player = players[0] as Node3D
		if player != null:
			player_health = player.get_node_or_null("Health") as DamageReceiver
	# T-OW-02: in the open world every traffic / parked car is in "vehicles"; a mission that
	# brings its own car tags it "mission_car" (M01's level has exactly one car, unchanged)
	var cars := get_tree().get_nodes_in_group(&"mission_car")
	if cars.is_empty() and mission_aircraft == null:
		cars = get_tree().get_nodes_in_group(VEHICLE_GROUP)
	if not cars.is_empty():
		mission_car = cars[0] as Vehicle
	package = _find_package()
	_wire_package()
	if player != null and player_health != null:
		if not player_health.died.is_connected(_on_player_died):
			player_health.died.connect(_on_player_died)

func _find_package() -> CarriedItem:
	for n in get_tree().get_nodes_in_group(&"mission_items"):
		var ci := n as CarriedItem
		if ci != null:
			return ci
	return null

func _wire_package() -> void:
	if package == null:
		return
	if package.health != null and not package.health.died.is_connected(_on_package_died):
		package.health.died.connect(_on_package_died)

func _on_player_died(_info: DamageInfo) -> void:
	if state == State.RUNNING:
		fail("Jason died")

func _on_package_died(_info: DamageInfo) -> void:
	if state == State.RUNNING:
		fail("Package destroyed")

func _find_health(n: Node) -> DamageReceiver:
	if n is DamageReceiver:
		return n as DamageReceiver
	var h := n.get_node_or_null("Health") as DamageReceiver
	if h != null:
		return h
	for c in n.get_children():
		if c is DamageReceiver:
			return c as DamageReceiver
	return null

func _node(path: NodePath) -> Node:
	if path.is_empty() or level == null:
		return null
	return level.get_node_or_null(path)

func say_now() -> void:
	if not waiting:
		return
	waiting = false
	if state == State.RUNNING and current_objective() != null:
		_play_subtitles(current_objective())

func _play_subtitles(obj: ObjectiveData) -> void:
	if obj.subtitles.is_empty():
		return
	for line in obj.subtitles:
		_subtitle_queue.append(line)
	if _subtitle_left <= 0.0 and not _subtitle_queue.is_empty():
		_show_next_subtitle()

## T-AUD-04: a line stands as long as the data says, and never shorter than it is spoken.
static func line_seconds(line: Dictionary) -> float:
	return maxf(float(line.get("seconds", 2.5)), VoiceOver.hold(String(line.get("speaker", "")), String(line.get("text", ""))))

## The clock of a timed objective waits for its spoken lines, and for those still open from the one before.
func _spoken_clock(obj: ObjectiveData) -> float:
	if obj.auto_seconds <= 0.0:
		return obj.auto_seconds
	var written := 0.0
	var spoken := 0.0
	var voices := 0.0
	for line in obj.subtitles:
		written += float(line.get("seconds", 2.5))
		spoken += line_seconds(line)
		voices += VoiceOver.hold(String(line.get("speaker", "")), String(line.get("text", "")))
	if voices <= 0.0:                    # nobody has a voice: the clock of the data
		return obj.auto_seconds
	var open := maxf(_subtitle_left, 0.0)
	for line in _subtitle_queue:
		open += line_seconds(line)
	return maxf(obj.auto_seconds + spoken - written, open + spoken)

func _show_next_subtitle() -> void:
	if _subtitle_queue.is_empty():
		return
	var line: Dictionary = _subtitle_queue.pop_front()
	_subtitle_left = line_seconds(line)
	subtitle.emit(String(line.get("speaker", "")), String(line.get("text", "")))

## T-MIS-08: on to the next line of a conversation, or past all of them. The clock of the objective loses the time
## that was not spoken; after the last line the conversation is over. Only objectives with a clock can be cut short.
func skip_lines(all := false) -> void:
	var obj := current_objective()
	if state != State.RUNNING or waiting or obj == null or obj.auto_seconds <= 0.0:
		return
	if all or _subtitle_queue.is_empty():
		_subtitle_queue.clear()
		_subtitle_left = 0.0
		subtitle.emit("", "")
		_complete_current()
		return
	_auto_left -= maxf(_subtitle_left, 0.0)
	_show_next_subtitle()
	var rest := _subtitle_left
	for line in _subtitle_queue:
		rest += line_seconds(line)
	_auto_left = maxf(_auto_left, rest)

func _tick_subtitles(delta: float) -> void:
	if _subtitle_left <= 0.0:
		return
	_subtitle_left -= delta
	if _subtitle_left <= 0.0:
		if not _subtitle_queue.is_empty():
			_show_next_subtitle()
		elif sabotage != 5:
			# B-UI-02 (T-BUILD-02): clear the line when the call is over - it used to stay on
			# screen for the rest of the mission. UW_MISSION_SABOTAGE=5 = the old behaviour.
			subtitle.emit("", "")
