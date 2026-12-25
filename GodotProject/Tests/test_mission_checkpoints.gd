extends SceneTree
## T-MIS-10 - a failed, quit or reloaded mission goes on at the last step reached, at every story station.
## Real worlds, the real mission sets and the real answers on the failure screen. Travel is done by placing him (or his
## car); every change of the mission itself goes the way it goes in play: markers, areas, doors, pickups, deliveries,
## hits, the save file. The one play-through with nothing but inputs is T-QA-29.
##   1  input after a failure, a death and an arrest          4  storage error: one reward, not two
##   2  the failure screen with keyboard and gamepad          5  table: every step of every station: fail, retry
##   3  the people of a mission stay for their talk           6  table: every step saved, loaded into a new world
## Negative controls (debug builds): UW_CHECKPOINT_SABOTAGE = first_step | no_la_save | hot_input | runaway | double_pay | loose_car
## Shorter runs while working: UW_CP_ONLY=input|screen|partner|pay|M04_TheRaid|...   (several with commas; all = everything in one run)
## The gate ends a suite after 600 s and the whole table takes about 450 s on a free machine, so the gate runs it in two
## files: this one does parts 1 to 4 and Los Angeles with Dead Drop, test_mission_checkpoints_ny.gd does Brooklyn.
const STATE := MissionManager.State
const VALID := preload("res://Scripts/mission/ny_story_checkpoint.gd")
const LA := "res://Scenes/World/LA_World.tscn"
const NY := "res://Scenes/World/NY_World.tscn"
const PACE := 60

var failures := 0
var checks := 0
var w: WorldRoot
var st: StoryMissions
var kept: Array = []                 # {city, station, step, file}: what phase 6 loads
var only := OS.get_environment("UW_CP_ONLY")

func check(ok: bool, message: String) -> bool:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", message)
	failures += 0 if ok else 1
	return ok

## What this file does when nobody chose a part (the Brooklyn file answers "NY").
func gate_part() -> String:
	return "input,screen,partner,pay,LA"

func _initialize() -> void:
	if only == "":
		only = gate_part()
	elif only == "all":
		only = ""
	_run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func until(f: Callable, s: float) -> bool:
	for i in int(s * PACE):
		if f.call():
			return true
		await physics_frame
	return f.call()

func wants(part: String) -> bool:
	return only == "" or part in only.split(",")

# --- the world ----------------------------------------------------------------------------------
func file_of(city: String) -> String:
	return "world_" + city.to_lower()

func open(city: String) -> void:
	await close()
	w = (load(LA if city == "LA" else NY) as PackedScene).instantiate() as WorldRoot
	root.add_child(w)
	current_scene = w
	st = w.get_node("Story")
	st.auto_chapter_switch = false
	await until(func(): return st.is_active() and st.manager != null and st.manager.state == STATE.RUNNING or st.marker != null, 5.0)
	await frames(10)

func close() -> void:
	if is_instance_valid(w):
		w.queue_free()
		await frames(4)
	w = null
	for a in InputMap.get_actions():
		Input.action_release(a)

func begin(city: String, done: Array, cash := 1000) -> void:
	await close()
	SaveGame.write(file_of(city), {"kind": file_of(city), "cash": cash, "story": done, "jobs": []})
	await open(city)

func to_marker() -> bool:
	if not await until(func(): return is_instance_valid(st.marker), 8.0):
		return false
	var jobs := w.get_node_or_null("SideJobs") as SideJobManager
	if jobs != null and jobs.is_active():
		check(false, "no side job started by itself before %s (%s)" % [st.next_mission().get("id", ""), jobs.active.get("id")])     # T-MIS-11
		jobs.fail("not asked for")
	var ride := w.player.vehicle as Vehicle
	if ride != null:                                     # to the kerb first: another car may stand at his door
		put_car(ride, CheckpointWorld.kerb(w, ride.global_position + Vector3(0, 0, 20), ride.global_rotation.y, ride).origin)
		await frames(20)
	await leave()                                        # Arrival ends in Sam's car since T-CINE-01
	place(st.marker.global_position)
	return await until(func(): return st.manager != null and st.manager.state == STATE.RUNNING, 5.0)

func place(at: Vector3) -> void:
	var p := w.player
	p.global_position = at + Vector3.UP * 0.15
	p.velocity = Vector3.ZERO

func hit(hp: DamageReceiver) -> void:
	hp.invulnerable = false
	var i := DamageInfo.new()
	i.amount = 9999.0
	i.base_damage = 9999.0
	hp.apply_damage(i)

# --- keys and pad -------------------------------------------------------------------------------
func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame
		await physics_frame

