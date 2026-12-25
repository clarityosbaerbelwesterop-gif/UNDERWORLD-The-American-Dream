# UNDERWORLD - checkpoint save/load tests (T-SAVE-01, TD-035).
#
#   UW_SAVE_DIR=$(mktemp -d) godot --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_save.gd
#
# Drives the REAL level and the REAL shipping entry scene:
#   1. SaveGame file format: round trip, atomic write, missing / corrupt / foreign files rejected
#   2. M01 writes its checkpoints to disk (garage arrival, after the pickup) with player, car,
#      package and the dead gunmen
#   3. Quit + continue: a fresh level resumes from the file at the objective after the checkpoint,
#      package still in Jason's hands, garage still cleared, and the mission can be FINISHED from
#      there; the passed mission deletes the save
#   4. Dying after the pickup (in-memory restart) keeps the package with Jason (was a soft lock)
#   5. Invalid saves are rejected before anything in the level changes
#   6. GameBoot continues from the autosave, starts fresh on a corrupt file and on --new-game
#   7. A second Godot PROCESS (the game started again after quitting) continues from the file
#
# Negative controls (corrupt the production code path; the ordinary checks below must FAIL):
#   UW_SAVE_SABOTAGE=1  MissionManager never writes the checkpoint to disk
#   UW_SAVE_SABOTAGE=2  restoring a checkpoint ignores the package state (crate back on the bench)
#   UW_SAVE_SABOTAGE=3  SaveGame.read() skips the checksum (tampered/corrupt files load)
#   UW_SAVE_SABOTAGE=4  SaveGame.write() skips verification of the closed temporary file
#   UW_CAMPAIGN_SABOTAGE=mixed  campaign opens the standalone checkpoint
#   UW_CAMPAIGN_SABOTAGE=refill  checkpoint retries always restore full health
#   UW_CAMPAIGN_SABOTAGE=early / repay  delete checkpoint on failure / pay a committed flag twice
extends SceneTree

const PAD := preload("res://Tests/tools/demo_pad.gd")
const LEVEL := "res://Scenes/Levels/LA_CallowayAve.tscn"
const HZ := 60.0
const WATCHDOG := 60 * 400
const SLOT := "test_m01"

var failures: Array[String] = []
var _frames := 0
var _done := false

var level: Node3D
var mm: MissionManager
var player: PlayerController
var car: Vehicle
var pkg: CarriedItem
var saved_cp5: Dictionary = {}

func check(cond: bool, msg: String) -> void:
	if cond:
		print("[GPTEST][PASS] ", msg)
	else:
		print("[GPTEST][FAIL] ", msg)
		failures.append(msg)

func _initialize() -> void:
	_run()

func _process(_d: float) -> bool:
	_frames += 1
	if _frames > WATCHDOG and not _done:
		print("[GPTEST][FAIL] watchdog")
		quit(1)
	return false

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func seconds(s: float) -> void:
	await frames(int(round(s * HZ)))

func _run() -> void:
	print("[GPTEST] == T-SAVE-01 checkpoint save/load (UW_SAVE_SABOTAGE=%s, dir %s)" % [
		OS.get_environment("UW_SAVE_SABOTAGE"), SaveGame.save_dir()])
	check(OS.get_environment("UW_SAVE_DIR") != "", "test runs in a scratch save dir (UW_SAVE_DIR), never in the player's user://")
	_clean()
	test_file_format()
	test_failed_writes()
	await test_checkpoints_written()
	await test_quit_and_continue()
	await test_death_after_pickup_keeps_package()
	await test_invalid_saves_rejected()
	await test_game_boot_continue()
	test_second_process()
	await test_campaign_checkpoint()
	if not saved_cp5.is_empty():
		await test_campaign_reward()
	_clean()
	_done = true
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[GPTEST]   - ", f)
		quit(1)

func _clean() -> void:
	for s in [SLOT, "autosave", "fmt", "bad"]:
		SaveGame.delete(s)

# --- fixture ------------------------------------------------------------------

