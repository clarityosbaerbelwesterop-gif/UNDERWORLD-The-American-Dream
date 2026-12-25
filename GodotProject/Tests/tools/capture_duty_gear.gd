extends SceneTree
## T-PIPE-08 - the patrol officer as the game ships him, and the same man with duty belt and chest gear, in the game's own
## midday light, side by side. A look and a probe: the game itself does not put the gear on anybody yet.
## UW_CAPTURE_DIR=... UW_VIEWS=front,quarter,side,back,close   (no views: only the probe lines, works headless)
const SUN := preload("res://Scripts/game/sun_preset.gd")
const GEAR := {"SM_Prop_DutyBelt_Police": "Hips", "SM_Prop_ChestGear_Police": "Chest"}

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	_run()

## The way from the hips bone to the origin of a prop drawn for this body (uwp finish-marmor-gear), in Godot axes.
static func from_hips(model: Node3D) -> Vector3:
	for n: Node in [model] + model.find_children("*", "", true, false):
		var v: Variant = (n.get_meta("extras", {}) as Dictionary).get("uw_from_hips_m")
		if v is Array and v.size() == 3:
			return Vector3(v[0], v[2], -v[1])
	return Vector3.INF

## Hangs the prop on the bone it was drawn for. Returns its size in the skeleton's space, or an empty box when it is broken.
static func wear(npc: NPCController, asset: String, bone: String) -> AABB:
	var m := (load("res://Assets/Props/%s/%s.glb" % [asset, asset]) as PackedScene).instantiate() as Node3D
	var way := from_hips(m)
	if way == Vector3.INF:
		return AABB()
	for hull in m.find_children("*", "CollisionObject3D", true, false):
		hull.get_parent().remove_child(hull)
		hull.free()
	var sk := npc.visual.find_skeleton()
	var att := BoneAttachment3D.new()
	att.name = "Gear_" + asset
	att.bone_name = bone
	sk.add_child(att)
	var want := Transform3D(Basis.IDENTITY, sk.get_bone_global_rest(sk.find_bone("Hips")).origin + way)
	m.transform = sk.get_bone_global_rest(sk.find_bone(bone)).affine_inverse() * want
	att.add_child(m)
	var box := AABB()
	var tris := [0, 0, 0]
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		var level := 1 if mi.name.contains("_LOD1") else 2 if mi.name.contains("_LOD2") else 0
		for f in mi.mesh.get_surface_count():
			tris[level] += (mi.mesh.surface_get_array_index_len(f)) / 3
		var at := want
		var chain := Transform3D.IDENTITY
		var n: Node = mi
		while n != m:
			chain = (n as Node3D).transform * chain
			n = n.get_parent()
		box = (at * chain * mi.mesh.get_aabb()) if box.size == Vector3.ZERO else box.merge(at * chain * mi.mesh.get_aabb())
	print("[PROBE] %s on %s: triangles %s, box %s, hips at %.3f" % [asset, bone, tris, box, want.origin.y - way.y])
	return box

func _run() -> void:
	await frames(2)
	var out := OS.get_environment("UW_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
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
	var men: Array[NPCController] = []
	for i in 2:
		var npc := (load("res://Scenes/NPC/PT_NPC_Gunman.tscn") as PackedScene).instantiate() as NPCController
		CombatDB.cast(npc, "SK_NPC_Cop_LA", 0)
		stage.add_child(npc)
		npc.set_physics_process(false)
		npc.weapon.visible = false
		men.append(npc)
	for asset: String in GEAR:
		var box := wear(men[1], asset, GEAR[asset])
		var hips := men[1].visual.find_skeleton().get_bone_global_rest(men[1].visual.find_skeleton().find_bone("Hips")).origin
		var inside := box.has_point(hips + Vector3(0, 0.03, 0)) if asset.contains("Belt") else box.position.z > hips.z and box.position.y > hips.y + 0.25
		print("[PROBE][%s] %s sits on him where it was drawn" % ["PASS" if inside else "FAIL", asset])
	var vests := men[0].visual.find_skeleton().find_children("Armor_*", "", false, false).size()
	print("[PROBE][%s] one vest on him (%d)" % ["PASS" if vests == 1 else "FAIL", vests])
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.fov = 30
	cam.make_current()
	var way := {"front": Vector3(0, 0.05, 1), "quarter": Vector3(-0.75, 0.15, 1), "side": Vector3(-1, 0.05, 0.05), "back": Vector3(0.3, 0.1, -1), "close": Vector3(-0.6, 0.1, 1)}
	for view in OS.get_environment("UW_VIEWS").split(",", false):
		var d := (way[view] as Vector3).normalized()
		var right := Vector3.UP.cross(d).normalized()
		for i in 2:
			men[i].global_position = right * (0.52 if view != "close" else 0.4) * (i * 2 - 1)
			men[i].visual.set_speed(0.0)
		var look := Vector3(0, 0.92 if view != "close" else 1.1, 0)
		cam.global_position = look + d * (4.0 if view != "close" else 1.9)
		cam.look_at(look)
		for i in 30:
			for m in men:
				m.visual.update_generic(1.0 / 30.0)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/duty_gear_%s.png" % [out, view])
		print("[CAPTURE] ", view)
	quit(0)
