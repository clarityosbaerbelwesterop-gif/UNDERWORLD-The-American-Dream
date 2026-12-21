# UNDERWORLD - patrol / ambient walk route (T-AI-01/02): the Marker3D children in order.
class_name NPCRoute
extends Node3D

@export var loop := true

# Keep the ordered nodes, never their positions. A marker or the whole route can move.
# Lazy rebuild avoids walking the growing list for every add_child during street spawns.
var _markers: Array[Node3D] = []
var _dirty := true

func _notification(what: int) -> void:
	if what == NOTIFICATION_CHILD_ORDER_CHANGED:
		_dirty = true

func _refresh() -> void:
	if not _dirty:
		return
	_markers.clear()
	for c in get_children():
		if c is Node3D:
			_markers.append(c)
	if OS.is_debug_build() and OS.get_environment("UW_NPC_ROUTE_SABOTAGE") == "reverse":
		_markers.reverse()
	_dirty = false

func marker_at(i: int) -> Node3D:
	_refresh()
	return null if _markers.is_empty() else _markers[posmod(i, _markers.size())]

func get_points() -> Array[Vector3]:
	_refresh()
	var pts: Array[Vector3] = []
	for marker in _markers:
		pts.append(marker.global_position)
	return pts

func next_index(i: int) -> int:
	_refresh()
	var n := _markers.size()
	if n == 0:
		return 0
	return (i + 1) % n
