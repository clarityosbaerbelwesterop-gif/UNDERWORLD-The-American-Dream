## T-VEH-08 - can a person place the car with keys, with the browser pad and with a real pad?
##
## A modelled human drives the real Vehicle (entered with the real key) on flat ground:
##   digital: may only press or release A / D / W / S (or the same as full stick deflection, as the
##            browser stream sends it). Sees the car 0.15 s late (reaction + stream), decides every
##            0.18 s, looks about a second ahead: "if I let go now, does the nose point at my line?"
##            A small miss is a tap of 0.10-0.18 s, then he looks what it did; a large one is a held key.
##   analog:  the same eyes with a proportional stick and proportional triggers.
## No set_controls() on his car, no touching of the body while a course runs.
##
## Negative control: UW_DRIVE_SABOTAGE=raw (debug build) restores the raw input path -> must FAIL.
## UW_DRIVE_LOG=<file> writes every driven path as JSON (plots). UW_DRIVE_TUNE=1 adds the response table.
extends SceneTree

const Pad := preload("res://Tests/tools/demo_pad.gd")
const SEDAN := "res://Scenes/Vehicles/VH_Sedan_01.tscn"
const HZ := 60.0
const SEES := 9              # physics frames between the car moving and the driver knowing it
const DECIDES := 11          # frames between two decisions (0.18 s)
const TAP := 6               # frames of the shortest deliberate key tap
const KEYS := {"move_left": KEY_A, "move_right": KEY_D, "vehicle_accelerate": KEY_W, "vehicle_brake": KEY_S}

var failures := 0
var player: PlayerController
var stream: Node             # Tools/build/live/pad.gd, the receiving end of the browser stream
var car: Vehicle
var how := "keys"            # keys | browser | analog
var seen: Array[Dictionary] = []
var pressed := {}
var tap_left := 0
var waits := 0
var clock := 0
var stick := 0.0
var log_rows := {}
var contacts := 0
var props: Array[Node3D] = []

# one course
var path := PackedVector2Array()
var errs := PackedFloat32Array()
var trace: Array = []
var turns := 0               # steering reversals: the wheel really changes sides
var _side := 0

func check(ok: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if ok else "[GPTEST][FAIL] ", msg)
	failures += 0 if ok else 1

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

# --- hands ---------------------------------------------------------------------------------

