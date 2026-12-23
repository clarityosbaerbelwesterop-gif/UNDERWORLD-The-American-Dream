## T-OW-18, DRAFT. Street races: roll into the marker, three rivals, checkpoints, prize by place.
## Only a win counts as done and opens the next race. UW_RACE_SABOTAGE=norivals|cut|allwin.
extends RefCounted

const GATE := 12.0           # metres around the intersection that count as through
const SLOTS: Array[Vector2] = [Vector2(33, 2.2), Vector2(33, -2.2), Vector2(24, -2.2), Vector2(24, 2.2)]   # route m, side; last = the player
const OUT_OF_CAR := 15.0

var _jobs: SideJobManager
var _world: WorldRoot
var _job: Dictionary
var _route: Dictionary
var _line: RoadDriver        # the middle of the road, for the player's own distance
var rivals: Array[Dictionary] = []    # {"name", "drive", "skill", "done"}
var gates: PackedFloat32Array
var next_gate := 0
var clock := 0.0
var place := 1
var _car: Vehicle
var _wait := 0.0
var _count := 4
var _walking := 0.0
var _posts: Node3D
var _finish: Node3D
var _hud_t := 0.0

static func _sabotage(mode: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_RACE_SABOTAGE") == mode

## The route as one long list, laps unrolled.
static func nodes_of(job: Dictionary) -> Array:
	var once: Array = job.nodes
	var out := once.duplicate()
	if job.get("laps", 0) > 0:
		for lap in int(job.laps):
			out.append_array(once.slice(1) if lap > 0 else [])
			out.append(once[0])
	return out

func begin(jobs: SideJobManager) -> void:
	_jobs = jobs
	_world = jobs._world
	_job = jobs.active
	_car = _world.player.vehicle as Vehicle
	var nodes := nodes_of(_job)
	_line = RoadDriver.new()
	_line.setup(null, null, nodes, 0.0)
	gates = _line.node_at.slice(1)
	jobs.stage = "grid"
	_car.set_controls(0, 1, 0, 1)
	_wait = 0.45
	_fade(1.0, 0.35)
	_aim()

func _fade(alpha: float, seconds: float) -> void:
	var hud := _world.get_node_or_null("WorldHUD") as WorldHUD
	if hud != null:
		hud.fade_to(alpha, seconds)

func _line_up() -> void:
	var traffic := _world.get_node_or_null("Traffic") as TrafficSystem
	if traffic != null:
		traffic.suspended = true
	var slot := SLOTS[-1]
	_car.global_transform = _line.transform_at(slot.x, slot.y)
	_car.linear_velocity = Vector3.ZERO
	_car.angular_velocity = Vector3.ZERO
	_car.health = _car.data.max_health      # everybody starts with a sound car
	var streamer := _world.get_node_or_null("WorldStreamer") as WorldStreamer
	if streamer == null or _sabotage("norivals"):
		return
	var i := 0
	for r: Dictionary in _job.rivals:
		var at := _line.transform_at(SLOTS[i].x, SLOTS[i].y)
		var car := streamer.make_car(r.car, at)
		if car == null:
			continue
		car.data = car.data.duplicate() as VehicleData
		car.data.engine_force *= float(r.get("power", 1.15))
		car.data.max_health *= 3.0
		car.add_to_group(&"race_rivals")
		_world.vehicles_root.add_child(car)
		_jobs._spawned.append(car)
		SideJobManager.GARAGE_JOB._paint(car, Color(r.paint))
		var drive := RoadDriver.new()
		drive.setup(car, streamer, nodes_of(_job), [1.6, -1.4, -0.4][i % 3])
		drive.travelled = SLOTS[i].x
		car.set_controls(0, 1, 0, 1)
		rivals.append({"name": r.name, "drive": drive, "skill": float(r.skill), "done": -1.0})
		i += 1

func _aim() -> void:
	var at := _line.point(gates[next_gate])
	_jobs._set_target(at, _text())
	if _posts == null:
		_posts = _gate(false)
		_finish = _gate(true)
	var last := next_gate == gates.size() - 1
	_posts.visible = not last
	_finish.visible = last
	var gate := _finish if last else _posts
	var s := gates[next_gate] - RoadDriver.CORNER
	gate.global_transform = Transform3D(Basis.looking_at(_line.heading(s), Vector3.UP), _line.point(s))

func _text() -> String:
	return "%s • %d / %d • Checkpoint %d / %d" % [ordinal(place), place, rivals.size() + 1, next_gate + 1, gates.size()]

static func ordinal(n: int) -> String:
	return ["1st", "2nd", "3rd", "4th", "5th", "6th"][clampi(n - 1, 0, 5)]

## Two flares on the kerbs, or a chequered banner over the line.
func _gate(finish: bool) -> Node3D:
	var root := Node3D.new()
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.36, 0.12) if not finish else Color(0.9, 0.9, 0.88)
	glow.emission_enabled = true
	glow.emission = glow.albedo_color
	glow.emission_energy_multiplier = 2.5 if not finish else 0.4
	for side in [-6.4, 6.4]:
		var post := MeshInstance3D.new()
		var pipe := CylinderMesh.new()
		pipe.height = 5.2 if finish else 1.1
		pipe.top_radius = 0.07
		pipe.bottom_radius = 0.07
		pipe.radial_segments = 8
		pipe.material = glow
		post.mesh = pipe
		post.position = Vector3(side, pipe.height * 0.5, 0)
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(post)
		if not finish:
			var lamp := OmniLight3D.new()
			lamp.light_color = glow.albedo_color
			lamp.light_energy = 3.0
			lamp.omni_range = 7.0
			lamp.position = Vector3(side, 1.3, 0)
			root.add_child(lamp)
	if finish:
		var img := Image.create(24, 3, false, Image.FORMAT_RGB8)
		for x in 24:
			for y in 3:
				img.set_pixel(x, y, Color(0.04, 0.04, 0.04) if (x + y) % 2 == 0 else Color(0.92, 0.92, 0.9))
		var cloth := StandardMaterial3D.new()
		cloth.albedo_texture = ImageTexture.create_from_image(img)
		cloth.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
		cloth.roughness = 0.9
		var banner := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(12.8, 1.6)
		quad.material = cloth
		banner.mesh = quad
		banner.position = Vector3(0, 4.4, 0)
		root.add_child(banner)
	_world.add_child(root)
	_jobs._spawned.append(root)
	return root

