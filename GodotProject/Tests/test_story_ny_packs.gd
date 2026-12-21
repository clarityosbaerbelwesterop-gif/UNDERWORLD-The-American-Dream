extends SceneTree
## UW_CH2_SABOTAGE=packs must expose the legacy definitions to these checks.
var failures := 0

func check(ok: bool, text: String) -> void:
	print("[GPTEST]", "[PASS] " if ok else "[FAIL] ", text)
	failures += 0 if ok else 1

func _initialize() -> void:
	var chain := StoryMissions.load_chain("NY")
	var base := StoryMissions.load_chain("NY", {})
	check(chain.size() == 11 and chain.map(func(m): return m.id) == base.map(func(m): return m.id), "NY progression IDs stay in place")
	check(chain.slice(0, 5) == base.slice(0, 5), "packs leave M06–M10 unchanged")
	for path in StoryMissions.NY_PACKS:
		var stations := StoryMissions._read_missions(path)
		check(stations.size() == 3, "three stations at " + path.get_file())
		for station in stations:
			var index := StoryMissions.NY_STATIONS.find(station.id) + 2
			check(station.id in StoryMissions.NY_PACKS[path] and StoryMissions._station_valid(station) \
				and chain[index] == station, "%s runs its authored replacement" % station.id)
	var m: Dictionary = chain[5].duplicate(true)
	m.objectives[0].target = "NotInThisStation"
	check(not StoryMissions._station_valid(m), "unreachable target rejected")
	m = chain[5].duplicate(true)
	m.objectives[1].group = "missing"
	check(not StoryMissions._station_valid(m), "unspawned group rejected")
	m = chain[5].duplicate(true)
	m.objectives[0].subtitles = [[1]]
	check(not StoryMissions._station_valid(m), "truncated dialogue rejected")
	m = chain[5].duplicate(true)
	m.set.append(m.set[0])
	check(not StoryMissions._station_valid(m), "ambiguous node names rejected")
	m = chain.back().duplicate(true)
	m.objectives.back().credits = []
	check(not StoryMissions._station_valid(m), "empty credits rejected")
	if OS.get_environment("UW_SAVE_DIR") != "":
		var file := OS.get_environment("UW_SAVE_DIR").path_join("test-replacements.json")
		var stream := FileAccess.open(file, FileAccess.WRITE)
		stream.store_string(JSON.stringify({"missions": [chain[5], chain[5], chain[6], chain[8], m]}))
		stream.close()
		var mixed := StoryMissions.load_chain("NY", {file: [chain[5].id, chain[6].id, m.id]})
		check(mixed[5] == base[5] and mixed[6] == chain[6] and mixed[8] == base[8] and mixed.back() == base.back(),
			"ambiguous, malformed or out-of-range replacements fall back independently")
		DirAccess.remove_absolute(file)
	else:
		check(false, "isolated UW_SAVE_DIR for synthetic replacements")
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
