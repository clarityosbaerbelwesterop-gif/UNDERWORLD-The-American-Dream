## T-MIS-09 - what to do next while something has to be brought somewhere in a vehicle. The objective in the data
## says where it goes; this says the step he is at: to a vehicle, load it, get in, drive. One line for the HUD
## and one place for the marker, both from the real state. Knows nothing of a certain mission: every objective
## with `requires_package` has it. The conditions that complete an objective stay in MissionManager.
## Negative control (debug builds only): UW_GUIDE_SABOTAGE=mute  the line of the data and its marker, whatever he does.
class_name MissionGuide
extends RefCounted

const SCAN_EVERY := 10                 ## physics frames between two looks at all vehicles
const HOME := 25.0                     ## metres by which a vehicle of the mission is preferred to a parked one
const STICK := 12.0                    ## metres another one must be nearer before the marker changes over

enum Step { NONE, FIND, LOAD, ON_FOOT, BOARD }

var step := Step.NONE
var car: Vehicle                       ## where the marker leads, null = to the goal of the objective
var _m: MissionManager
var _scan := 0

func _init(manager: MissionManager) -> void:
	_m = manager

static func muted() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_GUIDE_SABOTAGE") == "mute"

func update() -> void:
	_scan -= 1
	step = _step()
	if step == Step.NONE:
		car = null
		_scan = 0
	elif step == Step.LOAD or step == Step.BOARD:
		_scan = 0

func _step() -> Step:
	var obj := _m.current_objective()
	var p := _m.player as PlayerController
	var pkg := _m.package
	if muted() or obj == null or not obj.requires_package or p == null or p.is_dead() or not is_instance_valid(pkg) \
			or not pkg.is_held() or _m._node(obj.target_path) is Vehicle:
		return Step.NONE
	if pkg.is_loaded():
		car = pkg.vehicle as Vehicle
		return Step.NONE if car == null or p.vehicle == car else Step.BOARD
	if p.vehicle != null:
		return Step.NONE
	var door := p.enterable_vehicle() as Vehicle
	if door != null and usable(door):
		car = door
		return Step.LOAD
	if _scan <= 0 or not is_instance_valid(car) or not usable(car):
		_scan = SCAN_EVERY
		_pick(p)
	var goal := _m._node(obj.target_path) as Area3D
	return Step.ON_FOOT if goal != null and goal.overlaps_body(p) and car != null else Step.FIND

## A vehicle he can walk up to and take: nobody in it, on its wheels, not driving off, not in the traffic.
static func usable(v: Vehicle) -> bool:
	return is_instance_valid(v) and v.is_inside_tree() and not v.is_queued_for_deletion() and v.driver == null \
		and v.state == Vehicle.State.IDLE and not v.is_wrecked() and v.linear_velocity.length() < 1.0 \
		and v.global_basis.y.y > 0.7

func _score(v: Vehicle, p: Node3D) -> float:
	return v.global_position.distance_to(p.global_position) - (HOME if v.get_parent() == _m.level else 0.0)

func _pick(p: Node3D) -> void:
	var best: Vehicle = null
	var least := INF
	for n in _m.get_tree().get_nodes_in_group(MissionManager.VEHICLE_GROUP):
		var v := n as Vehicle
		if v == null or v.is_in_group(&"traffic") or CarCrew.of(v) != null or not usable(v):
			continue
		var s := _score(v, p)
		if s < least:
			least = s
			best = v
	if is_instance_valid(car) and usable(car) and best != null and _score(car, p) < least + STICK:
		return
	car = best

## The line for this step, "" = the objective speaks for itself.
func line() -> String:
	if step == Step.NONE:
		return ""
	var what := UWSettings.text("cargo_" + _m.package.kind())
	match step:
		Step.LOAD:
			return UWSettings.text("guide_load") % [what, StoryMissions._control_hint("enter_vehicle")]
		Step.BOARD:
			return UWSettings.text("guide_board") % (what.left(1).to_upper() + what.substr(1))
		Step.ON_FOOT:
			return UWSettings.text("guide_on_foot") % what
	return UWSettings.text("guide_find" if car != null else "guide_none") % what
