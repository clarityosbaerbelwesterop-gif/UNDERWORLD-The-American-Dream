extends SceneTree
## T-MIS-09 - how Jason carries things: idle, mid-walk and after a turn, from the front, the side and the back. Forward Plus, look only.
## UW_PROPS=SM_Prop_PackageCrate,SM_Prop_GoldBar,SM_Prop_Duffel UW_STEPS=idle,walk,run UW_VIEWS=f,s,b UW_CAPTURE_DIR=...
## UW_CAR=VH_Pickup_01 instead films the crate going into that vehicle (from the side, every 0.15 s) and where it lies afterwards.
const SUN := preload("res://Scripts/game/sun_preset.gd")
var stage: Node3D
var cam: Camera3D
var out := ""

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame

func _package(model: String) -> CarriedItem:
	var pkg := CarriedItem.new()
	pkg.name = "Pickup"
	var mesh := (load("res://Assets/Props/%s/%s.glb" % [model, model]) as PackedScene).instantiate()
	mesh.name = "CrateMesh"
	pkg.add_child(mesh)
	return pkg

func _shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true          # everything between two pictures is only simulated
	for i in 2:
		await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])

func _run() -> void:
	RenderingServer.render_loop_enabled = false
	await frames(2)
	out = OS.get_environment("UW_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	stage = Node3D.new()
	root.add_child(stage)
	stage.add_child(SUN.make_sun("midday"))
	var we := WorldEnvironment.new()
	we.environment = (SUN.environment("midday") as Environment).duplicate()
	stage.add_child(we)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	stage.add_child(floor_body)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(120, 120)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.41, 0.39)
	ground.material_override = gm
	stage.add_child(ground)
	cam = Camera3D.new()
	stage.add_child(cam)
	cam.fov = 32
	var p := (load("res://Scenes/Player/Player.tscn") as PackedScene).instantiate() as PlayerController
	stage.add_child(p)
	await frames(10)
	cam.make_current()
	if OS.get_environment("UW_CAR") != "":
		await _into_car(p, OS.get_environment("UW_CAR"))
		print("[CARRY] done")
		quit()
		return
	var props := OS.get_environment("UW_PROPS")
	var steps := OS.get_environment("UW_STEPS")
	var views := OS.get_environment("UW_VIEWS")
	for model in (props if props != "" else "SM_Prop_PackageCrate").split(","):
		var pkg := _package(model)
		stage.add_child(pkg)
		pkg.global_position = p.global_position + Vector3(0, 0, 0.8)
		(p.get_node("WeaponController") as PlayerWeaponController).draw()       # he had his gun out a moment ago
		pkg.pick_up(p)
		for step in (steps if steps != "" else "idle,walk").split(","):
			if step == "idle":
				p.facing_yaw = PI * 0.5                                         # he looks along +X, as after a turn
				await frames(26)
			else:
				Input.action_press("move_right", 0.45 if step == "walk" else 1.0)
				await frames(16 if step == "walk" else 24)
			for view in (views if views != "" else "f,s,b").split(","):
				var yaw: float = {"f": 0.45, "s": PI * 0.5, "b": PI - 0.55}[view]
				var at := p.global_position + Vector3(0, 1.0, 0)
				cam.global_position = at + Vector3(sin(p.facing_yaw + yaw), 0.12, cos(p.facing_yaw + yaw)) * 3.4
				cam.look_at(at, Vector3.UP)
				# the picture is drawn with the pose of this very frame; no simulation in between
				await process_frame
				at = p.global_position + Vector3(0, 1.0, 0)
				cam.global_position = at + Vector3(sin(p.facing_yaw + yaw), 0.12, cos(p.facing_yaw + yaw)) * 3.4
				await _shot("%s_%s_%s" % [model, step, view])
			Input.action_release("move_right")
		pkg.drop()
		pkg.queue_free()
		await frames(30)
	print("[CARRY] done")
	quit()

func _into_car(p: PlayerController, id: String) -> void:
	var car := (load("res://Scenes/Vehicles/VH_Sedan_01.tscn") as PackedScene).instantiate() as Vehicle
	if id != "VH_Sedan_01":
		var d := car.data.duplicate() as VehicleData
		d.id = id
		d.model_scene = load("res://Assets/Vehicles/%s/%s.glb" % [id, id])
		car.data = d
	stage.add_child(car)
	car.global_position = Vector3(-2.4, 0.4, 0)
	var pkg := _package("SM_Prop_PackageCrate")
	stage.add_child(pkg)
	await frames(30)
	var door := car.get_enter_pose(&"SOCKET_Exit_Left")
	p.global_position = Vector3(door.origin.x + 0.25, 0.02, door.origin.z)
	p.facing_yaw = -PI * 0.5
	pkg.pick_up(p)
	await frames(26)
	cam.global_position = Vector3(2.4, 2.4, -5.2)
	cam.look_at(Vector3(-1.6, 0.9, 0))
	await _shot("%s_00" % id)
	p.try_enter_vehicle()
	for i in 7:
		await frames(8)
		cam.make_current()
		await process_frame
		await _shot("%s_%02d" % [id, i + 1])
	await frames(40)
	cam.make_current()
	cam.global_position = Vector3(-6.0, 2.6, -5.0)
	cam.look_at(car.global_position + Vector3(0, 0.8, -1.0))
	await process_frame
	await _shot("%s_lies" % id)