func hold(action: String, down: bool) -> void:
	if bool(pressed.get(action, false)) == down:
		return
	pressed[action] = down
	if how == "browser":
		# the packet pad.js sends (2 bytes of buttons, 6 signed axes: LX LY RX RY LT RT), read by the
		# stream's own pad.gd
		var packet := PackedByteArray()
		packet.resize(8)
		packet.encode_s8(2, 127 * (int(pressed.get("move_right", false)) - int(pressed.get("move_left", false))))
		packet.encode_s8(6, 127 * int(pressed.get("vehicle_brake", false)))
		packet.encode_s8(7, 127 * int(pressed.get("vehicle_accelerate", false)))
		stream.apply_pad(packet)
		return
	var e := InputEventKey.new()
	e.physical_keycode = KEYS[action]
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func let_go() -> void:
	for a: String in KEYS:
		hold(a, false)
	for a in [JOY_AXIS_LEFT_X, JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		Pad.axis(a, 0.0)
	stick = 0.0
	tap_left = 0
	waits = 0

## -1 right, 0, +1 left
func keys_steer(side: int) -> void:
	hold("move_left", side > 0)
	hold("move_right", side < 0)

func pedals(gas: float, brake: float) -> void:
	if how == "analog":
		Pad.axis(JOY_AXIS_TRIGGER_RIGHT, lerpf(0.2, 1.0, gas) if gas > 0.0 else 0.0)
		Pad.axis(JOY_AXIS_TRIGGER_LEFT, lerpf(0.2, 1.0, brake) if brake > 0.0 else 0.0)
	else:
		hold("vehicle_accelerate", gas > 0.35)
		hold("vehicle_brake", brake > 0.35)

func analog_steer(v: float) -> void:
	stick = clampf(v, -1, 1)
	Pad.axis(JOY_AXIS_LEFT_X, 0.0 if absf(stick) < 0.005 else -signf(stick) * lerpf(0.2, 1.0, absf(stick)))

# --- eyes ----------------------------------------------------------------------------------

static func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func look() -> Dictionary:
	seen.append({"p": flat(car.global_position), "f": flat(car.global_basis.z).normalized(), "v": car.forward_speed, "w": car.angular_velocity.y})
	if seen.size() > SEES + 1:
		seen.pop_front()
	return seen[0]

## Signed distance of p from the path, + = the path lies to the left of somebody travelling along it.
func off_path(p: Vector2) -> float:
	var best := INF
	var out := 0.0
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := p.distance_squared_to(q)
		if d < best:
			best = d
			var dir := (b - a).normalized()
			# left of the direction of travel (x, z) with y up: (z, -x)
			out = (p - q).dot(Vector2(dir.y, -dir.x))
	return -out if best < INF else 0.0

func path_end(p: Vector2) -> float:
	var dir := (path[-1] - path[-2]).normalized()
	return (path[-1] - p).dot(dir)

## Steers one decision tick along the path. `back`: the car travels backwards, he looks over the boot.
func follow(s: Dictionary, back: bool) -> void:
	if how != "analog" and tap_left > 0:
		tap_left -= 1
		if tap_left == 0:
			keys_steer(0)
			waits = DECIDES      # he looks what the tap did before he presses again
	elif waits > 0:
		waits -= 1
	var tick := 3 if how == "analog" else DECIDES
	if clock % tick != 0:
		return
	var ahead := clampf(absf(s.v), 3.2, 22.0)
	var dir: Vector2 = s.f * (-1.0 if back else 1.0)
	var ref: Vector2 = s.p + dir * (1.4 if back else 0.0)
	if how == "analog":
		# pure pursuit with a thumb: bend needed to reach the path ahead, as a share of the full lock
		var goal := _ahead_point(ref, ahead)
		var side := (goal - ref).dot(Vector2(dir.y, -dir.x)) * (-1.0 if back else 1.0)
		var bend := 2.0 * side / maxf((goal - ref).length_squared(), 1.0)
		var base := absf((car.wheel_design_pos[&"Wheel_FL"] as Vector3).z - (car.wheel_design_pos[&"Wheel_RL"] as Vector3).z)
		analog_steer(rad_to_deg(atan(bend * base)) / full_lock(s.v))
		return
	# "If I let go now, does the nose (or the boot) end up pointing at my line?" He is used to the car
	# turning on for a moment and to seeing it late: 0.3 s together.
	var nose := dir.rotated(-float(s.w) * 0.3)
	var to := _ahead_point(ref, ahead) - ref
	var miss := -nose.angle_to(to) * (-1.0 if back else 1.0)       # + = left key
	var dead := deg_to_rad(0.4) + 0.12 / ahead
	var big := dead * 4.0
	if absf(miss) > big:
		keys_steer(int(signf(miss)))
		tap_left = 0
		waits = 0
	elif tap_left > 0:
		return
	elif absf(miss) < dead or waits > 0:
		keys_steer(0)
	else:
		keys_steer(int(signf(miss)))
		tap_left = roundi(lerpf(TAP, DECIDES, inverse_lerp(dead, big, absf(miss))))

## What full stick gives at this speed: the driver knows his car.
func full_lock(speed: float) -> float:
	return car.player_lock_deg(speed, how == "analog")

func _ahead_point(p: Vector2, dist: float) -> Vector2:
	var best := INF
	var at := 0
	for i in path.size():
		var d := p.distance_squared_to(path[i])
		if d < best:
			best = d
			at = i
	var left := dist
	while at < path.size() - 1 and left > 0.0:
		left -= path[at].distance_to(path[at + 1])
		at += 1
	return path[at] + ((path[-1] - path[-2]).normalized() * left if left > 0.0 else Vector2.ZERO)

## Holds a speed with the pedals; back = the brake key is the gas.
func cruise(s: Dictionary, want: float, back := false) -> void:
	if clock % (3 if how == "analog" else DECIDES) != 0:
		return
	var v: float = -s.v if back else s.v
	var gas := 0.0
	var brk := 0.0
	if how == "analog":
		gas = clampf((want - v) * 0.5, 0, 1)
		brk = clampf((v - want - 0.4) * 0.35, 0, 1)
	else:
		gas = 1.0 if v < want - 0.35 else 0.0
		brk = 1.0 if v > want + 1.2 else 0.0
	if back:
		pedals(brk, gas)
	else:
		pedals(gas, brk)

func full_stop() -> void:
	for i in 400:
		if absf(car.forward_speed) < 0.12:
			break
		pedals(0.0 if car.forward_speed > 0 else 1.0, 1.0 if car.forward_speed > 0 else 0.0)
		_note()
		await physics_frame
	let_go()
	for i in 12:
		_note()
		await physics_frame

# --- course bookkeeping ----------------------------------------------------------------------

func _place(pos: Vector2, dir: Vector2, speed: float) -> void:
	let_go()
	for p in props:
		p.queue_free()
	props.clear()
	car.health = car.data.max_health
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y)), Vector3(pos.x, 0.02, pos.y))
	car.linear_velocity = Vector3(dir.x, 0, dir.y) * speed
	car.angular_velocity = Vector3.ZERO
	car.steer_angle_deg = 0.0
	await frames(3)
	car.linear_velocity = Vector3(dir.x, 0, dir.y) * speed
	if speed == 0.0:
		await frames(40)
	seen.clear()
	errs.clear()
	trace = []
	turns = 0
	_side = 0
	contacts = 0
	clock = 0

