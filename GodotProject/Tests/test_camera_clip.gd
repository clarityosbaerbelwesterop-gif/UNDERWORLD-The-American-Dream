extends SceneTree
## T-CAM-01 - the lens is never inside or behind buildings, props, other cars or people: on foot and in every vehicle.
##
## The suite looks for its own places in both cities (a ray from the street to the nearest facade of every kind of
## building, parked cars, fences, poles, signs, the rooms one can walk into), puts Jason there, turns the camera
## all the way round at several pitches in explore and aim framing over both shoulders, walks him along the wall, and
## measures EVERY physics frame what the picture was drawn from. Then the same for every vehicle type, driven with
## the real input actions. The rules do not use anything of the camera's own code: a probe sphere at the lens touches
## nothing on World | Vehicles, and the line from his head (or from the car's roof) to the lens is free.
##
## Negative controls (debug builds): UW_CAMERA_SABOTAGE=arm   the old arm that starts beside the shoulder and snaps
##                                   UW_CAMERA_SABOTAGE=chase the old chase camera without any collision test
##                                   UW_CAMERA_SABOTAGE=people nobody at the lens fades
##                                   UW_CAMERA_SABOTAGE=body   only the pieces of Jason at the near plane go: a hollow jacket
## Every type of vehicle once: four in LA, three of three heights in Brooklyn; UW_CLIP_ALL=1 drives all seven in both.
## Narrow a run while working: UW_CLIP_CITY=LA|NY|M01, UW_CLIP_PART=foot|car|motion|people
const HZ := 60.0
const SOLID := 1 | 8                # World | Vehicles
const PROBE := 0.12                 # near plane corner at 82 deg and 16:9 is 0.10 m away
const PITCHES := [-45.0, -12.0, 20.0]
const YAW_STEP := 8.0               # degrees per frame: a quick mouse
const HEAD := 1.55
const FLEET := ["VH_Sedan_01", "VH_Taxi_NY_01", "VH_Pickup_01", "VH_Van_01", "VH_Muscle_01", "VH_Police_01", "VH_Motorcycle_01"]
const KEYS := ["move_left", "move_right", "move_forward", "move_back", "aim", "sprint", "crouch", "vehicle_accelerate",
	"vehicle_brake", "vehicle_handbrake", "look_left", "look_right", "look_up", "look_down"]

var failures: PackedStringArray = []
var w: WorldRoot
var p: PlayerController
var rig: CameraRig
var streamer: WorldStreamer
var place := ""
var frames_seen := 0
var bad := {}                       # place -> {"inside", "behind", "frames", "worst"}
var watch := Callable()             # one audit per frame while it is set
var gone := 0                       # frames without Jason in the picture
var total := Vector3i.ZERO          # frames, inside, behind
var car: Vehicle

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await physics_frame
		if watch.is_valid():
			watch.call()

func until(cond: Callable, max_s: float) -> bool:
	for i in int(max_s * HZ):
		if cond.call():
			return true
		await frames(1)
	return cond.call()

func release_all() -> void:
	for k: String in KEYS:
		Input.action_release(k)

func wants(part: String) -> bool:
	var only := OS.get_environment("UW_CLIP_PART")
	return only == "" or part in only.split(",")

# --- the rules ----------------------------------------------------------------

func space() -> PhysicsDirectSpaceState3D:
	return root.get_world_3d().direct_space_state

func ray(from: Vector3, to: Vector3, mask := SOLID, skip: Array[RID] = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, skip)
	return space().intersect_ray(q)

func touches(at: Vector3, r: float, mask := SOLID, skip: Array[RID] = []) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = r
	q.shape = s
	q.transform.origin = at
	q.collision_mask = mask
	q.exclude = skip
	return space().intersect_shape(q, 8)

func _what(hit: Dictionary) -> String:
	var c := hit.get("collider") as Node
	if c == null:
		return "?"
	if c is Vehicle:
		return (c as Vehicle).data.id
	var n := c
	while n.get_parent() != null and n.scene_file_path == "" and n != w:
		n = n.get_parent()
	return String(n.scene_file_path.get_file().get_basename() if n.scene_file_path != "" and n != w else String(c.name))

func _note(kind: String, text: String) -> void:
	var e: Dictionary = bad.get_or_add(place, {"frames": 0, "inside": 0, "behind": 0, "half": 0, "worst": ""})
	e[kind] += 1
	if e.worst == "":
		e.worst = text

func audit(cam: Camera3D, head: Vector3, skip: Array[RID]) -> void:
	if not cam.is_current():
		return
	var lens := cam.global_position
	frames_seen += 1
	(bad.get_or_add(place, {"frames": 0, "inside": 0, "behind": 0, "half": 0, "worst": ""}) as Dictionary).frames += 1
	var over := touches(lens, PROBE, SOLID, skip)
	if OS.get_environment("UW_CLIP_VERBOSE") != "" and not over.is_empty():
		print("[CLIP] ", place, " in ", _what(over[0]), " lens ", lens, " head ", head, " car ", car.global_transform if is_instance_valid(car) else null)
	if not over.is_empty():
		_note("inside", "in %s, %.2f m from him, yaw %.0f" % [_what(over[0]), lens.distance_to(head), rad_to_deg(cam.global_rotation.y)])
	elif lens.distance_to(head) > 0.02:
		var hit := ray(head, lens, SOLID, skip)
		if not hit.is_empty():
			_note("behind", "behind %s, %.2f m from him, yaw %.0f" % [_what(hit), lens.distance_to(head), rad_to_deg(cam.global_rotation.y)])
			if OS.get_environment("UW_CLIP_VERBOSE") != "":
				print("[CLIP] ", place, " ", bad[place].worst, " lens ", lens, " head ", head, " hit ", hit.position)