func pad(button: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame
		await physics_frame

## Answer the screen: A / Enter on "Retry", one down for "Quit".
func answer(retry := true, with_pad := true) -> bool:
	if not await until(func(): return FailScreen.up() and FailScreen.current.armed, 8.0):
		return false
	if is_instance_valid(st) and is_instance_valid(st.set_root):            # it fails at full speed: the stop is no crash
		for n in st.set_root.get_children():
			if n is Vehicle and not n.is_wrecked():
				(n as Vehicle).roll_on(Vector3(0, 0, 25))
	if not retry:
		if with_pad: await pad(JOY_BUTTON_DPAD_DOWN)
		else: await key(KEY_DOWN)
	if with_pad: await pad(JOY_BUTTON_A)
	else: await key(KEY_ENTER)
	return await until(func(): return not FailScreen.up() and not InputGate.closed(), 25.0)

# --- 1 input ------------------------------------------------------------------------------------
func _input_part() -> void:
	print("[GPTEST] == nothing he still holds acts after a failure, a death, an arrest")
	await begin("LA", ["M00_Arrival", "M02_TheRoute", "M01_DeadDrop"])
	var wc := w.player.get_node("WeaponController") as PlayerWeaponController
	wc.give("WPN_SMG_01", 120)                      # an automatic: it fires as long as the trigger is held
	wc.select("WPN_SMG_01")
	await to_marker()
	st.end_shots()
	await frames(90)
	for n in get_nodes_in_group(&"raid"):
		(n as MissionEnemy).deactivate()
	var shots := [0]
	wc.shot_fired.connect(func(_s): shots[0] += 1)
	Input.action_press("fire")
	await until(func(): return shots[0] > 0, 3.0)
	check(shots[0] > 0, "the gun fires while he holds the trigger (%d)" % shots[0])
	Input.action_press("move_forward")
	hit(w.player.health)
	await frames(3)
	shots[0] = 0
	await until(func(): return FailScreen.up() and FailScreen.current.armed, 8.0)
	await pad(JOY_BUTTON_A)
	check(await until(func(): return not FailScreen.up() and st.manager.state == STATE.RUNNING, 20.0), "he goes on")
	var from := w.player.global_position
	await frames(90)
	check(shots[0] == 0, "a trigger held since before the failure fires nothing after it (%d rounds)" % shots[0])
	check(w.player.global_position.distance_to(from) < 0.3, "a stick held since before the failure walks nowhere (%.2f m)" % w.player.global_position.distance_to(from))
	Input.action_release("fire")
	Input.action_release("move_forward")
	await frames(4)
	st.end_shots()
	Input.action_press("move_forward")
	await frames(60)
	Input.action_release("move_forward")
	check(w.player.global_position.distance_to(from) > 1.0, "let go and pressed again he walks (%.2f m)" % w.player.global_position.distance_to(from))
	# death and arrest on the street
	await begin("LA", ["M00_Arrival"])
	var rs := w.get_node("Respawn") as RespawnSystem
	var hud := w.get_node("WorldHUD") as WorldHUD
	for kind: String in ["wasted", "busted"]:
		Input.action_press("move_forward")
		if kind == "wasted":
			hit(w.player.health)
		else:
			rs._run("busted")
		check(await until(func(): return rs.busy, 1.0) and hud._why.text == UWSettings.text(kind + "_why"), "%s says what happened: '%s'" % [kind, hud._why.text])
		await until(func(): return not rs.busy, 10.0)
		await frames(5)
		from = w.player.global_position
		await frames(60)
		check(w.player.global_position.distance_to(from) < 0.3, "%s: the held stick walks nowhere at the door (%.2f m)" % [kind, w.player.global_position.distance_to(from)])
		Input.action_release("move_forward")
		await frames(5)
		check(w.player.input_enabled, "%s: hands off, and he is free" % kind)

# --- 2 screen -----------------------------------------------------------------------------------
func _screen_part() -> void:
	print("[GPTEST] == the failure screen, keyboard and gamepad, retry and quit")
	await begin("LA", [])
	await to_marker()
	await reach(0)
	await reach(1)
	await reach(2)
	var hud := w.get_node("HUD") as CanvasLayer
	st.manager.mission_car.health = 0.0
	await frames(2)
	check(st.manager.state == STATE.FAILED and FailScreen.up(), "the wreck of the mission car is a failure with a screen")
	var s := FailScreen.current
	check((s._box.get_node("Title") as Label).text == UWSettings.text("fail_title") and s._reason_label.text == UWSettings.text("fail_sedan_destroyed"),
		"it says why: '%s'" % s._reason_label.text)
	check(not hud.visible and not s.retry_button.visible and Engine.time_scale < 0.6, "the picture slows down, the HUD is gone, no button yet")
	var view := s.get_viewport().get_visible_rect().size
	var shade := s._root.get_node("Shade") as ColorRect
	var shade_on_screen := shade.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, shade.size)
	check(shade_on_screen.size.x >= view.x - 1.0 and shade_on_screen.size.y >= view.y - 1.0 and shade.color.a > 0.2,
		"the picture behind the words is dimmed over the whole screen (%d x %d of %d x %d)" % [shade_on_screen.size.x, shade_on_screen.size.y, view.x, view.y])
	check(s._black.size.x >= view.x - 1.0 and s._black.size.y >= view.y - 1.0,
		"the black that covers the restart is as large as the screen (%d x %d)" % [s._black.size.x, s._black.size.y])
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	check(not s.answered and FailScreen.up(), "a button hammered in the fight answers nothing")
	await until(func(): return s.armed, 8.0)
	check(paused and is_equal_approx(Engine.time_scale, 1.0) and s.retry_button.has_focus(), "the picture stands still, Retry has the focus")
	check(s._hint.visible and s._hint.text != "", "the keys are named: '%s'" % s._hint.text)
	await key(KEY_ESCAPE)
	await key(KEY_M)
	check(paused and FailScreen.up() and not (w.get_node("PauseMenu") as PauseMenu).open, "no pause menu and no map on top of it")
	await frames(300)
	check(st.manager.state == STATE.FAILED, "nothing restarts by itself")
	await key(KEY_DOWN)
	check(s.quit_button.has_focus(), "down: Quit mission")
	await key(KEY_UP)
	await key(KEY_ENTER)
	check(await until(func(): return not FailScreen.up() and st.manager != null and st.manager.state == STATE.RUNNING, 20.0) and st.manager.current_index == 3 and not paused,
		"Enter on Retry: he goes on at step 3 (step %d)" % st.manager.current_index)
	await until(func(): return w.find_child("FailScreen", false, false) == null, 3.0)
	check(hud.visible, "the HUD is back")
	hit(w.player.health)
	check(await answer(false, true), "gamepad: down, A")
	await frames(10)
	check(not st.is_active() and st.marker != null and w.cash == 1000 and not w.player.is_dead() and w.player.input_enabled, "Quit mission: free on the street, marker back, nothing paid")
	check(not SaveGame.read("world_la").has("story_checkpoint"), "and the save names no running mission")
	var p := w.player.global_position
	check(absf(p.z - 168.0) > 5.0 and Vector2(p.x + 212, p.z - 175).length() > 3.0, "he stands beside the marker, not in the road and not on it (%s)" % p)
	UWSettings.values["language"] = "de"
	UWSettings.apply_locale(self)
	for why in ["Jason died", "Sedan destroyed", "Mission vehicle wrecked", "Package destroyed", "Package left behind", "Cargo left behind", "Cargo vehicle lost", "Car rolled over", "Cargo car rolled over",
			"Take the cash in the getaway car", "Plane destroyed", "Progress could not be saved. Check storage.", "gone:Sam", "gone:Buyer"]:
		if FailScreen.plain(why) == why or FailScreen.plain(why).begins_with("gone"):
			check(false, "no plain words for '%s'" % why)
	check(UWSettings.TEXT_EN.keys().all(func(k): return not k.begins_with("fail_") or UWSettings.TEXT_DE.has(k)), "every reason has plain words, English and German")
	UWSettings.values["language"] = "en"
	UWSettings.apply_locale(self)

