extends SceneTree
## T-AI-03 - how hard does an enemy of the story hit? One gunman per kind on open ground, the player stands or runs
## sideways; health lost per second over 20 s, five seeds. The numbers behind combat.json `story`.
##   godot --headless --fixed-fps 60 --path GodotProject --script res://Tests/tools/measure_enemy_fire.gd
const SECONDS := 20.0
const NEAR := [10.0, 18.0]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(cs)
	root.add_child(floor_body)
	var kinds: Array = [["default", ""]]
	for role in ["enemy_light", "enemy_medium", "enemy_heavy", "fbi_tactical", "boss"]:
		for w in CombatDB.archetype(role).get("weapons", []):
			if CombatDB.weapon(w).magazine_size > 0:
				kinds.append([role, w])
	print("[FIRE] kind weapon | dps standing 10 m, 18 m | dps running 10 m, 18 m")
	for k: Array in kinds:
		var row: PackedStringArray = []
		for running in [false, true]:
			for d: float in NEAR:
				var sum := 0.0
				for s in 5:
					sum += await _shoot(k[0], k[1], d, running, s + 1)
				row.append("%.1f" % (sum / 5.0 / SECONDS))
		print("[FIRE] %-13s %-16s %s" % [k[0], k[1], "  ".join(row)])
	quit()

func _shoot(role: String, weapon: String, distance: float, running: bool, seed_n: int) -> float:
	var player := (load("res://Scenes/Player/Player.tscn") as PackedScene).instantiate() as PlayerController
	root.add_child(player)
	player.global_position = Vector3(0, 0.05, 0)
	var npc := (load("res://Scenes/NPC/PT_NPC_Gunman.tscn") as PackedScene).instantiate() as NPCController
	if role != "default":
		CombatDB.apply(npc, role, weapon)
	npc.position = Vector3(0, 0.05, distance)
	npc.rotation.y = PI
	root.add_child(npc)
	await physics_frame
	npc._rng.seed = seed_n
	player.health.max_health = 100000.0
	player.health.reset()
	for i in int(SECONDS * 60.0):
		if running:
			player.velocity = Vector3.ZERO
			player.global_position.x = 5.0 * sin(float(i) / 60.0)          # 5 m/s at most, from side to side
			player.velocity = Vector3(5.0 * cos(float(i) / 60.0), 0, 0)
		else:
			player.global_position = Vector3(0, player.global_position.y, 0)
		await physics_frame
	var lost: float = player.health.max_health - player.health.health
	player.queue_free()
	npc.queue_free()
	await physics_frame
	return lost
