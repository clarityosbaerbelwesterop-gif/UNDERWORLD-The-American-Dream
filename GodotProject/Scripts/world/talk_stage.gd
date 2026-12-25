## T-CINE-01 - the stage of a filmed talk or film moment: the ground between the people who speak, the sight lines of
## the lens and a margin. While it is closed no passer-by and no traffic car comes in; whoever is on it walks or drives
## off, and nobody new appears there. Nobody is ever taken away in view.
##   StoryMissions keeps passers-by off the mark before he gets there (keep_free), closes the stage for the talk
##   (close_talk) and opens it again; StoryShots closes one for its low lenses (close_film).
##   PedestrianSystem, NPCController, TrafficSystem, TrafficPilot and BarkSystem ask it.
## Negative controls (debug builds): UW_STAGE_SABOTAGE = open (no stage) | back (the lens takes whoever it can see) |
## loose (a film leaves his car alone) | curtain (talks run behind the black) | mark (nobody is brought to his place) |
## foot (Arrival ends without the car). See Tests/test_talk_stage.gd.
class_name TalkStage
extends RefCounted

const MARGIN := 1.3               # m round the hull of people and lenses
const MARK := 5.0                 # m round somebody he is about to talk to
const BEHIND := 2.0               # m of ground behind a head that the lens shows
const LOW := 4.0                  # m; a lens above the street has nobody walk in front of it
const REACH := 9.0                # m in front of a low film lens
const OFF_SPEED := 2.3            # m/s, a brisk walk

static var current: TalkStage

var world: WorldRoot
var live := false                 # being filmed: cars and remarks stay out too
var areas: Array[PackedVector2Array] = []
var _exits := {}                  # passer-by -> [where he leaves the stage, tick, where he was then, tries that led nowhere]

