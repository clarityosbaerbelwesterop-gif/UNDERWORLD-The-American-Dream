# UNDERWORLD - day / night cycle for the open world (T-OW-06). Blends between the calibrated
# light presets (SunPreset + ENV_*.tres, T-LOOK-01/02) over a game day:
#   LA: night -> dawn (golden) -> midday -> golden hour -> night
#   NY: night -> overcast day -> night
# The sun's elevation / colour / energy and the environment's ambient, exposure and fog are
# interpolated; the environment resource (with its chapter grade) switches at the halfway point
# of a transition. At night a pool of lights switches on at the streetlights around the player.
class_name TimeOfDay
extends Node

signal hour_changed(hour: int)

@export var day_minutes := 24.0          # real minutes per game day (1 game hour = 1 real minute)
@export var lamp_pool := 14
const KEYS := {
	"LA": [[0.0, "night"], [5.0, "night"], [6.8, "golden_hour"], [10.0, "midday"], [16.0, "midday"],
		[18.6, "golden_hour"], [20.4, "night"], [24.0, "night"]],
	"NY": [[0.0, "ny_night"], [6.0, "ny_night"], [8.0, "ny_overcast"], [17.5, "ny_overcast"], [19.5, "ny_night"], [24.0, "ny_night"]],
}
const START := {"LA": 17.6, "NY": 13.0}

var hour := 17.6
## Set by Weather (T-OW-07): key light multiplier and fog multiplier during rain.
var weather_light := 1.0
var weather_fog := 1.0
var preset_a := ""
var preset_b := ""
var blend := 0.0
var darkness := 0.0
var env_preset := ""
var lamps: Array[OmniLight3D] = []
var _sun: DirectionalLight3D
var _we: WorldEnvironment
var _envs := {}
var _base := {}
var _world: WorldRoot
var _lamp_t := 0.0
var _last_hour := -1
var _haze_x := 1.0

static func sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_TOD_SABOTAGE").strip_edges() == "1"

## Negative control for test_look_haze (T-LOOK-04): UW_HAZE_SABOTAGE=1 (debug builds) brings back the
## old haze, 2.5x the fog density (LA golden hour "Mars", milky New York).
static func haze_sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_HAZE_SABOTAGE").strip_edges() == "1"

func _ready() -> void:
	_world = WorldRoot.of(self)
	if _world == null:
		return
	_sun = _world.get_node_or_null("Lighting/Sun") as DirectionalLight3D
	_we = _world.get_node_or_null("Lighting/WorldEnvironment") as WorldEnvironment
	hour = float(START.get(WorldLayout.city, 17.6))
	_haze_x = 2.5 if haze_sabotage() else 1.0
	for i in lamp_pool:
		var l := OmniLight3D.new()
		l.name = "StreetLamp_%d" % i
		l.light_color = Color(1.0, 0.78, 0.48)
		l.omni_range = 17.0
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.visible = false
		_world.add_child.call_deferred(l)
		lamps.append(l)
	apply()

func keys() -> Array:
	return KEYS.get(WorldLayout.city, KEYS["LA"])

func clock_text() -> String:
	var m := int(fmod(hour, 1.0) * 60.0)
	return "%02d:%02d" % [int(hour) % 24, m]

func set_hour(h: float) -> void:
	hour = fposmod(h, 24.0)
	apply()

func _process(delta: float) -> void:
	if _world == null or sabotage():
		return
	hour = fposmod(hour + delta * 24.0 / (day_minutes * 60.0), 24.0)
	apply()
	_lamp_t -= delta
	if _lamp_t <= 0.0:
		_lamp_t = 1.0
		_place_lamps()
	if int(hour) != _last_hour:
		_last_hour = int(hour)
		hour_changed.emit(_last_hour)

func _base_env(preset: String) -> Environment:
	if not _base.has(preset):
		_base[preset] = SunPreset.environment(preset)
	return _base[preset]

func _graded(preset: String) -> Environment:
	if not _envs.has(preset):
		_envs[preset] = SunPreset.graded_environment(preset)
	return _envs[preset]

