# UNDERWORLD - headless kerb test for VH_Sedan_01 (T-ART-04, Blocker B-009).
#
# B-009: the sedan rolled over on a 16 cm kerb at ~14 m/s (M01 drive video 0:22, the
# autopilot cutting the north-west corner). This test reproduces that manoeuvre on the
# real VH_Sedan_01: the car accelerates to 14 m/s on a straight and then cuts the corner
# (steering + 16 cm kerb line across the road, 30 deg to the direction of travel).
# The car must stay on its wheels:
#   * it really reaches the target speed and really touches the 16 cm kerb,
#   * the body never tilts past TILT_LIMIT (no rollover),
#   * it ends upright, still on four wheels and still able to brake.
#
# Run directly:
#   godot --headless --fixed-fps 60 --path GodotProject --script res://Tests/test_vehicle_kerb.gd
#
# Negative control: UW_VEHICLE_SABOTAGE=3 (debug build only, TD-020) puts the car back
# on the old B-009 tuning in Scripts/vehicle/vehicle.gd (centre of mass 0.45 m, no
# anti-roll) -> the car tips over and this test must FAIL (exit 1).
extends SceneTree

const SEDAN := "res://Scenes/Vehicles/VH_Sedan_01.tscn"
const HZ := 60.0

## B-009: the exact height of the M01 sidewalk kerb.
const KERB_HEIGHT := 0.16
## Kerb line length / width (m).
const KERB_LENGTH := 80.0
const KERB_WIDTH := 0.6
## Kerb line angle against the direction of travel: the car hits it obliquely,
## first with one side - that is what tipped the car over in the drive video.
const KERB_ANGLE_DEG := 30.0
## Speed at the kerb (m/s) - the speed from the drive video.
const TARGET_SPEED := 14.0
## Distance from the car to the kerb when the target speed is reached (m).
const APPROACH_DIST := 12.0
## Steering of the corner cut (0..1 of the speed-dependent max steer).
## 0.5 = about 11 deg of wheel angle at 14 m/s - a hard city corner.
const CORNER_STEER := 0.5
## The body may never tilt more than this against the world up axis (deg).
## 45 deg = clearly no rollover; a rolled car lies at 90 deg or on its roof.
const TILT_LIMIT_DEG := 45.0
## The car must still be standing at the end of the run.
const FINAL_UPSIDE_MIN := 0.7
## Watchdog for the whole scenario (s).
const TIMEOUT_S := 20.0

var failures: Array[String] = []
var _frames := 0
var _done := false

var world: Node3D
var car: Vehicle
var kerb: StaticBody3D

var max_tilt_deg := 0.0
var max_roll_deg := 0.0
var max_contact_y := -INF
var min_car_y := INF
var speed_at_kerb := 0.0
var kerb_z := 0.0
var kerb_hit := false


func check(cond: bool, msg: String) -> void:
	if cond:
		print("[GPTEST][PASS] ", msg)
	else:
		print("[GPTEST][FAIL] ", msg)
		failures.append(msg)


func _initialize() -> void:
	_run_all()


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames > int(TIMEOUT_S * HZ) and not _done:
		print("[GPTEST][FAIL] watchdog: the kerb run did not finish in %d frames" % int(TIMEOUT_S * HZ))
		quit(1)
	return false


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func seconds(s: float) -> void:
	await frames(int(round(s * HZ)))


# --- world ---------------------------------------------------------------------

