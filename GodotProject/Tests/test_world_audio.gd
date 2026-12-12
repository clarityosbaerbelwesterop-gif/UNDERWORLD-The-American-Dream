extends SceneTree
## T-AUD-02 - the open world makes its sounds: street bed by city and time of day (crossfade), rain
## layer by weather, sirens on chasing cruisers (wail far / yelp near, off after the chase, off in a
## car the player took), chase score that rests after the chase, wanted / cash / WASTED cues, menu
## theme + menu click / move / back. Headless: voices are allocated and logged, not heard - this
## test proves the wiring, nobody has listened (see BERICHT_T-AUD-02).
## Negative control (manual): UW_WORLD_AUDIO_SABOTAGE=1 -> FAIL.
const HZ := 60.0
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

func _sirens() -> Array:
	var out := []
	for car in get_nodes_in_group(&"police_cars"):
		var s := (car as Node).get_node_or_null("UW_Siren")
		out.append([car, String(s.get_meta(&"mode", "")) if s != null else ""])
	return out

func _run() -> void:
	print("[GPTEST] == World audio (T-AUD-02)")
	await frames(2)
	var a := AudioDirector.instance
	check(a != null, "the Audio autoload is up")
	# --- menu ------------------------------------------------------------------------------------
	var mm := (load("res://Scenes/UI/MainMenu.tscn") as PackedScene).instantiate() as MainMenu
	root.add_child(mm)
	await frames(3)
	check(a.music_state == "menu" and a.played("MUS_Menu_Theme"), "the main menu plays its theme")
	a.clear_history()
	(mm.items_box.get_child(1) as Control).grab_focus()
	await frames(1)
	mm._settings_btn.pressed.emit()          # the Settings button: click + open
	await frames(1)
	mm.back()
	await frames(1)
	check(a.played("UI_Hover") and a.played("UI_Click") and a.played("UI_Back"),
		"menu: moving focus, pressing and going back each make their sound")
	mm.queue_free()
	await frames(2)
	check(a.music_state == "", "leaving the menu stops its theme (it never runs into the game)")
	# --- world -----------------------------------------------------------------------------------
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(int(2.5 * HZ))
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	var weather := w.get_node("Weather") as Weather
	var wanted := w.get_node("Wanted") as WantedSystem
	tod.day_minutes = 1.0e6       # hold the clock
	var day := tod.darkness < 0.45
	check(a.ambience_key == ("LA" if day else "LA_night"),
		"the street bed starts with the world: %s (darkness %.2f)" % [a.ambience_key, tod.darkness])
	tod.hour = 13.0 if not day else 23.5
	await _wait_until(func(): return a.ambience_key == ("LA_night" if day else "LA"), 3.0)
	check(a.ambience_key == ("LA_night" if day else "LA"), "the bed follows the clock (%s at %.1f h)" % [a.ambience_key, tod.hour])
	tod.hour = 13.0
	await _wait_until(func(): return a.ambience_key == "LA", 3.0)
	check(a.ambience_key == "LA" and a.played("AMB_LA_Street_Day"), "midday: the LA day bed")
	weather.set_rain(0.9)
	await _wait_until(func(): return a.rain_bed_id() != "", 30.0)
	check(a.rain_bed_id() == "AMB_Rain_Light" and weather.intensity < 0.7,
		"a shower builds: it starts on the light layer (intensity %.2f, %s)" % [weather.intensity, a.rain_bed_id()])
	weather.intensity = 0.9               # skip the rest of the ramp
	await frames(40)
	check(a.rain_bed_id() == "AMB_Rain_Heavy", "pouring rain lays the heavy rain bed over the street (%s)" % a.rain_bed_id())
	weather.set_rain(0.4)
	weather.intensity = 0.4
	await frames(40)
	check(a.rain_bed_id() == "AMB_Rain_Light", "easing off goes back to the light layer")
	weather.set_rain(0.0)
	weather.intensity = 0.0
	await frames(40)
	check(a.rain_bed_id() == "" and a.rain_amount == 0.0, "the rain layer goes when the rain stops")
	# --- chase -----------------------------------------------------------------------------------
	a.clear_history()
	wanted.set_level(2, "test")
	await frames(2)
	check(a.played("UI_Wanted"), "a new wanted star rings")
	check(a.music_state == "combat", "the chase score starts with the wanted level (%s)" % a.music_state)
	var focus := w.focus_position()
	var spawned := 0
	for i in 12:
		if not get_nodes_in_group(&"police_cars").is_empty():
			break
		wanted._spawn_cruiser(focus)
		spawned += 1
	await frames(40)
	var cars := _sirens()
	var all_on := not cars.is_empty()
	for c in cars:
		all_on = all_on and c[1] != ""
	check(all_on, "every chasing cruiser runs its siren (%d cars)" % cars.size())
	if not cars.is_empty():
		var car := cars[0][0] as Vehicle
		car.global_position = focus + Vector3(12, 0.5, 0)
		await frames(40)
		var sn := car.get_node_or_null("UW_Siren")     # null when nothing is wired (sabotage)
		var mode := String(sn.get_meta(&"mode", "")) if sn != null else ""
		check(mode == "Yelp", "close by the siren switches to yelp (%s)" % mode)
		var named := 0
		for n in car.get_children():
			if String(n.name).begins_with("UW_Siren") and not n.is_queued_for_deletion():
				named += 1
		check(named == 1, "one siren per car after a mode change (%d)" % named)
	wanted.set_level(0, "test")
	await frames(40)
	var any_on := false
	for c in _sirens():
		any_on = any_on or c[1] != ""
	check(not any_on, "the sirens stop when the chase ends")
	check(a.music_state == "combat", "the chase score rests a moment, not cut dead")
	await _wait_until(func(): return a.music_state == "", 12.0)
	check(a.music_state == "", "and then goes quiet (free roam has no score)")
	a.set_music("explore")                # a story mission's score is playing ...
	wanted.set_level(1, "test")
	await frames(2)
	wanted.set_level(0, "test")
	await _wait_until(func(): return a.music_state != "combat", 12.0)
	check(a.music_state == "explore", "... and after a chase the mission's score comes back, not silence (%s)" % a.music_state)
	a.set_music("")
	# --- cash + wasted ---------------------------------------------------------------------------
	a.clear_history()
	w.add_cash(100, "test")
	await frames(2)
	check(a.played("UI_Cash"), "cash gained rings the register")
	var hp := w.player.get_node("Health") as DamageReceiver
	var info := DamageInfo.new()
	info.amount = 999.0
	info.base_damage = 999.0
	hp.apply_damage(info)
	await frames(30)
	check(a.played("MUS_Stinger_MissionFailed"), "WASTED plays the stinger")
	w.queue_free()
	await frames(5)
	check(a.ambience_key == "" and a.rain_amount == 0.0, "leaving the world stops its bed")
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)
