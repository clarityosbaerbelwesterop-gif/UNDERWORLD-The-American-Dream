## T-MIS-07 - films a conversation. Starts on both people, then cuts with every line: over the shoulder
## of the listener onto the speaker, close-ups on short and on last lines, a slow push on long ones. Stays on
## one side of the two (180-degree rule), and never puts a wall, a sign or a pole in front of a face:
## every position is tested and moved in, or to the other side, before it is used.
## Lives on the story camera (StoryMissions.dialogue_cam) and disappears with it.
## UW_TALK_SABOTAGE=still never cuts, =blind takes positions untested.
class_name DialogueDirector
extends Node

enum Shot { BOTH, SHOULDER, CLOSE }
const OPENING := 1.5                   # seconds on both people before the first cut
const MASK := 1 | 4 | 8                # World, people, cars: nobody and nothing in front of a face
const SCREEN_LEAD := 0.13              # the speaker sits off centre, looking into the picture

var cam: Camera3D
var hero: Node3D                       # Jason
var other: Node3D
var shot := Shot.BOTH
var on_hero := false
var cuts := 0
var lines := 0
var total := 0                         # lines of this scene, to know the last one
var side := 1.0
var _time := 0.0
var _since := 0.0
var _hold := 0.0
var _next := {}
var _from := Transform3D.IDENTITY
var _push := 0.0
var _aim := Vector3.ZERO
var _sway := 0.0
var _skip: Array[RID] = []              # the two themselves
var _guard := LensGuard.new()

static func roll(camera: Camera3D, a: Node3D, b: Node3D, line_count: int) -> DialogueDirector:
	var d := DialogueDirector.new()
	d.name = "Director"
	d.cam = camera
	d.hero = a
	d.other = b
	d.total = line_count
	camera.add_child(d)
	return d

func _ready() -> void:
	_sway = randf() * 10.0
	_skip = bodies([hero, other])
	side = pick_side(cam.get_world_3d(), _guard, head_of(hero), head_of(other), _skip)
	_cut(Shot.BOTH, false)
	cuts = 0
	for pair: Array in [[hero, other], [other, hero]]:
		var talk := FaceTalk.of(pair[0])
		if talk != null:
			talk.look_target = head_of(pair[1])

static func bodies(who: Array) -> Array[RID]:
	var out: Array[RID] = []
	for n in who:
		if is_instance_valid(n) and n.has_method("get_self_rids"):
			out.append_array(n.get_self_rids())
	return out

## The side of the two the lens stays on: where it sees them, and off the carriageway if both do.
static func pick_side(world: World3D, guard: LensGuard, a: Vector3, b: Vector3, skip: Array[RID]) -> float:
	var worth := []
	for s: float in [1.0, -1.0]:
		var total := 0.0
		for kind: Array in [[Shot.BOTH, false], [Shot.SHOULDER, false], [Shot.SHOULDER, true], [Shot.CLOSE, false], [Shot.CLOSE, true]]:
			var p := spot(a, b, kind[0], kind[1], s)
			total += clear_way(world, guard, p, skip) * (3.0 if kind[0] == Shot.BOTH else 1.0)
			if kind[0] == Shot.BOTH and (absf(TrafficPilot._off(p.eye.x)) < WorldLayout.ROAD_HALF or absf(TrafficPilot._off(p.eye.z)) < WorldLayout.ROAD_HALF):
				total -= 0.5
		worth.append(total)
	return 1.0 if worth[0] >= worth[1] else -1.0

## Where the lens may stand in this talk (for TalkStage).
static func places(a: Vector3, b: Vector3, on: float) -> Array:
	var out := []
	for kind: Array in [[Shot.BOTH, false], [Shot.SHOULDER, false], [Shot.SHOULDER, true], [Shot.CLOSE, false], [Shot.CLOSE, true]]:
		out.append(spot(a, b, kind[0], kind[1], on).eye)
	return out

func _exit_tree() -> void:
	for who in [hero, other]:
		if is_instance_valid(who) and who.is_inside_tree():
			var talk := FaceTalk.of(who)
			if talk != null:
				talk.leave()

static func head_of(who: Node3D) -> Vector3:
	if not is_instance_valid(who):
		return Vector3.ZERO
	var visible_body: Node3D = who
	for sk: Skeleton3D in visible_body.find_children("*", "Skeleton3D", true, false):
		var i := sk.find_bone("Head")
		if i >= 0:
			return sk.global_transform * (sk.get_bone_global_pose(i).origin + Vector3(0, 0.07, 0))
	return who.global_position + Vector3(0, 1.62, 0)

