extends SceneTree
## Input.parse_input_event reaches the viewport AND the global physics action state.
## UW_PAD_SABOTAGE=resume restores the leaked menu presses (debug only).
const PAD := preload("res://Tests/tools/demo_pad.gd")
var failures := 0
var jumps := 0
var crouches := 0

func check(ok: bool, message: String) -> void:
	print("[GPTEST]", "[PASS] " if ok else "[FAIL] ", message)
	failures += 0 if ok else 1

func _initialize() -> void:
	_run.call_deferred()

func _settle(count := 3) -> void:
	for i in count:
		await physics_frame
	await process_frame

func _run() -> void:
	if OS.get_environment("UW_SAVE_DIR").is_empty():
		quit(2)
		return
	var world := (load(CampaignSlots.NY_SCENE) as PackedScene).instantiate() as WorldRoot
	world.save_slot = ""
	root.add_child(world)
	var p := world.player
	var menu := world.get_node("PauseMenu") as PauseMenu
	p.jumped.connect(func(): jumps += 1)
	p.crouch_changed.connect(func(_on): crouches += 1)
	await _settle(30)
	check(p.input_enabled and p.is_on_floor() and not p.is_crouching, "on foot on the Brooklyn pavement")
	PAD.tap(JOY_BUTTON_START)
	await _settle()
	check(paused and menu.open and root.gui_get_focus_owner() == menu.main_box.get_node("Resume"), "Start pauses with Resume focused")
	PAD.tap(JOY_BUTTON_A)
	await _settle(10)
	check(not paused and not menu.open and p.is_on_floor() and jumps == 0 and p._jump_buffer == 0, "quick A resumes without jumping or buffering a jump")
	# A leaked jump in the negative control must not hide the B case.
	await _settle(65)
	PAD.tap(JOY_BUTTON_START)
	await _settle()
	PAD.button(JOY_BUTTON_B, true)
	await _settle()
	check(not paused and not menu.open and not p.is_crouching and crouches == 0, "held B resumes without crouching")
	check(not Input.is_action_pressed("crouch"), "menu B cannot remain held as the throttle-cut action")
	PAD.button(JOY_BUTTON_B, false)
	await _settle(4)
	check(crouches == 0 and not p.is_crouching, "B release leaves the standing pose unchanged")
	PAD.tap(JOY_BUTTON_B)
	await _settle()
	check(p.is_crouching and crouches == 1 and not paused, "a fresh B still crouches")
	PAD.tap(JOY_BUTTON_START)
	await _settle()
	PAD.tap(JOY_BUTTON_A)
	await _settle()
	check(not paused and p.is_crouching and crouches == 1, "A resumes without standing up from a crouch")
	PAD.tap(JOY_BUTTON_B)
	await _settle()
	check(not p.is_crouching and crouches == 2, "a new B stands back up")
	var swap := InputEventJoypadButton.new()
	swap.button_index = JOY_BUTTON_B
	UWSettings.rebind("jump", swap, self)
	PAD.tap(JOY_BUTTON_START)
	await _settle()
	PAD.tap(JOY_BUTTON_B)
	await _settle()
	check(not paused and jumps == 0 and p.is_on_floor(), "B resumes without jumping after swapping jump and crouch")
	UWSettings.reset_to_defaults(self)
	PAD.tap(JOY_BUTTON_START)
	await _settle()
	PAD.button(JOY_BUTTON_A, true)
	await _settle()
	PAD.button(JOY_BUTTON_A, false)
	check(not paused and not menu.open, "release of a longer A press resumes immediately")
	await _settle()
	PAD.tap(JOY_BUTTON_START)
	await _settle()
	PAD.tap(JOY_BUTTON_A)
	PAD.tap(JOY_BUTTON_A)
	await _settle()
	check(jumps == 1 and not p.is_on_floor(), "a fresh A before the next physics tick can jump")
	paused = false
	world.queue_free()
	await _settle(5)
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	await AudioDirector.quit_game(self, 0 if failures == 0 else 1)
