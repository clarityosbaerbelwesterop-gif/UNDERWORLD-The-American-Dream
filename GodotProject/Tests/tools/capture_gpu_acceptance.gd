extends SceneTree
## C1 / T-BUILD-02 acceptance package, open-world LA part: shots through the REAL gameplay camera
## (CameraRig behind Jason), aiming with the weapon in hand, a traffic car, a rainy night, plus
## renderer counters per shot (draw calls, primitives, objects, video memory). Counters are
## renderer-independent; frame TIMES are not taken here (lavapipe = CPU, never quote FPS).
##   UW_CAPTURE_DIR=/abs/dir Tools/godot_phase8_capture.sh --renderer fwdplus --res 1920x1080 \
##       --script res://Tests/tools/capture_gpu_acceptance.gd
## Writes <dir>/<shot>.png and <dir>/metrics.json.

var out := "/tmp/uw_gpu_acceptance"
var metrics := {}
var w: WorldRoot

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(name: String, settle := 6) -> void:
	if settle > 0:
		await frames(settle)
	var img := root.get_texture().get_image()
	if img == null or img.is_empty() or img.save_png(out.path_join(name + ".png")) != OK:
		push_error("Could not capture " + name)
		quit(1)
		return
	var m := {
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"video_mem_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"texture_mem_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, 0.1),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"size": "%dx%d" % [img.get_width(), img.get_height()],
	}
	if w != null:
		var st := w.get_node_or_null("WorldStreamer") as WorldStreamer
		var tr := w.get_node_or_null("Traffic") as TrafficSystem
		var pe := w.get_node_or_null("Pedestrians") as PedestrianSystem
		m["cells_loaded"] = st.loaded.size() if st != null else -1
		m["traffic_cars"] = tr.drivers.size() if tr != null else -1
		m["pedestrians"] = pe.peds.size() if pe != null else -1
	metrics[name] = m
	print("[GPU_ACC] ", name, " ", JSON.stringify(m))

