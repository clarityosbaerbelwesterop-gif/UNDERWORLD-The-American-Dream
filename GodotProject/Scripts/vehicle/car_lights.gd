## T-VEH-07 - what a car's lamps do: headlamps after dark while somebody drives, tail lamps that flare up under
## the brake, and the light bar of a police car on a call. The lamp glass of every model already exists as its own
## material; here it only changes between a few shared states, so a hundred cars need no material of their own.
## Red and blue take turns, each lamp lights up twice a second: below the three flashes a second that can hurt.
## Negative control: UW_LIGHTS_SABOTAGE=off (debug builds) leaves every lamp as it was.
class_name CarLights
extends Node3D

const DARK := 0.22                     ## TimeOfDay.darkness from which people switch their lamps on
const BEAM_M := 34.0
const BEAM_FADE := 70.0                ## metres from the camera where the beams end (the lamps stay lit)
const TURN := 0.25                     ## seconds one colour of the bar has before the other takes over
const GLOW := {                        ## emission strength per lamp and state
	&"Headlight": {&"off": 0.25, &"on": 7.0},
	&"Taillight": {&"off": 0.08, &"on": 1.3, &"brake": 6.0},
	&"LightRed": {&"off": 0.15, &"on": 11.0},
	&"LightBlue": {&"off": 0.15, &"on": 13.0},
}
const TINT := {&"Taillight": Color(0.95, 0.05, 0.03)}
static var darkness := 0.0             ## set by TimeOfDay
static var _paint := {}                ## [material, state] -> the same lamp in that state

var car: Vehicle
var emergency := false                 ## the bar runs because the story says so
var left_on := false                   ## somebody got out and left the headlamps burning
var lit := false
var braking := false
var bar := &""                         ## &"" | &"LightRed" | &"LightBlue"
var beam: SpotLight3D
var _glass := {}                       ## kind -> [[mesh, surface, material], ...]
var _bar_lamps := {}                   ## kind -> OmniLight3D
var _t := 0.0
var _look := 0.0
var _on_call := false

static func fit(v: Vehicle) -> CarLights:
	if OS.is_debug_build() and OS.get_environment("UW_LIGHTS_SABOTAGE") == "off":
		return null
	var l := CarLights.new()
	l.name = "Lights"
	l.car = v
	v.add_child(l)
	return l

func _ready() -> void:
	_look = randf() * 0.2
	for node in car.model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as BaseMaterial3D
			if mat == null:
				continue
			for kind: StringName in GLOW:
				if mat.resource_name.ends_with(kind):
					if not _glass.has(kind):
						_glass[kind] = []
					_glass[kind].append([mi, i, mat])
	for kind: StringName in _glass:
		_switch(kind, &"off")

func _switch(kind: StringName, state: StringName) -> void:
	for g: Array in _glass.get(kind, []):
		if is_instance_valid(g[0]):
			(g[0] as MeshInstance3D).set_surface_override_material(g[1], _state_of(g[2], kind, state))

static func _state_of(base: BaseMaterial3D, kind: StringName, state: StringName) -> BaseMaterial3D:
	var key := [base, state]
	if not _paint.has(key):
		var m := base.duplicate() as BaseMaterial3D
		if TINT.has(kind) or not m.emission_enabled:
			m.emission = TINT.get(kind, m.albedo_color)
		m.emission_enabled = true
		m.emission_energy_multiplier = GLOW[kind][state]
		_paint[key] = m
	return _paint[key]

func _spot(socket: StringName) -> Vector3:
	var s := car.get_socket(socket)
	return car.global_transform.affine_inverse() * s.global_position if s != null else Vector3(0, 0.7, 2.2)

func _make_beam() -> void:
	beam = SpotLight3D.new()
	beam.name = "Beam"
	var l := _spot(&"SOCKET_Headlight_L")
	var r := _spot(&"SOCKET_Headlight_R") if car.get_socket(&"SOCKET_Headlight_R") != null else l
	beam.position = (l + r) * 0.5 + Vector3(0, 0.05, 0.12)
	beam.rotation = Vector3(deg_to_rad(-3.5), PI, 0.0)          # the car looks along +Z, a lamp along -Z
	beam.spot_range = BEAM_M
	beam.spot_angle = 36.0
	beam.spot_angle_attenuation = 1.4
	beam.light_energy = 7.0
	beam.light_color = Color(1.0, 0.93, 0.80)
	beam.light_specular = 0.6
	beam.shadow_enabled = false
	beam.distance_fade_enabled = true
	beam.distance_fade_begin = BEAM_FADE - 20.0
	beam.distance_fade_length = 20.0
	add_child(beam)

func _make_bar() -> void:
	for kind: StringName in [&"LightRed", &"LightBlue"]:
		var o := OmniLight3D.new()
		o.name = String(kind)
		o.light_color = Color(1.0, 0.10, 0.06) if kind == &"LightRed" else Color(0.12, 0.28, 1.0)
		o.omni_range = 16.0
		o.light_energy = 6.0
		o.position = Vector3(0.45 if kind == &"LightRed" else -0.45, 1.85, -0.1)
		o.distance_fade_enabled = true
		o.distance_fade_begin = 80.0
		o.distance_fade_length = 30.0
		o.visible = false
		add_child(o)
		_bar_lamps[kind] = o

func running() -> bool:
	return (car.driver != null or car.control_override) and not car.is_wrecked()

func _process(delta: float) -> void:
	_t += delta
	_look -= delta
	if _look <= 0.0:
		_look = 0.15
		_update()
	if _on_call:
		var want := &"LightRed" if fmod(_t, TURN * 2.0) < TURN else &"LightBlue"
		if want != bar:
			_show_bar(want)
	elif bar != &"":
		_show_bar(&"")

func _update() -> void:
	var on := (running() or left_on) and darkness > DARK
	if on != lit:
		lit = on
		_switch(&"Headlight", &"on" if on else &"off")
		if on and beam == null:
			_make_beam()
		if beam != null:
			beam.visible = on
	if lit and beam != null:
		beam.shadow_enabled = car.driver is PlayerController
	var stop := running() and _stopping()
	_set_tail(&"brake" if stop else (&"on" if lit else &"off"))
	braking = stop
	_on_call = _glass.has(&"LightRed") and not car.is_wrecked() and (emergency or _called())

## Under the brake: the pedal while rolling, or standing at a red light with a foot on it.
func _stopping() -> bool:
	if car.handbrake_input > 0.5 and absf(car.forward_speed) > 1.0:
		return true
	return car.brake_input > 0.05 and car.forward_speed > -0.3

var _tail := &""
func _set_tail(state: StringName) -> void:
	if state != _tail:
		_tail = state
		_switch(&"Taillight", state)

func _called() -> bool:
	if not car.is_in_group(&"police_cars") or car.driver is PlayerController:
		return false
	var w := WorldRoot.of(car)
	var wanted := w.get_node_or_null("Wanted") as WantedSystem if w != null else null
	return wanted != null and wanted.stars > 0

func _show_bar(kind: StringName) -> void:
	bar = kind
	if _bar_lamps.is_empty():
		_make_bar()
	for k: StringName in _bar_lamps:
		(_bar_lamps[k] as OmniLight3D).visible = k == kind
		_switch(k, &"on" if k == kind else &"off")