# --- 3 partners ---------------------------------------------------------------------------------
func _partner_part() -> void:
	print("[GPTEST] == Sam stays for his talk")
	await begin("LA", [])
	await to_marker()
	await frames(180)                                  # the ways are there: he could run
	var sam := st.set_root.get_node("Sam") as NPCController
	var post := sam.global_position
	AIPerception.emit_noise(self, post + Vector3(8, 0, 0), 60.0, w.player, "gunshot")
	await frames(240)
	check(sam.get_state() == "idle" and sam.global_position.distance_to(post) < 1.0, "a shot beside him: he stays (%s, %.1f m from his place)" % [sam.get_state(), sam.global_position.distance_to(post)])
	var back := w.player.global_position
	place(post + Vector3(-110, 0, -4))
	sam.queue_free()
	await frames(10)
	sam = st.set_root.get_node_or_null("Sam")
	check(st.manager.state == STATE.RUNNING and sam != null and sam.global_position.distance_to(post) < 1.0, "lost while nobody is near: he is put back, no failure")
	place(back)
	await until(func(): return w.stands(), 10.0)
	place((st.set_root.get_node("Area_Sam") as Node3D).global_position + Vector3(1.5, 0, 0))
	await until(func(): return st.dialogue_cam != null or st.manager.state == STATE.FAILED, 4.0)
	var off := sam.global_position.distance_to(w.player.global_position) if is_instance_valid(sam) else INF
	check(st.dialogue_cam != null and off < 8.0, "the talk is played with him (camera %s, he is %.1f m away)" % [st.dialogue_cam != null, off])
	if not is_instance_valid(sam):
		return
	hit(sam.health)
	await frames(4)
	check(st.manager.state == STATE.FAILED and st.dialogue_cam == null, "without him there is no talk, the mission fails (%s)" % STATE.keys()[st.manager.state])
	check(FailScreen.up() and FailScreen.current._reason_label.text == "Sam is gone.", "and says so")
	await answer()
	sam = st.set_root.get_node_or_null("Sam")
	await talk_there()
	check(st.manager.current_index == 1 and sam != null and not sam.is_dead() and sam.global_position.distance_to(post) < 1.0, "the checkpoint brings him back to his place")
	check(st.dialogue_cam != null and w.player.global_position.distance_to(post) < 5.0, "and the talk is played with both of them")
	await reach(1)
	await frames(3)
	check(not (st.set_root.get_node("Sam") as NPCController).steady, "after his last line he is a man like any other")

# --- 4 pay --------------------------------------------------------------------------------------
func _pay_part() -> void:
	print("[GPTEST] == the disk refuses the last save: paid once")
	await begin("LA", [])
	await to_marker()
	var paid: Array = []
	w.cash_changed.connect(func(_c, d, why): if d != 0: paid.append([d, why]))
	await reach(0)
	await reach(1)
	await reach(2)
	w.add_cash(120, "found")
	var temp := SaveGame.path("world_la") + ".tmp"
	DirAccess.make_dir_absolute(temp)
	await reach(3)
	await frames(3)
	check(st.manager != null and st.manager.state == STATE.FAILED, "the write fails: the mission says so instead of paying")
	DirAccess.remove_absolute(temp)
	await answer()
	check(st.manager.current_index == 3, "he goes on at the last step (%d)" % st.manager.current_index)
	await reach(3)
	await until(func(): return not st.is_active(), 4.0)
	check(w.cash == 1000 + 120 + 500, "one reward and the money he found (%d, paid %s)" % [w.cash, str(paid)])
	var d := SaveGame.read("world_la")
	check(int(d.cash) == 1620 and d.story.count("M00_Arrival") == 1 and not d.has("story_checkpoint"), "the same on disk")
	await open("LA")
	check(w.cash == 1620 and not st.is_active() and st.next_mission().id == "M02_TheRoute", "and after Continue")