func _static_box(parent: Node3D, name: String, size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = pos
	body.add_child(cs)
	parent.add_child(body)
	return body


func _build_world() -> void:
	world = Node3D.new()
	world.name = "KerbWorld"
	root.add_child(world)
	# Road: 400 x 400 m, top surface at y = 0 (the asset origin stands on the floor).
	_static_box(world, "Floor", Vector3(400, 1, 400), Vector3(0, -0.5, 0))
	# Kerb: 16 cm step, rotated against the direction of travel.
	kerb = _static_box(world, "Kerb", Vector3(KERB_LENGTH, KERB_HEIGHT, KERB_WIDTH),
		Vector3(0, KERB_HEIGHT * 0.5, 0))


# --- measurement ----------------------------------------------------------------

## Tilt of the body against the world up axis (pitch + roll combined), 0 = level.
func _tilt_deg() -> float:
	var up := car.global_basis.y.normalized()
	return rad_to_deg(acos(clampf(up.dot(Vector3.UP), -1.0, 1.0)))


## Roll around the driving axis: positive = the left side (+X) is up.
func _roll_deg() -> float:
	var fwd := car.global_basis.z
	var flat := Vector3(fwd.x, 0.0, fwd.z)
	if flat.length() < 0.01:
		return 0.0
	var left_ref := Vector3.UP.cross(flat.normalized()).normalized()
	var left_axis := car.global_basis.x
	return rad_to_deg(atan2(left_axis.dot(Vector3.UP), left_axis.dot(left_ref)))


func _sample() -> void:
	max_tilt_deg = maxf(max_tilt_deg, _tilt_deg())
	max_roll_deg = maxf(max_roll_deg, absf(_roll_deg()))
	min_car_y = minf(min_car_y, car.global_position.y)
	for wn in car.wheels:
		var w := car.wheels[wn] as VehicleWheel3D
		if w.is_in_contact():
			max_contact_y = maxf(max_contact_y, w.get_contact_point().y)


# --- scenario -------------------------------------------------------------------

func _run_all() -> void:
	await frames(1)
	_build_world()
	car = (load(SEDAN) as PackedScene).instantiate() as Vehicle
	car.name = "VH_Sedan_01"
	world.add_child(car)
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -80))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	await frames(2)
	check(car.assembly_errors.is_empty(), "VH_Sedan_01 assembles without errors %s" % car.assembly_errors)

	# Phase 1: accelerate to the target speed.
	car.set_controls(1.0, 0.0, 0.0)
	var n := 0
	while car.forward_speed < TARGET_SPEED and n < int(12.0 * HZ):
		await frames(1)
		n += 1
		_sample()
	check(car.forward_speed >= TARGET_SPEED,
		"car reaches %.1f m/s on the runway (%.1f m/s)" % [TARGET_SPEED, car.forward_speed])

	# The kerb appears in front of the car now that the speed is up.
	kerb_z = car.global_position.z + APPROACH_DIST
	kerb.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(KERB_ANGLE_DEG)), Vector3(0, 0, kerb_z))
	print("[GPTEST] kerb at z %.1f m (%.1f m ahead), angle %.0f deg, height %.2f m" % [kerb_z, APPROACH_DIST, KERB_ANGLE_DEG, KERB_HEIGHT])

	# Phase 2: hold ~14 m/s, cut the corner over the kerb.
	var crossed := false
	while n < int(TIMEOUT_S * HZ):
		await frames(1)
		n += 1
		_sample()
		var v := car.forward_speed
		if v < TARGET_SPEED - 0.3:
			car.set_controls(1.0, 0.0, CORNER_STEER)
		elif v > TARGET_SPEED + 0.6:
			car.set_controls(0.0, 0.4, CORNER_STEER)
		else:
			car.set_controls(0.35, 0.0, CORNER_STEER)
		if not crossed and car.global_position.z > kerb_z:
			crossed = true
			speed_at_kerb = v
			kerb_hit = max_contact_y > KERB_HEIGHT - 0.06
			break
	# Phase 3: the car must survive the impact (2 s after the kerb).
	if crossed:
		await seconds(2.0)
		_sample()
	var v_before_brake := car.forward_speed
	car.set_controls(0.0, 1.0, 0.0)
	await seconds(1.5)
	_sample()

	check(crossed, "the car reached the kerb")
	check(speed_at_kerb > TARGET_SPEED - 1.5 and speed_at_kerb < TARGET_SPEED + 2.5,
		"speed at the kerb %.1f m/s (~%.0f m/s, the speed from the drive video)" % [speed_at_kerb, TARGET_SPEED])
	check(kerb_hit, "the wheels really touched the 16 cm kerb (highest contact %.3f m)" % max_contact_y)
	print("[GPTEST] max tilt %.1f deg, max roll %.1f deg, max contact y %.3f m, min body y %.3f m" % [max_tilt_deg, max_roll_deg, max_contact_y, min_car_y])
	check(max_tilt_deg < TILT_LIMIT_DEG,
		"[ACCEPTANCE] no rollover over the 16 cm kerb at %.0f m/s (max tilt %.1f deg < %.0f)" % [speed_at_kerb, max_tilt_deg, TILT_LIMIT_DEG])
	var up_now := car.global_basis.y.normalized().dot(Vector3.UP)
	check(up_now > FINAL_UPSIDE_MIN, "the car is still upright after the kerb (up-axis %.2f > %.2f)" % [up_now, FINAL_UPSIDE_MIN])
	var on_wheels := 0
	for wn in car.wheels:
		if (car.wheels[wn] as VehicleWheel3D).is_in_contact():
			on_wheels += 1
	check(on_wheels == 4, "all 4 wheels are back on the road after the kerb (%d in contact)" % on_wheels)
	check(car.forward_speed < v_before_brake - 0.5,
		"the car still brakes after the kerb (%.1f m/s -> %.1f m/s)" % [v_before_brake, car.forward_speed])
	check(min_car_y > -0.05, "the car never fell through the floor (min body y %.3f m)" % min_car_y)

	_done = true
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		for f in failures:
			print("[GPTEST]   - ", f)
		quit(1)
