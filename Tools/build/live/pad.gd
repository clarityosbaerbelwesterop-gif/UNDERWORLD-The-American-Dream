## Optional host-side input for the private test build. Requires a separate override.cfg.
extends Node

var receiver := PacketPeerUDP.new()
var pressed := 0
var axes := [0, 0, 0, 0, 0, 0]
var last_input := 0
var active := false
var previous := ""
var previous_us := 0
var frames := PackedInt64Array()
var sample_file: FileAccess

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var err := receiver.bind(19661, "127.0.0.1")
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
		if not get_tree().paused and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.joy_connection_changed.emit(0, false)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	while receiver.get_available_packet_count() > 0:
		var packet := receiver.get_packet()
		if packet.size() == 8:
			last_input = now
			active = true
			apply_pad(packet)
		elif packet.size() == 1:
			disconnect_pad()
	if now - last_input > 2000:
		disconnect_pad()
	var focus := get_viewport().gui_get_focus_owner()
	var scene := get_tree().current_scene
	var state := (str(scene.name) if scene else "loading") + ":" + (str(focus.name) if focus else "play")
	var t := Time.get_ticks_usec()
	if state != previous:
		print("UW_PAD: scene=", state)
		previous = state
		frames.clear()
	elif active and previous_us > 0 and not get_tree().paused and focus == null:
		frames.append(t - previous_us)
		if frames.size() >= 120:
			if sample_file != null:
				sample_file.store_line(JSON.stringify({"scene": state, "us": frames, "end_ms": now}))
				sample_file.flush()
			frames.clear()
	previous_us = t
