## Run with Godot --headless --path GodotProject --script <absolute path to this file>.
## UW_LIVE_SABOTAGE=drop suppresses the disconnect notification in a debug build.
extends SceneTree

var failures := 0
var disconnects := 0

func check(ok: bool, message: String) -> void:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", message)
	if not ok:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _on_pad(_id: int, connected: bool) -> void:
	if not connected:
		disconnects += 1

func _run() -> void:
	# An ephemeral port keeps this test independent from a running private build.
	OS.set_environment("UW_DEMO_PAD_PORT", "0")
	Engine.max_fps = 60
	var pad = load(get_script().resource_path.get_base_dir().path_join("pad.gd")).new()
	root.add_child(pad)
	pad.set_process(false)
	var player := PacketPeerUDP.new()
	player.set_dest_address("127.0.0.1", pad.receiver.get_local_port())
	var world := Node.new()
	world.name = "LA_World"
	root.add_child(world)
	current_scene = world
	var live_pause := PauseMenu.new()
	live_pause.name = "PauseMenu"
	world.add_child(live_pause)
	Input.joy_connection_changed.connect(_on_pad)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.put_packet(PackedByteArray([0, 0, 0, 129, 0, 0, 127, 0]))
	pad._process(0.0)
	check(pad.active and Engine.max_fps == 60 and pad.axes[1] == -127 and pad.axes[4] == 127, "movement and aim reach the active session")
	pad._process(0.0)
	check(pad.frames.size() == 1, "only a continuous play interval is measured")
	player.put_packet(PackedByteArray([0]))
	pad._process(0.0)
	check(paused and live_pause.open and disconnects == 1, "disconnect pauses with an uncaptured mouse")
	check(not pad.active and pad.axes == [0,0,0,0,0,0] and pad.frames.is_empty() and pad.previous_us == 0, "connection loss releases axes and flushes the partial sample")
	check(Engine.max_fps == 10, "disconnected pause throttles background work")
	player.put_packet(PackedByteArray([0]))
	pad._process(0.0)
	check(disconnects == 1, "duplicate disconnection does not toggle the menu")
	player.put_packet(PackedByteArray([0,0,0,0,0,0,0,0]))
	pad._process(0.0)
	check(pad.active and paused and Engine.max_fps == 60 and pad.frames.is_empty(), "reconnection restores the frame cap and waits for Resume")
	if live_pause.open:
		live_pause.toggle()
	pad._process(0.0)
	check(pad.frames.is_empty(), "resuming cannot count a menu interval as a gameplay stall")
	pad.last_input = Time.get_ticks_msec() - 2100
	pad._process(0.0)
	check(paused and disconnects == 2, "a missing heartbeat pauses too")
	paused = false
	var log_path: String = pad.sample_file.get_path()
	pad.sample_file.close()
	var rows := FileAccess.get_file_as_string(log_path).split("\n", false)
	check(rows.size() == 1 and JSON.parse_string(rows[0]).us.size() == 1, "only the completed interval was saved")
	DirAccess.remove_absolute(log_path)
	pad.free()
	world.free()
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
