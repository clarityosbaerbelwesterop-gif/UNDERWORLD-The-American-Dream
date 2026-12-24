## T-VEH-08. Turns what the player's fingers do into what a driver's hands and feet do.
##
## Only the human goes through here. Traffic, racers and story cars use Vehicle.set_controls() and
## are not touched.
##
## A key, a D-pad or the browser stream only knows "nothing" and "everything". For those the steering
## builds up while the key is held (tap = small correction, hold = more lock), runs back to the middle
## when it is let go and crosses over quickly when the other key comes; gas and brake build up too.
## A real stick or trigger is passed on directly, with a response curve and no delay.
## Which of the two it is, is read from the values themselves, because the browser sends its keys as a
## stick that jumps from 0 to full.
##
## For both, full deflection means "as much as this car can use at this speed", not "past the grip".
##
## Reverse: the brake key brakes to a stop, the car stands for a moment, then it backs up slowly and
## gets faster the longer the key is held. Pressed at a standstill it backs up at once. The gas key
## while rolling backwards brakes first and then pulls away forwards.
extends RefCounted

const ROLLING := 0.5         # m/s, below this the car counts as standing
const ANALOG_MEMORY := 1.5   # s a device stays "analog" after an in-between value

## One input channel: tells a jumping key from a travelling stick.
class Channel:
	var value := 0.0
	var digital := true
	var _travel := 0.0       # time left in which a jump still counts as a real stick
	var _jumps := 0          # presses in a row without anything in between: that is a key again
	func read(raw: float, delta: float) -> void:
		var size := absf(raw)
		_travel = maxf(0.0, _travel - delta)
		if size > 0.02 and size < 0.98:
			_travel = ANALOG_MEMORY
			_jumps = 0
			digital = false
		elif size >= 0.98:
			if absf(raw - value) > 0.9:
				_jumps += 1
				digital = digital or _travel <= 0.0 or _jumps > 1
			elif not digital:
				_travel = ANALOG_MEMORY      # a stick held at the stop stays a stick
		value = raw

var steer := 0.0             # -1..1 of the usable lock, + = left
var gas := 0.0               # 0..1 engine forwards
var brake := 0.0             # 0..1 brakes
var back := 0.0              # 0..1 engine backwards
var coasting := false        # both feet off

var _stick := Channel.new()
var _right := Channel.new()
var _left := Channel.new()
var _gas_foot := 0.0
var _brake_foot := 0.0
var _backing := false
var _braked := false         # this press of the brake began while the car rolled forwards
var _stood := 0.0
var _back_time := 0.0

## He steers with a real stick at the moment.
func on_stick() -> bool:
	return not _stick.digital

func reset() -> void:
	steer = 0.0
	gas = 0.0
	brake = 0.0
	back = 0.0
	_gas_foot = 0.0
	_brake_foot = 0.0
	_backing = false
	_braked = false
	_back_time = 0.0

func update(delta: float, data: VehicleData, speed: float) -> void:
	_stick.read(Input.get_axis("move_right", "move_left"), delta)
	_right.read(Input.get_action_strength("vehicle_accelerate"), delta)
	_left.read(Input.get_action_strength("vehicle_brake"), delta)
	_hands(delta, data, speed)
	_feet(delta, data, speed)

func _hands(delta: float, data: VehicleData, speed: float) -> void:
	var raw := _stick.value
	if not _stick.digital:
		steer = signf(raw) * pow(absf(raw), data.stick_curve)
		return
	if raw == 0.0:
		steer = move_toward(steer, 0.0, data.key_steer_return * delta)
		return
	var left := delta
	if steer * raw < 0.0:
		# over the middle first, quicker than winding on
		var cross := minf(left, absf(steer) / data.key_steer_counter)
		steer = move_toward(steer, 0.0, data.key_steer_counter * cross)
		left -= cross
	var v := absf(speed)
	var rate := lerpf(data.key_steer_rate_walk, data.key_steer_rate, clampf((v - 2.0) / 3.0, 0.0, 1.0))
	rate = lerpf(rate, data.key_steer_rate_fast, clampf((v - 5.0) / 15.0, 0.0, 1.0))
	rate *= lerpf(data.key_steer_first, 2.0 - data.key_steer_first, smoothstep(0.05, 0.5, absf(steer)))
	steer = move_toward(steer, signf(raw), rate * left)

func _feet(delta: float, data: VehicleData, speed: float) -> void:
	var walking := 1.0 - clampf((absf(speed) - 3.0) / 6.0, 0.0, 1.0)
	_gas_foot = _press(_gas_foot, _right, lerpf(1.0, data.key_pedal_start, walking), data.key_pedal_time, delta)
	var firm := lerpf(0.85, 0.6, walking)          # a brake key bites sooner than a gas key pushes
	if speed < -ROLLING:
		_gas_foot = maxf(_gas_foot, firm if _right.digital and _right.value > 0.0 else 0.0)
	var braking := _press(_brake_foot, _left, firm, data.key_pedal_time * 0.5, delta)
	if _left.value > 0.0 and _brake_foot == 0.0:
		_braked = speed > ROLLING
		_stood = 0.0
	_brake_foot = braking
	gas = _gas_foot
	brake = 0.0
	back = 0.0
	coasting = _gas_foot == 0.0 and _brake_foot == 0.0
	if _gas_foot > 0.0 and _brake_foot > 0.0:
		brake = _brake_foot          # both pedals: the brake holds against the engine
		_backing = false
		return
	if _gas_foot > 0.0:
		_backing = false
		if speed < -ROLLING:
			gas = 0.0
			brake = _gas_foot
		return
	if _brake_foot == 0.0:
		_backing = false
		_back_time = 0.0
		return
	if not _backing:
		if speed > ROLLING or (_braked and _stood < data.reverse_pause):
			brake = _brake_foot
			if absf(speed) <= ROLLING:
				_stood += delta
			return
		_backing = true
		_back_time = 0.0
	_back_time += delta
	var most := data.reverse_top_speed * _left.value
	if _left.digital:
		most = lerpf(data.reverse_key_speed, data.reverse_top_speed, smoothstep(1.5, 5.0, _back_time))
	back = (minf(1.0, 0.35 + _back_time * 1.1) if _left.digital else _brake_foot) * clampf((most + speed) * 1.2, 0.0, 1.0)

## How far down the pedal is. A key starts at `start` and gets to the floor in `time` seconds.
static func _press(foot: float, pedal: Channel, start: float, time: float, delta: float) -> float:
	if pedal.value <= 0.0:
		return 0.0
	if not pedal.digital:
		return pedal.value
	return minf(1.0, maxf(foot, start) + (delta * (1.0 - start) / maxf(time, 0.01) if foot > 0.0 else 0.0))

## The most the front wheels turn for the player at this speed (degrees): full lock while manoeuvring,
## then only as much as the tyres turn into sideways force.
static func lock_deg(data: VehicleData, wheelbase: float, speed: float, stick := false) -> float:
	var push := data.steer_grip if speed >= 0.0 else data.steer_grip_reverse
	if stick:
		push *= data.stick_reach
	return minf(data.steer_max_deg, rad_to_deg(atan(wheelbase * push / maxf(speed * speed, 0.01))))