func load_level(slot := SLOT) -> void:
	level = (load(LEVEL) as PackedScene).instantiate()
	root.add_child(level)
	await frames(3)
	mm = level.get_node("MissionManager") as MissionManager
	mm.save_slot = slot
	player = level.get_node("Player") as PlayerController
	car = level.get_node("VH_Sedan_01") as Vehicle
	pkg = level.get_node("Mission/Pickup_Package") as CarriedItem

func unload() -> void:
	level.queue_free()
	await frames(3)

func board_car() -> bool:
	player.global_position = car.get_socket(&"SOCKET_Exit_Left").global_position
	await frames(2)
	var ok := car.enter(player)
	await seconds(car.enter_duration() + 0.1)
	return ok and car.driver == player

func leave_car() -> void:
	car.request_exit()
	await seconds(car.exit_duration() + 0.6)

func kill_all_enemies() -> void:
	for guard in 4:
		for n in get_nodes_in_group("mission_enemies"):
			var e := n as MissionEnemy
			if e != null and not e.is_dead() and e.health != null:
				e.health.apply_damage(_damage(1000.0))
		await frames(12)
		if _dead_enemies() == get_nodes_in_group("mission_enemy").size():
			return

func _dead_enemies() -> int:
	var c := 0
	for n in get_nodes_in_group("mission_enemy"):
		if (n as MissionEnemy).is_dead():
			c += 1
	return c

func _active_enemies() -> int:
	var c := 0
	for n in get_nodes_in_group("mission_enemy"):
		var e := n as MissionEnemy
		if e.is_active() and not e.is_dead():
			c += 1
	return c

func _damage(amount: float) -> DamageInfo:
	var info := DamageInfo.new()
	info.amount = amount
	return info

## Plays M01 from the start up to the checkpoint after the pickup (objective 6 running).
func play_to_pickup(check_cp2 := false) -> void:
	var car_at_cp := {}
	mm.checkpoint_persisted.connect(func(i: int, _p: String) -> void: car_at_cp[i] = car.global_position)
	mm.start()
	await seconds(8.5)
	await board_car()
	car.global_position = level.get_node("Mission/Area_GarageArrival").global_position
	car.linear_velocity = Vector3.ZERO
	await frames(8)
	if check_cp2:
		check(mm.checkpoint_index == 2, "checkpoint 2 reached (garage arrival)")
		var d := SaveGame.read(SLOT)
		check(SaveGame.exists(SLOT) and int(d.get("checkpoint_index", -9)) == 2,
			"garage-arrival checkpoint written to disk (%s, index %s)" % [SaveGame.path(SLOT), str(d.get("checkpoint_index", "-"))])
		check(not FileAccess.file_exists(SaveGame.path(SLOT) + ".tmp"), "atomic write: no .tmp left behind")
		var cp := SaveGame.vec3_from_json(d.get("car", {}).get("pos"), Vector3.INF)
		var at: Vector3 = car_at_cp.get(2, Vector3.INF)
		check(cp.distance_to(at) < 0.01, "saved car position = car at the moment of the checkpoint (%.3f m)" % cp.distance_to(at))
		var pp := SaveGame.vec3_from_json(d.get("player", {}).get("pos"), Vector3.INF)
		check(pp.distance_to(car.get_socket(&"SOCKET_Exit_Left").global_position) < 0.3,
			"saved player position is the driver's exit socket, not the seat (B-M01-05)")
		check(String(d.get("package", {}).get("state", "")) == "ON_GROUND", "package on the bench at checkpoint 2")
		check((d.get("dead_enemies", [-1]) as Array).is_empty(), "no dead gunmen at checkpoint 2")
	await leave_car()
	player.global_position = level.get_node("Mission/Area_GarageInside").global_position
	await frames(6)
	await kill_all_enemies()
	await frames(8)
	player.global_position = pkg.global_position + Vector3(0, -1.0, 0.9)
	await frames(3)
	player.health.health = 47.5 # Wounded at the pickup, independent of the gunmen's aim.
	mm.try_interact(player)
	await frames(6)

# --- 1. file format -------------------------------------------------------------

