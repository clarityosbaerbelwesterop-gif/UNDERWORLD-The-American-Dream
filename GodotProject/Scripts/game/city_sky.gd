## T-LOOK-10 - drives the cloud dome (city_sky.gdshader): colours follow the sun and the sky of the
## current environment, cover follows the weather, stars come out at night. GradedWorld adds one to every
## level, so the story levels, both cities and the title share it.
## UW_SKY_SABOTAGE=empty leaves the sky bare, =stuck ignores the rain.
class_name CitySky
extends MeshInstance3D

const COVER := {"golden_hour": 0.46, "midday": 0.34, "night": 0.40, "ny_night": 0.66, "ny_overcast": 0.92}
const WIND := Vector2(0.0016, 0.0007)
static var _noise: Texture2D

var preset := "golden_hour"
var _env: WorldEnvironment
var _sun: DirectionalLight3D
var _mat: ShaderMaterial
var _drift := Vector2(0.3, 0.1)
var _now := {}

static func attach(env: WorldEnvironment, first: String) -> void:
	if OS.is_debug_build() and OS.get_environment("UW_SKY_SABOTAGE") == "empty":
		return
	var sky := CitySky.new()
	sky.name = "CitySky"
	sky.preset = first
	sky._env = env
	env.add_child(sky)

static func noise_texture() -> Texture2D:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.seed = 77
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.013
		n.fractal_octaves = 4
		var img := n.get_seamless_image(256, 256)
		img.generate_mipmaps()
		_noise = ImageTexture.create_from_image(img)
	return _noise

func _ready() -> void:
	var dome := SphereMesh.new()
	dome.radius = 100.0
	dome.height = 200.0
	dome.radial_segments = 32
	dome.rings = 16
	mesh = dome
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	extra_cull_margin = 16000.0
	ignore_occlusion_culling = true
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://Scripts/game/city_sky.gdshader")
	_mat.render_priority = -120
	_mat.set_shader_parameter("noise", noise_texture())
	material_override = _mat
	_process(0.0)

func _process(delta: float) -> void:
	if not is_instance_valid(_sun):
		for n in _env.get_parent().get_children():
			if n is DirectionalLight3D:
				_sun = n
				break
	var want := target()
	for key: String in want:
		_now[key] = want[key] if not _now.has(key) or delta <= 0.0 else lerp(_now[key], want[key], minf(1.0, delta * 1.5))
		_mat.set_shader_parameter(key, _now[key])
	_drift += WIND * delta
	_mat.set_shader_parameter("drift", _drift)
	if _sun != null:
		_mat.set_shader_parameter("to_sun", _sun.global_basis.z)

## What the sky should look like right now.
func target() -> Dictionary:
	var env := _env.environment
	var colors := env.sky.sky_material as ProceduralSkyMaterial if env != null and env.sky != null else null
	var top := colors.sky_top_color if colors != null else Color(0.3, 0.45, 0.7)
	var low := colors.sky_horizon_color if colors != null else Color(0.8, 0.7, 0.6)
	var clouds := float(COVER.get(preset, 0.45))
	var world := WorldRoot.of(self)
	var night := preset.ends_with("night")
	if world != null:
		var tod := world.get_node_or_null("TimeOfDay") as TimeOfDay
		if tod != null and COVER.has(tod.preset_a) and COVER.has(tod.preset_b):
			clouds = lerpf(COVER[tod.preset_a], COVER[tod.preset_b], tod.blend)
			night = tod.env_preset.ends_with("night")
		var weather := world.get_node_or_null("Weather") as Weather
		if weather != null and not (OS.is_debug_build() and OS.get_environment("UW_SKY_SABOTAGE") == "stuck"):
			clouds = lerpf(clouds, 1.0, clampf(weather.intensity, 0.0, 1.0))
	var energy := clampf(_sun.light_energy, 0.0, 2.2) if _sun != null else 1.0
	var sun := _sun.light_color if _sun != null else Color.WHITE
	var strength := 0.10 if night else clampf(0.35 + energy * 0.42, 0.0, 1.15)
	return {
		"lit": (sun * strength).lerp(low, 0.25),
		"shade": top.lerp(low, 0.45) * (0.8 if not night else 0.9),
		"cover": clouds,
		"stars": 0.9 * (1.0 - clouds * 0.5) if night else 0.0,
	}
