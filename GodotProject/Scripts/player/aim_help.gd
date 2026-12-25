# UNDERWORLD - aiming with a gamepad (T-GP-06, live QA F-4-8). Only the stick is changed, never the mouse.
#   curve  while he aims, a small deflection turns more slowly; full deflection stays what it was
#   slow   the stick turns more slowly while the crosshair is on or beside an armed man
#   pull   when he raises the gun near one, the view goes a little of the way towards him, once
# Settings "aim_help": 0 = off (the stick as it always was), 1 = standard.
# UW_GUNFIGHT_SABOTAGE=noassist | nocurve (debug builds).
class_name AimHelp
extends RefCounted

const RANGE := 45.0          ## m
const CURVE := 1.7           ## exponent of the deflection
const SLOW := 0.45           ## share of the turn rate on the target
const BODY := 0.35           ## m, half a man
const BESIDE := 2.0          ## degrees round him in which the slowing fades in
const PULL_CONE := 5.0       ## degrees
const PULL_SHARE := 0.6      ## of the way
const PULL_TIME := 0.2       ## s

var on := true
var pad := false             ## the last thing he looked around with was a stick
var target: NPCController    ## who it helps with right now
var _was_aiming := false
var _pull_left := 0.0
var _pull := Vector2.ZERO

func heard(event: InputEvent) -> void:
	if event is InputEventMouse or event is InputEventKey:
		pad = false
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.45:
		pad = true

## Stick deflection in, stick deflection out.
func stick(rig: CameraRig, raw: Vector2) -> Vector2:
	if raw != Vector2.ZERO:
		pad = true
	target = null
	if not on or not pad or not rig.is_aiming():
		return raw
	var out := raw
	if not FairFire.sabotage("nocurve") and raw != Vector2.ZERO:
		out = raw * pow(minf(raw.length(), 1.0), (CURVE - 1.0) * rig.aim_blend)
	if raw == Vector2.ZERO or FairFire.sabotage("noassist"):
		return out
	var near := _nearest(rig, BESIDE + 3.0)
	if near.is_empty():
		return out
	target = near["who"]
	var beside: float = maxf(near["off"] - near["half"], 0.0)
	return out * lerpf(1.0, lerpf(SLOW, 1.0, smoothstep(0.0, BESIDE, beside)), rig.aim_blend)

## Look input in radians (x right, y up) that he gets for raising the gun near somebody.
func pull(rig: CameraRig, delta: float) -> Vector2:
	var aiming := rig.is_aiming()
	var starts := aiming and not _was_aiming
	_was_aiming = aiming
	if starts and on and pad and not FairFire.sabotage("noassist"):
		_pull_left = PULL_TIME
	if not aiming or _pull_left <= 0.0:
		_pull_left = 0.0
		return Vector2.ZERO
	if starts:
		var near := _nearest(rig, PULL_CONE)
		if near.is_empty():
			_pull_left = 0.0
			return Vector2.ZERO
		_pull = near["way"] * PULL_SHARE
	var step := minf(delta, _pull_left)
	_pull_left -= step
	return _pull * step / PULL_TIME

## The armed man nearest to the crosshair that the lens can see: {who, off (deg), half (deg), way (rad)}.
func _nearest(rig: CameraRig, cone: float) -> Dictionary:
	var ray := rig.get_aim_ray()
	var eye: Vector3 = ray[0]
	var way: Vector3 = ray[1]
	var best := {}
	for n in rig.get_tree().get_nodes_in_group(&"npc"):
		var npc := n as NPCController
		if npc == null or npc.is_dead() or not npc.is_visible_in_tree() or npc.weapon == null or npc is AllyCompanion:
			continue
		var at: Vector3 = npc.global_position + Vector3.UP * (0.8 if npc.is_crouched else 1.2)
		var to := at - eye
		var d := to.length()
		if d > RANGE or d < 1.0 or to.dot(way) <= 0.0:
			continue
		var off := rad_to_deg(way.angle_to(to))
		if off > cone + 1.0 or off >= float(best.get("off", INF)):
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, at, 1 | 8, rig.player.get_self_rids())
		if not rig.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		best = {"who": npc, "off": off, "half": rad_to_deg(atan(BODY / d)),
			"way": Vector2(wrapf(atan2(way.x, way.z) - atan2(to.x, to.z), -PI, PI), asin(clampf(to.y / d, -1, 1)) - asin(clampf(way.y, -1, 1)))}
	return best
