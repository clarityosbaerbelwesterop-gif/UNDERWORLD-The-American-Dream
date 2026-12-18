# UNDERWORLD - weather for the open world (T-OW-07): clear spells and rain showers.
# Rain = the FX_Rain particles riding with the camera, a wet film on the streets (MaterialPass.wet:
# darker, glossier asphalt and concrete; the shared street materials + every kit material under the
# loaded cells), more fog and a dimmer key light (through TimeOfDay), slower traffic, fewer people
# outside and a few remarks. NY rains more often than LA. Wet streets dry slowly after a shower.
class_name Weather
extends Node

signal rain_changed(raining: bool)

@export var rain_chance := {"LA": 0.15, "NY": 0.45}
@export var spell_seconds := Vector2(240.0, 540.0)    # clear spell length (real seconds)
@export var shower_seconds := Vector2(120.0, 260.0)
@export var ramp_seconds := 25.0
@export var dry_seconds := 120.0
const RAIN := "res://Scenes/FX/FX_Rain.tscn"

var intensity := 0.0          # 0..1 rain now
var target := 0.0
var wetness := 0.0
var raining := false
var rng := RandomNumberGenerator.new()
var _left := 0.0
var _fx: Node3D
var _parts: Array = []
var _world: WorldRoot
var _wet_applied := -1.0
var _wet_t := 0.0
var _street_mats: Array = []
var _base_peds := -1
var _base_cruise := -1.0

static func sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_WEATHER_SABOTAGE").strip_edges() == "1"

func _ready() -> void:
	rng.seed = 1984
	_world = WorldRoot.of(self)
	if _world == null:
		return
	_left = rng.randf_range(spell_seconds.x, spell_seconds.y)
	for n in ["M_World_Asphalt.tres", "M_World_Concrete.tres"]:
		var p: String = WorldLayout.cell_dir() + "Shared/" + String(n)
		if ResourceLoader.exists(p):
			_street_mats.append(load(p))
	if ResourceLoader.exists(RAIN):
		_fx = (load(RAIN) as PackedScene).instantiate() as Node3D
		_fx.name = "RainFX"
		_world.add_child.call_deferred(_fx)
		for c in _fx.find_children("*", "GPUParticles3D", true, false):
			_parts.append(c)
			(c as GPUParticles3D).emitting = false

## Start (amount > 0) or stop (0) a shower now; tests and story beats use this.
func set_rain(amount: float) -> void:
	target = clampf(amount, 0.0, 1.0)
	_left = rng.randf_range(shower_seconds.x, shower_seconds.y) if target > 0.0 else rng.randf_range(spell_seconds.x, spell_seconds.y)

func _process(delta: float) -> void:
	if _world == null or sabotage():
		return
	_left -= delta
	if _left <= 0.0:
		if target > 0.0:
			set_rain(0.0)
		elif rng.randf() < float(rain_chance.get(WorldLayout.city, 0.2)):
			set_rain(rng.randf_range(0.55, 1.0))
		else:
			_left = rng.randf_range(spell_seconds.x, spell_seconds.y)
	intensity = move_toward(intensity, target, delta / ramp_seconds)
	if intensity > 0.05:
		wetness = minf(1.0, wetness + delta / ramp_seconds * intensity)
	else:
		wetness = maxf(0.0, wetness - delta / dry_seconds)
	var now := intensity > 0.05
	if now != raining:
		raining = now
		rain_changed.emit(raining)
		var barks := _world.get_node_or_null("Barks")
		if raining and barks != null and barks.has_method("say_line"):
			barks.say_line("Jason", "rain")
	_update_fx()
	_update_world()
	_wet_t -= delta
	if _wet_t <= 0.0 and absf(wetness - _wet_applied) > 0.02:
		_wet_t = 2.0
		apply_wetness()

func _update_fx() -> void:
	if _fx == null or not _fx.is_inside_tree():
		return
	var cam := _world.get_viewport().get_camera_3d()
	var at := cam.global_position if cam != null else _world.focus_position()
	_fx.global_position = at + Vector3(0, 10.0, 0)
	for p in _parts:
		var gp := p as GPUParticles3D
		gp.emitting = intensity > 0.05
		gp.amount_ratio = clampf(intensity, 0.05, 1.0)

func _update_world() -> void:
	var tod := _world.get_node_or_null("TimeOfDay") as TimeOfDay
	if tod != null:
		tod.weather_light = 1.0 - 0.55 * intensity
		tod.weather_fog = 1.0 + 1.6 * intensity
	var tr := _world.get_node_or_null("Traffic") as TrafficSystem
	if tr != null:
		if _base_cruise < 0.0:
			_base_cruise = tr.cruise_speed
		tr.cruise_speed = _base_cruise * (1.0 - 0.25 * intensity)
	var ps := _world.get_node_or_null("Pedestrians") as PedestrianSystem
	if ps != null:
		if _base_peds < 0:
			_base_peds = ps.max_peds
		ps.max_peds = int(round(_base_peds * (1.0 - 0.45 * intensity)))

## Wet film on the shared street materials + every road / concrete material in the loaded cells.
func apply_wetness() -> void:
	_wet_applied = wetness
	for m in _street_mats:
		MaterialPass.wet(m as StandardMaterial3D, wetness)
	var st := _world.get_node_or_null("WorldStreamer") as WorldStreamer
	if st != null:
		st.street_surfaces.set_wetness(wetness)
		MaterialPass.set_wetness(st, wetness)
