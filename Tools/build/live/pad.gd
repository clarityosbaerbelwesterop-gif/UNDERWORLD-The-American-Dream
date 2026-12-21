## Optional host-side input for the private test build. Requires a separate override.cfg.
extends Node

var receiver := PacketPeerUDP.new()
var pressed := 0
var axes := [0, 0, 0, 0, 0, 0]
var last_input := 0
var active := false
var pause_pending := false
var play_limit := 0
var previous := ""
var previous_us := 0
var frames := PackedInt64Array()
var sample_file: FileAccess

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var port := OS.get_environment("UW_DEMO_PAD_PORT")
	var err := receiver.bind(19661 if port.is_empty() else int(port), "127.0.0.1")
	play_limit = Engine.max_fps
	sample_file = FileAccess.open("user://demo-%d.jsonl" % OS.get_process_id(), FileAccess.WRITE)
	print("UW_PAD: bind=", err)
	if err != OK:
		set_process(false)

func apply_pad(packet: PackedByteArray) -> void:
	var bits := packet.decode_u16(0)
	for i in 15:
		if (bits ^ pressed) & (1 << i):
			var event := InputEventJoypadButton.new()
			event.button_index = i as JoyButton
			event.pressed = (bits & (1 << i)) != 0
			event.pressure = 1.0 if event.pressed else 0.0
			Input.parse_input_event(event)
	pressed = bits
	for i in 6:
		var value := packet.decode_s8(2 + i)
		if value != axes[i]:
			axes[i] = value
			var event := InputEventJoypadMotion.new()
			event.axis = i as JoyAxis
			event.axis_value = clampf(value / 127.0, -1.0, 1.0)
			Input.parse_input_event(event)
	Input.flush_buffered_events()

func disconnect_pad() -> void:
	if active:
		active = false
		apply_pad(PackedByteArray([0,0,0,0,0,0,0,0]))
		pause_pending = not get_tree().paused
		_flush_samples()
		previous_us = 0

func _flush_samples() -> void:
	if frames.is_empty():
		return
	if sample_file != null:
		sample_file.store_line(JSON.stringify({"scene": previous, "us": frames, "end_ms": previous_us / 1000}))
		sample_file.flush()
	frames.clear()

func _exit_tree() -> void:
	_flush_samples()
	receiver.close()

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	while receiver.get_available_packet_count() > 0:
		var packet := receiver.get_packet()
		if packet.size() == 8:
			last_input = now
			active = true
			pause_pending = false
			apply_pad(packet)
		elif packet.size() == 1:
			disconnect_pad()
	if now - last_input > 2000:
		disconnect_pad()
	var scene := get_tree().current_scene
	# X11 can release the mouse when a browser loses focus. A disappearing pad
	# must still pause the running world, even during the transition into LA.
	if pause_pending and scene != null and scene.has_node("PauseMenu"):
		pause_pending = false
		if not get_tree().paused and not (OS.is_debug_build() and OS.get_environment("UW_LIVE_SABOTAGE") == "drop"):
			Input.joy_connection_changed.emit(0, false)
	var focus := get_viewport().gui_get_focus_owner()
	var idle := not active and (get_tree().paused or focus != null)
	var limit := 10 if idle else play_limit
	if Engine.max_fps != limit:
		Engine.max_fps = limit
	var state := (str(scene.name) if scene else "loading") + ":" + (str(focus.name) if focus else "play")
	var t := Time.get_ticks_usec()
	var measuring := active and scene != null and not get_tree().paused and focus == null and scene.has_node("PauseMenu")
	if state != previous or not measuring:
		_flush_samples()
		previous_us = 0
	if state != previous:
		print("UW_PAD: scene=", state)
		previous = state
	if not measuring:
		return
	if previous_us > 0:
		frames.append(t - previous_us)
	previous_us = t
	if frames.size() >= 120:
		_flush_samples()
