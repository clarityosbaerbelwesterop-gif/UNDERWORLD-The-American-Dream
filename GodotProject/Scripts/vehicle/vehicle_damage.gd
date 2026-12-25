# UNDERWORLD - what a collision does to a car (T-VEH-09).
#
# Damage comes from CONTACTS the physics engine reports, not from "the speed changed": the closing speed of
# the two bodies along the contact normal, as it was before the solver touched them. So a teleport, a
# checkpoint restore, being put on the ground or a push out of an overlap costs nothing, and the number does
# not depend on the physics tick rate. One crash (all contacts without a pause of EVENT_GAP) costs what its
# hardest contact costs, once, and never more than MAX_SHARE of a full car.
#
# The condition stages below are the same for crashes and bullets; CarFire shows them.
class_name VehicleDamage
extends RefCounted

## What the player sees: nothing / light smoke / dark smoke and a rough, weak engine / engine fire / dead.
enum Stage { SOUND, SMOKING, FAILING, BURNING, DEAD }
const SMOKING_AT := 0.6
const FAILING_AT := 0.4
const BURNING_AT := 0.25

const FEEL_SPEED := 1.5           # m/s closing speed: from here on it is a bump somebody hears
const EVENT_GAP := 0.25           # s without a contact: the next one is a new crash
const MAX_SHARE := 0.35           # of max_health: the most one crash may cost
const SETTLE := 0.4               # s after a teleport in which contacts are not crashes
const LIMP_POWER := 0.6           # engine force left in stage FAILING
const LIMP_PERIOD := 1.3          # s between two misfires ...
const LIMP_CUT := 0.16            # ... each this long
const HELD_AFTER := 0.8           # s under gas without moving against something solid
const HELD_SPEED := 0.4           # m/s
## A speed jump no contact explains (m/s in one tick). Counted, never corrected: the tests want zero.
const JOLT := 4.0

var last_impact := 0.0            # m/s, hardest contact of the running / last crash
var last_cost := 0.0              # health the running / last crash has cost
var jolts := 0
var held := false                 # Jason gives gas (or reverses) and something solid does not let the car go
var _held_time := 0.0
var _car: Vehicle
var _peak := 0.0
var _gap := 99.0
var _settle := SETTLE
var _last_pos := Vector3.INF
var _last_velocity := Vector3.ZERO
var _engine_time := 0.0
var _kicked := false

static func sabotage() -> String:
	return OS.get_environment("UW_VEHDMG_SABOTAGE") if OS.is_debug_build() else ""

func _init(car: Vehicle) -> void:
	_car = car

## The body was given a new speed on purpose: nothing hit it. (A new place is noticed by itself.)
func forgive() -> void:
	_last_velocity = _car.linear_velocity
	_kicked = true

## Once per physics tick, after the engine has solved the last one.
func step(delta: float) -> void:
	var v := _car.linear_velocity
	var pos := _car.global_position
	var dv := (v - _last_velocity).length()
	var speed := maxf(v.length(), _last_velocity.length())
	if not _last_pos.is_finite() or pos.distance_to(_last_pos) > speed * delta * 2.0 + 0.3:
		_settle = SETTLE
	_last_pos = pos
	_last_velocity = v
	_engine_time += delta
	_feel_held(delta)
	if sabotage() == "raw":
		_raw(dv)
		return
	# a car that was really stopped changed its speed: a scrape along a seam in a wall did not
	var hit := minf(_hardest_contact(), dv * 2.0 + 1.0)
	if dv > JOLT + hit * 1.5 and _settle <= 0.0 and not _kicked:
		jolts += 1
	_kicked = false
	_settle -= delta
	if hit <= FEEL_SPEED or _settle > 0.0:
		_gap += delta
		return
	if _gap >= EVENT_GAP:                     # a new crash
		_peak = 0.0
		last_cost = 0.0
	_gap = 0.0
	if hit <= _peak:
		return
	var heard := _peak
	_peak = hit
	last_impact = hit
	var more := maxf(cost(_car.data, hit) - last_cost, 0.0)
	last_cost += more
	if more > 0.0 or hit > heard + 2.0:
		_car.take_damage(more, null, hit)