# --- 5 table ------------------------------------------------------------------------------------
func obj() -> ObjectiveData:
	return st.manager.current_objective() if st.manager != null else null

func node(path: Variant) -> Node:
	return st.set_root.get_node_or_null(NodePath(String(path)))

func board(car: Vehicle) -> bool:
	place(car.get_socket(&"SOCKET_Exit_Left").global_position)
	await frames(3)
	if not w.player.try_enter_vehicle():
		return false
	return await until(func(): return w.player.vehicle != null and (w.player.vehicle as Vehicle).state == Vehicle.State.DRIVING, 6.0)

func put_car(car: Vehicle, at: Vector3) -> void:
	car.global_position = at + Vector3.UP * 0.4
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO

func leave() -> void:
	var car := w.player.vehicle as Vehicle
	if car == null:
		return
	car.linear_velocity = Vector3.ZERO
	await frames(2)
	car.request_exit()
	await until(func(): return w.player.vehicle == null, 6.0)
	await frames(4)

func a_car() -> Vehicle:
	if st.manager.mission_car != null:
		return st.manager.mission_car
	for n in st.set_root.get_children():
		if n is Vehicle and not String(n.name).begins_with("Film"):
			return n
	return w.get_node("PlayerCar")

## A talk begins when the black has lifted and its stage is clear, not behind it (T-CINE-01).
func talk_there() -> void:
	var m := st.manager
	if m != null and m.current_objective() != null and m.current_objective().has_meta(&"uw_cam_on"):
		await until(func(): return st.dialogue_cam != null or st.manager != m or m.state != STATE.RUNNING, 6.0)

## Do what step `i` asks for. True when the mission has moved on.
func reach(i: int) -> bool:
	var m := st.manager
	if m == null or m.current_index != i or m.state != STATE.RUNNING:
		return false
	var o := m.current_objective()
	st.end_shots()
	var moved := func() -> bool: return st.manager != m or m.current_index != i or m.state != STATE.RUNNING
	if o.has_meta(&"uw_wanted_clear"):
		await frames(5)
		(w.get_node("Wanted") as WantedSystem).set_level(0, "test")
	elif o.has_meta(&"uw_require_in"):
		var plane := node(o.get_meta(&"uw_require_in")) as Aircraft
		place(plane.get_socket(&"SOCKET_Exit_Left").global_position)
		await frames(3)
		w.player.try_enter_vehicle()
	elif o.has_meta(&"uw_require_alt"):
		(w.player.vehicle as Aircraft).global_position.y = float(o.get_meta(&"uw_require_alt")) + 20.0
	elif o.has_meta(&"uw_require_beyond_x"):
		(w.player.vehicle as Aircraft).global_position.x = float(o.get_meta(&"uw_require_beyond_x")) + 20.0
	elif o.auto_seconds > 0.0:
		await talk_there()
		await frames(20)
		if st.credits != null:
			await frames(10)
			Input.action_press("interact")
			await frames(2)
			Input.action_release("interact")
		elif st.dialogue_cam != null:
			Input.action_press("interact")
			await until(moved, 3.0)
			Input.action_release("interact")
	elif o.kind == ObjectiveData.Kind.SURVIVE:
		for n in get_nodes_in_group(o.target_group):
			if is_instance_valid(n) and st.set_root.is_ancestor_of(n) and not n.is_dead():
				hit(n.health)
	elif o.kind == ObjectiveData.Kind.INTERACT:
		await leave()
		place((node(o.target_path) as Node3D).global_position + Vector3(0, 0, -1.0))
		await until(func(): return w.player.input_enabled and w.player.is_on_floor(), 3.0)
		if not w.player.try_interact():
			place((node(o.target_path) as Node3D).global_position + Vector3(0, 0, 1.0))
			await frames(20)
			w.player.try_interact()
	else:
		var to := node(o.target_path)
		if to is Vehicle:
			await leave()
			await board(to)
		elif o.has_meta(&"uw_in_car"):                 # it counts only in that car (T-CINE-01)
			var car := node(o.get_meta(&"uw_in_car")) as Vehicle
			if w.player.vehicle != car:
				await leave()
				await board(car)
			put_car(car, (to as Node3D).global_position)
		elif o.requires_package:
			if w.player.vehicle == null:
				await board(a_car())
			put_car(w.player.vehicle, (to as Node3D).global_position)
		elif w.player.vehicle != null and not o.has_meta(&"uw_on_foot") and o.kind == ObjectiveData.Kind.ENTER_AREA:
			put_car(w.player.vehicle, (to as Node3D).global_position)
		else:
			await leave()
			place((to as Node3D).global_position + Vector3(0.6, 0, 0.6))
	# A step with a clock lasts as long as its spoken lines since T-AUD-04: wait for the clock of the mission, not of the data.
	return await until(moved, maxf(maxf(o.auto_seconds, m._auto_left) + 3.0, 8.0))

