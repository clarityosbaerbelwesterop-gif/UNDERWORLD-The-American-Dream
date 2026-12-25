## T-MIS-08 - the film moments between the conversations: the raid seen from the street, the police in front
## of the bank, headlights on the farm road. A list of camera moves in the mission data ("shots" of an
## objective), played when the objective starts, with the cinema bars on and nobody able to hurt Jason.
## Any key that means "play" ends it on the spot, keys held since before do not count.
##   {"eye": P, "at": P, "eye_to": P, "at_to": P, "sec": 3.0, "fov": 38}
##   P = [x, y, z] in the city, or ["Node", dx, dy, dz] next to someone of the mission set ("Jason" = the player)
## Negative controls (debug builds): UW_SHOTS_SABOTAGE=stuck never ends, =blind takes a camera inside a wall.
class_name StoryShots
extends Node

signal finished

const MASK := 1                        # World
const FROM := 0.35                     # seconds before a key counts
var world: WorldRoot
var stage: Node3D
var shots: Array = []
var cam: Camera3D
var index := -1
var skipped := false
var _at := 0.0
var _all := 0.0
var _a := [Vector3.ZERO, Vector3.ZERO]
var _b := [Vector3.ZERO, Vector3.ZERO]
var _held := {}
var _was_safe := false
var _was_input := true
var _car: Vehicle

static func roll(w: WorldRoot, set_root: Node3D, list: Array) -> StoryShots:
	var s := StoryShots.new()
	s.name = "StoryShots"
	s.world = w
	s.stage = set_root
	s.shots = list
	w.add_child(s)
	return s

static func _sabotage(what: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_SHOTS_SABOTAGE") == what

func _ready() -> void:
	process_physics_priority = 100     # after everybody has moved
	var p := world.player
	_was_safe = p.health.invulnerable
	_was_input = p.input_enabled
	p.health.invulnerable = true
	p.input_enabled = false
	# the car he sits in waits until the film is over (T-CINE-01)
	_car = p.vehicle as Vehicle
	if _car != null and _car.state == Vehicle.State.EXITING:
		_car.eject_driver()
		_car = null
	if _car != null and not TalkStage.sabotage("loose"):
		_car.hold_for(&"film", true)
	for a in MissionOpening.PLAY:
		_held[a] = InputMap.has_action(a) and Input.is_action_pressed(a)
	WorldMarker.quiet = true
	cam = Camera3D.new()
	cam.name = "ShotCam"
	world.add_child(cam)
	var hud := world.get_node_or_null("WorldHUD") as WorldHUD
	if hud != null:
		hud.set_letterbox(true)
	_next()
	cam.make_current()

func point(p: Variant) -> Vector3:
	if p is Array and p.size() == 4 and p[0] is String:
		var who: Node3D = world.player if p[0] == "Jason" else (stage.get_node_or_null(p[0]) as Node3D if is_instance_valid(stage) else null)
		return (who.global_position if who != null else world.focus_position()) + Vector3(p[1], p[2], p[3])
	return WorldLayout.v3(p)

## The place for the camera: as asked for, or as far out as one can go without a wall in between.
func _free(eye: Vector3, at: Vector3) -> Vector3:
	if _sabotage("blind"):
		return eye
	var q := PhysicsRayQueryParameters3D.create(at, eye, MASK, world.player.get_self_rids())
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	return eye if hit.is_empty() else (hit.position as Vector3) + (at - eye).normalized() * 0.35

func _next() -> void:
	index += 1
	_at = 0.0
	if index >= shots.size():
		finish()
		return
	var s: Dictionary = shots[index]
	cam.fov = float(s.get("fov", 40.0))
	_a = [_free(point(s.eye), point(s.at)), point(s.at)]
	var at_to := point(s.get("at_to", s.at))
	_b = [_free(point(s.get("eye_to", s.eye)), at_to), at_to]
	TalkStage.open()
	var lines := [_a, _b]                              # this shot, and those that follow as far as they are known now
	for k in range(index + 1, shots.size()):
		lines.append([point(shots[k].eye), point(shots[k].at)])
	TalkStage.close_film(world, lines)
	if TalkStage.filming():
		TalkStage.current.clear_now()                  # a cut: nobody saw where they stood
	_place()

func _place() -> void:
	var s: Dictionary = shots[index]
	var t := clampf(_at / maxf(float(s.get("sec", 3.0)), 0.1), 0.0, 1.0)
	t = lerpf(t, smoothstep(0.0, 1.0, t), 0.5)          # starts and stops like a dolly, not like a tween
	var eye := (_a[0] as Vector3).lerp(_b[0], t)
	var at := (_a[1] as Vector3).lerp(_b[1], t)
	# someone the shot looks at may walk: follow half of it
	if shots[index].at is Array and (shots[index].at as Array).size() == 4 and not shots[index].has("at_to"):
		at = at.lerp(point(shots[index].at), 0.5)
	if eye.distance_to(at) > 0.05:
		cam.look_at_from_position(eye, at, Vector3.UP)

func _physics_process(delta: float) -> void:
	if _sabotage("stuck"):
		return
	_at += delta
	_all += delta
	for a in MissionOpening.PLAY:
		if not InputMap.has_action(a):
			continue
		var down := Input.is_action_pressed(a)
		if _held.get(a, false):
			_held[a] = down
		elif down and _all > FROM:
			skipped = true
			finish()
			return
	if _at >= float(shots[index].get("sec", 3.0)):
		_next()
	elif index >= 0:
		_place()

func finish() -> void:
	if is_queued_for_deletion():
		return
	set_physics_process(false)
	_give_back()
	queue_free()
	finished.emit()

func _exit_tree() -> void:
	_give_back()

## At once and only once: the next film or a conversation may begin before this node is gone.
var _given := false
func _give_back() -> void:
	if _given:
		return
	_given = true
	WorldMarker.quiet = false
	TalkStage.open()
	if is_instance_valid(_car):
		_car.hold_for(&"film", false)
	var p := world.player if is_instance_valid(world) else null
	if is_instance_valid(p):
		p.health.invulnerable = _was_safe
		if not p.is_dead():
			p.input_enabled = _was_input or p.vehicle == null     # not "off" because InputGate was still shut (T-MIS-10)
		var v := p.vehicle
		var vc := v.get_node_or_null("ChaseCamera") as Camera3D if v != null else null
		if v != null and "chase_camera" in v and v.chase_camera != null:
			vc = v.chase_camera
		var back := vc if vc != null else p.camera_rig.camera
		if is_instance_valid(cam) and cam.current and back != null and back.is_inside_tree():
			back.make_current()
	if is_instance_valid(cam):
		cam.queue_free()
	var hud := world.get_node_or_null("WorldHUD") as WorldHUD if is_instance_valid(world) else null
	if hud != null and hud.is_inside_tree():
		hud.set_letterbox(false)
