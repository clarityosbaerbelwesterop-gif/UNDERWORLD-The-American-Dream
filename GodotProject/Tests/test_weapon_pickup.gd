extends SceneTree
## UNDERWORLD - T-WPN-07 weapon pickups (C4): the player gets more than the pistol in play.
## 1. Test range, real player: a pickup is taken by walking onto it (reach ~0.9 m, not from 3 m),
##    adds the weapon with magazine + reserve, does NOT switch the held gun, hides itself and comes
##    back after its respawn time; taken again it adds exactly magazine + reserve as ammo.
## 2. Rules: an owned melee weapon and an "ammo" pickup for an unowned gun stay lying; a seated
##    player (in a car) takes nothing; a drop vanishes after its lifetime.
## 3. A real armed NPC (PT_NPC_Gunman, CombatDB enemy_heavy) drops his rifle where he dies, with one
##    magazine; the gun in his hand is hidden; an NPC with drops_weapon = false drops nothing.
## 4. Open world LA and NY: PickupSystem places every entry of Data/Weapons/pickups.json, every
##    weapon id is real, every pickup lies on the kerb top of a public sidewalk strip inside the
##    district, and LA offers at least 8 different weapons.
##   UW_SAVE_DIR=$(mktemp -d) $GODOT --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_weapon_pickup.gd
## Negative control: UW_PICKUP_SABOTAGE=1 (pickups give nothing and never come back) -> FAIL, rc=1.

const TEST_RANGE := "res://Scenes/Test/PT_PlayerTestRange.tscn"
const HZ := 60.0
const SPAWN := Vector3(25.5, 0, 0)

var failures: Array[String] = []
var _frames := 0
var scene: Node
var p: PlayerController
var ctrl: PlayerWeaponController

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run_all()

func _process(_d: float) -> bool:
	_frames += 1
	if _frames > 60 * 400:
		print("[GPTEST][FAIL] watchdog")
		quit(1)
	return false

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func seconds(s: float) -> void:
	await frames(int(round(s * HZ)))

func _run_all() -> void:
	await process_frame
	if WeaponPickup.sabotage():
		print("[GPTEST] SABOTAGE MODE: pickups give nothing")
	await setup()
	await _test_take_new_weapon()
	await _test_rules()
	await _test_npc_drop()
	await teardown()
	await _test_world("LA", 12)
	await _test_world("NY", 8)
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)

func setup() -> void:
	scene = (load(TEST_RANGE) as PackedScene).instantiate()
	root.add_child(scene)
	p = scene.get_node("Player")
	ctrl = p.get_node("WeaponController")
	await frames(2)
	p.global_position = SPAWN
	p.velocity = Vector3.ZERO
	await frames(5)

func teardown() -> void:
	scene.queue_free()
	await frames(2)

## Puts a pickup on the floor `ahead` m in front of the player's spawn.
func place(id: String, ahead: float, respawn := 0.0, kind := "weapon") -> WeaponPickup:
	var pu := WeaponPickup.new()
	pu.weapon_id = id
	pu.kind = kind
	pu.respawn_secs = respawn
	scene.add_child(pu)
	pu.global_position = SPAWN + Vector3(0, 0, -ahead)
	return pu

## Moves the player so his feet stand `off` m from the pickup and waits `n` physics frames.
func stand_near(pu: WeaponPickup, off: float, n := 8) -> void:
	p.global_position = pu.global_position + Vector3(off, 0.05, 0)
	p.velocity = Vector3.ZERO
	await frames(n)