static func sabotage(what: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_STAGE_SABOTAGE") == what

static func on() -> bool:
	return current != null and is_instance_valid(current.world) and current.world.is_inside_tree()

static func filming() -> bool:
	return on() and current.live

static func open() -> void:
	current = null

static func _close(w: WorldRoot, what: Array[PackedVector2Array], filmed: bool) -> void:
	if sabotage("open"):
		return
	var s := TalkStage.new()
	s.world = w
	s.live = filmed
	s.areas = what
	current = s

static func _hull(points: PackedVector2Array) -> PackedVector2Array:
	var around := PackedVector2Array()
	for p in points:
		for k in 8:
			around.append(p + Vector2.from_angle(TAU * k / 8.0) * MARGIN)
	return Geometry2D.convex_hull(around)

static func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

## Somebody waits for him there: the passers-by leave him alone.
static func keep_free(w: WorldRoot, at: Vector3) -> void:
	if filming() or on() and not current.areas.is_empty() and Geometry2D.is_point_in_polygon(flat(at), current.areas[0]):
		return
	var ring := PackedVector2Array()
	for k in 16:
		ring.append(flat(at) + Vector2.from_angle(TAU * k / 16.0) * MARK)
	_close(w, [ring], false)

## The talk of `a` and `b` (heads), filmed from the places in `lenses`.
static func close_talk(w: WorldRoot, a: Vector3, b: Vector3, lenses: Array) -> void:
	var points := PackedVector2Array([flat(a), flat(b)])
	for lens: Vector3 in lenses:
		points.append(flat(lens))
		for head: Vector3 in [a, b]:
			points.append(flat(head) + (flat(head) - flat(lens)).normalized() * BEHIND)
	_close(w, [_hull(points)], true)

## Film moments: `lines` = [lens, what it looks at]. At a cut nobody has seen where they stood.
static func close_film(w: WorldRoot, lines: Array) -> void:
	var out: Array[PackedVector2Array] = []
	for l: Array in lines:
		var lens: Vector3 = l[0]
		if lens.y > LOW:
			continue
		var way := flat(l[1]) - flat(lens)
		out.append(_hull(PackedVector2Array([flat(lens), flat(lens) + way.limit_length(REACH)])))
	if not out.is_empty():
		_close(w, out, true)

func holds(p: Vector2) -> bool:
	for a in areas:
		if Geometry2D.is_point_in_polygon(p, a):
			return true
	return false

## Any part of the car on the stage?
func holds_car(v: Vehicle) -> bool:
	var s := TrafficPilot.size_of(v)
	var along := flat(v.global_basis.z).normalized()
	var across := TrafficPilot.right_of(along)
	for f: float in [s[0], s[0] * 0.5, 0.0, -s[1] * 0.5, -s[1]]:
		for side: float in [-s[2], s[2]]:
			if holds(flat(v.global_position) + along * f + across * side):
				return true
	return false

## Nothing new appears here: `room` metres round `p` are off the stage.
static func off_limits(p: Vector3, room := 1.0) -> bool:
	if not on():
		return false
	for k in 8:
		if current.holds(flat(p) + Vector2.from_angle(TAU * k / 8.0) * room):
			return true
	return current.holds(flat(p))

# --- people ----------------------------------------------------------------------------------------
func _walkers() -> Array:
	return world.get_tree().get_nodes_in_group(&"pedestrians").filter(
		func(n): return n is NPCController and not n.is_dead() and not n.is_queued_for_deletion() and holds(flat(n.global_position)))

## Still somebody on it who can leave by himself.
func busy() -> bool:
	if not _walkers().is_empty():
		return true
	var t := world.get_node_or_null("Traffic") as TrafficSystem
	return live and t != null and t.active_cars().any(func(c): return c.linear_velocity.length() > 1.0 and holds_car(c))

## The way a passer-by wants to go, bent so that he leaves the stage or stops at its edge.
static func steer(npc: NPCController, want: Vector3) -> Vector3:
	if not on() or not npc.is_in_group(&"pedestrians"):
		return want
	var here := flat(npc.global_position)
	if current.holds(here):
		var to: Vector3 = current._exit_for(npc) - npc.global_position
		to.y = 0.0
		return to.normalized() * maxf(OFF_SPEED, want.length())
	current._exits.erase(npc)
	if want.length() < 0.05 or not current.holds(here + flat(want).normalized() * 0.6):
		return want
	if npc.get_state() != "flee":
		return Vector3.ZERO                          # he waits until they are done
	for k in [40.0, -40.0, 80.0, -80.0, 120.0, -120.0]:
		var round_it := want.rotated(Vector3.UP, deg_to_rad(k))
		if not current.holds(here + flat(round_it).normalized() * 0.6):
			return round_it
	return -want

## The nearest way off the stage: free, level, not between the two who talk, not onto the road if there is another.
func _exit_for(npc: NPCController) -> Vector3:
	var from := npc.global_position
	var bad := []
	if _exits.has(npc):
		var e: Array = _exits[npc]
		if Engine.get_physics_frames() - e[1] < 45:
			return e[0]
		if from.distance_to(e[2]) > 0.5:
			_exits[npc] = [e[0], Engine.get_physics_frames(), from, e[3]]
			return e[0]
		bad = e[3] + [e[0]]                          # something holds him up there: another way
	var here := flat(from)
	var space := world.get_world_3d().direct_space_state
	var best := from + npc.get_forward() * 6.0
	var least := INF
	for k in 24:
		var dir := Vector2.from_angle(TAU * k / 24.0)
		var far := 0.5
		while far < 24.0 and holds(here + dir * far):
			far += 0.5
		var to := here + dir * (far + 0.8)
		var goal := Vector3(to.x, from.y, to.y)
		var cost := far
		for up: float in [0.4, 1.0]:                 # his shoulders have to pass, not only his middle
			for wide: float in [-0.35, 0.35]:
				var off := Vector3(-dir.y * wide, up, dir.x * wide)
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from + off, goal + off, 1 | 4 | 8, npc.get_self_rids())).is_empty():
					cost += 15.0
		if bad.any(func(b: Vector3) -> bool: return b.distance_to(goal) < 1.5):
			cost += 100.0
		if absf(TrafficPilot._off(to.x)) < WorldLayout.ROAD_HALF or absf(TrafficPilot._off(to.y)) < WorldLayout.ROAD_HALF:
			cost += 5.0
		if cost < least:
			least = cost
			best = goal
	_exits[npc] = [best, Engine.get_physics_frames(), from, bad]
	return best

## Only behind the black and in the frame of a cut to another camera: whoever is still on it stands beside it.
func clear_now() -> void:
	for npc: NPCController in _walkers():
		npc.global_position = _exit_for(npc) + Vector3(0, 0.1, 0)
		npc.velocity = Vector3.ZERO

# --- cars ------------------------------------------------------------------------------------------
## Metres of his line a driver has left before the stage begins, INF = none ahead or he is on it and drives off.
static func road_left(car: Vehicle, path: PackedVector2Array, from: int, half: float) -> float:
	if not filming() or current.holds(flat(car.global_position)):
		return INF
	if current.holds_car(car):
		return 0.0                                   # his bonnet is on it: he stops there
	for j in range(maxi(from, 0), mini(from + 32, path.size() - 1)):
		var side := TrafficPilot.right_of((path[j + 1] - path[j]).normalized()) * half
		if current.holds(path[j]) or current.holds(path[j] + side) or current.holds(path[j] - side):
			return float(j - from)
	return INF
