# UNDERWORLD - guns are held, vests are worn (T-ANIM-03, T-CHAR-03).
# Every armed person has the gun in the hand; what needs two hands gets two; a vest lies on the wearer's own torso.
# Sabotage (debug builds only): UW_GUN_SABOTAGE=float   the gun hangs at the stand-in socket in front of the chest, as before
#                               UW_GUN_SABOTAGE=onehand rifles are held like a pistol, as before
#                               UW_ARMOR_SABOTAGE=onesize everybody gets the vest of the mean body
extends SceneTree

const PALM_ON_GUN := 0.02
const LONG := ["WPN_Rifle_01", "WPN_SMG_01", "WPN_Shotgun_01", "WPN_Sniper_01"]
var failures: Array[String] = []
var stage: Node3D

func check(ok: bool, msg: String) -> void:
	print("[GPTEST][%s] %s" % ["PASS" if ok else "FAIL", msg])
	if not ok:
		failures.append(msg)

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	await frames(2)
	stage = Node3D.new()
	root.add_child(stage)
	await _every_gun_in_a_hand()
	for gun: String in LONG:
		await _two_hands("SK_NPC_FBI_Tactical", gun)
	await _two_hands("SK_NPC_Cuervos_Soldier", "WPN_SMG_01")
	await _pistol()
	await _jason()
	await _vests()
	stage.queue_free()
	await frames(3)
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[GPTEST]   - ", f)
		quit(1)

func _man(body: String, gun := "") -> NPCController:
	var npc := (load("res://Scenes/NPC/PT_NPC_Gunman.tscn") as PackedScene).instantiate() as NPCController
	CombatDB.cast(npc, body, 0)
	stage.add_child(npc)
	npc.set_physics_process(false)
	if gun != "":
		npc.weapon.data = CombatDB.weapon(gun)
		npc.weapon._apply_data()
	npc.weapon.set_physics_process(false)
	_probe(npc.visual)
	return npc

## What the game does every frame while he stands there: aim = he shoots at something along `dir`.
func _live(npc: NPCController, dir: Vector3, aim: bool, speed: float, n := 45) -> void:
	var v := npc.visual
	v.set_speed(speed)
	v.set_aiming(aim)
	v.aim_pitch = asin(dir.normalized().y) if aim else 0.0
	for i in n:
		v.update_generic(1.0 / 30.0)
		if not v.hold_long_gun(npc.weapon, dir, aim, speed, 1.0 / 30.0):
			v.hold_pistol(npc.weapon, dir)
		await process_frame

## Where a bone really is once the arms have been put on the gun: an attachment sees that, the skeleton's pose does not.
func _at(v: CharacterVisual, bone: String) -> Transform3D:
	var sk := v.find_skeleton()
	var probe := sk.get_node_or_null("Probe_" + bone) as BoneAttachment3D
	return probe.global_transform if probe != null else Transform3D.IDENTITY

func _probe(v: CharacterVisual) -> void:
	var sk := v.find_skeleton()
	for bone in ["LeftHand", "RightHand", "RightUpperArm", "Chest", "Hips"]:
		var a := BoneAttachment3D.new()
		a.name = "Probe_" + bone
		sk.add_child(a)
		a.bone_name = bone

func _hand(v: CharacterVisual, side: String) -> Vector3:
	return _at(v, side + "Hand") * LongGunHold.PALM

func _bone(v: CharacterVisual, bone: String) -> Vector3:
	return _at(v, bone).origin

