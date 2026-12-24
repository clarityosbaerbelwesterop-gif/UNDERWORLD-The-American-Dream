extends SceneTree
## P1 / T-DATA-01 - the combat database (Data/Content/combat.json) and the armor system.
##   * every reference resolves (weapons, armor, base profiles, faction rosters)
##   * tiers are ordered (civilian < light < medium < heavy < boss)
##   * time-to-kill with the pistol lies in the design_targets bands (armor simulated for real)
##   * armor: covered zone only, penetration, depletion, reset
##   * CombatDB.apply() turns a real NPC into an archetype
##   * the shipped WPN_Pistol_01.tres agrees with the database (one source of truth)
##   * T-AI-06: everybody who shoots at Jason in the story has a role, and it can be seen on him
## Negative controls: UW_COMBAT_SABOTAGE=1 switches armor off -> armor + TTK checks fail;
##   UW_ROLES_SABOTAGE=clones -> every enemy is the same man again (3 fails).

var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	if cond:
		print("[GPTEST][PASS] ", msg)
	else:
		print("[GPTEST][FAIL] ", msg)
		failures.append(msg)

func _initialize() -> void:
	_run()

func _run() -> void:
	print("[GPTEST] == combat database + armor (P1)")
	var db := CombatDB.data()
	check(not db.is_empty(), "combat.json loads")
	test_references(db)
	test_tiers()
	test_ttk(db)
	test_armor()
	test_pistol_matches_shipped()
	test_weapon_assets(db)
	await test_apply_to_npc()
	test_police_answer()
	await test_roles()
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[GPTEST]   - ", f)
		quit(1)

func test_references(db: Dictionary) -> void:
	var weapons: Dictionary = db.get("weapons", {})
	check(weapons.size() >= 10, "weapon catalogue has >= 10 weapons (%d)" % weapons.size())
	var bad := []
	for aid in CombatDB.archetype_ids():
		var a := CombatDB.archetype(aid)
		for w in a.get("weapons", []):
			if not weapons.has(w):
				bad.append("%s->%s" % [aid, w])
		for ar in a.get("armor", []):
			if CombatDB.armor_def(String(ar)).is_empty():
				bad.append("%s->armor %s" % [aid, ar])
		if not ResourceLoader.exists("res://Data/AI/%s.tres" % String(a.get("base_profile", ""))):
			bad.append("%s->profile %s" % [aid, a.get("base_profile")])
	for fid in (db.get("factions", {}) as Dictionary):
		for arch in ((db["factions"][fid] as Dictionary).get("roster", {}) as Dictionary):
			if CombatDB.archetype(String(arch)).is_empty():
				bad.append("%s roster->%s" % [fid, arch])
	check(bad.is_empty(), "every weapon/armor/profile/roster reference resolves %s" % str(bad))
	for wid in weapons:
		var wd := CombatDB.weapon(wid)
		check(wd != null and wd.id == wid and wd.damage > 0.0, "%s builds a WeaponData (damage %.0f)" % [wid, wd.damage if wd else -1.0])

func test_tiers() -> void:
	var order := ["civilian", "enemy_light", "enemy_medium", "enemy_heavy", "boss"]
	var prev := 0.0
	var ok := true
	for t in order:
		var hp := float(CombatDB.archetype(t).get("max_health", 0))
		if hp <= prev:
			ok = false
		prev = hp
	check(ok, "health rises with the tier (civilian < light < medium < heavy < boss)")
	var e_light := float(CombatDB.archetype("enemy_light")["aim_error_deg"])
	var e_heavy := float(CombatDB.archetype("enemy_heavy")["aim_error_deg"])
	var e_boss := float(CombatDB.archetype("boss")["aim_error_deg"])
	check(e_light > e_heavy and e_heavy > e_boss, "accuracy rises with the tier (aim error %.1f > %.1f > %.1f)" % [e_light, e_heavy, e_boss])
	check((CombatDB.archetype("boss").get("phases", []) as Array).size() >= 2, "the boss has >= 2 phases")

