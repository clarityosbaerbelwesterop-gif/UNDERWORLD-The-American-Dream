# UNDERWORLD - one tracer round (T-FX-02, C3): a glowing streak flying from the muzzle to the hit
# point at a visual speed (a real 900 m/s round would cross 15 m per frame and never be seen), drawn
# with the additive particle shader and turned around its flight axis to face the camera each frame.
class_name FXTracer
extends MeshInstance3D

const SPEED := 380.0          # m/s, readable at 60 fps (6 m per frame)
const LENGTH := 2.4           # streak length in metres (reads as motion blur)
const WIDTH := 0.05
const INTENSITY := 6.0        # HDR, feeds the glow
## Minimum apparent width in radians (~2 px at 1080p): a 5 cm streak is sub-pixel beyond ~15 m, so far
## away the quad widens with distance instead (tracers read as glowing lines at any range).
const MIN_WIDTH_RAD := 0.002
const SHADER := "res://Scripts/fx/spatial_fx_particle_add.gdshader"
const SHEET := "res://Assets/FX/Textures/T_FX_Streak.png"

static var _mat: ShaderMaterial

var from := Vector3.ZERO
var to := Vector3.ZERO
var travelled := 0.0
var _dir := Vector3.FORWARD
var _dist := 0.0

func launch(a: Vector3, b: Vector3) -> void:
	from = a
	to = b
	_dist = a.distance_to(b)
	_dir = (b - a) / maxf(_dist, 0.001)
	name = "FX_Tracer"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := QuadMesh.new()
	q.size = Vector2(WIDTH, LENGTH)
	q.center_offset = Vector3(0, -LENGTH * 0.5, 0)   # origin = head (sheet top), tail trails behind
	q.material = _material()
	mesh = q
	_place()

static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load(SHADER)
		_mat.set_shader_parameter("sheet_texture", load(SHEET))
		_mat.set_shader_parameter("billboard", false)
		_mat.set_shader_parameter("tint_amount", 0.0)
		_mat.set_shader_parameter("intensity", INTENSITY)
	return _mat

func _process(delta: float) -> void:
	travelled += SPEED * delta
	if travelled - LENGTH >= _dist:      # the tail has reached the target
		queue_free()
		return
	_place()

func _place() -> void:
	var head := from + _dir * minf(travelled, _dist)
	var y := _dir
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var to_cam := (cam.global_position - head) if cam != null else Vector3.UP
	var x := y.cross(to_cam)
	if x.length_squared() < 1e-6:
		x = y.cross(Vector3.UP if absf(y.y) < 0.99 else Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	# never draw the tail behind the muzzle: shrink the streak while it leaves the barrel
	var len_now := clampf(travelled, 0.05, LENGTH)
	var w := 1.0
	if cam != null:
		w = maxf(1.0, cam.global_position.distance_to(head) * MIN_WIDTH_RAD / WIDTH)
	global_transform = Transform3D(Basis(x * w, y * (len_now / LENGTH), z), head)