func _every_gun_in_a_hand() -> void:
	var worst := 0.0
	var who := ""
	var n := 0
	for f in CombatDB.data().factions:
		var faction = CombatDB.data().factions[f]
		if not faction is Dictionary:
			continue
		for role: String in faction.get("roster", {}):
			for body: String in faction.roster[role]:
				var npc := _man(body)
				await _live(npc, npc.get_forward(), false, 0.0, 4)
				if npc.weapon.grip == null:
					print("[GUNS] ", body, " has ", npc.weapon.data.id if npc.weapon.data != null else "nothing")
					npc.queue_free()
					continue
				var off := npc.weapon.grip.global_position.distance_to(_hand(npc.visual, "Right"))
				n += 1
				if off > worst:
					worst = off
					who = body
				npc.queue_free()
				await frames(1)
	check(n >= 15 and worst < 0.06, "%d armed people: the grip lies in the right hand (worst %.0f mm: %s)" % [n, worst * 1000.0, who])

func _two_hands(body: String, gun: String) -> void:
	var npc := _man(body, gun)
	var v := npc.visual
	var tag := "%s with %s" % [body.trim_prefix("SK_NPC_"), gun.trim_prefix("WPN_").trim_suffix("_01")]
	var ahead := npc.get_forward()
	var worst_angle := 0.0
	var worst_left := 0.0
	var worst_stock := 0.0
	var g: Dictionary = LongGunHold.GUNS[gun]
	for pitch in [0.0, 0.5, -0.5]:
		var dir := ahead.rotated(npc.global_basis.x, pitch * signf(ahead.rotated(npc.global_basis.x, 0.1).y)).normalized()
		await _live(npc, dir, true, 0.0)
		worst_angle = maxf(worst_angle, rad_to_deg(npc.weapon.muzzle.global_basis.z.angle_to(dir)))
		worst_left = maxf(worst_left, _off_fore_end(npc, g))
		var butt := npc.weapon.grip.global_transform * Vector3(0, float(g.stock), -float(g.butt))
		worst_stock = maxf(worst_stock, butt.distance_to(_bone(v, "RightUpperArm")))
	check(worst_angle < 0.6, "%s: level, uphill and downhill the barrel points where he looks (%.2f deg)" % [tag, worst_angle])
	check(worst_left < PALM_ON_GUN, "%s: the left hand carries the fore-end while he aims (%.1f mm)" % [tag, worst_left * 1000.0])
	check(worst_stock < 0.13, "%s: the stock is in the shoulder (%.0f mm from the joint)" % [tag, worst_stock * 1000.0])
	await _live(npc, ahead, false, 0.0)
	var down := npc.weapon.muzzle.global_basis.z
	var chest := _bone(v, "Chest")
	check(_off_fore_end(npc, g) < PALM_ON_GUN and down.y < -0.3 and npc.weapon.grip.global_position.y < chest.y + 0.05,
		"%s: standing, both hands on it, muzzle down (%.1f mm, %.2f)" % [tag, _off_fore_end(npc, g) * 1000.0, down.y])
	await _live(npc, ahead, false, 5.2)
	var up := npc.weapon.muzzle.global_basis.z
	check(_off_fore_end(npc, g) < PALM_ON_GUN and up.y > 0.4, "%s: running, in front of the chest, muzzle up (%.2f)" % [tag, up.y])
	await _live(npc, ahead, true, 0.0)
	npc.weapon.is_reloading = true
	var at := {}
	for share in [0.0, 0.18, 0.41, 0.72, 1.0]:
		npc.weapon.reload_left = npc.weapon.data.reload_time * (1.0 - share)
		await _live(npc, ahead, true, 0.0, 12)
		at[share] = [_hand(v, "Left").distance_to(npc.weapon.grip.global_transform * (g.mag as Vector3)), _hand(v, "Left").y - _bone(v, "Hips").y]
	check(at[0.18][0] < 0.09 and at[0.72][0] < 0.09, "%s: reloading, the left hand is at the magazine, twice (%.0f and %.0f mm)" % [tag, at[0.18][0] * 1000.0, at[0.72][0] * 1000.0])
	check(at[0.41][0] > 0.15 and at[0.41][1] < 0.16, "%s: in between it is at the belt for the next one (%.2f m away)" % [tag, at[0.41][0]])
	npc.weapon.is_reloading = false
	await _live(npc, ahead, true, 0.0, 20)
	check(_off_fore_end(npc, g) < PALM_ON_GUN, "%s: and back under the fore-end" % tag)
	var rest := npc.weapon.muzzle.global_position
	v.shot_from(npc.weapon)
	var jump := 0.0
	for i in 4:
		await _live(npc, ahead, true, 0.0, 1)
		jump = maxf(jump, npc.weapon.muzzle.global_position.distance_to(rest))
	await _live(npc, ahead, true, 0.0, 30)
	var left := npc.weapon.muzzle.global_position.distance_to(rest)
	check(jump > 0.006 and left < 0.004, "%s: a shot kicks (%.0f mm) and he is back on target (%.1f mm)" % [tag, jump * 1000.0, left * 1000.0])
	npc.queue_free()
	await frames(2)