## Every way this step can go wrong.
func reasons() -> Array:
	var m := st.manager
	var out := ["death"]
	if m.mission_car != null and not (m as Object).get("consumed"):
		out.append("car")
	if is_instance_valid(m.package) and m.package.is_held():
		out.append("load")
		out.append("left")
	for who: String in st._partners:
		if st._partners[who].has("post") and not st._partners[who].ally and m.current_index <= st._partners[who].until:
			out.append("gone:" + who)
			break
	if m.mission_aircraft != null:
		out.append("plane")
	return out

func go_wrong(how: String) -> void:
	match how.get_slice(":", 0):
		"death": hit(w.player.health)
		"car": st.manager.mission_car.health = 0.0
		"load": hit(st.manager.package.health)
		"left":                                   # he puts it down and is somewhere else
			await leave()
			var cargo := st.manager.package
			if cargo.is_carried():
				cargo.drop()
			var way := Vector3(st.manager.package_stray_distance + 30.0, 0, 0)
			place(w.player.global_position + (way if w.player.global_position.x < 0.0 else -way))
		"gone":
			var npc := node(how.get_slice(":", 1)) as NPCController
			if npc.global_position.distance_to(w.player.global_position) < StoryMissions.UNSEEN:
				npc.queue_free()
			else:
				hit(npc.health)                 # far away only his death counts: who is merely missing is put back unseen
		"plane": st.manager.mission_aircraft.wrecked.emit()

## What stands where this car stands (only for the message of a red check).
func beside(car: Vehicle) -> String:
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 1.0, 6.5)
	q.shape = box
	q.transform = Transform3D(car.global_basis, car.global_position + Vector3.UP * 1.2)
	q.collision_mask = 1 | 2 | 4 | 8
	q.exclude = [car.get_rid()]
	var out: PackedStringArray = []
	for r in car.get_world_3d().direct_space_state.intersect_shape(q, 8):
		out.append("%s at %s" % [r.collider.get_path().get_concatenated_names().right(60), (r.collider as Node3D).global_position])
	return ", ".join(out)

func rounds() -> Dictionary:
	return (w.player.get_node("WeaponController") as PlayerWeaponController).to_save()

func in_traffic(car: Node3D) -> bool:
	var x := absf(fposmod(car.global_position.x - WorldLayout.ORIGIN + 42.0, 84.0) - 42.0)
	var z := absf(fposmod(car.global_position.z - WorldLayout.ORIGIN + 42.0, 84.0) - 42.0)
	if not WorldLayout.in_district(car.global_position) or minf(x, z) > WorldLayout.ROAD_HALF:
		return false
	return minf(x, z) < 2.9 or maxf(x, z) < 11.5            # in a lane, or on a junction / its crossings

## "" = the world is as step `i` needs it, else what is wrong.
func wrong(i: int, was: Dictionary) -> String:
	var m := st.manager
	if m == null or m.state != STATE.RUNNING or m.current_index != i:
		return "at step %s instead of %d" % [str(m.current_index) if m != null else "none", i]
	var p := w.player
	var o := obj()
	if p.is_dead() or p.health.health < p.health.max_health * 0.39 or p.vehicle != null:
		return "Jason is not on his feet (%.0f hp)" % p.health.health
	if w.cash != was.cash:
		return "money %d instead of %d" % [w.cash, was.cash]
	if rounds() != was.rounds:
		return "ammunition %s instead of %s" % [rounds(), was.rounds]
	var stars := (w.get_node("Wanted") as WantedSystem).stars
	if stars != int(o.get_meta(&"uw_wanted", 0)):
		return "%d stars" % stars
	if (w.get_node("WorldHUD") as WorldHUD).objective_label.text != m.objective_line() or o.text != "" and m.objective_line() == "":
		return "objective text '%s'" % (w.get_node("WorldHUD") as WorldHUD).objective_label.text
	var h: float = (w.get_node("TimeOfDay") as TimeOfDay).hour
	var due: float = float(o.get_meta(&"uw_hour", was.hour))
	if absf(h - due) > 0.35:
		return "clock %.2f instead of %.2f" % [h, due]
	for n in st.set_root.get_children():
		if n is Vehicle and not String(n.name).begins_with("Film"):
			if not CheckpointWorld.whole(n):
				return "%s is damaged (%.0f, at %s, %.1f m/s, up %.2f; beside it: %s)" % [n.name, n.health, n.global_position, n.linear_velocity.length(), n.global_basis.y.y, beside(n)]
			if in_traffic(n) and not bool(st.current.get("no_traffic", false)):
				return "%s stands in the traffic at %s" % [n.name, n.global_position]
	if was.rode != "":
		var near := INF
		for v in get_nodes_in_group(&"vehicles"):
			if v is Vehicle and String(v.data.id) == was.rode and CheckpointWorld.whole(v) and (not in_traffic(v) or bool(st.current.get("no_traffic", false))):
				near = minf(near, v.global_position.distance_to(p.global_position))
		if near > 40.0:
			return "the car he came in (%s) is %.0f m away" % [was.rode, near]
	var cargo := "none"
	if is_instance_valid(m.package) and not m.package.is_queued_for_deletion():
		cargo = "held" if m.package.is_held() else "there"
	if cargo != was.cargo:
		return "cargo %s instead of %s" % [cargo, was.cargo]
	for who: String in st._partners:
		var q: Dictionary = st._partners[who]
		if q.has("post") and not q.ally and i <= q.until and not st._partner_there(who):
			return who + " is not at his place"
	if o.has_meta(&"uw_cam_on") and st.dialogue_cam == null and st._dialogue_return == null:
		return "the talk is not played"
	return ""