func test_ttk(db: Dictionary) -> void:
	var bands: Dictionary = (db.get("design_targets", {}) as Dictionary).get("pistol_body_hits_to_kill", {})
	for arch in bands:
		var b: Array = bands[arch]
		var n := CombatDB.pistol_hits_to_kill(String(arch))
		check(n >= int(b[0]) and n <= int(b[1]), "%s dies to %d pistol body hits (band %d-%d)" % [arch, n, int(b[0]), int(b[1])])

func test_armor() -> void:
	var hp := DamageReceiver.new()
	hp.max_health = 100.0
	hp.reset()
	hp.set_armor([{"id": "vest", "zone": 0, "absorb": 0.5, "points": 20.0}, {"id": "helmet", "zone": 1, "absorb": 0.6, "points": 10.0}])
	var body := _hit(hp, 20.0, 0, 0.0)
	check(is_equal_approx(body.absorbed, 10.0) and is_equal_approx(hp.health, 90.0), "vest absorbs half of a body hit (health %.1f, absorbed %.1f)" % [hp.health, body.absorbed])
	var limb := _hit(hp, 20.0, 2, 0.0)
	check(is_zero_approx(limb.absorbed) and is_equal_approx(hp.health, 70.0), "limbs are not armored (health %.1f)" % hp.health)
	var pen := _hit(hp, 10.0, 0, 0.5)
	check(is_equal_approx(pen.absorbed, 2.5), "armor penetration 0.5 halves the absorption (absorbed %.2f)" % pen.absorbed)
	_hit(hp, 40.0, 0, 0.0)   # vest has 7.5 left -> takes 7.5
	var after := _hit(hp, 10.0, 0, 0.0)
	check(is_zero_approx(after.absorbed), "a depleted vest absorbs nothing")
	var head := _hit(hp, 10.0, 1, 0.0)
	check(is_equal_approx(head.absorbed, 6.0), "the helmet covers head hits (absorbed %.1f)" % head.absorbed)
	hp.reset()
	check(is_equal_approx(hp.armor_points(), hp.armor_max_points()) and hp.armor_points() > 0.0, "reset restores armor (%.1f)" % hp.armor_points())
	hp.free()

func _hit(hp: DamageReceiver, amount: float, zone: int, pen: float) -> DamageInfo:
	var i := DamageInfo.new()
	i.amount = amount
	i.zone = zone
	i.armor_penetration = pen
	hp.apply_damage(i)
	return i

func test_pistol_matches_shipped() -> void:
	var shipped := load("res://Data/Weapons/WPN_Pistol_01.tres") as WeaponData
	var db := CombatDB.weapon("WPN_Pistol_01")
	var same := shipped != null and db != null and shipped.damage == db.damage and shipped.rpm == db.rpm \
		and shipped.magazine_size == db.magazine_size and shipped.reload_time == db.reload_time \
		and shipped.headshot_multiplier == db.headshot_multiplier
	check(same, "shipped WPN_Pistol_01.tres agrees with combat.json (damage/rpm/mag/reload/headshot)")