## How far the palm is from the underside of the fore-end, along the piece of it a hand can reach.
func _off_fore_end(npc: NPCController, g: Dictionary) -> float:
	var grip := npc.weapon.grip.global_transform
	var palm := grip.affine_inverse() * _hand(npc.visual, "Left")
	var fore: Vector3 = g.fore
	var on := Vector3(fore.x, fore.y, clampf(palm.z, float(g.near), fore.z))
	return absf(palm.distance_to(on) - LongGunHold.PALM_DEPTH)

func _pistol() -> void:
	var npc := _man("SK_NPC_Cop_LA", "WPN_Pistol_01")
	var ahead := npc.get_forward()
	await _live(npc, ahead, true, 0.0, 60)
	var e := npc.visual.hand_ik.get_position_errors()
	var turn := rad_to_deg(npc.weapon.muzzle.global_basis.z.angle_to(ahead))
	check(npc.visual.hand_ik.ik_mode == "pistol" and e.x < PALM_ON_GUN and turn < 0.6, "the policeman aims the pistol with two hands at his man (%.1f mm, %.2f deg)" % [e.x * 1000.0, turn])
	await _live(npc, ahead, false, 0.0, 30)
	check(npc.visual.hand_ik.ik_mode == "carry" and npc.weapon.muzzle.global_basis.z.y < 0.2, "and lets it hang when nobody is there")
	npc.queue_free()
	await frames(2)

func _jason() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(40, 0.2, 40)
	ground.add_child(shape)
	ground.position.y = -0.1
	stage.add_child(ground)
	var p := (load("res://Scenes/Player/Player.tscn") as PackedScene).instantiate() as PlayerController
	stage.add_child(p)
	await frames(10)
	var pwc := p.get_node("WeaponController") as PlayerWeaponController
	pwc.weapon.data = CombatDB.weapon("WPN_Rifle_01")
	pwc.weapon._apply_data()
	pwc.draw()
	await frames(40)
	var ik := p.visual.hand_ik
	var e := ik.get_position_errors()
	check(ik.ik_mode == "long" and e.x < PALM_ON_GUN, "Jason carries a rifle in both hands (%s, %.1f mm)" % [ik.ik_mode, e.x * 1000.0])
	Input.action_press("aim")
	await frames(60)
	e = ik.get_position_errors()
	var turn := rad_to_deg(pwc.weapon.muzzle.global_basis.z.angle_to(p.camera_rig.get_aim_ray()[1]))
	check(ik.ik_mode == "long" and e.x < PALM_ON_GUN and turn < 0.6, "and aims it along the camera (%.1f mm, %.2f deg)" % [e.x * 1000.0, turn])
	Input.action_release("aim")
	p.queue_free()
	ground.queue_free()
	await frames(2)

