extends SceneTree
## T-AUD-04 - how far the music gives way under speech, measured on the real mixer without a sound card:
##   godot --headless --audio-driver Dummy --path GodotProject --script res://Tests/tools/measure_voice_duck.gd
## Real time (no --fixed-fps). Prints the RMS of the Music bus before, during and after a line. Not part of the gate.

func _initialize() -> void:
	_run.call_deferred()

func _level(tap: AudioEffectCapture, seconds: float) -> float:
	tap.clear_buffer()
	var sum := 0.0
	var n := 0
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame
		OS.delay_msec(10)
		var ready := tap.get_frames_available()
		for f in tap.get_buffer(ready):
			sum += f.x * f.x + f.y * f.y
		n += ready
	return 10.0 * log(maxf(sum / maxf(2.0 * n, 1.0), 1e-12)) / log(10.0)

func _run() -> void:
	for i in 5:
		await process_frame
	var d := AudioDirector.instance
	d.output = true
	d._amb.stop()
	var tap := AudioEffectCapture.new()
	tap.buffer_length = 1.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Music"), tap)
	var tone := AudioStreamPlayer.new()          # an even hum at the level of the score: the music itself swells
	var hum := AudioStreamWAV.new()
	hum.format = AudioStreamWAV.FORMAT_16_BITS
	hum.mix_rate = 44100
	hum.loop_mode = AudioStreamWAV.LOOP_FORWARD
	hum.loop_end = 44100
	var data := PackedByteArray()
	data.resize(88200)
	for i in 44100:
		data.encode_s16(i * 2, int(32767.0 * 0.14 * sin(TAU * 220.0 * i / 44100.0)))
	hum.data = data
	tone.stream = hum
	tone.bus = &"Music"
	root.add_child(tone)
	tone.play()
	await _level(tap, 1.0)
	var before := await _level(tap, 2.0)
	var s := d.voice.line("Sam", "Here it's just hot. The car's yours. Your place is in East Hollow. Rest up - work starts tomorrow.")
	await _level(tap, 0.4)
	var during := await _level(tap, maxf(s - 0.8, 1.0))
	await _level(tap, 2.5)
	var after := await _level(tap, 2.0)
	print("[DUCK] music %.1f dB, under a line of %.1f s %.1f dB, afterwards %.1f dB: %.1f dB down" % [before, s, during, after, before - during])
	tone.stop()
	await AudioDirector.quit_game(self)