## A line starts. `hero_speaks` false = the person in front of him.
func line(hero_speaks: bool, text: String, seconds: float) -> void:
	lines += 1
	if text == "" or FaceTalk.sabotage("still"):
		return
	var last := lines >= total
	var kind := Shot.CLOSE if (text.length() < 26 and lines > 1) or (last and total > 1) else Shot.SHOULDER
	_next = {"shot": kind, "hero": hero_speaks, "seconds": seconds}
	_hold = maxf(0.0, OPENING - _time) if lines == 1 and seconds > OPENING + 1.0 else 0.0

func _process(delta: float) -> void:
	if not is_instance_valid(hero) or not is_instance_valid(other):
		return
	_time += delta
	_since += delta
	if not _next.is_empty():
		_hold -= delta
		if _hold <= 0.0:
			var n := _next
			_next = {}
			_cut(n.shot, n.hero)
	_watch(delta)
	# a slow push in, and the hand of whoever holds the camera
	var gone := minf(_since / 7.0, 1.0)
	var at := _from.origin.lerp(_from.origin.move_toward(_aim, _push), smoothstep(0.0, 1.0, gone))
	var t := _time * 0.7 + _sway
	at += _from.basis.x * 0.006 * sin(t * 1.3) + _from.basis.y * 0.005 * sin(t * 1.9 + 1.0)
	cam.global_position = at
	cam.look_at(_aim + _from.basis.x * 0.004 * sin(t * 0.9 + 2.0), Vector3.UP)

## Somebody or something got in front of the face he looks at: another place, at most once a second.
var _hidden := 0.0
func _watch(delta: float) -> void:
	var world := cam.get_world_3d()
	if world == null or FaceTalk.sabotage("blind") or TalkStage.sabotage("open"):
		return
	var free := true
	for who: Node3D in ([hero, other] if shot == Shot.BOTH else [hero if on_hero else other]):
		var to := head_of(who)
		var hit := world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, to, MASK, _skip))
		free = free and (hit.is_empty() or to.distance_to(hit.position) < 0.2)
	_hidden = 0.0 if free else _hidden + delta
	if _hidden > 0.1 and _since > 1.0:
		_hidden = 0.0
		_cut(shot, on_hero)

func _cut(kind: Shot, hero_is_subject: bool) -> void:
	shot = kind
	on_hero = hero_is_subject
	cuts += 1
	_since = 0.0
	var best := _spot(kind, hero_is_subject, side)
	if not FaceTalk.sabotage("blind"):
		# the wanted place first, then nearer, then close-ups of the same person from other angles, last from the other
		# side of the two. Never somebody else: whoever speaks shows his face (T-CINE-01).
		var tries: Array[Dictionary] = [best]
		for closer: float in [0.72, 0.5]:
			tries.append(_spot(kind, hero_is_subject, side, closer))
		if kind == Shot.BOTH:                               # a fence as high as a head: over it
			for up: float in [0.9, 1.5]:
				var high := _spot(kind, hero_is_subject, side, 0.85)
				high.eye += Vector3(0, up, 0)
				tries.append(high)
		if TalkStage.sabotage("back"):
			tries = [_spot(Shot.SHOULDER, not hero_is_subject, side)]
		else:
			for s: float in [side, -side]:
				for turn: float in [0.0, 25.0, 45.0, -15.0]:
					tries.append(_spot(Shot.CLOSE, hero_is_subject, s, 1.0, turn))
					tries.append(_spot(Shot.CLOSE, hero_is_subject, s, 0.6, turn))
			tries.append(_spot(kind, hero_is_subject, -side))
		var most := -1.0
		for option in tries:
			var score := _clear(option)
			if score > most + 0.01:
				most = score
				best = option
			if score >= 1.0:
				break
	cam.fov = best.fov
	_aim = best.aim
	_push = best.push
	_from = Transform3D(Basis.IDENTITY, best.eye).looking_at(best.aim, Vector3.UP)
	cam.global_transform = _from
	_focus(best)

func _spot(kind: Shot, hero_is_subject: bool, on: float, near := 1.0, turn := 0.0) -> Dictionary:
	return spot(head_of(hero), head_of(other), kind, hero_is_subject, on, near, turn)

