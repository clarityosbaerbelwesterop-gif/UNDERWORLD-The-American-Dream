extends SceneTree
## Driver hand-fit review, identical cabin cameras in both turns and at rest.
## --fixed-fps 60 --script res://Tests/tools/capture_steering.gd
## Uses the sedan's real seat, interior, steering controls and animation.

func _initialize() -> void:
	_run()

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out.is_empty() or DisplayServer.get_name() == "headless":
		push_error("Set UW_CAPTURE_DIR and run with a display")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	var level := (load("res://Scenes/Test/PT_VehicleTestRange.tscn") as PackedScene).instantiate()
	root.add_child(level)
	var car := level.get_node("VH_Sedan_01") as Vehicle
	var player := level.get_node("Player") as PlayerController
	for i in 60:
		await physics_frame
	if not car.enter(player):
		push_error("cannot enter the sedan")
		await AudioDirector.quit_game(self, 1)
		return
	for i in ceili((car.enter_duration() + 1.0) * 60):
		await physics_frame
		if player.visual.is_seated():
			break
	if player.visual.seated_slot != "sit_driver":
		push_error("driver not seated")
		await AudioDirector.quit_game(self, 1)
		return
	var camera := Camera3D.new()
	car.add_child(camera)
	camera.near = 0.015
	camera.fov = 68
	camera.make_current()
	var rim := car.to_local(car.get_steering_wheel_pose().origin)
	var views := {"palms": Vector3(0, 0.17, -0.37), "elbows": Vector3(-0.68, 0.18, -0.14)}
	for steer in [0, 1, -1]:
		car.set_controls(0.0, 0.0, steer, 1.0)
		for i in 45:
			await physics_frame
		if absf(car.steer_angle_deg - steer * car.data.steer_max_deg) > 0.2:
			push_error("steering did not reach lock")
			await AudioDirector.quit_game(self, 1)
			return
		for view in views:
			camera.position = rim + views[view]
			var target := rim + Vector3(0, -0.04, -0.18 if view == "elbows" else 0.0)
			camera.look_at(car.to_global(target), car.global_basis.y)
			for i in 8:
				await process_frame
			await RenderingServer.frame_post_draw
			var name := "steering_%s_%+03d.png" % [view, roundi(car.steer_angle_deg)]
			var result := root.get_texture().get_image().save_png(out.path_join(name))
			if result != OK:
				push_error("save failed: " + name)
				await AudioDirector.quit_game(self, 1)
				return
			print("[STEERING] ", name, " errors_m=", player.visual.hand_ik.get_position_errors())
	await AudioDirector.quit_game(self)