## From the axis of the body outwards: first the cloth, then the vest, and never much air between them.
func _vests() -> void:
	var fit := ArmorFit.data()
	var seen := 0
	var kinds := {}
	for f in CombatDB.data().factions:
		var faction = CombatDB.data().factions[f]
		if not faction is Dictionary:
			continue
		for role: String in faction.get("roster", {}):
			var props := CombatDB.worn(role)
			var vest := ""
			for id: String in props:
				if id.begins_with("vest"):
					vest = props[id]
			if vest == "":
				continue
			for body: String in faction.roster[role]:
				seen += 1
				kinds[vest] = true
				check(fit.bodies.has(body), "%s has been measured for a vest" % body)
				var npc := _man(body)
				await frames(2)
				await _one_vest(npc, body, vest)
				npc.queue_free()
				await frames(1)
	check(seen >= 7 and kinds.has("SM_Prop_Vest_Police") and kinds.has("SM_Prop_Vest_FBI"), "%d people wear a vest, the police and the FBI have their own %s" % [seen, kinds.keys()])

func _one_vest(npc: NPCController, body: String, vest: String) -> void:
	var sk := npc.visual.find_skeleton()
	var cloth: Array[Array] = []
	for mi: MeshInstance3D in npc.visual.model.find_children("*", "MeshInstance3D", true, false):
		if mi.skin != null and not "LOD1" in mi.name and not "LOD2" in mi.name and not "Hair" in mi.name:
			cloth.append([mi.mesh.generate_triangle_mesh(), Transform3D.IDENTITY])
	var worn: Array[Array] = []
	for att: BoneAttachment3D in sk.find_children("Armor_*", "BoneAttachment3D", true, false):
		if att.bone_name == "Chest":
			var rest := sk.get_bone_global_rest(sk.find_bone("Chest"))
			for mi: MeshInstance3D in att.find_children("*", "MeshInstance3D", true, false):
				if not "LOD1" in mi.name and not "LOD2" in mi.name:
					worn.append([mi.mesh.generate_triangle_mesh(), rest * _to(mi, att)])
	var hips := sk.get_bone_global_rest(sk.find_bone("Hips")).origin.y
	var k: float = (sk.get_bone_global_rest(sk.find_bone("LeftUpperArm")).origin.y - hips) / float(ArmorFit.data().joint)
	var pokes := 0
	var gap := 0.0
	var n := 0
	for h in [0.13, 0.17, 0.21, 0.25]:
		for deg in range(0, 360, 15):
			var a := deg_to_rad(deg)
			var axis := Vector3(0, hips + h * k, -float(ArmorFit.data().axis))
			var dir := Vector3(sin(a), 0, cos(a))
			var skin := _outermost(cloth, axis, dir)
			var over := _outermost(worn, axis, dir)
			var under := _innermost(worn, axis, dir)
			if over < 0.0:
				pokes += 1
				continue
			n += 1
			if over < skin - 0.002:
				pokes += 1
			gap = maxf(gap, under - skin)
	check(not worn.is_empty() and n >= 90 and pokes <= 2 and gap < 0.035, "%s: the vest lies over the shirt all around (%d of 96 looks through, at most %.0f mm of air)" % [body, pokes, gap * 1000.0])

static func _to(n: Node3D, top: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != top:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t

static func _outermost(meshes: Array[Array], axis: Vector3, dir: Vector3) -> float:
	return _hit(meshes, axis + dir * 0.32, -dir, axis, dir)

static func _innermost(meshes: Array[Array], axis: Vector3, dir: Vector3) -> float:
	return _hit(meshes, axis, dir, axis, dir)

## The first face on the way, and how far from the axis it is (arms further out than 0.32 m are not looked at).
static func _hit(meshes: Array[Array], from: Vector3, way: Vector3, axis: Vector3, dir: Vector3) -> float:
	var best := -1.0
	var near := INF
	for m in meshes:
		var t: Transform3D = m[1]
		var back := t.affine_inverse()
		var hit := (m[0] as TriangleMesh).intersect_ray(back * from, (back.basis * way).normalized())
		if not hit.is_empty():
			var at: Vector3 = t * (hit.position as Vector3)
			if at.distance_to(from) < near:
				near = at.distance_to(from)
				best = (at - axis).dot(dir)
	return best