func _test_take_new_weapon() -> void:
	# Arrange
	var wd := CombatDB.weapon("WPN_SMG_01")
	var pu := place("WPN_SMG_01", 6.0, 2.0)
	var got := []
	pu.picked.connect(func(_by, id, r): got.append([id, r]))
	await frames(3)
	check(pu.available and pu.visible and pu.get_node_or_null("Model") != null and pu.get_node("Model").get_child_count() > 0,
		"pickup shows the real SMG model")
	check(not ctrl.has_weapon("WPN_SMG_01"), "player starts without the SMG")
	# Act 1: stand 3 m away
	await stand_near(pu, 3.0)
	# Assert 1
	check(pu.available and not ctrl.has_weapon("WPN_SMG_01"), "not taken from 3 m away")
	# Act 2: walk onto it
	await stand_near(pu, 0.3)
	# Assert 2
	check(ctrl.has_weapon("WPN_SMG_01"), "walking onto the pickup adds the SMG")
	if ctrl.has_weapon("WPN_SMG_01"):
		var o: Dictionary = ctrl.owned["WPN_SMG_01"]
		check(int(o["ammo"]) == wd.magazine_size and int(o["reserve"]) == wd.reserve_ammo,
			"new SMG comes with a full magazine + reserve (%d / %d)" % [int(o["ammo"]), int(o["reserve"])])
	check(ctrl.current_id == "WPN_Pistol_01", "picking up does not switch the held gun (%s)" % ctrl.current_id)
	check(got.size() == 1 and got[0][0] == "WPN_SMG_01", "picked signal once (%s)" % [got])
	check(not pu.available and not pu.visible and not pu.monitoring, "taken pickup is hidden and stops detecting")
	# Act 3: step away, wait for the respawn
	await stand_near(pu, 4.0, 2)
	await seconds(2.2)
	check(pu.available and pu.visible, "pickup is back after its respawn time (2 s)")
	# Act 4: take it again while owning the SMG
	var before := int(ctrl.owned.get("WPN_SMG_01", {}).get("reserve", 0))
	await stand_near(pu, 0.2)
	var after := int(ctrl.owned.get("WPN_SMG_01", {}).get("reserve", 0))
	check(after - before == wd.magazine_size + wd.reserve_ammo,
		"second pickup adds magazine + reserve as ammo (+%d, want +%d)" % [after - before, wd.magazine_size + wd.reserve_ammo])
	await stand_near(pu, 4.0, 2)
	pu.queue_free()
	await frames(2)

func _test_rules() -> void:
	# owned melee weapon stays lying
	var k1 := place("WPN_Knife_01", 6.0)
	await stand_near(k1, 0.2)
	check(ctrl.has_weapon("WPN_Knife_01"), "knife pickup adds the knife")
	var k2 := place("WPN_Knife_01", 9.0)
	await stand_near(k2, 0.2)
	check(is_instance_valid(k2) and k2.available, "a second knife stays lying (nothing to add to a melee weapon)")
	# ammo for a gun the player does not own stays lying
	var am := place("WPN_Rifle_01", 12.0, 0.0, "ammo")
	await stand_near(am, 0.2)
	check(is_instance_valid(am) and am.available and not ctrl.has_weapon("WPN_Rifle_01"), "rifle ammo is not taken without a rifle")
	# seated player takes nothing (layer 0 like PlayerController does when he sits in a car)
	var sg := place("WPN_Shotgun_01", 15.0)
	var car := Node3D.new()
	scene.add_child(car)
	var layer := p.collision_layer
	p.vehicle = car
	p.collision_layer = 0
	await stand_near(sg, 0.2)
	check(sg.available and not ctrl.has_weapon("WPN_Shotgun_01"), "a seated player takes nothing")
	check(not sg.try_take(p), "try_take refuses while seated")
	p.vehicle = null
	p.collision_layer = layer
	car.queue_free()
	await stand_near(sg, 0.2)
	check(ctrl.has_weapon("WPN_Shotgun_01"), "on foot the same shotgun is taken")
	# a drop vanishes after its lifetime
	var dr := WeaponPickup.drop(scene, SPAWN + Vector3(8, 0, -8), "WPN_Pistol_01", 12, 1.0)
	check(dr != null and dr.respawn_secs == 0.0, "drop() makes a one-shot pickup")
	await seconds(1.3)
	check(not is_instance_valid(dr), "an untouched drop is gone after its lifetime (1 s)")
	p.global_position = SPAWN + Vector3(0, 0.05, 6)
	for n in [k2, am, sg]:
		if is_instance_valid(n):
			n.queue_free()
	await frames(2)

