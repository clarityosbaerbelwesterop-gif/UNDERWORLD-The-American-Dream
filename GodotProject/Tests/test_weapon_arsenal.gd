# UNDERWORLD - T-WPN-06: all ten combat.json weapons playable, inventory and switching.
# Uses the PT_PlayerTestRange lane (player spawn (25.5, 0, 0), Target_10m (27, 0, -10),
# Target_35m (24, 0, -35), Backstop z = -38.5). Input goes through the real actions.
# Negative control: UW_ARSENAL_SABOTAGE=1 (debug builds) - a switch forgets the holstered weapon's
# rounds and a shotgun shell fires one pellet -> the rounds-kept and pellet checks FAIL.
extends SceneTree

const TEST_RANGE := "res://Scenes/Test/PT_PlayerTestRange.tscn"
const HZ := 60.0
const SPAWN := Vector3(25.5, 0, 0)
const ACTIONS := ["fire", "aim", "reload", "sprint", "weapon_next", "weapon_prev", "weapon_slot_1",
	"weapon_slot_2", "weapon_slot_3", "weapon_slot_4", "weapon_slot_5", "weapon_slot_6", "weapon_slot_7"]

var failures: Array[String] = []
var _frames := 0
var scene: Node
var p: PlayerController
var ctrl: PlayerWeaponController
var w: Weapon
var rig: CameraRig

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run_all()

func _process(_d: float) -> bool:
	_frames += 1
	if _frames > 60 * 240:
		print("[GPTEST][FAIL] watchdog")
		quit(1)
	return false

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func seconds(s: float) -> void:
	await frames(int(round(s * HZ)))

func release_all() -> void:
	for a in ACTIONS:
		if InputMap.has_action(a):
			Input.action_release(a)

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(1)
	Input.action_release(action)
	await frames(1)

func setup() -> void:
	scene = (load(TEST_RANGE) as PackedScene).instantiate()
	root.add_child(scene)
	p = scene.get_node("Player")
	ctrl = p.get_node("WeaponController")
	rig = p.camera_rig
	w = ctrl.weapon
	w.spread_seed = 1234
	w._rng.seed = 1234
	await frames(2)
	p.global_position = SPAWN
	p.velocity = Vector3.ZERO
	await frames(5)

func teardown() -> void:
	release_all()
	scene.queue_free()
	await frames(2)

func dummy(n: String) -> Node:
	return scene.get_node(n)

func hp(n: String) -> float:
	return (dummy(n).get_node("DamageReceiver") as DamageReceiver).health

func reset_dummy(n: String) -> void:
	dummy(n).reset()

## Point the crosshair at a world point (iterates because the camera position depends on the angles).
func aim_at(pt: Vector3) -> void:
	for i in 4:
		var r := rig.get_aim_ray()
		var dir: Vector3 = (pt - r[0]).normalized()
		rig.yaw = atan2(-dir.x, -dir.z)
		rig.pitch = asin(clampf(dir.y, -1.0, 1.0))
		rig.recoil_offset = Vector2.ZERO
		rig.apply_look(Vector2.ZERO)
		await frames(2)

func shoot() -> Dictionary:
	var shots := []
	var cb := func(s): shots.append(s)
	w.fired.connect(cb)
	await tap("fire")
	w.fired.disconnect(cb)
	return shots[0] if shots.size() > 0 else {}

func _run_all() -> void:
	await frames(1)
	test_data()
	test_input_map()
	await test_inventory_and_switching()
	await test_shotgun_pellets()
	await test_melee()
	await test_grenade()
	await test_molotov()
	await test_save_roundtrip()
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[GPTEST]   - ", f)
		quit(1)

# --- tests ---------------------------------------------------------------------