func audit_foot() -> void:
	if p.vehicle == null:
		var h := HEAD if not p.is_crouching else 1.05
		audit(rig.camera, p.global_position + Vector3.UP * h, [p.get_rid()])
		if rig.camera.is_current():
			var half := _half_of_him()
			if half != "":
				_note("half", half)

## Jason is either whole in the picture or not in it at all: a piece less, or the lens in his flesh, shows him from the
## inside. "" = fine.
func _half_of_him() -> String:
	var shown := 0
	var all := 0
	for n in p.visual.find_children("SK_Jason*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		all += 1
		shown += int(mi.is_visible_in_tree() and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	if shown == 0:
		gone += 1
		return ""
	if shown < all:
		return "%d of %d pieces of him in the picture" % [shown, all]
	var sk := p.visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for i in sk.get_bone_count():
		var bone := sk.get_bone_name(i).to_lower()
		var thick := 0.2 if bone.contains("spine") or bone.contains("head") or bone.contains("neck") or bone.contains("chest") or bone.contains("hips") else 0.12
		if (sk.global_transform * sk.get_bone_global_pose(i).origin).distance_to(rig.camera.global_position) < thick:
			return "the lens is in his %s" % bone
	return ""

func audit_car() -> void:
	if is_instance_valid(car) and p.vehicle == car:
		audit(car.chase_camera, car.global_transform * Vector3(0, _eye(car), 0), [car.get_rid()])

## Just under the roof; on a motorcycle the rider's head.
func _eye(v: Vehicle) -> float:
	var seat := v.global_transform.affine_inverse() * v.get_socket(&"SOCKET_Seat_Driver").global_position
	return maxf(_roof(v), seat.y + 0.75) - 0.1

func _roof(v: Vehicle) -> float:
	var top := 0.0
	for n in v.find_children("*", "CollisionShape3D", true, false):
		var cs := n as CollisionShape3D
		if cs.shape is ConvexPolygonShape3D:
			for q: Vector3 in (cs.shape as ConvexPolygonShape3D).points:
				top = maxf(top, (v.global_transform.affine_inverse() * (cs.global_transform * q)).y)
	return top

## Closes one place: one check line with its numbers.
func verdict(at: String) -> void:
	var e: Dictionary = bad.get(at, {})
	if e.is_empty():
		check(false, "%s: nothing was measured" % at)
		return
	total += Vector3i(e.frames, e.inside, e.behind)
	check(e.inside == 0 and e.behind == 0 and e.half == 0, "%s: %d of %d frames inside, %d behind%s%s" % [at, e.inside, e.frames, e.behind,
		"" if e.half == 0 else ", %d show him in pieces" % e.half,
		"" if e.worst == "" else " (first: %s)" % e.worst])

# --- places --------------------------------------------------------------------

func put(at: Vector3) -> void:
	p.global_position = at + Vector3.UP * 0.05
	p.velocity = Vector3.ZERO

func go(at: Vector3) -> void:
	watch = Callable()
	release_all()
	put(at)
	await frames(5)
	await until(func(): return streamer.settled(), 20.0)
	put(at)
	await frames(20)

## The facade of building `b` as the street sees it: {"at" (0.4 m in front of it), "n" (out of the wall)}.
func facade(b: Dictionary, aside := 0.0) -> Dictionary:
	var r: Array = b.rect
	var c := Vector3(float(r[0]) + float(r[2]) * 0.5, 0.0, float(r[1]) + float(r[3]) * 0.5)
	var out := Basis(Vector3.UP, float(b.rot)) * Vector3.BACK
	var side := out.cross(Vector3.UP)
	var half := (float(r[2]) if absf(out.x) > 0.5 else float(r[3])) * 0.5
	var from := c + out * (half + 3.0) + side * aside + Vector3.UP * 1.1
	var hit := ray(from, from - out * 8.0, 1)
	if hit.is_empty():
		return {}
	var at: Vector3 = hit.position + hit.normal * 0.42
	var ground := ray(at, at + Vector3.DOWN * 4.0, 1)
	if ground.is_empty():
		return {}
	return {"at": ground.position, "n": Vector3(hit.normal.x, 0, hit.normal.z).normalized()}

func yaw_to(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)

func set_pitch(deg: float) -> void:
	rig.apply_look(Vector2(0.0, deg_to_rad(deg) - rig.pitch))

## Once round at three pitches, explore and aim, over the right and the left shoulder.
func sweep() -> void:
	watch = audit_foot
	for aiming in [false, true]:
		if aiming:
			Input.action_press("aim")
		await frames(12)
		for i in PITCHES.size():
			if aiming and i == 1:
				continue
			set_pitch(PITCHES[i])
			for k in int(360.0 / YAW_STEP):
				rig.apply_look(Vector2(deg_to_rad(YAW_STEP), 0.0))
				await frames(1)
			if i == 0 or i == PITCHES.size() - 1:
				rig.swap_shoulder()
		Input.action_release("aim")
	# and with the right stick held over, as on a pad
	set_pitch(-12.0)
	Input.action_press("look_left", 1.0)
	await frames(40)
	Input.action_release("look_left")

## Along the wall, looking along it, the shoulder on the stone.
func along(n: Vector3) -> void:
	watch = audit_foot
	for way in [1.0, -1.0]:
		rig.set_yaw(yaw_to(n.cross(Vector3.UP) * way + n * -0.12))
		set_pitch(-8.0)
		Input.action_press("move_forward")
		await frames(100)
		Input.action_release("move_forward")

func foot_place(at: String, pos: Vector3, n := Vector3.ZERO) -> void:
	place = at
	await go(pos)
	await sweep()
	if n != Vector3.ZERO:
		await along(n)
	watch = Callable()
	release_all()
	verdict(at)

func near(kind: String, from: Vector3) -> Node3D:
	var best: Node3D = null
	for c: Node3D in streamer.loaded.values():
		for n in c.get_node("Props").get_children():
			if n is Node3D and (n as Node3D).scene_file_path.contains(kind) \
					and (best == null or n.global_position.distance_to(from) < best.global_position.distance_to(from)):
				best = n
	return best

func beside(n: Node3D) -> Vector3:
	# the first free spot next to a thing, from four sides
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var from := n.global_position + d * 6.0 + Vector3.UP * 1.0
		var hit := ray(from, n.global_position + Vector3.UP * 1.0)
		var at := n.global_position + d * 0.8
		if not hit.is_empty():
			at = Vector3(hit.position.x, n.global_position.y, hit.position.z) + d * 0.45
		var ground := ray(at + Vector3.UP * 0.8, at + Vector3.DOWN * 3.0, 1)
		if ground.is_empty():
			continue
		var cyl := PhysicsShapeQueryParameters3D.new()
		var s := CylinderShape3D.new()
		s.radius = 0.36
		s.height = 1.6
		cyl.shape = s
		cyl.transform.origin = ground.position + Vector3.UP * 0.95
		cyl.collision_mask = SOLID
		if space().intersect_shape(cyl, 1).is_empty():
			return ground.position
	return Vector3.INF

func _foot() -> void:
	var kits := {}
	for b: Dictionary in WorldLayout.data().get("buildings", []):
		var r: Array = b.rect
		var d := Vector2(float(r[0]), float(r[1])).distance_to(Vector2(-60, 20))
		if not kits.has(b.kit) or d < kits[b.kit].d:
			kits[b.kit] = {"b": b, "d": d}
	for kit: String in kits:
		var b: Dictionary = kits[kit].b
		var r: Array = b.rect
		await go(Vector3(float(r[0]) + float(r[2]) * 0.5, 0.2, float(r[1]) + float(r[3]) * 0.5)
			+ Basis(Vector3.UP, float(b.rot)) * Vector3(0, 0, maxf(float(r[2]), float(r[3])) * 0.5 + 3.0))
		var f := facade(b, 1.0)
		if f.is_empty():
			print("[CLIP] no facade found at ", kit)
			continue
		await foot_place("%s facade %s" % [w.city, kit.trim_prefix("SM_")], f.at, f.n)
		if kit in ["SM_NY_Bldg_Tenement", "SM_LA_Bldg_ShopStucco"]:
			# its corner: the end of the front, and the gap to the neighbour
			var half := (float(r[2]) if absf(f.n.z) > 0.5 else float(r[3])) * 0.5
			var c := facade(b, half - 0.5)
			if not c.is_empty():
				await foot_place("%s corner %s" % [w.city, kit.trim_prefix("SM_")], c.at, c.n)
	await go(Vector3(-77, 0.2, 18))
	for kind: String in ["Fence_Chainlink", "WoodFence", "StreetSign", "Streetlight", "BusStop", "PhoneBooth", "Sign_Pole",
			"Awning", "Sign_Projecting", "Dumpster", "Container", "SubwayEntrance", "PowerPole"]:
		var n := near(kind, p.global_position)
		var at := beside(n) if n != null else Vector3.INF
		if at.is_finite():
			await foot_place("%s at %s" % [w.city, kind], at)
	var cars := get_nodes_in_group(&"parked_cars").filter(func(c): return c is Vehicle)
	if not cars.is_empty():
		var a := cars[0] as Vehicle
		var b := streamer.make_car("VH_Van_01", a.global_transform.translated(a.global_basis.x * -2.95))
		w.vehicles_root.add_child(b)
		await frames(30)
		await foot_place("%s between two parked cars" % w.city, a.global_position - a.global_basis.x * 1.45)
		b.queue_free()
	await _rooms()

func _rooms() -> void:
	var it := w.get_node("Interiors") as InteriorSystem
	var done := {}
	for id: String in it.index:
		var e: Dictionary = it.index[id]
		if not e.type.has("room") or done.has(e.type.key):
			continue
		done[e.type.key] = true
		var room: Array = e.type.room
		await go(e.xform * Vector3(0, 0.2, float(room[1]) + 3.0))
		await until(func(): return it.open_sites.has(id), 10.0)
		await frames(20)
		# three spots with floor and head room: behind the door, the middle, the back wall
		var n := 0
		for z: float in [float(room[1]) - 0.8, float(room[1]) - 2.4, float(room[1]) - 4.0, float(room[1]) - 5.0]:
			for x: float in [0.0, 1.2, -1.2, 2.2]:
				var at: Vector3 = e.xform * Vector3(x, 0.3, z)
				var cyl := PhysicsShapeQueryParameters3D.new()
				var s := CylinderShape3D.new()
				s.radius = 0.38
				s.height = 1.7
				cyl.shape = s
				cyl.transform.origin = at + Vector3.UP * 0.9
				cyl.collision_mask = SOLID
				if space().intersect_shape(cyl, 1).is_empty() and n < 3:
					n += 1
					place = "%s inside the %s, spot %d" % [w.city, e.type.key, n]
					watch = Callable()
					put(at)
					await frames(25)
					await sweep()
					verdict(place)
					break
		watch = Callable()

# --- motion: straight in, eased out --------------------------------------------

func _wall(size: Vector3, at: Vector3, rot := 0.0) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	b.add_child(cs)
	w.add_child(b)
	b.global_transform = Transform3D(Basis(Vector3.UP, rot), at)
	return b

func _motion() -> void:
	# a wide, empty crossing
	var c := WorldLayout.node_pos(4, 4)
	await go(c)
	var spot := p.global_position
	rig.set_yaw(0.0)
	set_pitch(-12.0)
	await frames(60)
	var head := func() -> Vector3: return p.global_position + Vector3.UP * HEAD
	var full: float = rig.camera.global_position.distance_to(head.call())
	check(full > 3.0, "%s open street: the camera stands %.2f m behind him" % [w.city, full])
	gone = 0
	place = "%s open street, all round" % w.city
	await sweep()
	watch = Callable()
	verdict(place)
	check(gone == 0, "%s open street: he is in the picture all the time (%d frames without him)" % [w.city, gone])
	rig.set_yaw(0.0)
	set_pitch(-12.0)
	await frames(150)
	place = "%s a wall drops in behind him" % w.city
	var b := _wall(Vector3(8, 6, 0.3), spot + Vector3(0, 3, 1.5))
	await frames(1)               # the body enters the space
	watch = audit_foot
	await frames(40)
	var short: float = rig.camera.global_position.distance_to(head.call())
	verdict(place)
	watch = Callable()
	b.queue_free()
	var last := short
	var jump := 0.0
	var back := -1
	for i in 180:
		await frames(1)
		var d: float = rig.camera.global_position.distance_to(head.call())
		jump = maxf(jump, d - last)
		last = d
		if back < 0 and d > full - 0.1:
			back = i
	check(short < 1.6 and jump < 0.15 and back > 10 and back < 120,
		"%s the way back is eased: %.2f m, largest step %.3f m a frame, back at %.2f m after %d frames" % [w.city, short, jump, full, back])
	# posts of a fence between him and the lens while he walks past them
	var posts: Array[StaticBody3D] = []
	for i in 7:
		posts.append(_wall(Vector3(0.1, 3, 0.1), spot + Vector3(1.0 + i * 1.2, 1.5, 1.3)))
	place = "%s posts between him and the lens" % w.city
	rig.set_yaw(0.0)
	watch = audit_foot
	Input.action_press("move_right")
	jump = 0.0
	last = INF
	var turns := 0               # times the lens came out by 15 cm or more
	var low := INF
	for i in 200:
		await frames(1)
		var d: float = rig.camera.global_position.distance_to(head.call())
		if last < INF:
			jump = maxf(jump, d - last)
		if d > low + 0.15:
			turns += 1
			low = INF
		else:
			low = minf(low, d) if low < INF or d < last else INF
		last = d
	Input.action_release("move_right")
	verdict(place)
	watch = Callable()
	check(jump < 0.15 and turns <= 3, "%s posts: the lens eases (largest step out %.3f m a frame, %d times out and in again for 7 posts)" % [w.city, jump, turns])
	for q in posts:
		q.queue_free()
	# standing still and turned against a wall, the picture stands still
	b = _wall(Vector3(8, 6, 0.3), spot + Vector3(0.62, 3, 0), PI * 0.5)
	put(spot)
	rig.set_yaw(0.1)
	await frames(200)
	var still := rig.camera.global_position
	var shake := 0.0
	for i in 60:
		await frames(1)
		shake = maxf(shake, rig.camera.global_position.distance_to(still))
	check(shake < 0.01, "%s shoulder on the wall, standing: the lens moves %.4f m in a second" % [w.city, shake])
	# looking along the wall, the shoulder on it: there is a picture, not the back of his head
	rig.set_yaw(-0.25)
	await frames(120)
	var room: float = rig.camera.global_position.distance_to(head.call())
	check(room > 1.8, "%s shoulder on the wall, looking along it: the lens finds room %.2f m behind him" % [w.city, room])
	Input.action_press("aim")
	await frames(60)
	room = rig.camera.global_position.distance_to(head.call())
	Input.action_release("aim")
	check(room > 0.9, "%s and while he aims (%.2f m)" % [w.city, room])
	await frames(30)
	# F-5-4: his back to the wall, aiming, letting go, turning 25 degrees each way
	b.global_transform = Transform3D(Basis.IDENTITY, spot + Vector3(0, 3, 0.6))
	put(spot)
	place = "%s his back to the wall, aiming" % w.city
	await frames(2)
	watch = audit_foot
	for deg: float in [0.0, 25.0, -25.0]:
		for shoulder in 2:
			for up: float in [-12.0, 20.0, -35.0]:
				rig.set_yaw(deg_to_rad(deg))
				set_pitch(up)
				Input.action_press("aim")
				await frames(35)
				Input.action_release("aim")
				await frames(35)
			rig.swap_shoulder()
	watch = Callable()
	verdict(place)
	# the crosshair ray starts at the lens and runs along the picture's centre
	var r := rig.get_aim_ray()
	check((r[0] as Vector3).distance_to(rig.camera.global_position) < 0.02 and (r[1] as Vector3).dot(-rig.camera.global_basis.z) > 0.99999,
		"%s the crosshair ray starts at the lens (%.3f m apart)" % [w.city, (r[0] as Vector3).distance_to(rig.camera.global_position)])
	b.queue_free()
	await frames(2)

# --- people at the lens ----------------------------------------------------------

func _shows_inside(npc: Node3D, cam: Camera3D) -> bool:
	var d := cam.global_position - npc.global_position
	if d.y < -0.1 or d.y > 1.95 or Vector2(d.x, d.z).length() > 0.42:
		return false
	for n in npc.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.is_visible_in_tree() and mi.transparency < 0.95 and mi.mesh != null:
			return true
	return false

func _people() -> void:
	var peds := w.get_node("Pedestrians") as PedestrianSystem
	await go(WorldLayout.node_pos(4, 4))
	rig.set_yaw(0.0)
	set_pitch(0.0)
	await frames(150)
	var full := rig.camera.global_position.distance_to(p.global_position + Vector3.UP * HEAD)
	var npc := peds.spawn_at(Vector2i(4, 4), 0, Vector3(rig.camera.global_position.x, p.global_position.y, rig.camera.global_position.z))
	npc.set_physics_process(false)
	await frames(30)
	var worst := 0
	var moved := 0.0
	var seen_far := false
	for i in 240:
		# he drifts through the lens from 2.5 m on one side to 2.5 m on the other
		npc.global_position = Vector3(rig.camera.global_position.x + (i - 120) / 48.0, p.global_position.y, rig.camera.global_position.z)
		await frames(1)
		worst += int(_shows_inside(npc, rig.camera))
		moved = maxf(moved, absf(rig.camera.global_position.distance_to(p.global_position + Vector3.UP * HEAD) - full))
	for n in npc.find_children("*", "MeshInstance3D", true, false):
		seen_far = seen_far or ((n as MeshInstance3D).is_visible_in_tree() and (n as MeshInstance3D).transparency < 0.01)
	check(worst == 0, "%s on foot: a passer-by walks through the lens, %d of 240 frames show his inside" % [w.city, worst])
	check(moved < 0.05, "%s on foot: and the camera does not jump for him (%.3f m)" % [w.city, moved])
	check(seen_far, "%s on foot: he is whole again when he is past" % w.city)
	await _drive_new("VH_Sedan_01", Transform3D(Basis.IDENTITY, WorldLayout.node_pos(4, 4) + Vector3(0, 0.1, 0)))
	await frames(60)
	worst = 0
	for i in 120:
		npc.global_position = Vector3(car.chase_camera.global_position.x + (i - 60) / 30.0, car.chase_camera.global_position.y - 1.5, car.chase_camera.global_position.z)
		await frames(1)
		worst += int(_shows_inside(npc, car.chase_camera))
	check(worst == 0, "%s in a car: somebody at the lens, %d of 120 frames show his inside" % [w.city, worst])
	npc.queue_free()
	await _leave()

# --- vehicles -------------------------------------------------------------------

## A new car of this type at `xf`; Jason gets in with F and the door sequence runs.
func _drive_new(id: String, xf: Transform3D) -> bool:
	watch = Callable()
	release_all()
	car = streamer.make_car(id, xf)
	w.vehicles_root.add_child(car)
	await frames(20)
	var side := car.get_socket(&"SOCKET_Exit_Left")
	put(side.global_position)
	await frames(10)
	Input.action_press("enter_vehicle")
	await frames(2)
	Input.action_release("enter_vehicle")
	return await until(func(): return car.state == Vehicle.State.DRIVING, 4.0)

func _leave() -> void:
	watch = Callable()
	release_all()
	if is_instance_valid(car):
		car.eject_driver()
		await frames(4)
		car.queue_free()
	car = null
	await frames(3)

func _set_car(xf: Transform3D) -> void:
	watch = Callable()
	release_all()
	car.global_transform = xf
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	await frames(75)

func _car_at(at: String, xf: Transform3D, keys: Array, n: int) -> void:
	place = at
	await _set_car(xf)
	watch = audit_car
	await frames(20)
	for k: String in keys:
		Input.action_press(k)
	await frames(n)
	release_all()
	Input.action_press("vehicle_handbrake")
	await frames(30)
	watch = Callable()
	release_all()
	verdict(at)

## The place nearest to the wall (from `at` outwards along n) where the whole body stands free of awnings and steps.
func _free(way: Basis, at: Vector3, n: Vector3) -> Transform3D:
	var b := _box(car)
	var q := PhysicsShapeQueryParameters3D.new()
	var s := BoxShape3D.new()
	s.size = b.size - Vector3(0.0, 0.3, 0.0) + Vector3(0.1, 0.0, 0.1)
	q.shape = s
	q.collision_mask = 1
	for i in 20:
		var xf := Transform3D(way, at + n * 0.2 * i)
		q.transform = xf * Transform3D(Basis.IDENTITY, b.get_center() + Vector3(0, 0.3, 0))
		if space().intersect_shape(q, 1).is_empty():
			return xf
	return Transform3D(way, at)

## Something of the building touches its body (a tall van meets the awning before the wall).
func _against(v: Vehicle) -> bool:
	var b := _box(v)
	var q := PhysicsShapeQueryParameters3D.new()
	var s := BoxShape3D.new()
	s.size = b.size + Vector3(0.0, -0.4, 0.4)
	q.shape = s
	q.collision_mask = 1
	q.transform = v.global_transform * Transform3D(Basis.IDENTITY, b.get_center() + Vector3(0, 0.3, 0))
	return not space().intersect_shape(q, 1).is_empty()

func _box(v: Vehicle) -> AABB:
	var out := AABB()
	var first := true
	for n in v.find_children("*", "CollisionShape3D", true, false):
		var cs := n as CollisionShape3D
		if cs.shape is ConvexPolygonShape3D:
			for q: Vector3 in (cs.shape as ConvexPolygonShape3D).points:
				var l := v.global_transform.affine_inverse() * (cs.global_transform * q)
				out = AABB(l, Vector3.ZERO) if first else out.expand(l)
				first = false
	return out

func _cars() -> void:
	# a long front: the widest building near the start whose pavement is free
	var kit := "SM_NY_Bldg_Tenement" if w.city == "NY" else "SM_LA_Bldg_ShopStucco"
	var f := {}
	var best := INF
	for b: Dictionary in WorldLayout.data().get("buildings", []):
		var r: Array = b.rect
		var d := Vector2(float(r[0]), float(r[1])).distance_to(Vector2(-60, 20))
		if b.kit == kit and d < best:
			await go(Vector3(float(r[0]) + float(r[2]) * 0.5, 0.2, float(r[1]) + float(r[3]) * 0.5)
				+ Basis(Vector3.UP, float(b.rot)) * Vector3(0, 0, maxf(float(r[2]), float(r[3])) * 0.5 + 3.0)) if best == INF or d < best - 30.0 else null
			var g := facade(b, 0.0)
			if not g.is_empty():
				f = g
				best = d
	check(not f.is_empty(), "%s: a facade to park at" % w.city)
	if f.is_empty():
		return
	var wall: Vector3 = f.at - f.n * 0.42
	var n: Vector3 = f.n
	var way := Basis(Vector3.UP, atan2(n.z, -n.x))        # +Z along the front
	var out := Basis(Vector3.UP, atan2(n.x, n.z))         # nose out into the street
	var back := Basis(Vector3.UP, atan2(-n.x, -n.z))      # nose to the wall
	var up := Vector3.UP * 0.12
	await go(wall + n * 4.0)
	# where he gets in: 12 m of street with nothing parked or growing on it
	var start := wall + n * 5.0
	var room := PhysicsShapeQueryParameters3D.new()
	var clear := BoxShape3D.new()
	clear.size = Vector3(4.8, 1.6, 12.0)
	room.shape = clear
	room.collision_mask = SOLID
	for i in 60:
		var at := wall + n * (4.0 + 1.0 * (i % 6)) + way.z * 3.0 * (i / 12.0) * (1.0 if i % 2 == 0 else -1.0)
		room.transform = Transform3D(way, at + Vector3.UP * 1.3)
		if space().intersect_shape(room, 1).is_empty():
			start = at
			break
	var fleet: Array = ["VH_Sedan_01", "VH_Pickup_01", "VH_Muscle_01", "VH_Police_01"] if w.city == "LA" else ["VH_Taxi_NY_01", "VH_Van_01", "VH_Motorcycle_01"]
	if OS.get_environment("UW_CLIP_ALL") == "1":
		fleet = FLEET
	if OS.get_environment("UW_CLIP_CARS") != "":
		fleet = Array(OS.get_environment("UW_CLIP_CARS").split(","))
	# an empty crossing for what needs a free road: looking around, the view over the roof
	var crossing := Transform3D(Basis.IDENTITY, WorldLayout.node_pos(4, 4) + up * 2.0)
	for id: String in fleet:
		var tag := "%s %s" % [w.city, id.trim_prefix("VH_").trim_suffix("_01")]
		if not await _drive_new(id, Transform3D(way, start + up)):
			check(false, "%s: he gets in" % tag)
			await _leave()
			continue
		var box := _box(car)
		var wide := box.size.x * 0.5
		var tail := -box.position.z
		var nose := box.end.z
		await _car_at(tag + " parked beside the facade and off", _free(way, wall + n * (wide + 0.35) + up, n), ["vehicle_accelerate"], 90)
		await _car_at(tag + " turning out of the parking spot", _free(way, wall + n * (wide + 0.5) + up, n),
			["vehicle_accelerate", "move_right" if (way.x.dot(n)) > 0.0 else "move_left"], 100)
		await _car_at(tag + " tail at the wall and off", _free(out, wall + n * (tail + 0.4) + up, n), ["vehicle_accelerate"], 60)
		await _car_at(tag + " backs up to the wall", Transform3D(out, wall + n * (tail + 2.6) + up), ["vehicle_brake"], 150)
		var left := (car.global_position - wall).dot(n) - tail
		if id == "VH_Motorcycle_01":
			print("[CLIP] %s: this model has no wheel nodes and does not roll under its own power, measured standing" % tag)
		else:
			check(left < 1.6 or _against(car), "%s: it got there (%.2f m between tail and wall, or against its awning)" % [tag, left])
		await _car_at(tag + " nose at the wall and back", _free(back, wall + n * (nose + 0.4) + up, n), ["vehicle_brake"], 60)
		# a van right behind him, then he backs into it
		var mid := wall + n * 8.0
		var van := streamer.make_car("VH_Van_01", Transform3D(way, mid - way.z * (tail + 3.4) + up))
		w.vehicles_root.add_child(van)
		await _car_at(tag + " a van right behind", Transform3D(way, mid + up), ["vehicle_brake"], 50)
		# and one that rolls up behind him at town speed
		place = tag + " a van closes in from behind"
		van.global_transform = Transform3D(way, mid - way.z * 24.0 + up)
		await _set_car(Transform3D(way, mid + up))
		watch = audit_car
		van.control_override = true
		van.sleeping = false
		for i in 150:
			van.sleeping = false
			var gap := (car.global_position - van.global_position).dot(way.z)
			if gap > tail + 3.2:
				van.linear_velocity = way.z * minf(12.0, (gap - tail - 2.9) * 2.0)
			await frames(1)
		watch = Callable()
		verdict(place)
		van.queue_free()
		# under something low: 0.7 m above the roof
		var roof := _wall(Vector3(9, 0.3, 14), mid + Vector3.UP * (box.end.y + 0.7 + 0.15 + 0.1))
		await _car_at(tag + " under a low roof", Transform3D(way, mid + up), ["vehicle_accelerate"], 80)
		roof.queue_free()
		if id in ["VH_Sedan_01", "VH_Van_01"]:
			await _look_around(tag, crossing)
			await until(func(): return streamer.settled(), 20.0)
		# what he sees of the road: the ground 20 m ahead is in the picture and not hidden by his own car
		await _set_car(crossing)
		await until(func(): return streamer.settled(), 20.0)
		await frames(30)
		var road := crossing.origin + Vector3.BACK * 20.0
		var cam := car.chase_camera
		var hit := ray(cam.global_position, road + Vector3.UP * 0.3, 8)
		check(cam.is_position_in_frustum(road) and hit.is_empty(), "%s: he sees the road over the roof (lens %.2f m high, roof %.2f m)" % [
			tag, cam.global_position.y - car.global_position.y, box.end.y])
		# getting out beside the wall: not one frame from the wrong place
		await _set_car(_free(way, wall + n * (wide + 1.3) + up, n))
		await until(func(): return streamer.settled(), 20.0)
		place = tag + " he gets out at the wall"
		watch = func() -> void:
			audit_car()
			audit_foot()
		Input.action_press("enter_vehicle")
		await frames(2)
		Input.action_release("enter_vehicle")
		await until(func(): return p.vehicle == null, 4.0)
		await frames(20)
		watch = Callable()
		verdict(place)
		await _leave()
	await _plane(mid_of(wall, n), way)

## Looking around at the wheel: the stick turns the lens round the car, it stays while he stands, and swings back once he drives.
func _look_around(tag: String, xf: Transform3D) -> void:
	await _set_car(xf)
	place = tag + " looks around"
	watch = audit_car
	var cam := car.chase_camera
	var behind := func() -> float:
		var f := -cam.global_basis.z
		return rad_to_deg(Vector2(f.x, f.z).angle_to(Vector2(car.global_basis.z.x, car.global_basis.z.z)))
	Input.action_press("look_right", 1.0)
	await frames(45)
	Input.action_release("look_right")
	var turned: float = behind.call()
	await frames(150)
	var stayed: float = behind.call()
	Input.action_press("look_left", 1.0)       # over to the other side
	await frames(90)
	Input.action_release("look_left")
	Input.action_press("look_down", 1.0)
	await frames(60)
	Input.action_release("look_down")
	var high := cam.global_position.y - car.global_position.y
	Input.action_press("look_right", 1.0)
	await frames(125)              # all the way round
	Input.action_release("look_right")
	Input.action_press("vehicle_accelerate")
	await until(func(): return car.forward_speed > 4.0, 6.0)
	await frames(150)
	release_all()
	var back: float = behind.call()
	watch = Callable()
	verdict(place)
	check(absf(turned) > 60.0 and absf(stayed - turned) < 4.0, "%s: the stick turns the lens %.0f deg round the car and it stays there (%.0f)" % [tag, turned, stayed])
	check(high > 4.0 and absf(back) < 6.0, "%s: up to %.1f m high; driving brings it back behind him (%.1f deg)" % [tag, high, back])
	rig.require_mouse_capture = false
	for px: float in [300.0, -300.0]:
		var from: float = behind.call()
		var ev := InputEventMouseMotion.new()
		ev.relative = Vector2(px, 0)
		root.push_input(ev)
		await frames(3)
		turned = rad_to_deg(angle_difference(deg_to_rad(from), deg_to_rad(behind.call())))
	rig.require_mouse_capture = true
	check(absf(absf(turned) - rad_to_deg(300 * rig.mouse_sensitivity)) < 6.0, "%s: the mouse turns it too (%.0f deg)" % [tag, turned])

func mid_of(wall: Vector3, n: Vector3) -> Vector3:
	return wall + n * 9.0

func _plane(at: Vector3, way: Basis) -> void:
	var plane: Aircraft = null
	for v in get_nodes_in_group(&"aircraft"):
		plane = v as Aircraft
	var made := plane == null
	if made:
		plane = Aircraft.new()
		w.vehicles_root.add_child(plane)
	var home := plane.global_transform
	plane.global_transform = Transform3D(way, at + Vector3.UP * 0.2)
	plane.yaw = plane.rotation.y
	var b := _wall(Vector3(16, 9, 0.4), at - way.z * 5.5 + Vector3.UP * 4.5, atan2(way.z.x, way.z.z))
	await frames(10)
	plane.enter(p)
	place = "%s plane, its tail to a wall" % w.city
	await frames(5)
	watch = func() -> void:
		audit(plane.get_node("ChaseCamera"), plane.global_transform * Vector3(0, 1.4, 0), [plane.get_rid()])
	await frames(30)
	Input.action_press("sprint")
	await frames(120)
	release_all()
	watch = Callable()
	verdict(place)
	b.queue_free()
	plane.reset_on_runway(home)
	await frames(5)
	if made:
		plane.queue_free()

# --- the garage of Dead Drop (live finds F-5-2, F-5-4) ----------------------------

func _garage() -> void:
	var level := (load("res://Scenes/Levels/LA_CallowayAve.tscn") as PackedScene).instantiate()
	root.add_child(level)
	await frames(30)
	p = level.get_node("Player") as PlayerController
	rig = p.camera_rig
	(p.get_node("Health") as DamageReceiver).invulnerable = true
	for n in get_nodes_in_group(&"npc") + get_nodes_in_group(&"enemies"):
		(n as Node).queue_free()
	var g := (level.find_child("Bldg_GarageM01", true, false) as Node3D).global_position
	var inner := AABB(g + Vector3(-4.7, -0.5, -3.8), Vector3(9.4, 6.0, 7.6))
	# every spot of the floor where he fits, 1.2 m apart and 0.4 m off the walls; the flank door is in the +Z wall
	var spots := 0
	var left := 0
	var out := [0, ""]
	for x: float in [-3.0, -2.0, -0.8, 0.6, 2.0, 3.3, 4.35]:
		for z: float in [-3.4, -1.2, 1.0, 2.6, 3.4]:
			var at := g + Vector3(x, 0.2, z)
			var q := PhysicsShapeQueryParameters3D.new()
			var s := CylinderShape3D.new()
			s.radius = 0.36
			s.height = 1.6
			q.shape = s
			q.transform.origin = at + Vector3.UP * 0.95
			q.collision_mask = SOLID
			if not space().intersect_shape(q, 1).is_empty():
				continue
			spots += 1
			place = "M01 garage %.1f / %.1f" % [x, z]
			watch = Callable()
			put(at)
			await frames(15)
			# the outside only shows through an open door: the straight line from his head to the lens leaves by one
			watch = func() -> void:
				audit_foot()
				if inner.has_point(p.global_position + Vector3.UP) and not inner.has_point(rig.camera.global_position):
					out[0] += 1
					out[1] = place
			var had := failures.size()
			await sweep()
			watch = Callable()
			verdict(place)
			left += int(failures.size() > had)
	# as in the live play: he walks up to a wall, stays there with his shoulder on it and turns round with the stick
	for way: Array in [["back wall", Vector3(2.9, 0.2, 0.9), Vector3.RIGHT], ["back wall, corner", Vector3(3.9, 0.2, 1.8), Vector3(0.7, 0, 1)],
			["door wall", Vector3(0.6, 0.2, 2.2), Vector3.BACK], ["open side door", Vector3(-1.0, 0.2, 2.6), Vector3(-0.35, 0, 1)]]:
		for shoulder in 2:
			for turn: String in ["look_left", "look_right"]:
				place = "M01 garage, he turns round at the %s, %s, %s shoulder" % [way[0], turn, "right" if rig.shoulder_side > 0.0 else "left"]
				watch = Callable()
				put(g + way[1])
				rig.set_yaw(yaw_to(way[2]))
				set_pitch(-8.0)
				Input.action_press("move_forward")
				await frames(75)
				Input.action_release("move_forward")
				for aiming in [false, true]:
					if aiming:
						Input.action_press("aim")
						await frames(20)
					watch = audit_foot
					Input.action_press(turn, 1.0)
					await frames(130 if not aiming else 210)
					Input.action_release(turn)
					Input.action_release("aim")
					await frames(20)
				watch = Callable()
				verdict(place)
			rig.swap_shoulder()
	check(spots >= 8, "M01 garage: %d spots measured, %d of them bad" % [spots, left])
	print("[CLIP] garage: %d frames with the lens outside, seen through a door (last at %s)" % out)
	watch = Callable()
	release_all()
	level.queue_free()
	await frames(5)

# --- run --------------------------------------------------------------------------

func _run() -> void:
	print("[GPTEST] == the camera stays out of walls, cars and people (T-CAM-01), sabotage '%s'" % OS.get_environment("UW_CAMERA_SABOTAGE"))
	if OS.get_environment("UW_CLIP_CITY") in ["", "M01"] and wants("foot"):
		await _garage()
	for city: String in ["LA", "NY"]:
		if OS.get_environment("UW_CLIP_CITY") not in ["", city]:
			continue
		w = (load("res://Scenes/World/%s_World.tscn" % city) as PackedScene).instantiate() as WorldRoot
		w.save_slot = ""
		root.add_child(w)
		await frames(60)
		p = w.player
		rig = p.camera_rig
		streamer = w.get_node("WorldStreamer") as WorldStreamer
		(p.get_node("Health") as DamageReceiver).invulnerable = true
		(w.get_node("Traffic") as TrafficSystem).suspended = true
		(w.get_node("Pedestrians") as PedestrianSystem).max_peds = 0
		for npc in (w.get_node("Pedestrians") as PedestrianSystem).alive():
			(npc as Node).queue_free()
		for other in ["WorldHUD", "HUD", "Barks", "SideJobs", "Weather", "StreetEncounters", "Pickups", "CityMap", "WorldAudio", "TimeOfDay"]:
			if w.has_node(other):
				w.get_node(other).process_mode = Node.PROCESS_MODE_DISABLED      # nothing here looks at them
		await until(func(): return streamer.settled(), 20.0)
		if wants("motion"):
			await _motion()
		if wants("people"):
			await _people()
		if wants("foot"):
			await _foot()
		if wants("car"):
			await _cars()
		watch = Callable()
		release_all()
		w.queue_free()
		await frames(5)
	print("[CLIP] TOTAL frames %d, inside %d, behind %d, places %d, places failed %d" % [total.x, total.y, total.z, bad.size(),
		bad.values().filter(func(e): return e.inside + e.behind + e.half > 0).size()])
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)