func _note(err := NAN) -> void:
	clock += 1
	if not is_nan(err):
		errs.append(err)
	var a := car.steer_angle_deg / maxf(car.data.get_max_steer_deg(car.forward_speed), 1.0)
	var side := 1 if a > 0.06 else (-1 if a < -0.06 else 0)
	if side != 0 and side != _side:
		if _side != 0:
			turns += 1
		_side = side
	if clock % 3 == 0:
		trace.append([snappedf(car.global_position.x, 0.01), snappedf(car.global_position.z, 0.01),
			snappedf(atan2(car.global_basis.z.x, car.global_basis.z.z), 0.001), snappedf(car.forward_speed, 0.01), snappedf(car.steer_angle_deg, 0.1)])

## Follows `path` at `speed` (a number or a Callable(distance left) -> number).
func drive(speed, back := false, limit_s := 40.0, settle := 0.0) -> Dictionary:
	var start := car.global_position
	var time := 0.0
	while time < limit_s:
		var s := look()
		if path_end(flat(car.global_position)) < 0.3:
			break
		follow(s, back)
		cruise(s, speed.call(path_end(s.p)) if speed is Callable else float(speed), back)
		var ref := flat(car.global_position) - flat(car.global_basis.z).normalized() * (1.4 if back else 0.0)
		_note(off_path(ref) if car.global_position.distance_to(start) >= settle else NAN)
		await physics_frame
		time += 1.0 / HZ
	return result(time, time < limit_s)

func result(time: float, arrived: bool) -> Dictionary:
	var top := 0.0
	var sum := 0.0
	for e in errs:
		top = maxf(top, absf(e))
		sum += e * e
	var r := {"max": top, "rms": sqrt(sum / maxf(errs.size(), 1)), "turns": turns, "time": time, "hits": contacts, "ok": arrived,
		"end": absf(errs[-1]) if errs.size() > 0 else 0.0}
	return r

func straight(from: Vector2, dir: Vector2, length: float) -> void:
	path = PackedVector2Array()
	for i in int(length) + 1:
		path.append(from + dir * i)

func arc(centre: Vector2, radius: float, from_deg: float, to_deg: float) -> void:
	var n := int(absf(to_deg - from_deg) / 6.0) + 1
	for i in range(1, n + 1):
		var a := deg_to_rad(lerpf(from_deg, to_deg, float(i) / n))
		path.append(centre + Vector2(cos(a), sin(a)) * radius)

