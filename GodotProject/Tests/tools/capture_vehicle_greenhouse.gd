extends SceneTree
## T-VEH-06 evidence: the five profile-built cars (police, NY taxi, muscle, pickup, van) parked on an
## LA street by day, seen from where a player stands. GPU acceptance bug #14 was the taxi's roll-cage
## pillars and the open shelf over its doors (shot 04 of the acceptance run).
##   UW_CAPTURE_DIR=/tmp/x Tools/godot_phase8_capture.sh --renderer fwdplus --res 1920x1080 --script res://Tests/tools/capture_vehicle_greenhouse.gd

const CARS := ["VH_Police_01", "VH_Taxi_NY_01", "VH_Muscle_01", "VH_Pickup_01", "VH_Van_01", "VH_Sedan_01"]
const ROAD_X := -86.0          # southbound lane of the road at x = -84 (block column 3/4)
const Z0 := 14.0               # first car; the next one 7 m further north each
const GAP := 7.0
var out := "user://captures/vehicle_greenhouse"
var w: WorldRoot
var cam: Camera3D
var cars := {}

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(name: String) -> void:
	await frames(3)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("[VEH_CAP] ", name)

func look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	await frames(8)

func _run() -> void:
	await process_frame
	var d := OS.get_environment("UW_CAPTURE_DIR")
	if d != "":
		out = d
	DirAccess.make_dir_recursive_absolute(out)
	w = (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(10)
	var traffic := w.get_node_or_null("Traffic") as TrafficSystem
	if traffic != null:
		traffic.suspended = true          # an empty street: only the cars under review
	var tod := w.get_node_or_null("TimeOfDay") as TimeOfDay
	if tod != null:
		tod.set_hour(15.0)
		tod._place_lamps()
	var st := w.get_node("WorldStreamer") as WorldStreamer
	w.player.global_position = Vector3(-77.0, 0.2, Z0 + 2.0 * GAP)
	for i in 120:
		await process_frame
		if st.pending.is_empty():
			break
	await frames(30)
	w.player.visible = false
	for i in CARS.size():
		var id: String = CARS[i]
		var ps := load("res://Assets/Vehicles/%s/%s.glb" % [id, id]) as PackedScene
		var car := ps.instantiate() as Node3D
		w.add_child(car)
		car.global_position = Vector3(ROAD_X, 0.0, Z0 + GAP * i)     # front = +Z (north)
		cars[id] = car
	cam = Camera3D.new()
	cam.fov = 55.0
	cam.far = 1500.0
	root.add_child(cam)
	cam.make_current()
	await frames(20)
	var taxi := (cars["VH_Taxi_NY_01"] as Node3D).global_position
	# 01 the row from the kerb, eye height
	await look(Vector3(-79.5, 1.7, Z0 - 6.0), Vector3(ROAD_X, 0.9, Z0 + 2.0 * GAP))
	await shot("01_row_kerb_eye")
	# 02 taxi 3/4 front at the third-person camera distance (the acceptance shot 04 framing)
	await look(taxi + Vector3(4.2, 1.9, 4.6), taxi + Vector3(0, 0.95, 0.2))
	await shot("02_taxi_front34")
	# 03 taxi side at eye height: belt line, B pillar, sail panel
	await look(taxi + Vector3(5.6, 1.55, 0.0), taxi + Vector3(0, 1.0, 0.0))
	await shot("03_taxi_side_eye")
	# 04 police 3/4 rear
	var pol := (cars["VH_Police_01"] as Node3D).global_position
	await look(pol + Vector3(4.0, 1.9, -4.8), pol + Vector3(0, 0.9, 0))
	await shot("04_police_rear34")
	# 05 muscle coupe side (no B pillar)
	var mus := (cars["VH_Muscle_01"] as Node3D).global_position
	await look(mus + Vector3(5.4, 1.5, 0.6), mus + Vector3(0, 0.85, 0))
	await shot("05_muscle_side")
	# 06 pickup + van 3/4 front
	var pk := (cars["VH_Pickup_01"] as Node3D).global_position
	await look(pk + Vector3(5.5, 2.2, 13.0), pk + Vector3(0, 1.1, 3.5))
	await shot("06_pickup_van_front34")
	# 07 sedan (the most common car on the street) 3/4 front, third-person distance
	var sed := (cars["VH_Sedan_01"] as Node3D).global_position
	await look(sed + Vector3(4.2, 1.9, 4.6), sed + Vector3(0, 0.95, 0.2))
	await shot("07_sedan_front34")
	print("[VEH_CAP] done -> ", out)
	quit(0)
