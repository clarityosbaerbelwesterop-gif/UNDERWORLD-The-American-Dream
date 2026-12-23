extends SceneTree
## T-AUD-03 - the score follows the game: the title has its theme; a mission in Los Angeles plays the city's cue
## by day and by night; a conversation gets its own quiet music and the mission's cue comes back; a chase starts
## small and the whole orchestra comes in at three stars on the same bar, and leaves again; missions that ask for
## another cue get it; the last mission is not cut by the "passed" stinger; Brooklyn sounds like Brooklyn.
## Headless: players are allocated, nobody hears them. This proves the wiring and the positions, not the music.
## Negative control (manual): UW_SCORE_SABOTAGE=plain (one cue for every place) | stage (the chase never grows) -> FAIL.
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _wait_until(cond: Callable, max_s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(max_s * 1000.0):
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _initialize() -> void:
	_run()

func _world(path: String) -> WorldRoot:
	var w := (load(path) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(90)
	(w.get_node("TimeOfDay") as TimeOfDay).day_minutes = 1.0e6
	return w

func _scores(file: String) -> Dictionary:
	var out := {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	for m in (d["missions"] if d is Dictionary else d):
		out[m["id"]] = m.get("score", "")
	return out

func _run() -> void:
	print("[GPTEST] == The score (T-AUD-03)")
	await frames(2)
	var a := AudioDirector.instance
	var mus: Dictionary = a.bindings["music"]
	# every cue the bindings name is there and is a loop, except the stingers
	var bad := []
	var cues := {}
	for k in mus:
		var v: Variant = mus[k]
		for id in (v.values() if v is Dictionary else v if v is Array else [v]):
			if id is String:
				cues[id] = true
				if not a.has_event(id) or bool(a.events[id].get("loop", false)) == ("Stinger" in id):
					bad.append(id)
	check(bad.is_empty() and cues.size() >= 13, "every cue the score asks for exists, loops loop, stingers do not (%d cues) %s" % [cues.size(), bad])
	var one := a.pick_stream(String(mus["chase"][0]))
	var two := a.pick_stream(String(mus["chase"][1]))
	check(one != null and two != null and absf(one.get_length() - two.get_length()) < 0.01,
		"the two stages of the chase are equally long, so they can change places mid-bar")
	# --- Los Angeles -----------------------------------------------------------------------------
	var w := await _world("res://Scenes/World/LA_World.tscn")
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	tod.hour = 13.0
	await _wait_until(func(): return not a.score_night, 3.0)
	check(a.score_place == "LA" and not a.score_night, "the director knows the city and that it is day (%s)" % a.score_place)
	check(a.music_state == "", "free roam: no score, the city itself (and the car radio)")
	a.mission_score = ""
	a.set_music("explore")
	check(a.music_id == "MUS_SCO_LA_Day", "a mission by day: %s" % a.music_id)
	a.talk_music(true)
	check(a.music_state == "talk" and a.music_id == "MUS_SCO_Talk", "a conversation gets its own music (%s)" % a.music_id)
	a.talk_music(false)
	check(a.music_state == "explore" and a.music_id == "MUS_SCO_LA_Day", "afterwards the mission's cue comes back (%s)" % a.music_id)
	a.set_music("")
	a.talk_music(true)
	a.talk_music(false)
	check(a.music_state == "", "a conversation in free roam leaves silence behind")
	tod.hour = 23.5
	await _wait_until(func(): return a.score_night, 3.0)
	a.set_music("explore")
	check(a.music_id == "MUS_SCO_LA_Night", "the same mission at night: %s" % a.music_id)
	# --- the chase grows -------------------------------------------------------------------------
	var wanted := w.get_node("Wanted") as WantedSystem
	wanted.set_level(1, "test")
	await frames(2)
	check(a.music_state == "combat" and a.music_id == "MUS_SCO_Chase_1", "one star: the chase starts with a few players (%s)" % a.music_id)
	wanted.set_level(3, "test")
	await frames(2)
	check(a.music_id == "MUS_SCO_Chase_2", "three stars: the whole orchestra (%s)" % a.music_id)
	wanted.set_level(2, "test")
	await frames(2)
	check(a.music_id == "MUS_SCO_Chase_1", "back to two: it thins out again (%s)" % a.music_id)
	a.talk_music(true)
	check(a.music_id == "MUS_SCO_Chase_1", "nobody whispers during a chase: the talk music does not cut in")
	wanted.set_level(0, "test")
	await _wait_until(func(): return a.music_state != "combat", 12.0)
	check(a.music_state == "explore" and a.music_id == "MUS_SCO_LA_Night", "shaken off: the mission's cue is back (%s)" % a.music_id)
	a._combat_ping()
	check(a.music_id == "MUS_M01_Combat", "a gunfight without police plays the fight, not the chase (%s)" % a.music_id)
	a._combat_left = 0.01
	await _wait_until(func(): return a.music_state != "combat", 3.0)
	# --- what a mission asks for -----------------------------------------------------------------
	a.set_music("")
	a.mission_score = "tension"
	a.set_music("explore")
	check(a.music_id == "MUS_M01_Tension", "a mission that asks for tension gets it, day or night (%s)" % a.music_id)
	a.set_music("")
	a.mission_score = "finale"
	a.set_music("explore")
	var mm := MissionManager.new()
	root.add_child(mm)
	await frames(2)
	a.clear_history()
	mm.mission_completed.emit(null, 0)
	await frames(1)
	check(a.music_id == "MUS_SCO_Finale" and not a.played("MUS_Stinger_MissionPassed"), "the last mission's music plays on, no stinger over it")
	mm.queue_free()
	w.queue_free()
	await frames(5)
	check(a.music_state == "" and a.score_place == "" and a.mission_score == "", "leaving the world leaves no music behind")
	# --- the story's own list --------------------------------------------------------------------
	var la := _scores("res://Data/Missions/CH1_World_LA.json")
	var ny := _scores("res://Data/Missions/CH2_World_NY.json")
	ny.merge(_scores("res://Data/Missions/CH2_Missions_M11_M13.json"), true)
	ny.merge(_scores("res://Data/Missions/CH2_Missions_M14_M16.json"), true)
	var wrong := []
	for id in la.merged(ny):
		var s: String = la.merged(ny)[id]
		if s != "" and not mus.has(s):
			wrong.append(id)
	check(wrong.is_empty() and la.get("M04_TheRaid") == "tension" and ny.get("M16_Epilogue") == "finale" and la.get("M00_Arrival") == "",
		"every score a mission names exists; the raid is tense, the epilogue is the finale %s" % [wrong])
	# --- Brooklyn --------------------------------------------------------------------------------
	w = await _world("res://Scenes/World/NY_World.tscn")
	tod = w.get_node("TimeOfDay") as TimeOfDay
	tod.hour = 13.0
	await _wait_until(func(): return not a.score_night, 3.0)
	a.set_music("explore")
	check(a.score_place == "NY" and a.music_id == "MUS_SCO_NY_Day", "Brooklyn by day has its own cue (%s)" % a.music_id)
	a._combat_ping()
	check(a.music_id == "MUS_SCO_Combat_NY", "and its own fight (%s)" % a.music_id)
	w.queue_free()
	await frames(5)
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)
