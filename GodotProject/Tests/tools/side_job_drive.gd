## Timed, input-only street legs shared by the garage and branch escape tests.
## No steering overrides or movement of physics bodies in any helper.
extends SceneTree

const FLAGS := ["M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid", "M05_Wings", "M06_NewYork"]
const SLOT := "campaign2_world_ny"
var w: WorldRoot
var jobs: SideJobManager
var hud: WorldHUD
var wanted: WantedSystem
var failures := 0

func check(ok: bool, message: String) -> bool:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", message)
	failures += 0 if ok else 1
	return ok

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func open_world(profile: int, pos: Vector3, parked := Transform3D.IDENTITY) -> void:
	if is_instance_valid(w):
		w.queue_free()
		await frames(4)
	CampaignSlots.active = profile
	w = (load(CampaignSlots.NY_SCENE) as PackedScene).instantiate() as WorldRoot
	# Keep street geometry, parking, Wanted, damage and normal player/camera input.
	# Isolate moving traffic and pedestrians for repeatable braking distances.
	w.get_node("Traffic").max_cars = 0
	w.get_node("Pedestrians").max_peds = 0
	w.get_node("Player").position = pos + Vector3.UP * 0.18
	if parked != Transform3D.IDENTITY:
		w.get_node("PlayerCar").transform = parked
	root.add_child(w)
	jobs = w.get_node("SideJobs")
	hud = w.get_node("WorldHUD")
	wanted = w.get_node("Wanted")
	await frames(28)

func tap() -> void:
	await preload("res://Tests/tools/side_job_pad.gd").tap_y(self)

func walk(goal: Vector3, radius := 0.8) -> bool:
	for frame in 1800:
		var delta := (goal - w.player.global_position).slide(Vector3.UP)
		if delta.length() <= radius:
			return true
		if w.player.is_dead() or not w.player.input_enabled:
			break
		var dir := w.player.camera_rig.get_planar_basis().inverse() * delta.normalized()
		Input.action_press("move_right" if dir.x > 0 else "move_left", absf(dir.x))
		Input.action_press("move_back" if dir.z > 0 else "move_forward", absf(dir.z))
		Input.action_press("sprint")
		await physics_frame
		for action in ["move_right", "move_left", "move_forward", "move_back", "sprint"]:
			Input.action_release(action)
	return check(false, "walk blocked at %s to %s, stage=%s, health %.0f, input %s, vehicle %s, beside %s"
		% [w.player.global_position, goal, jobs.stage, w.player.health.health, w.player.input_enabled, w.player.vehicle, _beside()])

## What stands within reach of the player: the answer to "why does he not get on".
func _beside() -> PackedStringArray:
	var shape := SphereShape3D.new()
	shape.radius = 0.9
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = w.player.global_position + Vector3.UP * 1.1
	query.collision_mask = 1 | 4 | 8
	query.exclude = [w.player.get_rid()]
	var out: PackedStringArray = []
	for hit in w.player.get_world_3d().direct_space_state.intersect_shape(query, 8):
		var body := hit["collider"] as Node3D
		out.append("%s %s" % [body.get_path(), body.global_position])
	return out

func board(car: Vehicle) -> bool:
	await tap()
	for i in ceili(car.enter_duration() * 60) + 20:
		if car.state == Vehicle.State.DRIVING:
			break
		await physics_frame
	await frames(2)
	return check(w.player.vehicle == car and car.driver == w.player and not car.control_override and car.chase_camera.current,
		"enter_vehicle controls %s at %s; chase camera live" % [car.data.id, car.global_position])

func exit_car(car: Vehicle) -> bool:
	await tap()
	for i in ceili(car.exit_duration() * 60) + 24:
		if w.player.vehicle == null and w.player.input_enabled:
			break
		await physics_frame
	return check(w.player.vehicle == null and w.player.input_enabled and w.player.camera_rig.camera.current,
		"stopped, exited and regained on-foot input at %s" % w.player.global_position)

func drive(car: Vehicle, goal: Vector3, cruise: float, stop: bool) -> bool:
	var peak := 0.0
	for frame in 60 * 33:
		if not is_instance_valid(car) or car.is_wrecked() or car.driver != w.player or car.control_override:
			break
		var delta := (goal - car.global_position).slide(Vector3.UP)
		var distance := delta.length()
		peak = maxf(peak, car.forward_speed)
		if (not stop and distance < 3.0) or (stop and distance < 3.6 and car.linear_velocity.length() < 0.55):
			return check(peak > 4.0, "drove to %s, peak %.1f m/s, HP %.1f" % [car.global_position, peak, car.health])
		var angle := car.global_basis.z.slide(Vector3.UP).signed_angle_to(delta, Vector3.UP)
		var speed := minf(cruise, sqrt(maxf(distance - 1.8, 0.0) * 6.5)) if stop else cruise
		if frame % 120 == 0:
			print("[DRIVE] pos=", car.global_position, " speed=", car.forward_speed, " want=", speed, " yaw error=", angle)
		if distance > 3.0:
			Input.action_press("move_left" if angle > 0 else "move_right", clampf(absf(angle) * 1.8, 0, 1))
		if stop and distance < 2.6:
			Input.action_press("vehicle_handbrake")
		elif car.forward_speed < speed:
			Input.action_press("vehicle_accelerate", clampf((speed - car.forward_speed) * 0.6, 0.1, 1))
		elif car.forward_speed > speed + 0.1:
			Input.action_press("vehicle_brake", clampf((car.forward_speed - speed) * 0.6, 0.1, 1))
		await physics_frame
		for action in ["move_left", "move_right", "vehicle_accelerate", "vehicle_brake", "vehicle_handbrake"]:
			Input.action_release(action)
	return check(false, "drive ended at %s to %s stage=%s peak=%.1f" % [w.focus_position(), goal, jobs.stage, peak])

func finish() -> void:
	if is_instance_valid(w):
		w.queue_free()
		await frames(6)
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
