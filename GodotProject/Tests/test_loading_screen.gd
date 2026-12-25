extends SceneTree
## T-UI-06 - the curtain between two places.
##   1. every line names a real key and exists in both languages; every city has pictures
##   2. a new campaign: the story waits behind the curtain, the city stands when it rises, then Arrival runs
##   4. picture, black and shade fill the window and the bar grows (they had no size: only the words were drawn)
##   3. an unknown scene is refused and leaves nobody in the dark
## Negative controls: UW_LOADING_SABOTAGE=early (the city is not there yet), =open (the story talks behind it),
## =bare (the picture has no size, the bar stands still).
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	print("[GPTEST] == the way into a world (T-UI-06)")
	await process_frame
	var bad: PackedStringArray = []
	for row: Array in LoadingScreen.TIPS:
		if row[0] != "" and (not InputMap.has_action(row[0]) or row[1].count("%s") != 1 or row[2].count("%s") != 1):
			bad.append(row[0])
		if row[1] == row[2]:
			bad.append(row[1])
	var was := UWSettings.language()
	for code in ["en", "de"]:
		UWSettings.values["language"] = code
		for i in LoadingScreen.TIPS.size():
			if "%s" in LoadingScreen.tip(i) or "[]" in LoadingScreen.tip(i):
				bad.append("%s %d" % [code, i])
	UWSettings.values["language"] = was
	check(bad.is_empty(), "every line helps with a key that exists, in both languages %s" % [bad])
	for city in ["LA", "NY"]:
		var n := range(1, 9).filter(func(i: int) -> bool: return ResourceLoader.exists(LoadingScreen.STILLS % [city, i])).size()
		check(n >= 3, "%s has pictures to look at (%d)" % [city, n])
	check(LoadingScreen.city_of(CampaignSlots.LA_SCENE) == "LA" and LoadingScreen.city_of(CampaignSlots.NY_SCENE) == "NY", "it knows where the way leads")

	LoadingScreen.forced = true
	check(LoadingScreen.travel(self, "res://Scenes/World/Nowhere.tscn") == ERR_FILE_NOT_FOUND and not LoadingScreen.covers(), "a place that does not exist is refused")
	check(CampaignSlots.launch(self, 2) == OK and LoadingScreen.covers(), "a new campaign goes through the curtain")
	await process_frame
	var window := root.get_visible_rect()
	var small: PackedStringArray = []
	for c: Control in [LoadingScreen.current._curtain, LoadingScreen.current._still] + LoadingScreen.current._curtain.get_children():
		if not c.get_global_rect().grow(0.5).encloses(window):
			small.append("%s %s" % [c.get_class(), c.get_global_rect()])
	check(small.is_empty() and LoadingScreen.current._still.texture != null, "a picture covers the whole window %s" % [small])
	var early := false
	var bar := 0.0
	var world_at := 0
	var began := Time.get_ticks_msec()
	while is_instance_valid(LoadingScreen.current) and not LoadingScreen.current.lifted and Time.get_ticks_msec() - began < 60000:
		await process_frame
		if is_instance_valid(LoadingScreen.current):
			bar = maxf(bar, LoadingScreen.current._bar.size.x / maxf(LoadingScreen.current._bar_back.size.x, 1.0))
		var w := current_scene as WorldRoot
		if w != null:
			world_at += 1
			var s := w.get_node_or_null("Story") as StoryMissions
			var behind: bool = is_instance_valid(LoadingScreen.current) and not LoadingScreen.current.lifted
			early = early or (behind and s != null and not s.current.is_empty())
	var world := current_scene as WorldRoot
	check(world != null and world.city == "LA", "Los Angeles is there")
	if world == null:
		quit(1)
		return
	check(world.stands(), "the streets around him stand and he has ground under his feet when the curtain rises (%d pictures)" % world_at)
	check(bar > 0.3 and bar < 1.01, "the bar grows while he waits (%.2f of its length)" % bar)
	check(not early, "the story waited for the player")
	var story := world.get_node("Story") as StoryMissions
	for i in 300:
		if not story.current.is_empty():
			break
		await process_frame
	check(story.current.get("id") == "M00_Arrival", "Arrival runs as soon as he can see it")
	for i in 600:
		if not is_instance_valid(LoadingScreen.current):
			break
		await process_frame
	check(not is_instance_valid(LoadingScreen.current) and not LoadingScreen.covers(), "the curtain is gone")
	LoadingScreen.forced = false
	world.queue_free()
	await process_frame
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)
