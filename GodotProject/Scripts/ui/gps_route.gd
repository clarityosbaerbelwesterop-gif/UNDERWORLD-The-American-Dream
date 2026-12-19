## T-UI-05: road guidance on the complete, two-way WorldLayout grid shared by LA and Brooklyn.
## Only the solid road section is cached, in world XZ metres. The HUD draws the actual approach
## and destination separately: a sidewalk, lot or countryside target is not a new street.
class_name GPSRoute
extends RefCounted

const MOVE_M := 6.0    # less than the player arrow at either zoom
const TARGET_M := 1.0  # ignore vibration of parked mission vehicles

var road := PackedVector2Array()
var revisions := 0
var _city := ""
var _origin := Vector2.ZERO
var _goal := Vector2.ZERO
var _shortcut := OS.is_debug_build() and OS.get_environment("UW_GPS_SABOTAGE") == "shortcut"

func clear() -> void:
	_city = ""
	road.clear()

func update(origin: Vector2, goal: Vector2) -> void:
	if _city == WorldLayout.city and _origin.distance_squared_to(origin) < MOVE_M * MOVE_M \
			and _goal.distance_squared_to(goal) < TARGET_M * TARGET_M:
		return
	_city = WorldLayout.city
	_origin = origin
	_goal = goal
	revisions += 1
	road.clear()
	var a := snap(origin)
	var b := snap(goal)
	# On the final approach (e.g. beyond the western edge at the farm), don't send the
	# player all the way back to the city when the destination is already closer.
	if origin.distance_to(goal) < maxf(origin.distance_to(a), goal.distance_to(b)):
		return
	road.append(a)
	if not _shortcut:
		_turns(a, b)
	_append(b)

static func _nearest(v: float) -> float:
	var index := roundi((v - WorldLayout.ORIGIN) / WorldLayout.PITCH)
	return WorldLayout.road_coord(clampi(index, 0, WorldLayout.ROADS - 1))

## Snap to a road segment, not an intersection: two addresses on the same block can
## be reached directly. Points outside the district meet the outermost road first.
static func snap(p: Vector2) -> Vector2:
	var edge_min := WorldLayout.road_coord(0)
	var edge_max := WorldLayout.road_coord(WorldLayout.ROADS - 1)
	var q := p.clamp(Vector2(edge_min, edge_min), Vector2(edge_max, edge_max))
	var cross := Vector2(_nearest(q.x), _nearest(q.y))
	return Vector2(cross.x, q.y) if absf(cross.x - q.x) <= absf(cross.y - q.y) else Vector2(q.x, cross.y)

## At most two turns. Perpendicular roads meet directly. On parallel roads choose the
## last crossing before the destination to keep the turn stable while approaching it.
## If neither adjacent crossing lies between the two addresses, minimise the detour.
static func _crossing(start: float, end: float) -> float:
	var near_end := _nearest(end)
	if absf(end - start) < WorldLayout.PITCH:
		return _nearest((start + end) * 0.5)
	if (near_end - end) * (end - start) > 0.0:
		return near_end - signf(end - start) * WorldLayout.PITCH
	return near_end

func _turns(a: Vector2, b: Vector2) -> void:
	var a_ns := a.x == _nearest(a.x)
	var b_ns := b.x == _nearest(b.x)
	if a_ns != b_ns:
		_append(Vector2(a.x, b.y) if a_ns else Vector2(b.x, a.y))
	elif a_ns and a.x != b.x:
		var z := _crossing(a.y, b.y)
		_append(Vector2(a.x, z))
		_append(Vector2(b.x, z))
	elif not a_ns and a.y != b.y:
		var x := _crossing(a.x, b.x)
		_append(Vector2(x, a.y))
		_append(Vector2(x, b.y))

func _append(p: Vector2) -> void:
	if p != road[-1]:
		road.append(p)