func test_roles() -> void:
	var nobody := []
	var fighters := 0
	for city in ["LA", "NY"]:
		for m: Dictionary in StoryMissions.load_chain(city):
			for e: Dictionary in m.get("set", []):
				if e.get("type") == "npc" and e.get("hostile", false):
					fighters += 1
					var role := String(e.get("archetype", CombatDB.role_of(String(e.body))))
					if role == "" or CombatDB.gun_of(role, 0) == "":
						nobody.append("%s/%s" % [m.id, e.name])
	check(fighters >= 20 and nobody.is_empty(), "all %d men who fight Jason in the story have a role %s" % [fighters, nobody])
	var ps := load("res://Scenes/NPC/PT_NPC_Gunman.tscn") as PackedScene
	var guns := {}
	var worn := {}
	var health := {}
	for body in ["SK_NPC_Hermandad_A", "SK_NPC_Hermandad_Soldier", "SK_NPC_Hermandad_Heavy"]:
		var npc := ps.instantiate() as NPCController
		CombatDB.cast(npc, body, guns.size() % 2)
		root.add_child(npc)
		for i in 3:
			await physics_frame
		guns[npc.weapon.data.id if npc.weapon != null else ""] = true
		worn[body] = npc.find_children("Armor_*", "BoneAttachment3D", true, false).size()
		health[body] = (npc.get_node("Health") as DamageReceiver).max_health
		npc.queue_free()
		await physics_frame
	check(guns.size() == 3, "three kinds of men carry three kinds of guns %s" % [guns.keys()])
	check(worn.values() == [0, 1, 2], "the vest and the helmet are on the men who have them %s" % [worn])
	check(health["SK_NPC_Hermandad_A"] < health["SK_NPC_Hermandad_Heavy"], "a heavy takes more than a hired hand %s" % [health])
	var smg := CombatDB.profile("enemy_medium", "WPN_SMG_01")
	check(smg.burst_shot_interval < 0.12 and smg.burst_min >= 3, "an automatic is fired in bursts (%.2f s between rounds)" % smg.burst_shot_interval)
	for gang in ["los_cuervos", "la_hermandad"]:
		var men := CombatDB.crew(gang, 4)
		var roles := men.map(func(b: String) -> String: return CombatDB.role_of(b))
		check(men.size() == 4 and roles.has("enemy_heavy") and roles.has("enemy_light") and roles.has("enemy_medium"), "%s send four different men %s" % [gang, men])

## T-CHAR-03: patrolmen first, from four stars on the FBI is among them - and each of them is dressed for it.
func test_police_answer() -> void:
	var low := {}
	var high := {}
	for n in 6:
		low[WantedSystem.who_comes(3, n)] = true
		high[WantedSystem.who_comes(4, n)] = true
	check(low.keys() == ["SK_NPC_Cop_LA"] and high.size() == 2 and high.has("SK_NPC_FBI_Tactical"), "up to three stars the patrol comes, from four on the FBI too %s %s" % [low.keys(), high.keys()])
	check(CombatDB.worn("police_patrol").get("vest_light") == "SM_Prop_Vest_Police" and CombatDB.worn("fbi_tactical").get("vest_heavy") == "SM_Prop_Vest_FBI" \
		and CombatDB.worn("enemy_heavy").get("vest_heavy") == "SM_Prop_Vest_Heavy", "POLICE and FBI on their own vests only")

func test_apply_to_npc() -> void:
	var ps := load("res://Scenes/NPC/PT_NPC_Gunman.tscn") as PackedScene
	var npc := ps.instantiate() as NPCController
	check(CombatDB.apply(npc, "enemy_heavy"), "CombatDB.apply(enemy_heavy) on a real gunman")
	root.add_child(npc)
	for i in 3:
		await physics_frame
	var hp := npc.get_node("Health") as DamageReceiver
	check(is_equal_approx(hp.max_health, 150.0) and is_equal_approx(hp.health, 150.0), "heavy gunman has 150 HP (%.0f)" % hp.health)
	check(hp.armor_pieces.size() == 2 and hp.armor_points() > 150.0, "heavy gunman wears vest + helmet (%.0f armor)" % hp.armor_points())
	check(npc.profile.weapon != null and npc.profile.weapon.id == "WPN_Rifle_01", "heavy gunman carries the rifle")
	var capsule := npc.get_node_or_null("Pose/Visual/PT_Capsule") as MeshInstance3D
	var marker := npc.get_node_or_null("Pose/Visual/PT_FrontMarker") as MeshInstance3D
	var wsock := npc.get_node_or_null("Pose/Visual/PT_SOCKET_RightHand_Weapon") as Node3D
	check(npc.visual != null and npc.visual.model != null and capsule != null and not capsule.visible and not marker.visible,
		"NPC with a real model hides the PT capsule + front marker (was: red capsule over every enemy)")
	check(wsock != null and wsock.visible, "the weapon socket stays visible")
	var arm_nodes := npc.find_children("Armor_*", "BoneAttachment3D", true, false)
	var meshes := 0
	var bodies := 0
	for an in arm_nodes:
		meshes += an.find_children("*", "MeshInstance3D", true, false).size()
		bodies += an.find_children("*", "CollisionObject3D", true, false).size()
	check(arm_nodes.size() == 2 and meshes > 0 and bodies == 0, "heavy gunman shows vest + helmet on the skeleton (%d attachments, %d meshes, %d stray bodies)" % [arm_nodes.size(), meshes, bodies])
	var i := DamageInfo.new()
	i.amount = 25.0
	i.zone = 0
	i.armor_penetration = 0.1
	hp.apply_damage(i)
	check(hp.health > 125.0 and hp.health < 140.0, "a 25-damage pistol body hit costs the heavy %.1f HP, not 25" % (150.0 - hp.health))
	npc.queue_free()
	await physics_frame
	# bosses: concealed vest (armor counts, nothing drawn) and no helmet -> the suit stays visible
	var boss := ps.instantiate() as NPCController
	CombatDB.apply(boss, "boss")
	root.add_child(boss)
	for k in 3:
		await physics_frame
	var bhp := boss.get_node("Health") as DamageReceiver
	check(bhp.armor_pieces.size() == 1 and boss.find_children("Armor_*", "BoneAttachment3D", true, false).is_empty(),
		"boss: concealed heavy vest counts (%d piece), nothing drawn over the suit" % bhp.armor_pieces.size())
	boss.queue_free()
	await physics_frame