func situation() -> Dictionary:
	var m := st.manager
	var cargo := "none"
	if is_instance_valid(m.package) and not m.package.is_queued_for_deletion():
		cargo = "held" if m.package.is_held() else "there"
	return {"cash": w.cash, "rounds": rounds(), "hour": (w.get_node("TimeOfDay") as TimeOfDay).hour, "cargo": cargo,
		"rode": String((w.player.vehicle as Vehicle).data.id) if w.player.vehicle is Vehicle else ""}

func _station(m: Dictionary, city: String) -> void:
	var id := String(m.id)
	if not await to_marker() or st.current.id != id:
		var jobs := w.get_node_or_null("SideJobs") as SideJobManager
		check(false, "%s starts at its marker (running: '%s', job: %s, marker: %s, he is at %s, in %s)" % [id, st.current.get("id", ""),
			jobs != null and jobs.is_active(), st.marker.global_position if is_instance_valid(st.marker) else null, w.player.global_position, w.player.vehicle])
		return
	var before := w.cash
	var reward: int = st.manager.mission.reward_cash
	var bad: PackedStringArray = []
	var tries := 0
	var last := 0                              # where a failure goes back to
	var was := situation()
	var steps: int = st.manager.mission.objectives.size()
	for i in steps:
		if st.manager.current_index != i:
			break
		if i > 0 and not m.objectives[i - 1].has("no_checkpoint"):
			last = i
			was = situation()
			was.rounds = rounds()
		await frames(2)
		w.save()
		var file := SaveGame.read(file_of(city))
		var cp: Variant = file.get("story_checkpoint")
		if not VALID.valid(cp, m) or int(cp.checkpoint_index) != last - 1:
			bad.append("step %d: the save says %s" % [i, str(cp.checkpoint_index) if cp is Dictionary else "nothing"])
		else:
			kept.append({"city": city, "station": m, "step": last, "at": i, "file": file, "was": was.duplicate()})
		var n := 0
		for how: String in reasons():
			# half way through the step he has spent rounds and is wanted: neither may stay
			var wc := w.player.get_node("WeaponController") as PlayerWeaponController
			if wc.weapon != null and wc.weapon.ammo > 0 and not wc.weapon.data.is_melee():
				wc.weapon.set_ammo(wc.weapon.ammo - 1, wc.weapon.reserve)
			var wanted := w.get_node("Wanted") as WantedSystem
			if wanted.stars == 0 and not obj().has_meta(&"uw_wanted_clear"):
				wanted.set_level(1, "test")
			await go_wrong(how)
			tries += 1
			if not await until(func(): return st.manager.state == STATE.FAILED, 2.0):
				bad.append("step %d, %s: no failure" % [i, how])
				continue
			if not await answer(true, n % 2 == 0):
				bad.append("step %d, %s: no answer possible" % [i, how])
				break
			n += 1
			await talk_there()
			await frames(3)
			var what := wrong(last, was)
			if what != "":
				bad.append("step %d, %s: %s" % [i, how, what])
			# where the next step cannot be entered on foot he does the earlier one again
			for k in range(last, i):
				await reach(k)
		if not await reach(i):
			bad.append("step %d '%s' cannot be done after the retry" % [i, st.manager.objective_text() if st.manager != null else ""])
			break
	await until(func(): return not st.is_active(), 4.0)
	check(bad.is_empty(), "%s: %d steps, %d failures, each goes on at its step with the world as it was%s" % [id, steps, tries, "" if bad.is_empty() else "\n      " + "\n      ".join(bad)])
	var d := SaveGame.read(file_of(city))
	check(not st.is_active() and w.cash == before + reward and int(d.cash) == w.cash and Array(w.story_done).count(id) == 1 and d.story.count(id) == 1 and not d.has("story_checkpoint"),
		"%s: passed once, paid once (%d + %d = %d)" % [id, before, reward, w.cash])

func _chain(city: String, first: Array) -> void:
	print("[GPTEST] == %s: every step of every station fails and goes on" % city)
	var chain := StoryMissions.load_chain(city)
	var done := first.duplicate()
	var fresh := true
	for m: Dictionary in chain:
		if m.get("type", "") == "level" or not wants(m.id) and not wants(city):
			done.append(m.id)
			fresh = true
			continue
		if fresh:
			await begin(city, done)
			fresh = false
			(w.player.get_node("WeaponController") as PlayerWeaponController).give("WPN_Pistol_01", 60)
		await _station(m, city)
		done.append(m.id)
		if m.id == "M05_Wings":
			var cash := w.cash
			check(CampaignSlots.arrive_in_ny(1, w.cash, Array(w.story_done)) == OK, "LA to New York")
			await open("NY")
			check(w.cash == cash and Array(w.story_done) == done and st.next_mission().get("id") == "M06_NewYork", "money (%d) and progress came along" % w.cash)
			await close()
			SaveGame.delete("world_ny")
		await until(func(): return st == null or not is_instance_valid(st) or st.marker != null or st.next_mission().is_empty(), 8.0)
		if st == null or not is_instance_valid(st) or st.marker == null:
			fresh = true