func test_file_format() -> void:
	print("[GPTEST] == SaveGame file format")
	var data := {"mission_id": "M01_DeadDrop", "checkpoint_index": 5, "elapsed": 123.25,
		"player": {"pos": [1.5, 0.0, -2.25], "health": 80.0}, "dead_enemies": ["A", "B"]}
	check(SaveGame.write("fmt", data) == OK, "write() returns OK")
	check(SaveGame.exists("fmt"), "slot exists after write")
	var back := SaveGame.read("fmt")
	check(int(back.get("checkpoint_index", -1)) == 5 and String(back.get("mission_id", "")) == "M01_DeadDrop"
		and is_equal_approx(float(back.get("elapsed", 0.0)), 123.25)
		and SaveGame.vec3_from_json(back["player"]["pos"]).is_equal_approx(Vector3(1.5, 0.0, -2.25))
		and (back.get("dead_enemies", []) as Array).size() == 2,
		"round trip keeps every value")
	var b := Basis(Vector3.UP, 0.7) * Basis(Vector3.RIGHT, 0.1)
	check(SaveGame.basis_from_json(SaveGame.basis_to_json(b)).is_equal_approx(b.orthonormalized()), "basis round trip")
	check(SaveGame.read("does_not_exist").is_empty(), "missing slot -> {}")
	check(SaveGame.write("../escape", data) != OK and SaveGame.write("", data) != OK, "slot names cannot leave the save dir")
	# Tampered payload: still valid JSON, still a plausible save (other checkpoint), checksum stale.
	var text := FileAccess.get_file_as_string(SaveGame.path("fmt"))
	var w: Dictionary = JSON.parse_string(text)
	w["payload"] = String(w["payload"]).replace("\"checkpoint_index\":5", "\"checkpoint_index\":2")
	check(String(w["payload"]).contains("\"checkpoint_index\":2"), "tamper fixture changed the payload")
	_write_raw("bad", JSON.stringify(w))
	check(SaveGame.read("bad").is_empty(), "tampered file (checksum mismatch) is rejected")
	_write_raw("bad", text.substr(0, text.length() / 2))
	check(SaveGame.read("bad").is_empty(), "truncated file is rejected")
	w = JSON.parse_string(text)
	w["version"] = SaveGame.VERSION + 1
	_write_raw("bad", JSON.stringify(w))
	check(SaveGame.read("bad").is_empty(), "file from another save version is rejected")
	SaveGame.delete("fmt")
	SaveGame.delete("bad")
	check(not SaveGame.exists("fmt"), "delete() removes the slot")