## `turn` = degrees the lens of a close-up goes further round to the side of the face.
static func spot(hero_at: Vector3, other_at: Vector3, kind: Shot, hero_is_subject: bool, on: float, near := 1.0, turn := 0.0) -> Dictionary:
	var a := other_at if hero_is_subject else hero_at
	var b := hero_at if hero_is_subject else other_at          # the subject
	var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var dir := flat.normalized() if flat.length() > 0.3 else Vector3.BACK
	# the camera stays on the same side of the line between the two, whoever is the subject
	var line_dir := -dir if hero_is_subject else dir
	var right := line_dir.cross(Vector3.UP) * on
	var span := clampf(flat.length(), 0.8, 14.0)
	var eye := Vector3.ZERO
	var aim := b
	var tall := 0.62                                            # metres of picture height at the subject
	var push := 0.12
	match kind:
		Shot.BOTH:
			aim = (a + b) * 0.5 - Vector3(0, 0.22, 0)
			tall = clampf(span * 0.62 + 0.75, 1.5, 6.0)
			eye = aim + right * (1.9 + span * 0.75) * near - line_dir * 0.35 * span + Vector3(0, 0.12, 0)
			push = 0.35
		Shot.SHOULDER:
			if span > 5.5:                                       # too far apart for a shoulder
				eye = b - dir * 2.6 * near + right * 0.75 + Vector3(0, 0.02, 0)
				tall = 1.05
			else:
				eye = a - dir * 1.05 * near + right * 0.47 + Vector3(0, 0.06, 0)
				tall = 0.95
			aim = b - Vector3(0, 0.10, 0)
		Shot.CLOSE:
			eye = b - dir * minf(1.45, span * 0.8) * near + right * 0.52 + Vector3(0, 0.0, 0)
			if turn != 0.0:
				var off := eye - b
				var way := signf(off.cross(right).y)
				eye = b + off.rotated(Vector3.UP, deg_to_rad(turn) * way)
			aim = b - Vector3(0, 0.035, 0)
			tall = 0.50
	var far := eye.distance_to(aim)
	if kind != Shot.BOTH:
		aim += -right * tall * SCREEN_LEAD
	return {"kind": kind, "eye": eye, "aim": aim, "subject": b, "listener": a, "push": minf(push, far * 0.12),
		"fov": clampf(rad_to_deg(2.0 * atan(tall * 0.5 / maxf(far, 0.4))), 14.0, 62.0)}

## 1 = nothing between lens and faces, less = part of the way is free
func _clear(s: Dictionary) -> float:
	return clear_way(cam.get_world_3d(), _guard, s, _skip)

static func clear_way(world: World3D, guard: LensGuard, s: Dictionary, skip: Array[RID]) -> float:
	if world == null:
		return 1.0
	var worst := 1.0
	guard.begin(world, skip)
	var out: Vector3 = (s.eye - s.subject).normalized()
	worst = guard.reach(s.subject + out * 0.3, s.eye, true)       # room for the lens itself
	var targets: Array[Vector3] = [s.subject, s.subject - Vector3(0, 0.25, 0)]
	if s.kind == Shot.BOTH:
		targets.append_array([s.listener, s.listener - Vector3(0, 0.25, 0)])
	for to in targets:
		# from the face to the lens, and a hand's width further: the lens may not touch a wall either
		var way: Vector3 = s.eye - to
		var end: Vector3 = s.eye + way.normalized() * 0.25
		for off: Vector3 in [Vector3.ZERO, Vector3.UP.cross(way).normalized() * 0.09, -Vector3.UP.cross(way).normalized() * 0.09]:
			var hit := world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(to + off, end + off, MASK, skip))
			if hit.is_empty():                             # and the way he is seen: some hulls have one side only
				hit = world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(end + off, to + off, MASK, skip))
			if not hit.is_empty():
				worst = minf(worst, to.distance_to(hit.position) / maxf(way.length() + 0.25, 0.1))
	return worst

func _focus(s: Dictionary) -> void:
	if UWSettings._quality() < 1 or s.kind == Shot.BOTH:
		cam.attributes = null
		return
	var far := (s.eye as Vector3).distance_to(s.subject)
	var lens := CameraAttributesPractical.new()
	lens.dof_blur_far_enabled = true
	lens.dof_blur_far_distance = far + 0.9
	lens.dof_blur_far_transition = 4.0
	lens.dof_blur_amount = 0.07
	cam.attributes = lens
