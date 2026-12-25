extends SceneTree
## What passers-by say when the player walks by fits the clock (live play F-4-1: "Evening." and "Nice night for it."
## at 13:52). Negative control: UW_BARK_SABOTAGE=evening (the evening greetings are said at any hour).
var failed := 0

func check(ok: bool, message: String) -> void:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", message)
	if not ok:
		failed += 1

func _initialize() -> void:
	_run.call_deferred()

## 300 greetings at `hour`: how many of them name the evening.
func _evening_greetings(barks: BarkSystem, tod: TimeOfDay, hour: float) -> int:
	tod.set_hour(hour)
	var evening: Array = barks.lines.get("greet_evening", [])
	var n := 0
	for i in 300:
		if evening.has(barks.pick("greet")):
			n += 1
	return n

func _run() -> void:
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").is_empty():
		quit(2)
		return
	var world := (load(CampaignSlots.LA_SCENE) as PackedScene).instantiate() as WorldRoot
	world.save_slot = ""
	root.add_child(world)
	for i in 5:
		await process_frame
	var barks := world.get_node("Barks") as BarkSystem
	var tod := world.get_node("TimeOfDay") as TimeOfDay
	var neutral: Array = barks.lines.get("greet", [])
	var evening: Array = barks.lines.get("greet_evening", [])
	check(neutral.size() >= 2 and evening.size() >= 2, "greetings for any hour (%d) and for the evening (%d) exist" % [neutral.size(), evening.size()])
	var words := 0
	for l in neutral:
		for w in ["evening", "night", "morning", "afternoon"]:
			if String(l).to_lower().contains(w):
				words += 1
	check(words == 0, "no greeting for any hour names a time of day (%d do)" % words)
	for h in [6.0, 9.5, 13.87, 16.9]:
		var n := _evening_greetings(barks, tod, h)
		check(n == 0, "%s: nobody greets with the evening (%d of 300)" % [tod.clock_text(), n])
	for h in [17.6, 21.0, 0.5, 4.5]:
		var n := _evening_greetings(barks, tod, h)
		check(n > 60 and n < 240, "%s: evening greetings are among them (%d of 300)" % [tod.clock_text(), n])
	tod.set_hour(13.87)
	var said := 0
	for i in 300:
		if barks.pick("greet") != "":
			said += 1
	check(said == 300, "at midday a greeting is still said every time (%d of 300)" % said)
	print("[GPTEST] RESULT: %s" % ("PASS" if failed == 0 else "FAIL (%d)" % failed))
	quit(1 if failed > 0 else 0)