## Metres along the route.
func player_distance() -> float:
	var goal := gates[next_gate]
	var from := gates[next_gate - 1] if next_gate > 0 else 0.0
	return clampf(goal - _flat(_world.focus_position(), _line.point(goal)), from, goal)

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func tick(focus: Vector3, delta: float) -> void:
	if not is_instance_valid(_car) or _car.is_wrecked():
		_jobs.fail("Your car is wrecked.")
		return
	match _jobs.stage:
		"grid":
			_wait -= delta
			if _wait <= 0.0:
				_line_up()
				_fade(0.0, 0.5)
				_jobs.stage = "count"
				_wait = 1.0
		"count":
			_car.set_controls(0, 1, 0, 1)
			_wait -= delta
			if _wait <= 0.0:
				_wait = 1.0
				_count -= 1
				_world.show_notice(str(_count) if _count > 0 else "GO!", 0.9)
				if _count == 0:
					_car.control_override = false
					_jobs.stage = "race"
		"race":
			_race(focus, delta)

func _race(focus: Vector3, delta: float) -> void:
	clock += delta
	var mine := player_distance()
	for r in rivals:
		var drive: RoadDriver = r.drive
		# nobody runs away and nobody is lost: a little less gas in front, a little more behind
		var gap := drive.travelled - mine
		drive.cruise = (31.0 if gap < 0.0 else 27.0) * float(r.skill) * clampf(1.0 - gap / 700.0, 0.82, 1.12)
		drive.tick(delta)
		if r.done < 0.0 and drive.travelled >= gates[-1] - RoadDriver.STEP:
			r.done = clock
	if _world.player.vehicle != _car:
		_walking += delta
		if _walking > OUT_OF_CAR:
			_jobs.fail("You left your car.")
			return
	else:
		_walking = 0.0
		if _flat(focus, _line.point(gates[next_gate])) < GATE:
			next_gate = gates.size() if _sabotage("cut") else next_gate + 1
			if next_gate >= gates.size():
				_over()
				return
			_aim()
	var ahead := 0
	for r in rivals:
		if r.done >= 0.0 or (r.drive as RoadDriver).travelled > mine:
			ahead += 1
	_hud_t -= delta
	if ahead + 1 != place and _hud_t <= 0.0:
		place = ahead + 1
		_hud_t = 0.4
		_jobs._set_target(_jobs.target, _text())
	if _all_home() and clock > float(rivals.map(func(r): return r.done).max()) + 45.0:
		_jobs.fail("Everybody went home.")

func _all_home() -> bool:
	return not rivals.is_empty() and rivals.all(func(r): return r.done >= 0.0)

func _over() -> void:
	next_gate = gates.size() - 1
	place = 1
	for r in rivals:
		if r.done >= 0.0:
			place += 1
	if _sabotage("allwin"):
		place = 1
	var took := "%d:%04.1f" % [int(clock) / 60, fmod(clock, 60.0)]
	var prizes: Array = _job.prizes
	var prize := int(prizes[place - 1]) if place <= prizes.size() else 0
	if place == 1:
		_job.reward = prize
		_job.result = "1st place • %s • +$%d" % [took, prize]
		_jobs.complete()
		return
	if prize > 0 and _world.settle_activity(_job.id, _jobs._run_number, prize, 0.0, false) != OK:
		prize = 0
	_jobs.fail("%s place • %s%s" % [ordinal(place), took, " • +$%d" % prize if prize > 0 else ""])

func end() -> void:
	var traffic := _world.get_node_or_null("Traffic") as TrafficSystem
	if traffic != null:
		traffic.suspended = false
	if is_instance_valid(_car) and _car.driver == _world.player:
		_car.control_override = false
	_fade(0.0, 0.3)
