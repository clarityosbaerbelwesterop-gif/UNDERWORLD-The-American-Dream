extends SceneTree

# Quick check: alle 8 Lane-L4 NPC-GLBs laden, SkeletonProfileHumanoid-Bones + SOCKET_RightHand_Weapon verifizieren.

const NPCS := [
	"res://Assets/Characters/SK_NPC_Marco/SK_NPC_Marco.glb",
	"res://Assets/Characters/SK_NPC_Cartel_A/SK_NPC_Cartel_A.glb",
	"res://Assets/Characters/SK_NPC_Cartel_B/SK_NPC_Cartel_B.glb",
	"res://Assets/Characters/SK_NPC_Civilian_Female/SK_NPC_Civilian_Female.glb",
	"res://Assets/Characters/SK_NPC_Civ_Kit/SK_NPC_Civ_Kit.glb",
	"res://Assets/Characters/SK_NPC_Civilian_C/SK_NPC_Civilian_C.glb",
	"res://Assets/Characters/SK_NPC_Cop_LA/SK_NPC_Cop_LA.glb",
	"res://Assets/Characters/SK_NPC_Sam/SK_NPC_Sam.glb",
]

var failures := 0

func _initialize() -> void:
	var profile := SkeletonProfileHumanoid.new()
	var known := {}
	for i in profile.bone_size:
		known[String(profile.get_bone_name(i))] = true
	print("[NPCCHECK] SkeletonProfileHumanoid bones: ", profile.bone_size)
	for p in NPCS:
		print("[NPCCHECK] == ", p.get_file())
		var ps := load(p) as PackedScene
		if ps == null:
			print("[NPCCHECK][FAIL] ", p, " loads null")
			failures += 1
			continue
		var inst := ps.instantiate()
		var sks: Array = []
		_collect(inst, "Skeleton3D", sks)
		if sks.size() != 1:
			print("[NPCCHECK][FAIL] ", p.get_file(), " Skeleton3D count=", sks.size())
			failures += 1
		else:
			var sk: Skeleton3D = sks[0]
			var bones := sk.get_bone_count()
			var unknown: Array = []
			for i in bones:
				var bn := String(sk.get_bone_name(i))
				if not known.has(bn):
					unknown.append(bn)
			if bones != 53:
				print("[NPCCHECK][FAIL] ", p.get_file(), " bone_count=", bones, " != 53")
				failures += 1
			elif not unknown.is_empty():
				print("[NPCCHECK][FAIL] ", p.get_file(), " unknown bones: ", unknown)
				failures += 1
			else:
				print("[NPCCHECK][PASS] ", p.get_file(), " bones=", bones, " all in profile")
			# Hitbox-Zonen-Bones (humanoid_hitboxes.gd ZONES) + RightHand müssen existieren
			var hitbox_bones := ["Head", "Chest", "Hips", "LeftUpperArm", "RightUpperArm", "LeftUpperLeg", "RightUpperLeg", "RightHand"]
			var missing: Array = []
			for bn in hitbox_bones:
				if sk.find_bone(bn) == -1:
					missing.append(bn)
			if not missing.is_empty():
				print("[NPCCHECK][FAIL] ", p.get_file(), " missing hitbox bones: ", missing)
				failures += 1
			else:
				print("[NPCCHECK][PASS] ", p.get_file(), " hitbox bones Head/Chest/Hips/Arms/Legs/RightHand present")
		# SOCKET_RightHand_Weapon suchen
		var sockets: Array = []
		_collect_name(inst, "SOCKET_RightHand_Weapon", sockets)
		if sockets.is_empty():
			print("[NPCCHECK][FAIL] ", p.get_file(), " SOCKET_RightHand_Weapon missing")
			failures += 1
		else:
			print("[NPCCHECK][PASS] ", p.get_file(), " SOCKET_RightHand_Weapon found")
		# Animation count
		var anims := 0
		var anim_player := _find_anim_player(inst)
		if anim_player:
			anims = anim_player.get_animation_library("").get_animation_list().size() if anim_player.has_animation_library("") else 0
		# Fallback: animations on root
		if anims == 0 and inst.has_node("AnimationPlayer"):
			anims = inst.get_node("AnimationPlayer").get_animation_list().size()
		print("[NPCCHECK]   animations=", anims)
		inst.free()
	if failures == 0:
		print("[NPCCHECK] RESULT: PASS (all ", NPCS.size(), " NPCs)")
	else:
		print("[NPCCHECK] RESULT: FAIL (", failures, " failures)")
	quit(1 if failures > 0 else 0)

func _collect(n: Node, type: String, acc: Array) -> void:
	if n is Skeleton3D and type == "Skeleton3D":
		acc.append(n)
	for c in n.get_children():
		_collect(c, type, acc)

func _collect_name(n: Node, name: String, acc: Array) -> void:
	if n.name == name:
		acc.append(n)
	for c in n.get_children():
		_collect_name(c, name, acc)

func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_anim_player(c)
		if r:
			return r
	return null
