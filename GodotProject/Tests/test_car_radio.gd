extends SceneTree
## T-OW-22 - the car radio.
##   1. data: every station has songs that exist, long enough to be songs; both cities have at least four
##   2. he gets in: the radio plays, the score rests; the card names station and song
##   3. the dial goes round through all stations of the city and "off", back and forth
##   4. the stations run on without a listener; when a song ends the next one starts
##   5. off stays off in the next car; a car keeps the station it was left on; a police car has no radio
## Negative controls: UW_RADIO_SABOTAGE=restart (4 fails), =score (2 fails), =city (3 fails).
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func press(action: String) -> void:
	for down in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = down
		root.push_input(e)
	await frames(2)

func _car(id: String, at: Vector3) -> Vehicle:
	var data := (load("res://Data/Vehicles/VH_Sedan_01.tres") as VehicleData).duplicate() as VehicleData
	data.id = id                       # as the city builds its fleet (WorldStreamer.make_car)
	data.model_scene = load("res://Assets/Vehicles/%s/%s.glb" % [id, id])
	var v := Vehicle.new()
	v.data = data
	v.position = at
	root.add_child(v)
	return v

func _run() -> void:
	print("[GPTEST] == car radio (T-OW-22)")
	WorldLayout.set_city("LA")
	var a := AudioDirector.instance
	var r := a.radio
	CarRadio.switched_off = false
	var bad := PackedStringArray()
	var shortest := INF
	for s: Dictionary in r._all:
		if (s.songs as Array).size() < 2:
			bad.append(s.id)
		for x: Array in s.songs:
			if a.pick_stream(x[0]) == null or String(x[1]) == "" or String(x[2]) == "":
				bad.append(str(x))
			shortest = minf(shortest, r._length(x[0]))
	check(bad.is_empty() and shortest > 60.0, "every station has two songs that exist, the shortest %.0f s long %s" % [shortest, bad])
	var la := r.stations()
	WorldLayout.set_city("NY")
	var ny := r.stations()
	WorldLayout.set_city("LA")
	check(la.size() >= 4 and ny.size() >= 4 and not la.has(r.by_id("stoop")) and ny.has(r.by_id("stoop")), "both cities have their own dial (LA %d, NY %d)" % [la.size(), ny.size()])

	a.set_music("explore")
	await frames(3)
	check(a._music[a._music_active].stream != null and not a.score_rests(), "on foot the score plays")
	var p := PlayerController.new()
	p.set_physics_process(false)
	r.bind(p)
	var sedan := _car("VH_Sedan_01", Vector3.ZERO)
	p.vehicle_changed.emit(sedan)
	await frames(3)
	check(r.is_on() and not r.song.is_empty() and a.score_rests(), "he gets in: %s plays, the score rests" % r.station)
	check(r.card.text.contains(String(r.by_id(r.station).name)) and r.card.text.contains(r.song[1]) and r.card.modulate.a > 0.9, "the card says what is on (%s)" % r.card.text.replace("\n", " | "))
	for i in 240:
		await process_frame
	check(a._music[a._music_active].volume_db < -40.0, "the score has faded out (%.0f dB)" % a._music[a._music_active].volume_db)

	var first := r.station
	var seen := {}
	for i in la.size() + 1:
		seen[r.station] = true
		await press("radio_next")
	check(seen.size() == la.size() + 1 and seen.has(CarRadio.OFF) and r.station == first and seen.size() == 6, "the dial goes round: %s" % [seen.keys()])
	await press("radio_prev")
	await press("radio_next")
	check(r.station == first, "and back")

	var before := r.position_s()
	var was: Array = r.song
	p.vehicle_changed.emit(null)
	check(not r.is_on() and not a.score_rests(), "he gets out: quiet, the score is back")
	r.clock += 9.0
	p.vehicle_changed.emit(sedan)
	await frames(2)
	check(r.station == first and r.song == was and absf(r.position_s() - before - 9.0) < 1.0, "nine seconds later the song has moved on nine seconds (%.1f -> %.1f s)" % [before, r.position_s()])
	r.clock = r._until + 0.1
	await frames(2)
	check(r.song != was and r.position_s() < 2.0, "after the last bar comes the next song (%s)" % [r.song])

	r.tune("blue")
	p.vehicle_changed.emit(null)
	var pickup := _car("VH_Pickup_01", Vector3(20, 0, 0))
	p.vehicle_changed.emit(pickup)
	var other := r.station
	p.vehicle_changed.emit(sedan)
	check(other != CarRadio.OFF and r.station == "blue", "the sedan is still on the station he left (%s), the pickup had its own (%s)" % [r.station, other])
	r.tune(CarRadio.OFF)
	p.vehicle_changed.emit(pickup)
	check(r.station == CarRadio.OFF and CarRadio.switched_off, "off stays off in the next car")
	CarRadio.switched_off = false
	var police := _car("VH_Police_01", Vector3(40, 0, 0))
	p.vehicle_changed.emit(police)
	await press("radio_next")
	check(not r.is_on() and r.station == CarRadio.OFF, "a police car has no music")
	p.vehicle_changed.emit(null)
	a.set_music("")
	p.free()
	for c in [sedan, pickup, police]:
		c.queue_free()
	await frames(3)
	print("[GPTEST] RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)