func _write_raw(slot: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(SaveGame.save_dir())
	var f := FileAccess.open(SaveGame.path(slot), FileAccess.WRITE)
	f.store_string(text)
	f.close()

func _truncate_temp(tmp: String) -> void:
	var f := FileAccess.open(tmp, FileAccess.READ_WRITE)
	check(f != null and f.get_length() > 1 and f.resize(f.get_length() - 1) == OK,
		"simulate a missing last byte after a successful buffered write")
	if f != null:
		f.close()

func test_failed_writes() -> void:
	var slot := "fmt"
	var tmp := SaveGame.path(slot) + ".tmp"
	var old := {"cash": 2000, "name": "München 🚕"}
	var next := {"cash": 4500, "name": old.name}
	check(SaveGame.write(slot, old) == OK and SaveGame.read(slot).get("name") == old.name,
		"multibyte UTF-8 save survives verification")
	var original := _hash(slot)
	var stale := FileAccess.get_file_as_bytes(SaveGame.path(slot))
	if OS.has_feature("linux"):
		var dir := DirAccess.open(SaveGame.save_dir())
		var linked := dir.create_link(ProjectSettings.globalize_path(SaveGame.path(slot)), ProjectSettings.globalize_path(tmp))
		check(linked == OK and FileAccess.file_exists(tmp) and SaveGame.write(slot, next) != OK and _hash(slot) == original,
			"a temporary link to the live slot cannot truncate the previous save")
		if linked == OK:
			DirAccess.remove_absolute(tmp)
	SaveGame.debug_before_verify = _truncate_temp
	var result := SaveGame.write(slot, next)
	SaveGame.debug_before_verify = Callable()
	check(result == ERR_FILE_CORRUPT and _hash(slot) == original and not FileAccess.file_exists(tmp),
		"short write is rejected, previous slot intact, temporary file removed")
	# Replace the new bytes with equally long, valid JSON carrying a different valid checksum.
	SaveGame.debug_before_verify = func(file: String) -> void:
		var f := FileAccess.open(file, FileAccess.READ_WRITE)
		check(f != null and f.get_length() == stale.size() and f.store_buffer(stale),
			"simulate a stale but valid save of the same size")
		if f != null:
			f.close()
	result = SaveGame.write(slot, next)
	SaveGame.debug_before_verify = Callable()
	check(result == ERR_FILE_CORRUPT and _hash(slot) == original and not FileAccess.file_exists(tmp),
		"a different valid save cannot be acknowledged as the requested update")
	check(SaveGame.write(slot, next) == OK and SaveGame.read(slot).get("cash") == 4500,
		"clean retry replaces the old slot")
	SaveGame.delete(slot)
	SaveGame.debug_before_verify = func(file: String) -> void:
		check(DirAccess.remove_absolute(file) == OK, "temporary file disappears before reopen")
	result = SaveGame.write(slot, next)
	SaveGame.debug_before_verify = Callable()
	check(result != OK and not SaveGame.exists(slot), "failed first save leaves no slot")
	check(DirAccess.make_dir_absolute(SaveGame.path(slot)) == OK, "block final rename with a directory")
	check(SaveGame.write(slot, next) != OK and DirAccess.dir_exists_absolute(SaveGame.path(slot))
		and not FileAccess.file_exists(tmp), "rename failure removes only the temporary file")
	DirAccess.remove_absolute(SaveGame.path(slot))

# --- 2. checkpoints written -----------------------------------------------------

func test_checkpoints_written() -> void:
	print("[GPTEST] == M01 writes its checkpoints to disk")
	await load_level()
	await play_to_pickup(true)
	check(mm.current_index == 6 and pkg.is_carried(), "package picked up, objective 6 running")
	var d := SaveGame.read(SLOT)
	check(int(d.get("checkpoint_index", -9)) == 5, "pickup checkpoint written to disk (index %s)" % str(d.get("checkpoint_index", "-")))
	check(String(d.get("package", {}).get("state", "")) == "CARRIED", "saved package state CARRIED (%s)" % str(d.get("package", {}).get("state", "-")))
	var n_enemies := get_nodes_in_group("mission_enemy").size()
	check(n_enemies == 5 and (d.get("dead_enemies", []) as Array).size() == n_enemies,
		"all %d gunmen saved as dead (%d)" % [n_enemies, (d.get("dead_enemies", []) as Array).size()])
	check(String(d.get("mission_id", "")) == "M01_DeadDrop", "save names the mission")
	check(is_equal_approx(float(d.get("player", {}).get("health", 0)), 47.5), "checkpoint stores fractional health")
	saved_cp5 = d
	await unload()

# --- 3. quit + continue ---------------------------------------------------------

func test_quit_and_continue() -> void:
	print("[GPTEST] == quit, load a fresh level, continue from the file, finish M01")
	await load_level()
	check(mm.state == MissionManager.State.IDLE and _dead_enemies() == 0 and not pkg.is_carried(), "fresh level: nothing carried over in memory")
	var d := SaveGame.read(SLOT)
	check(not d.is_empty(), "save file readable after the level was freed")
	var ok := mm.resume_from_save(d)
	await frames(6)
	check(ok and mm.state == MissionManager.State.RUNNING, "resume_from_save() accepted the file")
	check(is_equal_approx(player.health.health, 47.5), "continue restores checkpoint health")
	check(mm.checkpoint_index == 5 and mm.current_index == 6, "continues at objective 6 'Deliver' (cp %d, obj %d)" % [mm.checkpoint_index, mm.current_index])
	check(mm.objective_text() == "Deliver the package to the warehouse.", "HUD objective after continue: %s" % mm.objective_text())
	check(pkg.is_carried() and pkg.carrier == player, "package is in Jason's hands again (state %s)" % CarriedItem.State.keys()[pkg.state])
	var pp := SaveGame.vec3_from_json(d.get("player", {}).get("pos"), Vector3.INF)
	check(player.global_position.distance_to(pp) < 0.5, "Jason at the saved position (%.2f m)" % player.global_position.distance_to(pp))
	var cp := SaveGame.vec3_from_json(d.get("car", {}).get("pos"), Vector3.INF)
	check(car.global_position.distance_to(cp) < 0.5, "sedan at the saved position (%.2f m)" % car.global_position.distance_to(cp))
	check(_dead_enemies() == 5 and _active_enemies() == 0, "garage stays cleared: %d dead, %d active" % [_dead_enemies(), _active_enemies()])
	check(SaveGame.exists(SLOT), "save still on disk while the mission runs")
	# Finish the mission from the loaded state: get in (the crate goes into the boot), drive.
	check(await board_car(), "Jason gets into the sedan after continuing")
	await frames(4)
	check(pkg.is_loaded(), "package loaded into the sedan by getting in")
	car.global_position = level.get_node("Mission/Area_Warehouse").global_position
	car.linear_velocity = Vector3.ZERO
	await frames(10)
	check(mm.current_index == 7, "delivered at the warehouse after continuing (obj %d)" % mm.current_index)
	mm.debug_complete_current()
	await frames(4)
	check(mm.state == MissionManager.State.COMPLETED, "mission COMPLETED from a loaded checkpoint")
	check(not SaveGame.exists(SLOT), "passed mission deletes its save (next boot starts fresh)")
	await unload()

# --- 4. die after the pickup ------------------------------------------------------

func test_death_after_pickup_keeps_package() -> void:
	print("[GPTEST] == die after the pickup -> restart keeps the package (B-M01-09, was a soft lock)")
	await load_level()
	await play_to_pickup()
	check(mm.checkpoint_index == 5 and pkg.is_carried(), "at checkpoint 5 with the package")
	var hp := player.get_node("Health") as DamageReceiver
	hp.apply_damage(_damage(999.0))
	await frames(4)
	check(mm.state == MissionManager.State.FAILED, "Jason died -> FAILED")
	await seconds(2.0)
	check(mm.state == MissionManager.State.RUNNING and mm.current_index == 6, "restart at objective 6")
	check(not hp.is_dead and is_equal_approx(hp.health, 47.5), "death rolls back health to the pickup checkpoint")
	check(pkg.is_carried() and pkg.carrier == player, "restart gives Jason the package back (state %s)" % CarriedItem.State.keys()[pkg.state])
	check(_dead_enemies() == 5 and _active_enemies() == 0, "restart keeps the garage cleared (%d dead, %d active)" % [_dead_enemies(), _active_enemies()])
	check(await board_car(), "back into the sedan")
	await frames(4)
	car.global_position = level.get_node("Mission/Area_Warehouse").global_position
	car.linear_velocity = Vector3.ZERO
	await frames(10)
	check(mm.current_index == 7, "mission can still be delivered after the restart (obj %d)" % mm.current_index)
	await unload()
	SaveGame.delete(SLOT)

# --- 5. invalid saves --------------------------------------------------------------

func test_invalid_saves_rejected() -> void:
	print("[GPTEST] == invalid saves are rejected before the level is touched")
	await load_level()
	var base := saved_cp5.duplicate(true)
	if base.is_empty():
		base = {"mission_id": "M01_DeadDrop", "checkpoint_index": 5, "player": {"pos": [0, 0, 0]}}
	var other := base.duplicate(true)
	other["mission_id"] = "M99_Nothing"
	check(not mm.resume_from_save(other), "save of another mission rejected")
	var not_cp := base.duplicate(true)
	not_cp["checkpoint_index"] = 7         # T-MIS-10: 3 is a checkpoint now; the outro is the one step that is none
	check(not mm.resume_from_save(not_cp), "index of a non-checkpoint objective rejected")
	var bad_pkg := base.duplicate(true)
	bad_pkg["package"] = {"state": "EXPLODED"}
	check(not mm.resume_from_save(bad_pkg), "unknown package state rejected")
	for invalid in [0.0, -1.0, NAN, INF, "47", null]:
		var bad_hp := base.duplicate(true)
		bad_hp["player"]["health"] = invalid
		check(not mm.validate_save(bad_hp).is_empty(), "invalid health rejected: %s" % str(invalid))
	check(mm.state == MissionManager.State.IDLE and mm.current_index == -1, "rejected saves left the mission untouched")
	var legacy := base.duplicate(true)
	legacy["player"].erase("health")
	player.health.health = 13.0
	check(mm.resume_from_save(legacy) and is_equal_approx(player.health.health, player.health.max_health), "legacy save without health starts alive at full health")
	await unload()
	await load_level()
	var high := base.duplicate(true)
	high["player"]["health"] = 10000
	check(mm.resume_from_save(high) and is_equal_approx(player.health.health, player.health.max_health), "health above the current limit is clamped on load")
	await unload()

# --- 6. GameBoot ----------------------------------------------------------------------

func _boot() -> Dictionary:
	var standalone := GameBoot.return_scene.is_empty()
	var game: Node = (load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene).instantiate()
	root.add_child(game)
	if standalone:
		check(await preload("res://Tests/tools/title_input.gd").dead_drop(game), "open standalone save through the title menu")
	else:
		check(not game.has_node("MainMenu"), "world handoff enters the level directly")
	await frames(12)
	var lvl := game.get_node("LA_CallowayAve")
	var m := lvl.get_node("MissionManager") as MissionManager
	var out := {"resumed": (game as GameBoot).resumed, "index": m.current_index, "state": m.state,
		"slot": m.save_slot, "carried": (lvl.get_node("Mission/Pickup_Package") as CarriedItem).is_carried()}
	game.queue_free()
	await frames(3)
	return out

func test_game_boot_continue() -> void:
	print("[GPTEST] == GameBoot continues from the autosave")
	SaveGame.delete("autosave")
	var r := await _boot()
	check(not r["resumed"] and r["state"] == MissionManager.State.RUNNING and r["index"] <= 1, "no save -> new mission (obj %d)" % r["index"])
	check(r["slot"] == "autosave", "GameBoot hands the autosave slot to the mission")
	check(not saved_cp5.is_empty() and SaveGame.write("autosave", saved_cp5) == OK, "autosave written from the checkpoint-5 state")
	r = await _boot()
	check(r["resumed"] and r["index"] == 6 and r["carried"], "boot continues at objective 6 with the package (resumed %s, obj %d)" % [str(r["resumed"]), r["index"]])
	# Tampered autosave (other checkpoint, stale checksum) -> refuse, start fresh.
	if not FileAccess.file_exists(SaveGame.path("autosave")):
		check(false, "the autosave must exist before altering the checkpoint")
		return
	var text := FileAccess.get_file_as_string(SaveGame.path("autosave"))
	var w: Dictionary = JSON.parse_string(text)
	w["payload"] = String(w["payload"]).replace("\"checkpoint_index\":5", "\"checkpoint_index\":2")
	_write_raw("autosave", JSON.stringify(w))
	r = await _boot()
	check(not r["resumed"] and r["index"] <= 1, "corrupt autosave -> new mission, not a half-loaded one (resumed %s, obj %d)" % [str(r["resumed"]), r["index"]])
	SaveGame.write("autosave", saved_cp5)
	SaveGame.delete("autosave")

# --- 7. second process ----------------------------------------------------------------

func test_second_process() -> void:
	print("[GPTEST] == quit + start the game again (second Godot process)")
	check(not saved_cp5.is_empty() and SaveGame.write("autosave", saved_cp5) == OK, "autosave on disk before the restart")
	var out: Array = []
	var args := PackedStringArray(["--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://Tests/tools/save_resume_child.gd"])
	var code := OS.execute(OS.get_executable_path(), args, out, true)
	var text := "\n".join(PackedStringArray(out))
	var line := ""
	for l in text.split("\n"):
		if l.begins_with("[SAVECHILD]"):
			line = l
	print("[GPTEST] child: %s (exit %d)" % [line, code])
	check(code == 0, "second process exited 0")
	check(line.contains("hp=47.50"), "second process restores the wound from disk")
	check(line.contains("resumed=true") and line.contains("index=6") and line.contains("checkpoint=5")
		and line.contains("carried=true") and line.contains("dead=5"),
		"restarted game continues at objective 6 with the package and a cleared garage")
	var errs := 0
	for l in text.split("\n"):
		if (l.begins_with("ERROR:") or l.begins_with("SCRIPT ERROR:")) and not l.contains("fontconfig"):
			errs += 1
			print("[GPTEST] child error: ", l)
	check(errs == 0, "second process logged no engine/script errors")
	SaveGame.delete("autosave")


# A campaign level and the stand-alone boot use the same scene. Neither may
# resume the other one's checkpoint, including when both files exist.
func test_campaign_checkpoint() -> void:
	SaveGame.delete("campaign_m01")
	check(SaveGame.write("autosave", saved_cp5) == OK, "seed standalone checkpoint")
	GameBoot.return_scene = "res://Scenes/World/LA_World.tscn"
	GameBoot.return_flag = "M01_DeadDrop"
	var world_boot := await _boot()
	check(world_boot.slot == "campaign_m01", "the marker selects the campaign checkpoint")
	check(not world_boot.resumed and world_boot.index <= 1, "standalone checkpoint cannot skip the campaign introduction")
	check(SaveGame.read("autosave") == saved_cp5, "standalone checkpoint unchanged by the campaign")
	SaveGame.delete("autosave")
	check(SaveGame.write("campaign_m01", saved_cp5) == OK, "seed campaign checkpoint")
	GameBoot.return_scene = "res://Scenes/World/LA_World.tscn"
	GameBoot.return_flag = "M01_DeadDrop"
	world_boot = await _boot()
	check(world_boot.resumed and world_boot.index == 6 and world_boot.carried, "campaign checkpoint restores the package")
	check(GameBoot.return_scene.is_empty() and GameBoot.return_flag.is_empty(), "return handoff is consumed on boot")
	GameBoot.return_scene = ""
	GameBoot.return_flag = ""
	var solo := await _boot()
	check(not solo.resumed and solo.slot == "autosave", "standalone boot ignores campaign checkpoint")
	check(SaveGame.read("campaign_m01") == saved_cp5, "campaign checkpoint unchanged by standalone play")
	SaveGame.delete("campaign_m01")

func _hash(slot: String) -> String:
	return FileAccess.get_sha256(SaveGame.path(slot)) if SaveGame.exists(slot) else ""

func test_campaign_reward() -> void:
	const LA := "campaign2_world_la"
	const CP := "campaign2_campaign_m01"
	const FLAGS := ["M00_Arrival", "M02_TheRoute"]
	var world := {"kind": "world_la", "cash": 2000, "story": FLAGS, "jobs": ["taxi"], "job_runs": {"taxi": 1}}
	check(SaveGame.write(LA, world) == OK and SaveGame.write(CP, saved_cp5) == OK, "campaign with a real delivery checkpoint in profile two")
	SaveGame.write("world_la", world)
	SaveGame.write("autosave", saved_cp5)
	var untouched := [_hash("world_la"), _hash("autosave")]
	var original := _hash(LA)
	var checkpoint := _hash(CP)
	if CampaignSlots.launch(self, 2) != OK:
		check(false, "launch Dead Drop in profile two")
		return
	await scene_changed
	await frames(10)
	var game := current_scene as GameBoot
	check(game != null and game.resumed and game.mission.current_index == 6 and game.mission.save_slot == CP,
		"campaign reopens the delivery in its own profile")
	if game == null:
		return
	var m := game.mission
	var hud := game.level.get_node("HUD") as HUD
	var menu := game.get_node("PauseMenu") as PauseMenu
	var payments: Array[int] = []
	m.mission_completed.connect(func(_data: MissionData, cash: int): payments.append(cash))
	var lock := SaveGame.path(LA) + ".tmp"
	check(DirAccess.make_dir_absolute(lock) == OK, "block the actual atomic write with a directory in place of the temp file")
	# The real pickup fixture was earned earlier in this suite. Skip the return drive here.
	m.debug_complete_current()
	check(m.checkpoint_index == 6 and _hash(CP) != checkpoint and int(SaveGame.read(CP).get("checkpoint_index", -1)) == 6, "T-MIS-10: the delivery made is a checkpoint of its own")
	checkpoint = _hash(CP)
	m.debug_complete_current()
	await process_frame
	check(paused and menu.open and m.state == MissionManager.State.AWAITING_SAVE and payments.is_empty() and hud.passed_cash == 0,
		"failed write pauses before HUD, completion and reward")
	check(_hash(CP) == checkpoint and _hash(LA) == original and CampaignSlots.inspect(2).get("checkpoint", false),
		"both files unchanged and delivery still resumable")
	if not paused:
		DirAccess.remove_absolute(lock)
		game.queue_free()
		await frames(3)
		return
	var retry := menu.main_box.get_node("Resume") as Button
	check(root.gui_get_focus_owner() == retry and retry.text == "Retry save" and menu._save_result.visible,
		"retry has gamepad focus and explains the error")
	PAD.tap(JOY_BUTTON_A)
	await process_frame
	check(paused and _hash(CP) == checkpoint and _hash(LA) == original, "A while still blocked keeps both files safe")
	DirAccess.remove_absolute(lock)
	UWSettings.set_language("de", self)
	check(retry.text == "Erneut speichern" and menu._save_result.text.contains("Belohnung"), "live German recovery text")
	_write_raw(LA, "{broken")
	var damaged := _hash(LA)
	PAD.tap(JOY_BUTTON_A)
	check(_hash(LA) == damaged and _hash(CP) == checkpoint and paused, "retry never overwrites an unreadable world")
	SaveGame.delete(LA)
	PAD.tap(JOY_BUTTON_A)
	check(not SaveGame.exists(LA) and _hash(CP) == checkpoint and paused, "temporarily missing city cannot be replaced with an empty campaign")
	SaveGame.write(LA, world)
	CampaignSlots.active = 1
	PAD.tap(JOY_BUTTON_A)
	check(paused and _hash(LA) == original and _hash(CP) == checkpoint and _hash("world_la") == untouched[0], "stale callback cannot write through a different active profile")
	CampaignSlots.active = 2
	SaveGame.debug_before_verify = _truncate_temp
	PAD.tap(JOY_BUTTON_A)
	SaveGame.debug_before_verify = Callable()
	check(paused and menu.open and m.state == MissionManager.State.AWAITING_SAVE and payments.is_empty()
		and hud.passed_cash == 0 and _hash(LA) == original and _hash(CP) == checkpoint and not FileAccess.file_exists(lock),
		"short reward write leaves world and checkpoint intact, no payout before retry")
	if not paused:
		game.queue_free()
		await frames(3)
		return
	PAD.tap(JOY_BUTTON_A)
	await process_frame
	var paid := SaveGame.read(LA)
	check(not paused and not menu.open and not SaveGame.exists(CP) and payments == [2500] and hud.passed_cash == 2500,
		"A completes exactly once, unpauses and releases the checkpoint after payment")
	check(paid.get("cash") == 4500 and paid.get("story") == FLAGS + ["M01_DeadDrop"] and paid.get("jobs") == ["taxi"] and paid.get("job_runs", {}).get("taxi") == 1,
		"world file has $4500, the earned flag, and prior side work")
	var committed := _hash(LA)
	check(game._save_reward(m.mission, "M01_DeadDrop", 2) and _hash(LA) == committed and not m.retry_completion() and payments.size() == 1,
		"replaying a committed result neither writes nor pays a second time")
	for i in 450:
		if current_scene is WorldRoot:
			break
		await process_frame
	var la := current_scene as WorldRoot
	check(la != null and la.save_slot == LA and la.cash == 4500 and la.get_node("Story").next_mission().get("id") == "M04_TheRaid",
		"automatic return to Los Angeles opens The Raid in profile two")
	check(untouched == [_hash("world_la"), _hash("autosave")], "first profile and standalone checkpoint untouched throughout")
	paused = false
	if current_scene != null:
		current_scene.queue_free()
	await frames(4)