# --- 5b Dead Drop, the one station with its own level ---------------------------------------------
const DD := "campaign_m01"
var game: GameBoot
var mm: MissionManager

func _enter_level() -> void:
	await _leave_level()
	GameBoot.return_scene = CampaignSlots.LA_SCENE
	GameBoot.return_flag = "M01_DeadDrop"
	game = (load("res://Scenes/Game_M01.tscn") as PackedScene).instantiate() as GameBoot
	root.add_child(game)
	current_scene = game
	await until(func(): return game.mission != null and game.mission.state == STATE.RUNNING, 10.0)
	mm = game.mission

func _leave_level() -> void:
	if is_instance_valid(game):
		game.queue_free()
		await frames(5)
	game = null

func _dd_step(i: int) -> bool:
	var p := mm.player as PlayerController
	var car := mm.mission_car
	var o := mm.current_objective()
	match i:
		0, 7: pass                                  # the call and the outro run by themselves
		1:
			p.global_position = car.get_socket(&"SOCKET_Exit_Left").global_position
			await frames(3)
			car.enter(p)
			await until(func(): return car.state == Vehicle.State.DRIVING, 6.0)
		2:
			if p.vehicle == null:
				await _dd_step(1)
			put_car(car, (game.level.get_node(o.target_path) as Node3D).global_position)
		3:
			if p.vehicle != null:
				car.linear_velocity = Vector3.ZERO
				await frames(5)
				car.request_exit()
				await until(func(): return p.vehicle == null, 6.0)
				await frames(5)
			p.global_position = (game.level.get_node(o.target_path) as Node3D).global_position
		4:
			for wave in [&"wave1", &"wave2"]:
				for n in get_nodes_in_group(wave):
					if not n.is_dead():
						hit(n.health)
				await frames(10)
		5:
			p.global_position = mm.package.global_position + Vector3(0, -1.0, 0.9)
			await frames(5)
			mm.try_interact(p)
		6:
			if p.vehicle == null:
				await _dd_step(1)
			if not mm.package.is_loaded():
				mm.package.load_into(car)
			put_car(car, (game.level.get_node(o.target_path) as Node3D).global_position)
	# The call and the outro last as long as their spoken lines since T-AUD-04: wait for the clock of the mission.
	return await until(func(): return mm.current_index != i or mm.state != STATE.RUNNING, maxf(mm._auto_left + 3.0, 12.0))

func _dd_wrong(i: int, ammo: Dictionary) -> String:
	var p := mm.player as PlayerController
	if mm.state != STATE.RUNNING or mm.current_index != i:
		return "at step %d instead of %d" % [mm.current_index, i]
	if p.is_dead() or not p.input_enabled or p.health.health < 40.0:
		return "Jason is not on his feet"
	for h in game.find_children("*", "CanvasLayer", true, false):
		if h is HUD and h.fail_label.text != "":
			return "'%s' still stands in the picture" % h.fail_label.text
	if not CheckpointWorld.whole(mm.mission_car):
		return "the car is damaged (%.0f)" % mm.mission_car.health
	if (p.get_node("WeaponController") as PlayerWeaponController).to_save() != ammo:
		return "ammunition differs"
	if i >= 6 and not mm.package.is_held() or i < 6 and mm.package.is_held():
		return "package " + str(CarriedItem.State.keys()[mm.package.state])
	if i == 4 and get_nodes_in_group(&"wave1").any(func(n): return n.is_dead() or not n.is_active()):
		return "the ambush does not wait for him"
	if i > 4 and get_nodes_in_group(&"mission_enemies").any(func(n): return not n.is_dead()):
		return "the ambush is back"
	return ""