## T-WPN-01: every combat.json weapon with a `scene` resolves to its weapon-grammar asset and keeps
## the REQ-GP02 contract: SOCKET_Muzzle in front (+Z) of the grip origin, firearms have a
## Magazine node and Fire/Reload/Empty clips, and the Reload clip is exactly as long as the
## gameplay reload_time (animation and gameplay cannot drift apart).
func test_weapon_assets(db: Dictionary) -> void:
	var firearms := ["pistol", "smg", "shotgun", "rifle", "sniper"]
	var n := 0
	for wid in (db.get("weapons", {}) as Dictionary):
		var w: Dictionary = db["weapons"][wid]
		if not w.has("scene"):
			continue
		n += 1
		var wd := CombatDB.weapon(wid)
		check(wd.scene != null, "%s: WeaponData.scene loaded from %s" % [wid, w["scene"]])
		if wd.scene == null:
			continue
		var inst := wd.scene.instantiate() as Node3D
		var muzzle := _find(inst, "SOCKET_Muzzle") as Node3D
		var fwd := muzzle.position.z if muzzle else -1.0
		var is_gun := String(w.get("class", "")) in firearms
		check(muzzle != null and fwd >= (0.15 if is_gun else 0.0), "%s: SOCKET_Muzzle %.3f m in front of the grip" % [wid, fwd])
		if is_gun:
			check(_find(inst, "Magazine") != null, "%s: Magazine node present" % wid)
			var ap := _find_class(inst, "AnimationPlayer") as AnimationPlayer
			var ok := ap != null
			for clip in ["Fire", "Reload", "Empty"]:
				ok = ok and ap.has_animation("A_%s_%s" % [wid, clip])
			check(ok, "%s: clips A_%s_Fire/Reload/Empty" % [wid, wid])
			if ok:
				var rl := ap.get_animation("A_%s_Reload" % wid).length
				var want := float(w.get("reload_time", 0.0))
				check(not _reload_mismatch(rl, want), "%s: Reload clip %.2f s == reload_time %.2f s" % [wid, rl, want])
				check(_reload_mismatch(rl, want + 0.5), "%s: the reload check bites (+0.5 s would fail)" % wid)
		inst.free()
	check(n >= 9, "combat.json links %d weapons to built assets (>= 9)" % n)

func _reload_mismatch(clip_len: float, reload_time: float) -> bool:
	return absf(clip_len - reload_time) > 1.0 / 30.0 + 0.001

func _find(n: Node, nm: String) -> Node:
	if String(n.name) == nm:
		return n
	for c in n.get_children():
		var r := _find(c, nm)
		if r != null:
			return r
	return null

func _find_class(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find_class(c, cls)
		if r != null:
			return r
	return null
