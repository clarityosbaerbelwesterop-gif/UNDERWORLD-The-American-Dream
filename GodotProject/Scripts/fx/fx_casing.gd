# UNDERWORLD - one ejected case (T-FX-02, C3). Cheap ballistic motion instead of a RigidBody: thrown
# right / up / slightly back out of SOCKET_Eject, spinning, one ray per frame against the World layer,
# bounces with energy loss, settles lying on the floor, and is gone after LIFETIME. At most MAX_LIVE
# cases exist at once (the oldest goes first).
class_name FXCasing
extends MeshInstance3D

const GRAVITY := 9.8
const LIFETIME := 6.0
const MAX_LIVE := 24
const WORLD_MASK := 1          # TD-010 layer 1 World
const BOUNCE := 0.35           # kept fraction of the normal speed per bounce
const FRICTION := 0.55         # kept fraction of the tangential speed per bounce
const REST_SPEED := 0.25

static var _live: Array = []
static var _mats: Dictionary = {}

var velocity := Vector3.ZERO
var spin := Vector3.ZERO
var age := 0.0
var resting := false
var bounces := 0
var _radius := 0.005

static func live_count() -> int:
	_live = _live.filter(func(c): return is_instance_valid(c))
	return _live.size()

func launch(eject: Transform3D, spec: Array) -> void:
	name = "FX_Casing"
	top_level = true
	_radius = float(spec[0])
	var m := CylinderMesh.new()
	m.top_radius = _radius
	m.bottom_radius = _radius
	m.height = float(spec[1])
	m.radial_segments = 10
	m.rings = 1
	m.material = _material(spec[2], float(spec[3]))
	mesh = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	global_transform = Transform3D(eject.basis.orthonormalized(), eject.origin)
	var b := eject.basis.orthonormalized()
	# TD-004: a weapon model faces +Z with +Y up, so its right-hand side is front x up = -X.
	# Out to the right, up, a little backwards (-Z = towards the shooter), with scatter.
	var right := b.z.cross(b.y)
	velocity = right * randf_range(2.0, 3.2) + b.y * randf_range(1.2, 2.0) - b.z * randf_range(0.2, 0.8)
	spin = Vector3(randf_range(-25, 25), randf_range(-8, 8), randf_range(-25, 25))
	_live.append(self)
	while live_count() > MAX_LIVE:
		var old: Variant = _live.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()

static func _material(col: Color, metallic: float) -> StandardMaterial3D:
	var key := "%s_%.1f" % [col.to_html(), metallic]
	if not _mats.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.metallic = metallic
		mat.roughness = 0.32 if metallic > 0.5 else 0.6
		_mats[key] = mat
	return _mats[key]

func _exit_tree() -> void:
	_live.erase(self)

func _physics_process(delta: float) -> void:
	age += delta
	if age >= LIFETIME:
		queue_free()
		return
	if resting:
		return
	velocity.y -= GRAVITY * delta
	var from := global_position
	var to := from + velocity * delta
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to + velocity.normalized() * _radius, WORLD_MASK))
	if hit.is_empty():
		global_position = to
		global_basis = (Basis.from_euler(spin * delta) * global_basis).orthonormalized()
		return
	var n: Vector3 = hit.normal
	var vn := n * velocity.dot(n)
	var vt := velocity - vn
	velocity = vt * FRICTION - vn * BOUNCE
	bounces += 1
	spin *= 0.5
	global_position = hit.position + n * _radius
	if velocity.length() < REST_SPEED or bounces >= 4:
		resting = true
		velocity = Vector3.ZERO
		# lie on the floor: cylinder axis (Y) along the surface, random heading
		var axis := n.cross(Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.FORWARD).normalized().rotated(n, randf() * TAU)
		global_basis = Basis(axis.cross(n), axis, n).orthonormalized()