func test_data() -> void:
	print("[GPTEST] == all ten weapons from combat.json")
	var ids := CombatDB.weapon_ids()
	check(ids.size() == 10, "combat.json lists 10 weapons (%d)" % ids.size())
	var bad := []
	var slots := {}
	for id in ids:
		var d := CombatDB.weapon(String(id))
		if d == null or d.scene == null or d.weapon_class == "":
			bad.append(id)
			continue
		slots[id] = d.slot()
	check(bad.is_empty(), "every weapon builds with its model and class %s" % [bad])
	check(slots.get("WPN_Knife_01") == 1 and slots.get("WPN_Bat_01") == 1 and slots.get("WPN_Pistol_01") == 2
		and slots.get("WPN_Revolver_01") == 2 and slots.get("WPN_SMG_01") == 3 and slots.get("WPN_Shotgun_01") == 4
		and slots.get("WPN_Rifle_01") == 5 and slots.get("WPN_Sniper_01") == 6 and slots.get("WPN_Grenade_01") == 7
		and slots.get("WPN_Molotov_01") == 7, "slots: melee 1, pistols 2, SMG 3, shotgun 4, rifle 5, sniper 6, thrown 7 %s" % [slots])
	var sg := CombatDB.weapon("WPN_Shotgun_01")
	var gr := CombatDB.weapon("WPN_Grenade_01")
	var mo := CombatDB.weapon("WPN_Molotov_01")
	check(sg.pellets == 8 and gr.blast_radius == 6.0 and mo.burn_dps == 15.0, "pellets / blast radius / burn from the JSON (%d, %.1f, %.1f)" % [sg.pellets, gr.blast_radius, mo.burn_dps])
	check(is_equal_approx(Explosion.falloff(1.0, 6.0), 1.0) and is_equal_approx(Explosion.falloff(6.0, 6.0), 0.0)
		and absf(Explosion.falloff(3.75, 6.0) - 0.5) < 0.01, "blast falloff: full inside a quarter of the radius, 0 at the edge")

func test_input_map() -> void:
	print("[GPTEST] == switching actions (setup_input_map.gd)")
	var ok := true
	for a in ACTIONS.slice(4):
		ok = ok and InputMap.has_action(a) and not InputMap.action_get_events(a).is_empty()
	check(ok, "weapon_next / weapon_prev / weapon_slot_1..7 exist with bindings")
	var pad_next := InputMap.action_get_events("weapon_next").any(func(e): return e is InputEventJoypadButton and e.button_index == JOY_BUTTON_DPAD_RIGHT)
	var pad_prev := InputMap.action_get_events("weapon_prev").any(func(e): return e is InputEventJoypadButton and e.button_index == JOY_BUTTON_DPAD_LEFT)
	check(pad_next and pad_prev, "a pad switches with the D-pad (right = next, left = previous)")
	var listed := UWSettings.ACTIONS.map(func(a): return a[0])
	check(ACTIONS.slice(4).all(func(a): return listed.has(a)), "every switching action can be rebound in Settings")

func test_inventory_and_switching() -> void:
	print("[GPTEST] == inventory + switching")
	await setup()
	check(ctrl.current_id == "WPN_Pistol_01" and ctrl.order() == ["WPN_Pistol_01"], "the player starts with the pistol only (%s)" % [ctrl.order()])
	for id in ["WPN_SMG_01", "WPN_Shotgun_01", "WPN_Knife_01", "WPN_Grenade_01"]:
		ctrl.give(id)
	check(ctrl.order() == ["WPN_Knife_01", "WPN_Pistol_01", "WPN_SMG_01", "WPN_Shotgun_01", "WPN_Grenade_01"], "owned weapons sort by slot (%s)" % [ctrl.order()])
	await aim_at(Vector3(24, 1.2, -38))
	for i in 3:
		await shoot()
		await seconds(0.25)
	check(w.ammo == 9, "pistol fired 3 rounds (%d)" % w.ammo)
	await tap("weapon_next")
	check(ctrl.current_id == "WPN_SMG_01" and w.data.id == "WPN_SMG_01" and w.ammo == 30, "weapon_next draws the SMG with a full magazine (%s, %d)" % [w.data.id, w.ammo])
	check(w.model != null and String(w.model.scene_file_path).contains("WPN_SMG_01"), "the SMG model is in the hand (%s)" % (w.model.scene_file_path if w.model else "none"))
	var early := await shoot()
	check(early.is_empty(), "no shot during the 0.3 s draw")
	await seconds(0.35)
	var later := await shoot()
	check(not later.is_empty(), "the SMG fires after the draw")
	await tap("weapon_prev")
	check(ctrl.current_id == "WPN_Pistol_01" and w.ammo == 9 and w.reserve == 60, "back to the pistol: its 9 / 60 rounds were kept (%d / %d)" % [w.ammo, w.reserve])
	await tap("weapon_slot_1")
	check(ctrl.current_id == "WPN_Knife_01", "key 1 draws the knife (%s)" % ctrl.current_id)
	await tap("weapon_slot_7")
	check(ctrl.current_id == "WPN_Grenade_01", "key 7 draws the grenade (%s)" % ctrl.current_id)
	await tap("weapon_prev")
	check(ctrl.current_id == "WPN_Shotgun_01", "weapon_prev from the grenade goes to the shotgun (%s)" % ctrl.current_id)
	await tap("weapon_next")
	await tap("weapon_next")
	check(ctrl.current_id == "WPN_Knife_01", "the cycle wraps from the last to the first slot (%s)" % ctrl.current_id)
	ctrl.give("WPN_SMG_01", 40)
	check(int(ctrl.owned["WPN_SMG_01"]["reserve"]) == 120 + 40 - 0 or int(ctrl.owned["WPN_SMG_01"]["reserve"]) > 120, "picking up a weapon you own adds rounds (%d)" % int(ctrl.owned["WPN_SMG_01"]["reserve"]))
	p.vehicle = Node3D.new()
	await tap("weapon_next")
	check(ctrl.current_id == "WPN_Knife_01", "no switching while driving")
	p.vehicle.free()
	p.vehicle = null
	await teardown()