func apply() -> void:
	var ks := keys()
	var k := 0
	for i in ks.size() - 1:
		if hour >= float(ks[i][0]) and hour < float(ks[i + 1][0]):
			k = i
			break
	var h0 := float(ks[k][0])
	var h1 := float(ks[k + 1][0])
	preset_a = String(ks[k][1])
	preset_b = String(ks[k + 1][1])
	blend = smoothstep(0.0, 1.0, (hour - h0) / maxf(h1 - h0, 0.001))
	var pa: Array = SunPreset.PRESETS[preset_a]
	var pb: Array = SunPreset.PRESETS[preset_b]
	var elev := lerpf(float(pa[0]), float(pb[0]), blend)
	var energy := lerpf(float(pa[3]), float(pb[3]), blend) * weather_light
	var col := (pa[2] as Color).lerp(pb[2] as Color, blend)
	# the sun travels east -> south -> west by day; the moon keeps its preset azimuth
	var day := hour >= 5.5 and hour <= 20.5
	var az := lerpf(80.0, 280.0, clampf((hour - 6.0) / 13.0, 0.0, 1.0)) if day else float(pa[1])
	darkness = clampf(1.0 - energy / 1.1, 0.0, 1.0) if not day or energy < 0.6 else 0.0
	CarLights.darkness = darkness
	if _world != null:
		var streamer := _world.get_node_or_null("WorldStreamer") as WorldStreamer
		if streamer != null:
			# Use the continuous preset blend. The lamp threshold jumps at dusk.
			var a := 1.0 if preset_a.ends_with("night") else 0.0
			var b := 1.0 if preset_b.ends_with("night") else 0.0
			streamer.windows.set_night(lerpf(a, b, blend))
	if _sun != null:
		_sun.rotation_degrees = Vector3(-elev, az, 0.0)
		_sun.light_color = col
		_sun.light_energy = energy
		_sun.light_specular = lerpf(float(SunPreset.GLINT.get(preset_a, 1.0)), float(SunPreset.GLINT.get(preset_b, 1.0)), blend) * minf(weather_light, 1.0)
	if _we != null:
		var want := preset_a if blend < 0.5 else preset_b
		if want != env_preset:
			env_preset = want
			_we.environment = _graded(want)
			UWSettings.apply_environment(_we.environment)
		var ea := _base_env(preset_a)
		var eb := _base_env(preset_b)
		var e := _we.environment
		if e != null and ea != null and eb != null:
			e.ambient_light_energy = lerpf(ea.ambient_light_energy, eb.ambient_light_energy, blend)
			e.tonemap_exposure = lerpf(ea.tonemap_exposure, eb.tonemap_exposure, blend)
			e.fog_density = lerpf(ea.fog_density, eb.fog_density, blend) * weather_fog * _haze_x

## Night practicals: the pool sits on the streetlights nearest to the player (loaded cells only).
func _place_lamps() -> void:
	var on := darkness > 0.25
	for l in lamps:
		l.visible = on
		l.light_energy = 2.6 * darkness if on else 0.0
	if not on:
		return
	var st := _world.get_node_or_null("WorldStreamer") as WorldStreamer
	if st == null:
		return
	var focus := _world.focus_position()
	var cands: Array = []
	for group in st.streetlights.values():
		for n: Node3D in group:
			if not is_instance_valid(n):
				continue
			var d := n.global_position.distance_squared_to(focus)
			if d < 120.0 * 120.0:
				cands.append([d, n])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	for i in lamps.size():
		if i < cands.size():
			var n := cands[i][1] as Node3D
			lamps[i].global_position = n.global_position + n.global_basis.z * 1.9 + Vector3(0, 6.7, 0)
		else:
			lamps[i].visible = false

func _exit_tree() -> void:
	CarLights.darkness = 0.0           # Calloway Avenue has its own fixed evening light

func lit_lamps() -> int:
	return lamps.filter(func(l): return l.visible and l.light_energy > 0.1).size()