func _test_npc_drop() -> void:
	var ps := load("res://Scenes/NPC/PT_NPC_Gunman.tscn") as PackedScene
	var npc := ps.instantiate() as NPCController
	CombatDB.apply(npc, "enemy_heavy")
	scene.add_child(npc)
	npc.global_position = SPAWN + Vector3(-10, 0, -20)
	await frames(5)
	var hp := npc.get_node("Health") as DamageReceiver
	var info := DamageInfo.new()
	info.amount = 10000.0
	info.armor_penetration = 1.0
	hp.apply_damage(info)
	await frames(3)
	var d := npc.dropped
	check(d != null and is_instance_valid(d), "a dead gunman drops his weapon")
	if d != null and is_instance_valid(d):
		check(d.weapon_id == "WPN_Rifle_01", "the drop is the rifle he carried (%s)" % d.weapon_id)
		check(d.rounds == CombatDB.weapon("WPN_Rifle_01").magazine_size, "the drop holds one magazine (%d)" % d.rounds)
		var flat := Vector2(d.global_position.x - npc.global_position.x, d.global_position.z - npc.global_position.z).length()
		check(flat < 0.5, "it lies where he fell (%.2f m)" % flat)
		check(d.lifetime > 0.0 and d.respawn_secs == 0.0, "the drop is temporary (%.0f s) and never respawns" % d.lifetime)
		check(npc.weapon != null and not npc.weapon.visible, "the gun in his hand is hidden, so it is not there twice")
		await stand_near(d, 0.2)
		check(ctrl.has_weapon("WPN_Rifle_01"), "walking over the drop gives the rifle")
	var npc2 := ps.instantiate() as NPCController
	CombatDB.apply(npc2, "enemy_heavy")
	npc2.drops_weapon = false
	scene.add_child(npc2)
	npc2.global_position = SPAWN + Vector3(10, 0, -20)
	await frames(5)
	(npc2.get_node("Health") as DamageReceiver).apply_damage(info)
	await frames(3)
	check(npc2.dropped == null, "drops_weapon = false drops nothing")

func _on_sidewalk(pos: Vector3) -> bool:
	# distance from the nearest road centreline on either axis must fall in the sidewalk strip
	var best := INF
	for k in WorldLayout.ROADS:
		var c := WorldLayout.road_coord(k)
		best = minf(best, minf(absf(pos.x - c), absf(pos.z - c)))
	return best >= WorldLayout.ROAD_HALF and best <= WorldLayout.ROAD_HALF + WorldLayout.SIDEWALK

func _test_world(city: String, want: int) -> void:
	var path := "res://Scenes/World/LA_World.tscn" if city == "LA" else "res://Scenes/World/NY_World.tscn"
	if not ResourceLoader.exists(path):
		check(false, "%s world scene exists (%s)" % [city, path])
		return
	var w := (load(path) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(5)
	var sys := w.get_node_or_null("Pickups") as PickupSystem
	check(sys != null, "%s: WorldRoot creates the PickupSystem" % city)
	if sys == null:
		w.queue_free()
		await frames(2)
		return
	check(sys.pickups.size() == want and PickupSystem.entries(city).size() == want,
		"%s: %d pickups placed from pickups.json (%d)" % [city, want, sys.pickups.size()])
	var bad_id := []
	var off_walk := []
	var kinds := {}
	for pu in sys.pickups:
		if CombatDB.weapon(pu.weapon_id) == null:
			bad_id.append(pu.name)
		kinds[pu.weapon_id] = true
		var g := pu.global_position
		if not (_on_sidewalk(g) and WorldLayout.in_district(g) and absf(g.y - PickupSystem.SIDEWALK_Y) < 0.01):
			off_walk.append("%s %s" % [pu.name, g])
	check(bad_id.is_empty(), "%s: every pickup names a real CombatDB weapon %s" % [city, bad_id])
	check(off_walk.is_empty(), "%s: every pickup lies on a sidewalk kerb top inside the district %s" % [city, off_walk])
	if city == "LA":
		check(kinds.size() >= 8, "LA offers at least 8 different weapons (%d)" % kinds.size())
	w.queue_free()
	await frames(3)
