# UNDERWORLD - the rules that keep a gunfight against the player fair (T-GP-06, live QA F-4-7 / F-5-1).
#   1 who opens fire on the player announces himself: his first burst goes past him, near enough to hear and see
#   2 of a whole crew only AIMING_AT_ONCE men aim to hit at the same time, the others fire past him
#   3 distance and a moving player spoil the aim, and staring at him longer does not take that away again
#   4 from FAR on, one man takes at most ONE_MAN of the health within a second, all together ALL_MEN
# 1 to 3 are for gunmen, not for the police (they have their own rules of when to shoot). 4 protects the player from everybody.
# Explosions, fire and blades are not in it. UW_GUNFIGHT_SABOTAGE=nowarn|crowd|nomove|nocap switches one rule off (debug builds).
class_name FairFire
extends RefCounted

const ANNOUNCE_FROM := 5.0       ## m: nearer than this he simply shoots
const AIMING_AT_ONCE := 2
const GRAZE := 0.25              ## share of the damage when a round that was meant to miss finds him all the same
const FAR := 8.0                 ## m
const ONE_MAN := 0.25            ## share of the full health per WINDOW
const ALL_MEN := 0.4
const WINDOW := 1.0              ## s
const FAR_FROM := 12.0           ## m: from here the aim gets worse for good
const FAR_ERROR := 0.8           ## degrees per 10 m beyond it
const POLICE := ["police_patrol", "fbi_tactical"]

static var _aiming := {}         ## shooter id -> until when (s)

static func sabotage(mode: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_GUNFIGHT_SABOTAGE") == mode

static func now() -> float:
	return Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)

static func holds_for(npc: Node, target: Node) -> bool:
	return target is PlayerController and not String(npc.get_meta(&"archetype", "")) in POLICE

## May he aim to hit with the burst he starts now? It keeps his place until the burst is over.
static func take_turn(npc: Node, seconds: float) -> bool:
	if sabotage("crowd"):
		return true
	var t := now()
	for id in _aiming.keys():
		if _aiming[id] <= t or _aiming[id] > t + 60.0 or not is_instance_id_valid(id):
			_aiming.erase(id)
	if _aiming.size() >= AIMING_AT_ONCE and not _aiming.has(npc.get_instance_id()):
		return false
	_aiming[npc.get_instance_id()] = t + seconds
	return true

## Degrees on top of the profile's own error. The profile's focus halves its errors with time; this part stays.
static func extra_error(p: AIProfile, distance: float, speed: float, seen_for: float) -> float:
	if sabotage("nomove"):
		return 0.0
	var focus := lerpf(1.0, p.focus_min_factor, clampf(seen_for / maxf(p.focus_time, 0.01), 0.0, 1.0))
	return p.aim_error_moving_target * clampf(speed / 3.5, 0.0, 1.5) * (1.0 - focus) \
		+ maxf(distance - FAR_FROM, 0.0) / 10.0 * FAR_ERROR

## A round out of the gun in his hand (not his grenade, not a fire he laid).
static func is_gunfire(info: DamageInfo) -> bool:
	var npc := info.source as NPCController
	return npc != null and npc.weapon != null and npc.weapon.data != null and not npc.weapon.data.is_melee() and info.weapon_id == npc.weapon.data.id

## A point beside him: wide enough for the gun's own spread, close enough to be heard.
static func past(eye: Vector3, at: Vector3, spread_deg: float, side: float) -> Vector3:
	var away := at - eye
	var right := away.cross(Vector3.UP).normalized()
	return at + right * side * (0.8 + away.length() * tan(deg_to_rad(spread_deg + 0.5))) + Vector3.UP * 0.25

## What is left of a hit on the player after rule 4. `log` is his own list of [time, shooter id, amount].
static func limit(log: Array, info: DamageInfo, full: float) -> float:
	if sabotage("nocap") or info.distance < FAR or not is_gunfire(info) or info.amount <= 0.0:
		return info.amount
	var t := now()
	var one := 0.0
	var all := 0.0
	for i in range(log.size() - 1, -1, -1):
		if log[i][0] <= t - WINDOW or log[i][0] > t:
			log.remove_at(i)
			continue
		all += log[i][2]
		if log[i][1] == info.source.get_instance_id():
			one += log[i][2]
	var left := minf(info.amount, minf(ONE_MAN * full - one, ALL_MEN * full - all))
	left = maxf(left, 0.0)
	log.append([t, info.source.get_instance_id(), left])
	return left
