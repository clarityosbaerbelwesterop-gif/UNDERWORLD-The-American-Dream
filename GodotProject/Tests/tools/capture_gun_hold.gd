extends SceneTree
## T-ANIM-03 - how people hold their guns: one man, one gun, four holds, two cameras. Forward Plus, look only.
## UW_BODY=SK_NPC_FBI_Tactical UW_GUNS=WPN_Rifle_01,WPN_SMG_01 UW_HOLDS=aim,ready,run,reload UW_VIEWS=f,s,b UW_CAPTURE_DIR=...
const SUN := preload("res://Scripts/game/sun_preset.gd")

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	_run()

func _run() -> void:
	await frames(2)                                        # before the first frame nothing in the tree is ready
	var out := OS.get_environment("UW_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	var body := OS.get_environment("UW_BODY")
	var stage := Node3D.new()
	root.add_child(stage)
	stage.add_child(SUN.make_sun("midday"))
	var we := WorldEnvironment.new()
	we.environment = (SUN.environment("midday") as Environment).duplicate()
	stage.add_child(we)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(60, 60)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.41, 0.39)
	ground.material_override = gm
	stage.add_child(ground)
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.fov = 30
	cam.make_current()
	for gun in OS.get_environment("UW_GUNS").split(",", false):
		var npc := (load("res://Scenes/NPC/PT_NPC_Gunman.tscn") as PackedScene).instantiate() as NPCController
		CombatDB.cast(npc, body if body != "SK_Jason" else "SK_NPC_Cartel_A", 0)
		if body == "SK_Jason":
			(npc.get_node("Pose/Visual/CharacterVisual") as CharacterVisual).model_scene = load("res://Assets/Characters/SK_Jason/SK_Jason.glb")
		npc.rotation.y = PI
		stage.add_child(npc)
		npc.set_physics_process(false)                     # after _ready, which switches it on
		npc.weapon.data = CombatDB.weapon(gun)
		npc.weapon._apply_data()
		var v := npc.visual
		for hold in OS.get_environment("UW_HOLDS").split(",", false):
			v.set_speed({"run": 5.0, "walk": 1.4}.get(hold, 0.0))
			v.set_aiming(hold in ["aim", "reload", "up", "down", "shot"])
			v.aim_pitch = {"up": 0.45, "down": -0.45}.get(hold, 0.0)
			npc.weapon.is_reloading = hold == "reload"
			npc.weapon.set_physics_process(false)
			npc.weapon.reload_left = npc.weapon.data.reload_time * 0.8
			var dir := Vector3(0, sin(v.aim_pitch), -cos(v.aim_pitch))
			for i in 60:
				v.update_generic(1.0 / 30.0)
				if not v.hold_long_gun(npc.weapon, dir, v.aiming, v.speed, 1.0 / 30.0):
					v.hold_pistol(npc.weapon, dir)
				await process_frame
			if hold == "shot":
				v.hand_ik.kick()
			var views := {"f": Vector3(1.5, 1.5, -3.0), "s": Vector3(-3.4, 1.4, -0.5), "b": Vector3(-1.4, 1.6, 2.9)}
			var chosen := OS.get_environment("UW_VIEWS")
			for view in (chosen if chosen != "" else "f,s").split(","):
				cam.position = views[view]
				cam.look_at(Vector3(0, 1.0, -0.1))
				await frames(3)
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/%s_%s_%s_%s.png" % [out, body, gun, hold, view])
			if v.hand_ik != null:
				print("[HOLD] ", gun, " ", hold, " ", v.hand_ik.ik_mode, " error ", v.hand_ik.get_position_errors())
		npc.queue_free()
		await frames(2)
	print("[HOLD] done")
	quit()
