# UNDERWORLD - keeps a lens out of walls, cars and people (T-CAM-01). Shared by the camera on foot
# (CameraRig), the chase camera (ChaseRig) and the plane.
#   reach()   how far a ball the size of the lens gets from a free point towards where the camera wants to be
#   clear()   can the point he looks from see the lens?
#   people()  whoever the lens would stand in fades out and comes back; people never push the camera
# Debug sabotage (UW_CAMERA_SABOTAGE): arm | chase | people | body (old = all four) bring the old faults back, see Tests/test_camera_clip.gd.
class_name LensGuard
extends RefCounted

const SOLID := 1 | 8          # World | Vehicles (TD-010)
const RADIUS := 0.2           # near plane corner at 82 deg, 16:9 = 0.10 m; the rest is room for one frame of traffic
const BACK_OFF := 0.02        # the engine finds the contact by halving; stay this much short of it
const PEOPLE := 4             # Characters
const FADE_FROM := 1.0        # metres from a body's axis where it starts to fade ...
const FADE_GONE := 0.55       # ... and is gone (a body is 0.35 m thick, arms reach out further)

var _ball := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()
var _thread := PhysicsShapeQueryParameters3D.new()
var _crowd := PhysicsShapeQueryParameters3D.new()
var _space: PhysicsDirectSpaceState3D
var _faded := {}              # body -> {GeometryInstance3D: transparency it had}

static var _mode := OS.get_environment("UW_CAMERA_SABOTAGE").strip_edges() if OS.is_debug_build() else ""

static func sabotaged(what: String) -> bool:
	return _mode == what or _mode == "old"

func _init(radius := RADIUS) -> void:
	_ball.radius = radius
	_query.shape = _ball
	_query.collision_mask = SOLID
	var thin := SphereShape3D.new()
	thin.radius = 0.06
	_thread.shape = thin
	_thread.collision_mask = SOLID
	var around := SphereShape3D.new()
	around.radius = FADE_FROM
	_crowd.shape = around
	_crowd.collision_mask = PEOPLE

func begin(world: World3D, skip: Array[RID]) -> void:
	_space = world.direct_space_state
	_query.exclude = skip
	_thread.exclude = skip

## Share of the way 0..1 the lens may go from `from` to `to`. The engine ignores what the ball already touches at
## the start, so the first cast of a chain asks (`wedged`): a car stuck in an awning goes with a thin ball instead.
func reach(from: Vector3, to: Vector3, wedged := false) -> float:
	var way := to - from
	var far := way.length()
	if far < 0.001:
		return 1.0
	var q := _query
	var short := BACK_OFF
	q.transform = Transform3D(Basis.IDENTITY, from)
	if wedged and not _space.intersect_shape(q, 1).is_empty():
		q = _thread
		short = RADIUS
		q.transform = Transform3D(Basis.IDENTITY, from)
		if not _space.intersect_shape(q, 1).is_empty():
			return 0.0
	q.motion = way
	var safe := _space.cast_motion(q)[0]
	if safe >= 1.0:
		return 1.0
	return clampf(safe - short / far, 0.0, 1.0)

## Nothing solid on the line between the two points, nor within 6 cm of it.
func clear(from: Vector3, to: Vector3) -> bool:
	_thread.transform = Transform3D(Basis.IDENTITY, from)
	_thread.motion = to - from
	return _space.cast_motion(_thread)[0] >= 1.0

## Fade whoever stands at the lens. `skip` = bodies that belong to the picture (a passenger).
func people(lens: Vector3, skip: Array = []) -> void:
	if sabotaged("people"):
		return
	var here := {}
	_crowd.transform.origin = lens
	for hit in _space.intersect_shape(_crowd, 8):
		var body := hit.collider as Node3D
		if body == null or body in skip or here.has(body):
			continue
		var d := lens - body.global_position
		var gap := Vector2(Vector2(d.x, d.z).length(), maxf(maxf(-d.y, d.y - 1.8), 0.0)).length()
		var gone := 1.0 - smoothstep(FADE_GONE, FADE_FROM, gap)
		if gone <= 0.0:
			continue
		here[body] = true
		if not _faded.has(body):
			var parts := {}
			for n in body.find_children("*", "GeometryInstance3D", true, false):
				parts[n] = (n as GeometryInstance3D).transparency
			_faded[body] = parts
		for n in _faded[body]:
			if is_instance_valid(n):
				n.transparency = maxf(float(_faded[body][n]), gone)
	for body in _faded.keys():
		if not here.has(body):
			_restore(body)

## Everybody is whole again (another camera took over, the player left).
func release() -> void:
	for body in _faded.keys():
		_restore(body)

func _restore(body: Variant) -> void:
	for n in _faded[body]:
		if is_instance_valid(n):
			n.transparency = _faded[body][n]
	_faded.erase(body)
