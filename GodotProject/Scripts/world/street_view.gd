class_name StreetView
extends RefCounted
## T-OW-11 (C6) - where the player looks. Ambient traffic and pedestrians use it to put street life
## into the picture instead of spreading it evenly around Jason: spawn on and near the street the
## camera looks down, appear close only where nobody can see it (round a corner, beside or behind the
## lens), recycle what is far off the view axis.
## Measured before (Tests/tools/capture_street_life.gd, LA street camera): 10 cars and 18 pedestrians
## alive, but on average 0.9 cars and 2.8 pedestrians in the frame.

## Layer 1 = static world (TD-010): buildings, walls, terrain hide a body, cars and people do not.
const WORLD_MASK := 1

static func camera_of(node: Node) -> Camera3D:
	var vp := node.get_viewport() if node != null and node.is_inside_tree() else null
	return vp.get_camera_3d() if vp != null else null

## True when `p` (the middle of a body) is inside the camera frustum, closer than `max_d`, and at
## least one of four sight lines (middle, 0.7 m higher, 0.8 m to either side) is free of world geometry.
## One line alone is fooled by thin things: a palm trunk or a lamp post blocks it while the person
## behind is plainly visible. Space query: call from _physics_process or after `await physics_frame`.
static func sees(cam: Camera3D, p: Vector3, max_d := 400.0) -> bool:
	if cam == null or not cam.is_inside_tree():
		return false
	var from := cam.global_position
	if from.distance_to(p) > max_d or not cam.is_position_in_frustum(p):
		return false
	var space := cam.get_world_3d().direct_space_state
	var side := (p - from).cross(Vector3.UP)
	side = side.normalized() * 0.8 if side.length_squared() > 0.0001 else Vector3.ZERO
	for q in [p, p + Vector3(0, 0.7, 0), p + side, p - side]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, q, WORLD_MASK))
		if hit.is_empty() or (hit["position"] as Vector3).distance_to(q) < 3.0:
			return true
	return false

## How much a body at `p` adds to the picture, 0..1: 1 on the street the camera looks down, falling
## off with the distance from the view axis (half at ~17 m to the side); behind the lens only close to
## it. With `dir` (its heading): ahead, coming toward the lens counts more than going away; behind,
## only heading into the view counts. Without a camera 1.
static func affinity(cam: Camera3D, p: Vector3, dir := Vector3.ZERO) -> float:
	if cam == null or not cam.is_inside_tree():
		return 1.0
	var f := -cam.global_basis.z
	f.y = 0.0
	if f.length_squared() < 0.0001:
		return 1.0                                      # looking straight down: no axis
	f = f.normalized()
	var v := p - cam.global_position
	v.y = 0.0
	var t := v.dot(f)
	var lat := absf(v.x * f.z - v.z * f.x)
	var along := 0.0 if dir == Vector3.ZERO else Vector3(dir.x, 0.0, dir.z).normalized().dot(f)
	if t > 0.0:      # ahead: coming toward the lens beats driving away
		return exp(-lat / 25.0) * (1.0 if dir == Vector3.ZERO else 0.6 + 0.4 * clampf(-along, 0.0, 1.0))
	var heading := 1.0 if dir == Vector3.ZERO else clampf(along, 0.0, 1.0)
	return exp(-lat / 10.0) * exp(t / 40.0) * heading

## The direction a body should walk to end up in the picture: into the view from behind the lens,
## toward the lens from ahead. ZERO without a camera.
static func walk_dir(cam: Camera3D, p: Vector3) -> Vector3:
	if cam == null or not cam.is_inside_tree():
		return Vector3.ZERO
	var f := -cam.global_basis.z
	f.y = 0.0
	if f.length_squared() < 0.0001:
		return Vector3.ZERO
	f = f.normalized()
	var v := p - cam.global_position
	return f if v.x * f.x + v.z * f.z < 0.0 else -f

## How many of `bodies` (Node3D) the camera sees closer than `max_d`, and the nearest distance.
## `lift` raises the test point from the body origin (feet / chassis) to its middle.
static func count_seen(cam: Camera3D, bodies: Array, lift := 1.0, max_d := 150.0) -> Dictionary:
	var n := 0
	var nearest := INF
	for b in bodies:
		if not is_instance_valid(b):
			continue
		var p := (b as Node3D).global_position + Vector3(0, lift, 0)
		if sees(cam, p, max_d):
			n += 1
			nearest = minf(nearest, cam.global_position.distance_to(p))
	return {"n": n, "nearest": nearest}