func test_shotgun_pellets() -> void:
	print("[GPTEST] == shotgun: 8 pellets per shell")
	await setup()
	ctrl.give("WPN_Shotgun_01")
	ctrl.select("WPN_Shotgun_01")
	await seconds(0.4)
	reset_dummy("Target_10m")
	await aim_at(Vector3(27, 1.15, -10))
	var before := hp("Target_10m")
	var shot := await shoot()
	var pellets: Array = shot.get("pellets", [])
	var dealt := 0.0
	var hits := 0
	for pl in pellets:
		if pl["damage"] != null:
			hits += 1
			dealt += (pl["damage"] as DamageInfo).amount
	check(pellets.size() == 8, "one shell = 8 pellets (%d)" % pellets.size())
	check(hits >= 3, "at 10 m at least 3 pellets hit the dummy (%d)" % hits)
	check(absf((before - hp("Target_10m")) - minf(dealt, before)) < 0.01, "the dummy lost the sum of the pellet damage (%.1f)" % dealt)
	check(w.ammo == 5, "one shell used (%d / 6)" % w.ammo)
	await teardown()

func test_melee() -> void:
	print("[GPTEST] == melee: knife and bat")
	await setup()
	ctrl.give("WPN_Knife_01")
	ctrl.select("WPN_Knife_01")
	await seconds(0.4)
	reset_dummy("Target_10m")
	p.global_position = Vector3(27, 0, -8.9)
	await frames(3)
	await aim_at(Vector3(27, 1.15, -10))
	var shot := await shoot()
	check(shot.get("melee", false) and shot.get("damage") != null, "the knife connects at 1.1 m")
	check(absf(hp("Target_10m") - 60.0) < 0.01, "a knife hit does 40 (dummy %.0f / 100)" % hp("Target_10m"))
	check(w.ammo == 0 and not w.is_reloading, "a knife needs no rounds and never reloads")
	await seconds(0.7)
	p.global_position = Vector3(27, 0, -6.0)
	await frames(3)
	await aim_at(Vector3(27, 1.15, -10))
	var miss := await shoot()
	check(not miss.is_empty() and miss.get("damage") == null, "out of reach at 4 m: a swing, no hit")
	ctrl.give("WPN_Bat_01")
	ctrl.select("WPN_Bat_01")
	await seconds(0.4)
	reset_dummy("Target_10m")
	p.global_position = Vector3(27, 0, -8.4)
	await frames(3)
	await aim_at(Vector3(27, 1.15, -10))
	var bat := await shoot()
	check(bat.get("damage") != null and absf(hp("Target_10m") - 65.0) < 0.01, "the bat reaches 1.6 m and does 35 (dummy %.0f)" % hp("Target_10m"))
	await teardown()