func block(at: Vector2, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1 << 3
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	body.position = Vector3(at.x, size.y * 0.5 + 0.25, at.y)
	root.add_child(body)
	props.append(body)

func outline() -> PackedVector2Array:
	var hx := 0.0
	var lo := INF
	var hi := -INF
	for p in (car.collision_shape.shape as ConvexPolygonShape3D).points:
		hx = maxf(hx, absf(p.x))
		lo = minf(lo, p.z)
		hi = maxf(hi, p.z)
	var out := PackedVector2Array()
	for c in [Vector3(hx, 0, hi), Vector3(-hx, 0, hi), Vector3(-hx, 0, lo), Vector3(hx, 0, lo)]:
		out.append(flat(car.global_transform * (c as Vector3)))
	return out

# --- the courses -----------------------------------------------------------------------------

## He joins the lane beside its middle and askew, three times differently: a key driver's result
## depends on the moment he presses, so the worst of three counts.
func lane(speed: float) -> Dictionary:
	var worst := {}
	for start: Vector2 in [Vector2(0.6, 2.0), Vector2(-0.4, -3.0), Vector2(0.9, -1.0)]:
		var a := deg_to_rad(start.y)
		await _place(Vector2(start.x, 0), Vector2(sin(a), cos(a)), speed)
		straight(Vector2(0, -5), Vector2(0, 1), 160)
		var r := await drive(speed, false, 45.0, maxf(20.0, speed * 2.5))
		if worst.is_empty() or r.rms > worst.rms:
			worst = r
	return worst

func lane_change() -> Dictionary:
	await _place(Vector2.ZERO, Vector2(0, 1), 12)
	path = PackedVector2Array()
	for i in 101:
		path.append(Vector2(3.5 * smoothstep(20.0, 45.0, i), i))
	return await drive(12.0)

func bend() -> Dictionary:
	await _place(Vector2.ZERO, Vector2(0, 1), 12)
	straight(Vector2.ZERO, Vector2(0, 1), 15)
	arc(Vector2(50, 15), 50, 180, 90)
	return await drive(12.0)

func corner() -> Dictionary:
	await _place(Vector2.ZERO, Vector2(0, 1), 11)
	straight(Vector2.ZERO, Vector2(0, 1), 32)
	arc(Vector2(9, 32), 9, 180, 90)
	for i in range(1, 31):
		path.append(Vector2(9 + i, 41))
	return await drive(func(left: float) -> float: return 11.0 if left > 64.0 else (6.5 if left > 27.0 else 11.0))

func slalom() -> Dictionary:
	await _place(Vector2.ZERO, Vector2(0, 1), 9)
	path = PackedVector2Array()
	for i in 121:
		path.append(Vector2(1.7 * sin(clampf(i - 10.0, 0, 100) / 40.0 * TAU), i))
	return await drive(9.0)

func reverse_straight() -> Dictionary:
	await _place(Vector2(0.25, 0), Vector2(sin(deg_to_rad(2)), cos(deg_to_rad(2))), 0)
	straight(Vector2(0, 2), Vector2(0, -1), 18)
	return await drive(2.4, true, 40.0, 2.0)

func reverse_corner() -> Dictionary:
	await _place(Vector2.ZERO, Vector2(0, 1), 0)
	straight(Vector2.ZERO, Vector2(0, -1), 6)
	arc(Vector2(7, -6), 7, 180, 270)
	for i in range(1, 9):
		path.append(Vector2(7 + i, -13))
	return await drive(2.0, true)

## Between two parked cars, 1.5 m of air in front and behind, out into the lane 2.8 m to the left.
## max = how far he swings past the middle of that lane, end = beside it at the end.
func parking_gap() -> Dictionary:
	await _place(Vector2.ZERO, Vector2(0, 1), 0)
	var o := outline()
	block(Vector2(0, o[0].y + 1.5 + 2.4), Vector3(1.9, 1.2, 4.8))
	block(Vector2(0, o[2].y - 1.5 - 2.4), Vector3(1.9, 1.2, 4.8))
	await frames(5)
	contacts = 0
	var time := 0
	# back towards the car behind, stop short of it
	while time < 600:
		var s := look()
		_note()
		if clock % DECIDES == 0 or how == "analog":
			pedals(0, 1.0 if how != "analog" else 0.35)
		if 1.5 + s.p.y < 0.85:
			break
		await physics_frame
		time += 1
	await full_stop()
	# wheel hard left and creep out until the nose is 35 degrees round
	while time < 1200:
		var s := look()
		_note()
		if how == "analog":
			analog_steer(1.0)
		elif clock % DECIDES == 0:
			keys_steer(1)
		cruise(s, 2.0)
		if (s.f as Vector2).x > sin(deg_to_rad(35)):
			break
		await physics_frame
		time += 1
	# into the lane
	path = PackedVector2Array()
	straight(Vector2(2.8, 0), Vector2(0, 1), 24)
	var over := 0.0
	var left := 60 * 25
	while path_end(flat(car.global_position)) > 0.3 and left > 0:
		var s := look()
		follow(s, false)
		cruise(s, 3.0)
		_note(off_path(flat(car.global_position)))
		over = maxf(over, car.global_position.x - 2.8)
		await physics_frame
		left -= 1
		time += 1
	var r := result(time / HZ, left > 0)
	r["max"] = over
	return r

## Turning round in a street of 9 m: nose left, tail, nose. Counts legs, time and how far any corner
## of the body leaves the asphalt (kerbs at +-4.5 m).
func three_point() -> Dictionary:
	await _place(Vector2(-2.2, 0), Vector2(0, 1), 0)
	var time := 0
	var legs := 0
	var out := 0.0
	var fwd := true
	var goal := Vector2(0, -1)
	while time < 60 * 45:
		legs += 1
		var stop_leg := false
		var leg := 0
		while not stop_leg and time < 60 * 45:
			var s := look()
			_note()
			var face: Vector2 = s.f
			var left := face.angle_to(goal)
			if how == "analog":
				analog_steer(1.0 if fwd else -1.0)
			elif clock % DECIDES == 0:
				keys_steer(1 if fwd else -1)
			var want := 2.2
			if clock % DECIDES == 0 or how == "analog":
				var v: float = absf(s.v)
				var push := (1.0 if v < want else 0.0) if how != "analog" else clampf((want - v) * 0.6, 0, 1)
				pedals(push if fwd else 0.0, 0.0 if fwd else push)
			var o := outline()
			var room := INF          # what is left to the kerb he is moving towards
			for k in ([0, 1] if fwd else [2, 3]):
				room = minf(room, 4.5 - (o[k].x if fwd else -o[k].x))
			for q in o:
				out = maxf(out, absf(q.x) - 4.5)
			leg += 1
			if absf(left) < deg_to_rad(14) and fwd:
				stop_leg = true
			elif room < 0.55 + absf(s.v) * 0.25 and leg > 20:
				stop_leg = true
			await physics_frame
			time += 1
		await full_stop()
		if flat(car.global_basis.z).normalized().dot(goal) > 0.9 or legs > 9:
			break
		fwd = not fwd
	var r := result(time / HZ, flat(car.global_basis.z).normalized().dot(goal) > 0.9)
	r["max"] = out
	r["turns"] = legs
	return r

## Digital key held at the kerb: how hard does the car jump, how hard does it stop, and what does
## the brake key do when it is simply kept down?
func pedals_at_walking_pace() -> Dictionary:
	await _place(Vector2.ZERO, Vector2(0, 1), 0)
	hold("vehicle_accelerate", true)
	await frames(12)
	hold("vehicle_accelerate", false)
	var tap := 0.0
	for i in 20:
		tap = maxf(tap, car.forward_speed)
		await physics_frame
	await _place(Vector2.ZERO, Vector2(0, 1), 3)
	var worst := 0.0
	var v := car.forward_speed
	var stopped := -1
	var back := -1
	hold("vehicle_brake", true)
	for i in 240:
		await physics_frame
		worst = maxf(worst, (v - car.forward_speed) * HZ if i > 2 and car.forward_speed > 0.2 else 0.0)
		v = car.forward_speed
		if stopped < 0 and v < 0.1:
			stopped = i
		if back < 0 and v < -0.3:
			back = i
	hold("vehicle_brake", false)
	var fastest := -car.forward_speed
	await frames(5)
	# the gas key while he rolls backwards is a brake first
	var z := car.global_position.z
	var vb := car.forward_speed
	hold("vehicle_accelerate", true)
	var halt := 0
	while car.forward_speed < -0.05 and halt < 300:
		await physics_frame
		halt += 1
	hold("vehicle_accelerate", false)
	var dist := absf(car.global_position.z - z)
	return {"tap": tap, "decel": worst, "stop_t": stopped / HZ, "pause": (back - stopped) / HZ, "after4": fastest, "halt_dist": dist, "halt_from": vb}

## Kicked sideways at 14 m/s (a slide): time until the car tracks straight again, driver on the path.
func slide() -> Dictionary:
	await _place(Vector2.ZERO, Vector2(0, 1), 14)
	straight(Vector2.ZERO, Vector2(0, 1), 140)
	for i in 30:
		var s := look()
		cruise(s, 14.0)
		_note()
		await physics_frame
	car.angular_velocity.y = 1.6
	car.linear_velocity += Vector3(2.5, 0, 0)
	turns = 0
	return await drive(14.0, false, 20.0)

# --- run ---------------------------------------------------------------------------------------

func board(id: String) -> void:
	if car != null:
		await full_stop()
		car.request_exit()
		await frames(ceili(car.exit_duration() * 60) + 10)
		player.global_position = Vector3(-30, 0.1, -30)
		car.queue_free()
		await frames(3)
	var streamer := WorldStreamer.new()
	car = streamer.make_car(id, Transform3D.IDENTITY)
	streamer.free()
	root.add_child(car)
	car.body_entered.connect(func(b: Node) -> void:
		if props.has(b):
			contacts += 1
			print("[DRIVE] touched a parked car at %s, %.2f m/s" % [car.global_position, car.forward_speed]))
	await frames(30)
	player.global_position = car.get_socket(&"SOCKET_Exit_Left").global_position + car.global_basis.x * 0.4
	await frames(4)
	Input.action_press("enter_vehicle")
	await frames(1)
	Input.action_release("enter_vehicle")
	for i in 600:
		if car.state == Vehicle.State.DRIVING:
			break
		await physics_frame
	check(car.state == Vehicle.State.DRIVING and player.vehicle == car and not car.control_override, "%s: the player sits at the wheel" % id)

func row(name: String, r: Dictionary) -> Dictionary:
	print("[DRIVE] %-28s max %5.2f  rms %5.2f  end %5.2f  reversals/legs %2d  time %5.1f s  contacts %d%s" % [
		name, r.max, r.rms, r.end, r.turns, r.time, r.hits, "" if r.ok else "  NOT ARRIVED"])
	log_rows[name] = {"trace": trace.duplicate(), "path": Array(path).map(func(p: Vector2) -> Array: return [p.x, p.y]), "r": r}
	return r

func course(which: Array) -> Dictionary:
	var out := {}
	var all := {"lane 5": lane.bind(5.0), "lane 10": lane.bind(10.0), "lane 20": lane.bind(20.0), "lane change 12": lane_change,
		"bend r50 12": bend, "corner 90": corner, "slalom 9": slalom, "slide 14": slide, "parking gap": parking_gap,
		"reverse 15 m": reverse_straight, "reverse corner": reverse_corner, "three-point": three_point}
	for name: String in which:
		out[name] = row("%s %s %s" % [car.data.id.trim_prefix("VH_").trim_suffix("_01"), how, name], await (all[name] as Callable).call())
	return out

func response() -> void:
	for v: float in [3.0, 5.0, 8.0, 12.0, 20.0]:
		for held: int in [6, 12, 30, 90]:
			await _place(Vector2.ZERO, Vector2(0, 1), v)
			keys_steer(1)
			var top := 0.0
			for i in held + 45:
				if i == held:
					keys_steer(0)
				if how == "keys":
					hold("vehicle_accelerate", car.forward_speed < v)
				top = maxf(top, absf(car.steer_angle_deg))
				await physics_frame
			print("[RESPONSE] v %4.1f key %.2f s -> lock %5.1f deg, heading %6.1f deg, side %5.2f m, speed after %4.1f, slip %.1f deg" % [v, held / HZ, top,
				rad_to_deg(car.global_rotation.y), car.global_position.x, car.forward_speed,
				rad_to_deg(flat(car.global_basis.z).angle_to(flat(car.linear_velocity)))])

func _run() -> void:
	await frames(2)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1200, 1, 1200)
	cs.shape = box
	cs.position.y = -0.5
	ground.add_child(cs)
	root.add_child(ground)
	var code := GDScript.new()
	code.source_code = FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../Tools/build/live/pad.gd"))
	code.reload()
	stream = code.new()          # not in the tree: no socket, only its way of turning packets into input
	player = (load("res://Scenes/Player/Player.tscn") as PackedScene).instantiate()
	player.position = Vector3(-30, 0.1, -30)
	root.add_child(player)
	await frames(5)
	await board("VH_Sedan_01")
	if OS.get_environment("UW_DRIVE_TUNE") == "1":
		await response()
	var whole := ["lane 5", "lane 10", "lane 20", "lane change 12", "bend r50 12", "corner 90", "slalom 9", "slide 14", "parking gap",
		"reverse 15 m", "reverse corner", "three-point"]
	var keys := await course(whole)
	var ped := await pedals_at_walking_pace()
	print("[DRIVE] pedals keys: ", ped)
	let_go()
	how = "analog"
	var pad := await course(whole)
	let_go()
	await frames(100)
	await hands()
	await frames(100)        # he puts the pad down and takes the keys
	how = "browser"
	var web := await course(["lane 10", "corner 90", "reverse 15 m"])
	let_go()
	await frames(100)
	how = "keys"
	var fleet := {}
	for id in ["VH_Muscle_01", "VH_Taxi_NY_01", "VH_Police_01", "VH_Pickup_01", "VH_Van_01"]:
		await board(id)
		var drives := await course(["lane 10", "corner 90", "parking gap", "reverse 15 m"])
		fleet[id] = {"drives": drives, "temper": await temper()}
	var file := OS.get_environment("UW_DRIVE_LOG")
	if file != "":
		FileAccess.open(file, FileAccess.WRITE).store_string(JSON.stringify(log_rows))
	stream.free()
	_judge(keys, pad, web, fleet, ped)
	let_go()
	print("[GPTEST] RESULT: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)

## How a body pulls away and turns in: seconds to 10 m/s, heading (deg) after 0.8 s of key at 12 m/s.
func temper() -> Dictionary:
	await _place(Vector2.ZERO, Vector2(0, 1), 0)
	hold("vehicle_accelerate", true)
	var n := 0
	while car.forward_speed < 10.0 and n < 600:
		await physics_frame
		n += 1
	await _place(Vector2.ZERO, Vector2(0, 1), 12)
	keys_steer(1)
	await frames(48)
	var yaw := rad_to_deg(car.global_rotation.y)
	let_go()
	print("[DRIVE] %s: 10 m/s after %.1f s, turns in %.1f deg in 0.8 s, %.0f kg" % [car.data.id, n / HZ, yaw, car.mass])
	return {"pull": n / HZ, "turn": yaw}

## The hands themselves: tap, hold, let go, the other way; and traffic's path beside them.
func hands() -> void:
	await _place(Vector2.ZERO, Vector2(0, 1), 12)
	keys_steer(1)
	await frames(TAP)
	keys_steer(0)
	await frames(50)
	var tap := rad_to_deg(car.global_rotation.y)
	await _place(Vector2.ZERO, Vector2(0, 1), 12)
	keys_steer(1)
	await frames(36)
	var wound := car.steer_angle_deg
	keys_steer(0)
	var back := 0
	while absf(car.steer_angle_deg) > 0.3 and back < 120:
		await physics_frame
		back += 1
	var held := rad_to_deg(car.global_rotation.y)
	check(tap > 0.1 and tap < 1.5, "12 m/s: a 0.1 s tap is a small correction (%.1f deg, raw path 6)" % tap)
	check(held > tap * 6.0, "holding the key 0.6 s asks for much more (%.1f deg)" % held)
	check(back <= 15, "let go, the wheels are straight again after %.2f s" % (back / HZ))
	await _place(Vector2.ZERO, Vector2(0, 1), 12)
	keys_steer(1)
	await frames(40)
	keys_steer(-1)
	var over := 0
	while car.steer_angle_deg > 0.0 and over < 120:
		await physics_frame
		over += 1
	keys_steer(0)
	check(over <= 12 and wound > 4.0, "the other key brings the wheel over the middle in %.2f s" % (over / HZ))
	# a stick is not smoothed: half deflection is half the usable lock within the wheel's own speed
	await _place(Vector2.ZERO, Vector2(0, 1), 12)
	how = "analog"
	analog_steer(0.5)
	await frames(6)
	check(absf(car.steer_angle_deg - 0.5 * full_lock(car.forward_speed)) < 0.6, "half stick is half the lock after 0.1 s (%.1f of %.1f deg)" % [
		car.steer_angle_deg, full_lock(car.forward_speed)])
	let_go()
	how = "keys"
	# traffic, racers and story cars: exactly the old response
	await _place(Vector2.ZERO, Vector2(0, 1), 12)
	car.set_controls(1.0, 0.0, 1.0)
	await frames(7)
	check(absf(car.steer_angle_deg - car.data.steer_rate_deg * 7.0 / HZ) < 2.5 and car.throttle == 1.0,
		"set_controls() is not shaped (%.1f deg after 7 frames, full gas at once)" % car.steer_angle_deg)
	await frames(20)
	check(absf(car.steer_angle_deg - car.data.get_max_steer_deg(car.forward_speed)) < 1.0, "and still reaches the full old lock (%.1f deg)" % car.steer_angle_deg)
	car.set_controls(0, 0, 0)
	car.control_override = false

## What a good drive is. A lane here is 3.4 m wide, the sedan 2.1 m: 0.65 m is what he has on each
## side. The raw input path needed 2.5 m at 10 m/s and turned the wheel over 21 times in 15 s.
## name: [widest miss (m), rms (m), wheel changes sides]
const BOUNDS := {
	"lane 5": [0.45, 0.20, 16], "lane 10": [0.50, 0.25, 8], "lane 20": [0.65, 0.45, 4],
	"lane change 12": [0.60, 0.25, 11], "bend r50 12": [0.90, 0.45, 10], "corner 90": [1.50, 0.55, 7],
	"slalom 9": [0.90, 0.40, 20], "slide 14": [2.40, 0.80, 7], "parking gap": [1.75, 0.80, 6],
	"reverse 15 m": [0.25, 0.18, 2], "reverse corner": [0.50, 0.30, 3], "three-point": [0.20, 0.10, 3]}
## The pad on the raw input path, measured on the same courses (widest miss): it must not get worse.
const PAD_BEFORE := {"lane 5": 0.01, "lane 10": 0.04, "lane 20": 0.07, "lane change 12": 0.19, "bend r50 12": 0.22, "corner 90": 0.45,
	"slalom 9": 0.36, "slide 14": 1.42, "parking gap": 0.57, "reverse 15 m": 0.12, "reverse corner": 0.30, "three-point": 0.0}

func good(who: String, name: String, r: Dictionary, slack := 1.0) -> void:
	var b: Array = BOUNDS[name]
	check(r.ok and r.hits == 0 and r.max <= b[0] * slack and r.rms <= b[1] * slack and r.turns <= b[2],
		"%s, %s: at most %.2f m off (%.2f), rms %.2f (%.2f), %d reversals/legs (%d), %d contacts" % [who, name, r.max, b[0] * slack, r.rms, b[1] * slack,
			r.turns, b[2], r.hits])

func _judge(keys: Dictionary, pad: Dictionary, web: Dictionary, fleet: Dictionary, ped: Dictionary) -> void:
	for name: String in keys:
		good("keys", name, keys[name])
	for name: String in web:
		good("browser pad", name, web[name])
	for name: String in pad:
		var r: Dictionary = pad[name]
		check(r.ok and r.hits == 0 and r.max <= PAD_BEFORE[name] + 0.1, "stick, %s: %.2f m off, no worse than before (%.2f)" % [name, r.max, PAD_BEFORE[name]])
	for id: String in fleet:
		for name: String in fleet[id].drives:
			good(id, name, fleet[id].drives[name], 1.1)
	check(ped.tap < 0.55, "a 0.2 s tap on the gas key creeps (%.2f m/s, raw path 0.86)" % ped.tap)
	check(ped.stop_t > 0.0 and ped.stop_t < 0.9, "the brake key stops the car from 3 m/s in %.2f s" % ped.stop_t)
	check(ped.pause >= 0.4 and ped.pause < 1.0, "held on, the car stands before it backs up (%.2f s until it rolls, raw path 0.18)" % ped.pause)
	check(ped.after4 < 5.0, "and backs up at a pace he can steer (%.1f m/s after 4 s, raw path 6.3)" % ped.after4)
	check(ped.halt_dist < 2.8, "the gas key stops a car rolling backwards at %.1f m/s in %.1f m (raw path 3.9)" % [-ped.halt_from, ped.halt_dist])
	var t := func(id: String) -> Dictionary: return fleet[id].temper
	check(t.call("VH_Muscle_01").pull < t.call("VH_Pickup_01").pull and t.call("VH_Pickup_01").pull < t.call("VH_Van_01").pull,
		"the muscle car pulls away before the pickup, the pickup before the van")
	check(t.call("VH_Muscle_01").turn > t.call("VH_Taxi_NY_01").turn and t.call("VH_Taxi_NY_01").turn > t.call("VH_Pickup_01").turn
		and t.call("VH_Pickup_01").turn > t.call("VH_Van_01").turn, "and turns in quicker than taxi, pickup and van, in that order")
