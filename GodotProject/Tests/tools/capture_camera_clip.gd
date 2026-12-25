extends "res://Tests/test_camera_clip.gd"
## T-CAM-01 pictures in Brooklyn: his shoulder at a facade, at a wall behind him, the van parked beside it, a car backed up to a
## wall, a van and a passer-by right behind. UW_CAPTURE_DIR. Every place twice in
## one run: before_* with the cameras as they were (UW_CAMERA_SABOTAGE=old), after_* as they are.
var _out := ""

func _mode(old: bool) -> void:
	LensGuard._mode = "old" if old else ""
	rig.spring_arm.collision_mask = 9 if old else 0
	rig.set("_room", Vector2.ONE)

func snap(title: String, cam: Camera3D) -> void:
	watch = Callable()
	var only := OS.get_environment("UW_CLIP_SHOTS")       # e.g. "2,5,6": the numbers the titles start with
	if only != "" and not title.get_slice("_", 0) in only.split(","):
		return
	for old in [true, false]:
		_mode(old)
		await frames(75)
		root.disable_3d = false
		for i in 3:
			await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(_out.path_join(("before_" if old else "after_") + title + ".png"))
		print("[CLIP] ", "before " if old else "after ", title, " lens ", cam.global_position, " touches ", touches(cam.global_position, PROBE).map(_what))
		root.disable_3d = true

func _run() -> void:
	_out = OS.get_environment("UW_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(_out)
	root.disable_3d = true
	w = (load("res://Scenes/World/NY_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(60)
	p = w.player
	rig = p.camera_rig
	streamer = w.get_node("WorldStreamer") as WorldStreamer
	(p.get_node("Health") as DamageReceiver).invulnerable = true
	(w.get_node("Traffic") as TrafficSystem).suspended = true
	(w.get_node("Pedestrians") as PedestrianSystem).max_peds = 0
	(w.get_node("TimeOfDay") as TimeOfDay).set_hour(12.5)
	await until(func(): return streamer.settled(), 20.0)
	var f := {}
	for b: Dictionary in WorldLayout.data().get("buildings", []):
		var r: Array = b.rect
		if b.kit == "SM_NY_Bldg_Tenement" and Vector2(float(r[0]), float(r[1])).distance_to(Vector2(-60, 20)) < 110.0 and f.is_empty():
			await go(Vector3(float(r[0]) + float(r[2]) * 0.5, 0.2, float(r[1]) + float(r[3]) * 0.5)
				+ Basis(Vector3.UP, float(b.rot)) * Vector3(0, 0, maxf(float(r[2]), float(r[3])) * 0.5 + 3.0))
			f = facade(b, 0.0)
	var n: Vector3 = f.n
	var wall: Vector3 = f.at - n * 0.42
	await go(f.at)
	for side in [1.0, -1.0]:
		var along_wall: Vector3 = n.cross(Vector3.UP) * side
		rig.set_yaw(yaw_to(along_wall + n * 0.25))
		set_pitch(-8.0)
		await frames(60)
		await snap("1_shoulder_%s" % ("a" if side > 0 else "b"), rig.camera)
	rig.set_yaw(yaw_to(n))
	await frames(60)
	await snap("2_back_to_the_wall", rig.camera)
	Input.action_press("aim")
	await frames(60)
	await snap("2_back_to_the_wall_aim", rig.camera)
	Input.action_release("aim")
	# a passer-by at the lens
	await go(wall + n * 5.0)
	rig.set_yaw(yaw_to(n.cross(Vector3.UP)))
	set_pitch(0.0)
	await frames(60)
	var npc := (w.get_node("Pedestrians") as PedestrianSystem).spawn_at(Vector2i(4, 4), 0, p.global_position + Vector3(0, 0, 9))
	npc.set_physics_process(false)
	var lens := rig.camera.global_position
	for step in [["3_passer_by_at_the_lens", 0.0], ["3_passer_by_beside", 0.8]]:
		npc.global_position = Vector3(lens.x, p.global_position.y, lens.z) - rig.camera.global_basis.z * 0.12 - rig.camera.global_basis.x * float(step[1])
		await frames(8)
		await snap(step[0], rig.camera)
	npc.queue_free()
	var way := Basis(Vector3.UP, atan2(n.z, -n.x))
	var out := Basis(Vector3.UP, atan2(n.x, n.z))
	var up := Vector3.UP * 0.12
	await _drive_new("VH_Van_01", Transform3D(way, wall + n * 5.0 + up))
	await _set_car(Transform3D(way, wall + n * (_box(car).size.x * 0.5 + 0.35) + up))
	await snap("4_van_beside_the_facade", car.chase_camera)
	await _leave()
	await _drive_new("VH_Taxi_NY_01", Transform3D(out, wall + n * 9.0 + up))
	await _set_car(Transform3D(out, wall + n * (-_box(car).position.z + 0.5) + up))
	await snap("5_taxi_backed_up_to_the_wall", car.chase_camera)
	var van := streamer.make_car("VH_Van_01", Transform3D(way, wall + n * 8.0 - way.z * 6.2 + up))
	w.vehicles_root.add_child(van)
	for i in 3:                        # with pictures one teleport of a resting car can get lost
		car.sleeping = false
		await frames(2)
		car.global_transform = Transform3D(way, wall + n * 8.0 + up)
	await _set_car(Transform3D(way, wall + n * 8.0 + up))
	await snap("6_van_right_behind", car.chase_camera)
	quit(0)