func stream_at(p: Vector3) -> void:
	var st := w.get_node("WorldStreamer") as WorldStreamer
	w.player.global_position = p
	for i in 120:
		await process_frame
		if st.pending.is_empty():
			break
	await frames(30)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("GPU capture requires a window and a rendering device.")
		quit(2)
		return
	var d := OS.get_environment("UW_CAPTURE_DIR")
	if d != "":
		out = d
	DirAccess.make_dir_recursive_absolute(out)
	print("[GPU_ACC] renderer ", RenderingServer.get_current_rendering_driver_name(), " / ",
		RenderingServer.get_video_adapter_name(), " / ", RenderingServer.get_video_adapter_vendor())
	w = (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(3)
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	tod.day_minutes = 1.0e6           # hold the clock
	tod.set_hour(12.0)
	tod._place_lamps()
	var rig := w.player.camera_rig
	# 1. gameplay camera, midday, East Hollow street (same spot as capture_daycycle)
	await stream_at(Vector3(-82.0, 0.5, 70.0))
	rig.set_yaw(0.0)                  # look north along the street
	await frames(40)
	await shot("01_la_gameplay_camera_day")
	# 2. aiming: the weapon in Jason's hand through the over-the-shoulder aim camera
	Input.action_press("aim")
	await frames(45)
	await shot("02_la_aim_weapon_in_hand")
	_aim_metrics("02_la_aim_weapon_in_hand")
	Input.action_release("aim")
	await frames(60)                  # back to the idle pose: the gun hangs in the right hand again
	# 3. close look at the weapon in the hand: free camera framed on the weapon's mesh bounds, from the
	#    right and slightly in front of the gameplay camera's view (the gun hangs in the right hand)
	var wc := w.player.get_node_or_null("WeaponController") as PlayerWeaponController
	if wc == null:
		for n in w.player.find_children("*", "PlayerWeaponController", true, false):
			wc = n as PlayerWeaponController
	var cam := Camera3D.new()
	cam.fov = 40.0
	w.add_child(cam)
	if wc != null and wc.weapon != null:
		var box := _mesh_aabb(wc.weapon)
		var center := box.get_center()
		var view := get_root().get_viewport().get_camera_3d()
		var right := view.global_basis.x if view != null else w.player.global_basis.x
		var fwd := -view.global_basis.z if view != null else -w.player.global_basis.z
		var dist := maxf(box.size.length() * 3.0, 0.9)   # hand, gun and thigh in frame, not a texture close-up
		cam.global_position = center + right * dist * 0.8 + fwd * dist * 0.55 + Vector3(0, 0.12, 0)
		cam.look_at(center, Vector3.UP)
		cam.make_current()
		await frames(10)
		await shot("03_weapon_in_hand_closeup")
		metrics["03_weapon_in_hand_closeup"]["weapon"] = wc.weapon.data.id if wc.weapon.data != null else ""
		metrics["03_weapon_in_hand_closeup"]["hand_to_grip_m"] = snappedf(_grip_offset(wc), 0.001)
		metrics["03_weapon_in_hand_closeup"]["weapon_bounds_m"] = [snappedf(box.size.x, 0.001), snappedf(box.size.y, 0.001), snappedf(box.size.z, 0.001)]
	# 4. a traffic car on the street
	var tr := w.get_node("Traffic") as TrafficSystem
	for i in 300:
		if not tr.active_cars().is_empty():
			break
		await process_frame
	var cars := tr.active_cars()
	if not cars.is_empty():
		var car := cars[0] as Node3D
		for c in cars:
			if (c as Node3D).global_position.distance_to(w.player.global_position) < car.global_position.distance_to(w.player.global_position):
				car = c
		cam.make_current()
		# Freezing a moving VehicleBody3D gives the wheels invalid RPM on Godot 4.7.2.
		# Track the live car for the whole exposure, including temporal settling.
		for i in 16:
			if not track_car(cam, car):
				push_error("Traffic car lost or wheel invalid during capture")
				quit(1)
				return
			await process_frame
		await shot("04_la_traffic_car", 0)
	# 5. rainy night through the gameplay camera
	var wx := w.get_node_or_null("Weather") as Weather
	if wx != null:
		wx.ramp_seconds = 0.5
		wx.set_rain(1.0)
		await frames(60)
		wx.apply_wetness()
	tod.set_hour(21.5)
	tod._place_lamps()
	cam.clear_current(false)
	_player_camera_current()
	await frames(40)
	await shot("05_la_night_rain_gameplay_camera")
	# 6. golden hour, aerial overview (streaming / LOD read)
	if wx != null:
		wx.set_rain(0.0)
		wx.intensity = 0.0
		wx.apply_wetness()
	tod.set_hour(18.6)
	tod._place_lamps()
	await stream_at(Vector3(-150.0, 0.5, 120.0))
	cam.global_position = Vector3(-150, 140, 120)
	cam.look_at(Vector3(-30, 0, -40), Vector3.UP)
	cam.fov = 60.0
	cam.make_current()
	await frames(20)
	await shot("06_la_aerial_golden_hour")
	var f := FileAccess.open(out.path_join("metrics.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(metrics, "  "))
	f.close()
	print("[GPU_ACC] done ", metrics.size(), " shots -> ", out)
	await AudioDirector.quit_game(self, 0 if metrics.size() == 6 else 1)

static func track_car(cam: Camera3D, car: Variant) -> bool:
	if not is_instance_valid(car) or not car.is_inside_tree() or not car.global_transform.is_finite():
		return false
	var vehicle := car as Vehicle
	if vehicle == null or vehicle.wheels.is_empty():
		return false
	for wheel: VehicleWheel3D in vehicle.wheels.values():
		if not wheel.global_transform.is_finite() or not is_finite(wheel.get_rpm()):
			return false
	if OS.is_debug_build() and OS.get_environment("UW_CAPTURE_SABOTAGE") == "stationary":
		return true
	var center := vehicle.global_position
	cam.global_position = center + vehicle.global_basis.x * 4.5 + vehicle.global_basis.z * 3.5 + Vector3.UP * 1.6
	cam.look_at(center + Vector3.UP * 0.7, Vector3.UP)
	return true

func _player_camera_current() -> void:
	for n in w.player.find_children("*", "Camera3D", true, false):
		(n as Camera3D).make_current()
		return

## The muzzle's local +Z is the barrel axis. The old grip-to-muzzle diagonal
## includes the pistol's 41 mm rise and is kept separately for comparisons.
func _aim_metrics(key: String) -> void:
	var wc: PlayerWeaponController = null
	for n in w.player.find_children("*", "PlayerWeaponController", true, false):
		wc = n as PlayerWeaponController
	if wc == null or wc.weapon == null or wc.weapon.muzzle == null:
		return
	var grip := wc.weapon.grip if wc.weapon.grip != null else wc.weapon
	var barrel := wc.weapon.muzzle.global_basis.z.normalized()
	var diagonal := (wc.weapon.muzzle.global_position - grip.global_position).normalized()
	var ray: Array = w.player.camera_rig.get_aim_ray()
	var aim := (ray[1] as Vector3).normalized()          # [origin, direction]
	metrics[key]["barrel_vs_aim_deg"] = snappedf(rad_to_deg(barrel.angle_to(aim)), 0.1)
	metrics[key]["grip_to_muzzle_vs_aim_deg"] = snappedf(rad_to_deg(diagonal.angle_to(aim)), 0.1)
	metrics[key]["barrel_dir"] = [snappedf(barrel.x, 0.01), snappedf(barrel.y, 0.01), snappedf(barrel.z, 0.01)]
	metrics[key]["aim_dir"] = [snappedf(aim.x, 0.01), snappedf(aim.y, 0.01), snappedf(aim.z, 0.01)]
	metrics[key]["grip_above_feet_m"] = snappedf(grip.global_position.y - w.player.global_position.y, 0.01)
	print("[GPU_ACC] aim ", JSON.stringify(metrics[key]))

## World-space bounds of every mesh under `n` (the weapon model, without the hand).
func _mesh_aabb(n: Node) -> AABB:
	var box := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		box = AABB((n as Node3D).global_position - Vector3.ONE * 0.1, Vector3.ONE * 0.2)
	return box

## Distance from the weapon's SOCKET_Grip (or origin) to the hand socket it hangs on.
func _grip_offset(wc: PlayerWeaponController) -> float:
	var grip := wc.weapon.grip if wc.weapon.grip != null else wc.weapon
	var hand := wc.weapon.get_parent() as Node3D
	return grip.global_position.distance_to(hand.global_position) if hand != null else -1.0
