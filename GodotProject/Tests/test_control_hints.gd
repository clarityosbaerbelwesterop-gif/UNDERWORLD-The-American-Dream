extends SceneTree
## UI only. UW_HUD_SABOTAGE=keyboard ignores live controller bindings in the hints.
var failed := 0

func check(ok: bool, message: String) -> void:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", message)
	if not ok:
		failed += 1

func _initialize() -> void:
	_run.call_deferred()

func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	return event

func _run() -> void:
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").is_empty():
		quit(2)
		return
	var world := (load(CampaignSlots.LA_SCENE) as PackedScene).instantiate() as WorldRoot
	world.save_slot = ""
	root.add_child(world)
	for i in 5:
		await process_frame
	var hud := world.get_node("HUD") as HUD
	var wh := world.get_node("WorldHUD") as WorldHUD
	var hints := hud.control_hints
	check(not hints.visible, "no generic help panel obscures exploration")
	var manager := MissionManager.new()
	manager.mission = load("res://Data/Missions/M01_DeadDrop.tres") as MissionData
	manager.save_slot = ""
	world.add_child(manager)
	wh.bind_mission(manager)
	var pad := _pad(JOY_BUTTON_DPAD_RIGHT)
	root.push_input(pad)
	pad.pressed = false
	root.push_input(pad)
	var obj := ObjectiveData.new()
	obj.kind = ObjectiveData.Kind.ENTER_AREA
	obj.target_path = ^"PlayerCar"
	# T-MIS-09: a hint shows only while its button does something, so he has to stand at the door.
	manager.objective_started.emit(0, obj)
	check(not hints.visible, "the car is out of reach: no 'Get in' (%s)" % hints.text)
	manager.player = world.player
	manager.level = world
	manager.state = MissionManager.State.RUNNING
	manager.set_physics_process(false)
	var ride := world.get_node("PlayerCar") as Vehicle
	world.player.global_position = ride.get_enter_pose(&"SOCKET_Exit_Left").origin
	check(world.player.enterable_vehicle() == ride, "at the door of the car")
	manager.objective_started.emit(0, obj)
	check(hints.is_visible_in_tree() and hints.text.contains("[Y]  Get in"), "vehicle objective uses the actual pad boarding action: " + hints.text)
	UWSettings.rebind("interact", _pad(JOY_BUTTON_X), self)
	check(hints.text.contains("[X]  Get in"), "rebinding updates an already visible boarding prompt")
	for i in manager.mission.objectives.size():
		var step := manager.mission.objectives[i]
		if step.kind == ObjectiveData.Kind.SURVIVE:
			manager.objective_started.emit(i, step)
			check(hints.text.contains("[LT]  Aim") and hints.text.contains("[RT]  Fire") and hints.text.contains("[Y]  Reload")
				and hints.text.contains("[D-pad right]"), "M01 fight shows the swapped reload button, both triggers and weapon cycle")
		if step.kind == ObjectiveData.Kind.INTERACT:
			manager.current_index = i
			manager.objective_started.emit(i, step)
			check(not hints.text.contains("Interact"), "nothing within reach: no 'Interact'")
			var thing := Node3D.new()
			thing.name = "ProbeThing"
			var use := Interactable.new()
			use.name = "Interact"
			thing.add_child(use)
			world.add_child(thing)
			thing.global_position = world.player.global_position
			step = step.duplicate()
			step.target_path = ^"ProbeThing/Interact"
			manager.mission = manager.mission.duplicate()
			manager.mission.objectives = manager.mission.objectives.duplicate()
			manager.mission.objectives[i] = step
			manager.objective_started.emit(i, step)
			check(hints.text.contains("[X]  Interact"), "M01 package uses the shared action")
	UWSettings.set_language("de", self)
	check(hints.text.contains("[X]  Interagieren"), "live German interaction prompt")
	var car := world.get_node("PlayerCar") as Vehicle
	world.player.vehicle_changed.emit(car)
	check(not hints.text.contains("aussteigen") and not hints.text.contains("Aussteigen"), "nobody at the wheel: no hint for getting out")
	car.state = Vehicle.State.DRIVING
	hints.call("_refresh")
	check(hints.text.contains("[RT]  Gas geben") and hints.text.contains("[LT]  Bremsen") and hints.text.contains("[RB]  Handbremse")
		and hints.text.contains("[X]  Aussteigen"), "car overrides the objective with German driver controls")
	car.state = Vehicle.State.IDLE
	var plane := Aircraft.new()
	world.player.vehicle_changed.emit(plane)
	check(hints.text.contains("[L3]  Vollgas") and hints.text.contains("[B]  Gas weg") and hints.text.contains("[Linker Stick runter]  Hochziehen")
		and hints.text.contains("Rollen") and not hints.text.contains("Handbremse"), "Wings shows the flight actions instead of car inputs: " + hints.text)
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = true
	root.push_input(key)
	key.pressed = false
	root.push_input(key)
	check(hints.text.contains("[S]  Hochziehen"), "keyboard input immediately changes the pitch hint")
	var axis := InputEventJoypadMotion.new()
	axis.axis = JOY_AXIS_LEFT_Y
	axis.axis_value = 0.1
	root.push_input(axis)
	check(hints.text.contains("[S]"), "stick drift cannot replace keyboard hints")
	axis.axis_value = 0.8
	root.push_input(axis)
	UWSettings.set_language("en", self)
	check(hints.text.contains("[Left stick down]  Pull up"), "stick movement restores English gamepad controls")
	wh.set_letterbox(true)
	check(not hints.is_visible_in_tree(), "cinema hides flight hints")
	wh.set_letterbox(false)
	UWSettings.values.hud = false
	UWSettings.apply(self)
	check(not hints.is_visible_in_tree(), "HUD off hides flight hints")
	UWSettings.reset_to_defaults(self)
	check(hints.is_visible_in_tree() and hints.text.contains("Full throttle"), "restoring the HUD restores flight hints")
	world.player.vehicle_changed.emit(null)
	plane.free()
	manager.mission_failed.emit("test")
	check(not hints.visible, "failure clears the on-foot objective prompt")
	world.queue_free()
	await process_frame
	await process_frame
	print("[GPTEST] RESULT: ", "PASS" if failed == 0 else "FAIL")
	quit(0 if failed == 0 else 1)