## Live finding F-3-5: the car stood under full gas at a lamp pole, idling, and nothing said why.
func _feel_held(delta: float) -> void:
	var push := _car.throttle - _car.brake_input
	var now := false
	if absf(push) > 0.4 and _car.driver is PlayerController and _car.linear_velocity.length() < HELD_SPEED \
			and not _car.is_wrecked() and sabotage() != "silent":
		var way := _car.global_basis.z * signf(push)
		var st := PhysicsServer3D.body_get_direct_state(_car.get_rid())
		for i in st.get_contact_count() if st != null else 0:
			now = now or st.get_contact_local_normal(i).dot(way) < -0.5
	_held_time = _held_time + delta if now else 0.0
	if held != (_held_time >= HELD_AFTER):
		held = not held
		_car.held_changed.emit(held)

## Health a contact at this closing speed costs a car (before what the same crash has cost already).
static func cost(data: VehicleData, closing: float) -> float:
	return minf(maxf(closing - data.crash_damage_threshold, 0.0) * data.crash_damage_per_mps, data.max_health * MAX_SHARE)

## Closing speed (m/s) of the hardest contact of the last tick, 0 = nothing touched or it moved apart.
## A light thing counts by its share of the momentum: a bin at 50 km/h is no wall at 50 km/h.
func _hardest_contact() -> float:
	var st := PhysicsServer3D.body_get_direct_state(_car.get_rid())
	if st == null:
		return 0.0
	var best := 0.0
	for i in st.get_contact_count():
		var other := st.get_contact_collider_object(i)
		if other is CharacterBody3D:
			continue                          # people do not dent cars
		var rel := st.get_contact_collider_velocity_at_position(i) - st.get_contact_local_velocity_at_position(i)
		var closing := rel.dot(st.get_contact_local_normal(i))
		if other is RigidBody3D and not (other as RigidBody3D).freeze:
			var m := (other as RigidBody3D).mass
			closing *= minf(1.0, 2.0 * m / (m + _car.mass))
		best = maxf(best, closing)
	return best

## Negative control: the model the players met on 2026-12-24 (any speed jump of a tick over 3 m/s, 40 HP
## per m/s, no limit per crash).
func _raw(dv: float) -> void:
	if dv > 3.0:
		_car.take_damage((dv - 3.0) * 40.0, null, dv)

# --- condition ----------------------------------------------------------------

static func stage_of(car: Vehicle) -> Stage:
	var f := car.health / maxf(car.data.max_health, 1.0)
	if car.health <= 0.0:
		return Stage.DEAD
	if car.is_wrecked():
		return Stage.FAILING                  # a car that is broken by design (the workshop's pickup) stands
	if f <= BURNING_AT:
		return Stage.BURNING
	if f <= FAILING_AT:
		return Stage.FAILING
	return Stage.SMOKING if f <= SMOKING_AT else Stage.SOUND

## The line above the driving controls, "" = nothing to say. Only what the driver has to act on.
static func note(car: Vehicle, german: bool) -> String:
	if car == null or car.damage == null or sabotage() == "silent":
		return ""
	if car.is_wrecked():
		return "Motor tot: Der Wagen fährt nicht mehr." if german else "Engine dead: this car is finished."
	if stage_of(car) == Stage.BURNING:
		return "Motor brennt: raus aus dem Wagen!" if german else "Engine on fire: get out!"
	if car.damage.held:
		return "Etwas blockiert den Wagen." if german else "Something is blocking the car."
	return ""

## Share of the engine force that is left (1 = sound). A rough engine misses a beat now and then.
func power() -> float:
	if sabotage() == "silent" or stage_of(_car) < Stage.FAILING:
		return 1.0
	return 0.0 if misfires() else LIMP_POWER

func misfires() -> bool:
	return stage_of(_car) >= Stage.FAILING and fmod(_engine_time, LIMP_PERIOD) < LIMP_CUT