func test_grenade() -> void:
	print("[GPTEST] == grenade: throw, fuse, blast")
	await setup()
	ctrl.give("WPN_Grenade_01")
	ctrl.select("WPN_Grenade_01")
	await seconds(0.4)
	check(w.ammo == 1 and w.reserve == 4, "grenades: 1 in hand + 4 (%d + %d)" % [w.ammo, w.reserve])
	await aim_at(Vector3(26, 0.5, -12))
	var shot := await shoot()
	var g: ThrownExplosive = shot.get("thrown")
	check(g != null and is_instance_valid(g), "fire throws a grenade")
	var start := g.global_position if g != null else Vector3.ZERO
	await seconds(0.5)
	check(g != null and is_instance_valid(g) and g.global_position.distance_to(start) > 3.0, "it flies (%.1f m in 0.5 s)" % (g.global_position.distance_to(start) if is_instance_valid(g) else -1.0))
	var exploded := []
	if g != null:
		g.detonated.connect(func(pos, hits): exploded.append([pos, hits.size()]))
	await seconds(2.3)
	check(exploded.size() == 1, "it goes off on its 2.5 s fuse")
	check(w.ammo == 1 and w.reserve == 3, "the next grenade is drawn (%d + %d)" % [w.ammo, w.reserve])
	# direct blast: a dummy 2 m away takes the full 150, one 30 m away nothing, one behind the backstop nothing
	reset_dummy("Target_10m")
	reset_dummy("Target_35m")
	await frames(2)  # re-enabled hitbox shapes reach the physics server on the next step
	var near := Explosion.blast(scene, Vector3(27, 0.3, -8.5), w.data, p)
	check(hp("Target_10m") <= 0.0 and near.size() >= 1, "a dummy 1.5 m from the blast dies (hp %.0f)" % hp("Target_10m"))
	check(hp("Target_35m") == 100.0, "a dummy 26 m away is untouched")
	reset_dummy("Target_35m")
	await frames(2)
	Explosion.blast(scene, Vector3(24, 0.3, -39.6), w.data, p)
	check(hp("Target_35m") == 100.0, "the backstop wall shields a dummy 4.6 m away (hp %.0f)" % hp("Target_35m"))
	await teardown()

func test_molotov() -> void:
	print("[GPTEST] == molotov: breaks on impact, fire burns")
	await setup()
	ctrl.give("WPN_Molotov_01")
	ctrl.select("WPN_Molotov_01")
	await seconds(0.4)
	reset_dummy("Target_10m")
	await aim_at(Vector3(27, 0.2, -9.0))
	var shot := await shoot()
	var m: ThrownExplosive = shot.get("thrown")
	var went := []
	if m != null:
		m.detonated.connect(func(pos, _h): went.append(pos))
	var flight := 0
	for i in 120:
		await frames(1)
		flight += 1
		if not went.is_empty():
			break
	check(went.size() == 1, "the molotov breaks on its first contact (%d frames in the air)" % flight)
	var zones := root.find_children("FireZone_*", "", true, false)
	check(zones.size() == 1, "it leaves a burning patch")
	var at: Vector3 = went[0] if not went.is_empty() else Vector3.ZERO
	check(at.distance_to(Vector3(27, 0, -10)) < 4.0, "it landed near the aim point (%.1f m off)" % at.distance_to(Vector3(27, 0, -10)))
	var h0 := hp("Target_10m")
	await seconds(2.0)
	check(hp("Target_10m") < h0, "the dummy standing in the fire burns (%.0f -> %.0f)" % [h0, hp("Target_10m")])
	await seconds(5.0)
	check(root.find_children("FireZone_*", "", true, false).is_empty(), "the fire dies after 6 s")
	await teardown()

func test_save_roundtrip() -> void:
	print("[GPTEST] == save / load keeps weapons and rounds")
	await setup()
	ctrl.give("WPN_Rifle_01")
	ctrl.give("WPN_Knife_01")
	ctrl.select("WPN_Rifle_01")
	w.set_ammo(17, 41)
	var saved := ctrl.to_save()
	await teardown()
	await setup()
	w.set_ammo(3, 7)  # the fresh pistol's live rounds must not survive the load
	ctrl.from_save(JSON.parse_string(JSON.stringify(saved)))
	check(ctrl.order() == ["WPN_Knife_01", "WPN_Pistol_01", "WPN_Rifle_01"], "owned weapons restored (%s)" % [ctrl.order()])
	check(ctrl.current_id == "WPN_Rifle_01" and w.ammo == 17 and w.reserve == 41, "the held rifle comes back with 17 / 41 (%d / %d)" % [w.ammo, w.reserve])
	check(int(ctrl.owned["WPN_Pistol_01"]["ammo"]) == 12, "the saved pistol rounds win over the live ones (%d)" % int(ctrl.owned["WPN_Pistol_01"]["ammo"]))
	await teardown()
