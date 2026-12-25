extends SceneTree
## T-PIPE-08 - the shipped pump shotgun and the trial model WPN_Shotgun_02 in the same hands, in the game's own midday light.
## A probe and a look: the game itself does not use the trial model yet.
## UW_CAPTURE_DIR=... UW_VIEWS=aim,ready,close   (no views: only the probe lines, works headless)
const SUN := preload("res://Scripts/game/sun_preset.gd")
const TRIAL := "res://Assets/Weapons/WPN_Shotgun_02/WPN_Shotgun_02.glb"
const VIEWS := {"aim": [Vector3(-3.2, 1.45, -0.6), Vector3(0, 1.15, -0.25), 30.0], "ready": [Vector3(1.6, 1.5, -2.6), Vector3(0, 1.05, -0.1), 30.0],
	"close": [Vector3(-1.5, 1.75, -0.75), Vector3(0, 1.4, -0.35), 32.0]}
var _fails := 0

func check(good: bool, text: String) -> void:
	print("[GPTEST][%s] %s" % ["PASS" if good else "FAIL", text])
	_fails += 0 if good else 1

func _initialize() -> void:
	_run()

func probe(gun: Weapon) -> void:
	var tris := [0, 0, 0]
	var root_inv := gun.model.global_transform.affine_inverse()
	var box := AABB()
	for mi: MeshInstance3D in gun.model.find_children("*", "MeshInstance3D", true, false):
		var level := 1 if mi.name.contains("_LOD1") else 2 if mi.name.contains("_LOD2") else 0
		for f in mi.mesh.get_surface_count():
			tris[level] += mi.mesh.surface_get_array_index_len(f) / 3
		var b := root_inv * mi.global_transform * mi.mesh.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	print("[PROBE] triangles %s, box %s" % [tris, box])
	check(gun.magazine != null and gun.slide != null and gun.grip != null and gun.eject != null, "Weapon finds magazine, slide, grip and eject")
	var tip := root_inv * gun.muzzle.global_position
	check(absf(tip.z - box.end.z) < 0.006 and tip.z > 0.4 and absf(tip.x) < 0.001, "muzzle socket at the tip, +Z (%v)" % tip)
	check((root_inv * gun.eject.global_position).x < 0.0, "ejection port on the right side (-X), like the pistol")
	check(tris[0] <= 8000 and tris[0] > tris[1] and tris[1] > tris[2] and tris[2] > 0, "three falling levels inside the budget %s" % [tris])
	check(gun.find_children("*", "CollisionObject3D", true, false).is_empty(), "a held gun carries no collision")
	var ap := gun.model_player
	var bolt := gun.model.find_child("SM_Bolt", true, false) as Node3D
	var rest := gun.model.to_local(gun.slide.global_position)
	var bolt_rest := gun.model.to_local(bolt.global_position)
	ap.play("A_WPN_Shotgun_02_Fire")
	ap.seek(11.0 / 30.0, true)
	ap.pause()
	for i in 3:                                            # the bone attachments follow on the next frame
		await process_frame
	var way := (gun.model.to_local(gun.slide.global_position) - rest).length()
	check(absf(way - 0.078) < 0.002 and absf((gun.model.to_local(bolt.global_position) - bolt_rest).length() - way) < 0.002, "the Fire clip racks pump and bolt %.3f m" % way)
	ap.seek(0.0, true)
	ap.stop()
	for i in 3:
		await process_frame

func _run() -> void:
	await process_frame
	await process_frame
	var out := OS.get_environment("UW_CAPTURE_DIR")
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
	cam.make_current()
	for which: String in ["shipped", "trial"]:
		var npc := (load("res://Scenes/NPC/PT_NPC_Gunman.tscn") as PackedScene).instantiate() as NPCController
		CombatDB.cast(npc, "SK_NPC_Cartel_A", 0)
		npc.rotation.y = PI
		stage.add_child(npc)
		npc.set_physics_process(false)
		var data := CombatDB.weapon("WPN_Shotgun_01").duplicate() as WeaponData
		if which == "trial":
			data.scene = load(TRIAL)
		npc.weapon.data = data
		npc.weapon._apply_data()
		npc.weapon.set_physics_process(false)
		var v := npc.visual
		if which == "trial":
			await process_frame
			await probe(npc.weapon)
		for view in OS.get_environment("UW_VIEWS").split(",", false):
			v.set_speed(0.0)
			v.set_aiming(view != "ready")
			for i in 45:
				v.update_generic(1.0 / 30.0)
				v.hold_long_gun(npc.weapon, Vector3(0, 0, -1), v.aiming, 0.0, 1.0 / 30.0)
				await process_frame
			cam.position = VIEWS[view][0]
			cam.look_at(VIEWS[view][1])
			cam.fov = VIEWS[view][2]
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%s.png" % [out, which, view])
		stage.remove_child(npc)
		npc.queue_free()
	print("[GPTEST] RESULT: %s (%d)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