func _dead_drop() -> void:
	print("[GPTEST] == M01_DeadDrop: every step fails, is saved, loaded")
	await close()
	SaveGame.delete(DD)
	SaveGame.write("world_la", {"kind": "world_la", "cash": 700, "story": ["M00_Arrival", "M02_TheRoute"], "jobs": []})
	await _enter_level()
	if not check(mm != null and mm.state == STATE.RUNNING, "the level starts from the campaign"):
		return
	var bad: PackedStringArray = []
	var saves := []
	var tries := 0
	var wc := mm.player.get_node("WeaponController") as PlayerWeaponController
	for i in 7:
		var ammo := wc.to_save()
		if i > 0:
			saves.append([i, SaveGame.read(DD), ammo])
		var ways := ["death", "car"] + (["package"] if i >= 5 else [])
		for how: String in ways:
			wc.weapon.set_ammo(maxi(wc.weapon.ammo - 1, 0), wc.weapon.reserve)
			match how:
				"death": hit((mm.player as PlayerController).health)
				"car": mm.mission_car.health = 0.0
				"package": hit(mm.package.health)
			tries += 1
			await until(func(): return mm.state == STATE.FAILED, 2.0)
			if not await answer(true, tries % 2 == 0):
				bad.append("step %d, %s: no answer possible" % [i, how])
				break
			await frames(3)
			var what := _dd_wrong(i, ammo)
			if what != "":
				bad.append("step %d, %s: %s" % [i, how, what])
		if not await _dd_step(i):
			bad.append("step %d cannot be done after the retry" % i)
			break
	var delivered := SaveGame.read(DD)                # quit after the delivery, before the reward
	check(bad.is_empty(), "M01_DeadDrop: %d failures, each goes on at its step%s" % [tries, "" if bad.is_empty() else "\n      " + "\n      ".join(bad)])
	await until(func(): return mm.state == STATE.COMPLETED, maxf(mm._auto_left + 3.0, 12.0))
	var d := SaveGame.read("world_la")
	check(mm.state == STATE.COMPLETED and int(d.cash) == 700 + 2500 and d.story.count("M01_DeadDrop") == 1 and not SaveGame.exists(DD),
		"M01_DeadDrop: passed once, paid once (%d)" % int(d.cash))
	bad = []
	for k: Array in saves:
		await _leave_level()
		SaveGame.write("world_la", {"kind": "world_la", "cash": 700, "story": ["M00_Arrival", "M02_TheRoute"], "jobs": []})
		SaveGame.write(DD, k[1])
		await _enter_level()
		await frames(5)
		var what := _dd_wrong(k[0], k[2]) if game.resumed else "started fresh"
		if what != "":
			bad.append("step %d: %s" % [k[0], what])
	check(bad.is_empty(), "M01_DeadDrop: %d saves, each goes on at its step%s" % [saves.size(), "" if bad.is_empty() else "\n      " + "\n      ".join(bad)])
	await _leave_level()
	SaveGame.write("world_la", {"kind": "world_la", "cash": 700, "story": ["M00_Arrival", "M02_TheRoute"], "jobs": []})
	SaveGame.write(DD, delivered)
	await _enter_level()
	var at := mm.current_index
	await until(func(): return mm.state == STATE.COMPLETED, maxf(mm._auto_left + 3.0, 12.0))
	d = SaveGame.read("world_la")
	check(at == 7 and mm.state == STATE.COMPLETED and int(d.cash) == 3200 and d.story.count("M01_DeadDrop") == 1, "M01_DeadDrop: quit between delivery and reward: it ends and pays once (step %d, %d)" % [at, int(d.cash)])
	await _leave_level()
	SaveGame.write("world_la", {"kind": "world_la", "cash": 700, "story": ["M00_Arrival", "M02_TheRoute"], "jobs": []})
	SaveGame.write(DD, saves[-1][1])
	await _enter_level()
	await frames(5)
	# Quit: back in the city beside the marker, nothing paid, the mission still to be done
	hit((mm.player as PlayerController).health)
	await until(func(): return FailScreen.up() and FailScreen.current.armed, 8.0)
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_A)
	var home := await until(func(): return current_scene is WorldRoot and (current_scene as WorldRoot).player != null, 60.0)
	if check(home, "Quit mission leads back to the city"):
		w = current_scene
		st = w.get_node("Story")
		await frames(120)
		check(not st.is_active() and w.cash == 700 and st.next_mission().id == "M01_DeadDrop" and is_instance_valid(st.marker) and not SaveGame.exists(DD)
			and w.player.global_position.distance_to(st.marker.global_position) < 9.0, "beside the marker, nothing paid, Dead Drop still open")
	game = null

# --- 6 save and load ----------------------------------------------------------------------------
func _loads() -> void:
	print("[GPTEST] == every step saved, the game closed, a new world loaded (%d)" % kept.size())
	var bad := {}
	for k: Dictionary in kept:
		await close()
		SaveGame.delete(file_of("LA" if k.city == "NY" else "NY"))      # the slot has one city
		SaveGame.write(file_of(k.city), k.file)
		await open(k.city)
		var id := String(k.station.id)
		if not bad.has(id):
			bad[id] = [PackedStringArray(), 0]
		bad[id][1] += 1
		var first := st.manager.current_index if st.manager != null else -1
		await until(func(): return w.stands(), 10.0)
		var was: Dictionary = k.was
		# M13 step 3 lasts 0.65 s by itself: it may be over before he stands. Where he came back to is what counts.
		var auto := float(k.station.objectives[k.step].get("auto", 0.0))
		var due: int = k.step + 1 if first == k.step and auto > 0.0 and auto < 1.0 and st.manager.current_index == k.step + 1 else k.step
		was.hour = float(k.file.hour)
		await talk_there()
		var what := wrong(due, was) if st.is_active() and st.current.id == id else "no running mission"
		if what == "" and String(CampaignSlots.inspect(1).get("mission", "")) != k.station.title:
			what = "the slot does not name the mission"
		if what != "":
			bad[id][0].append("step %d: %s" % [k.at, what])
	await close()
	for id: String in bad:
		check(bad[id][0].is_empty(), "%s: %d saves, each goes on at its step, partners, cars and clock as saved%s" % [id, bad[id][1], "" if bad[id][0].is_empty() else "\n      " + "\n      ".join(bad[id][0])])

func _run() -> void:
	if OS.get_environment("UW_RNG_SEED") == "":
		OS.set_environment("UW_RNG_SEED", "2")
	print("[GPTEST] == T-MIS-10 checkpoints")
	if wants("input"): await _input_part()
	if wants("screen"): await _screen_part()
	if wants("partner"): await _partner_part()
	if wants("pay"): await _pay_part()
	if only == "" or only == "table" or only.begins_with("M") or wants("LA") or wants("NY"):
		if only == "table": only = ""
		await _chain("LA", [])
		if wants("M01_DeadDrop") or wants("LA"): await _dead_drop()
		await close()
		await _chain("NY", ["M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid", "M05_Wings"])
		await _loads()
	await close()
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
