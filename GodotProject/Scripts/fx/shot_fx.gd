# UNDERWORLD - per-shot visuals that are not particle scenes (T-FX-02, C3):
#   * bullet holes: projected Decals (Assets/FX/Textures/T_FX_BulletHole_0x + _N normal map), random
#     variant / roll / size, tinted per surface; replace the T-FX-01 PT_ImpactDecal boxes
#   * tracers: a bright streak flying from the muzzle to the hit point (FXTracer), every Nth round
#     by weapon class (rifles every 2nd, SMGs every 3rd, snipers every round)
#   * casings: a brass case (or a shotgun shell) thrown out of SOCKET_Eject (FXCasing)
# Debug builds only: UW_FX_SABOTAGE=shotfx turns all three off (test_shot_fx must FAIL).
class_name ShotFX
extends RefCounted

const HOLE_TEX := ["res://Assets/FX/Textures/T_FX_BulletHole_01.png", "res://Assets/FX/Textures/T_FX_BulletHole_02.png"]
const HOLE_NRM := ["res://Assets/FX/Textures/T_FX_BulletHole_01_N.png", "res://Assets/FX/Textures/T_FX_BulletHole_02_N.png"]
## Decal footprint in metres (the crater is ~45 % of it) and projection depth.
const HOLE_SIZE := 0.09
const HOLE_DEPTH := 0.06
## Rounds per tracer by weapon class (0 = never).
const TRACER_EVERY := {"rifle": 2, "smg": 3, "sniper": 1}
## Casing by weapon class: [radius m, length m, colour, metallic]. Revolvers keep their brass.
const CASINGS := {
	"pistol": [0.0048, 0.019, Color(0.8, 0.62, 0.28), 1.0],
	"smg": [0.0048, 0.019, Color(0.8, 0.62, 0.28), 1.0],
	"rifle": [0.0056, 0.045, Color(0.8, 0.62, 0.28), 1.0],
	"sniper": [0.0065, 0.06, Color(0.8, 0.62, 0.28), 1.0],
	"shotgun": [0.0095, 0.065, Color(0.55, 0.08, 0.06), 0.0],
}
const NO_CASING_IDS := ["WPN_Revolver_01"]

static var _hole_tex: Array = []
static var _hole_nrm: Array = []

static func sabotaged() -> bool:
	return FXEffect.sabotage_mode() == "shotfx"

## A projected bullet hole at `pos` on a surface with `normal`, child of `parent` (top level).
static func bullet_hole(parent: Node, pos: Vector3, normal: Vector3, collider: Object = null) -> Decal:
	if sabotaged() or parent == null or not parent.is_inside_tree():
		return null
	if _hole_tex.is_empty():
		for i in HOLE_TEX.size():
			_hole_tex.append(load(HOLE_TEX[i]))
			_hole_nrm.append(load(HOLE_NRM[i]))
	var v := randi() % _hole_tex.size()
	var d := Decal.new()
	d.name = "DC_BulletHole"
	var s := HOLE_SIZE * randf_range(0.8, 1.2)
	d.size = Vector3(s, HOLE_DEPTH, s)
	d.texture_albedo = _hole_tex[v]
	d.texture_normal = _hole_nrm[v]
	d.normal_fade = 0.4                      # no smear onto faces at grazing angles
	d.upper_fade = 0.1
	d.lower_fade = 0.1
	d.modulate = _surface_tint(collider)
	d.cull_mask = 1                          # world geometry only, never characters or vehicles
	parent.add_child(d)
	var n := normal.normalized()
	var side := n.cross(Vector3.UP if absf(n.y) < 0.99 else Vector3.FORWARD).normalized()
	side = side.rotated(n, randf() * TAU)    # random roll
	d.global_transform = Transform3D(Basis(side, n, side.cross(n)), pos + n * (HOLE_DEPTH * 0.25))
	return d

static func _surface_tint(collider: Object) -> Color:
	if collider is Node:
		var c := collider as Node
		if c.is_in_group(&"surface_metal") or collider is VehicleBody3D:
			return Color(0.55, 0.55, 0.6)
		if c.is_in_group(&"surface_wood"):
			return Color(0.75, 0.6, 0.45)
	return Color(1, 1, 1)

static func wants_tracer(weapon_class: String, round_index: int) -> bool:
	var every := int(TRACER_EVERY.get(weapon_class, 0))
	return not sabotaged() and every > 0 and round_index % every == 0

static func tracer(parent: Node, from: Vector3, to: Vector3) -> FXTracer:
	if sabotaged() or parent == null or not parent.is_inside_tree() or from.distance_to(to) < 1.0:
		return null
	var t := FXTracer.new()
	parent.add_child(t)
	t.launch(from, to)
	return t

static func casing(parent: Node, eject: Transform3D, weapon_class: String, weapon_id: String) -> FXCasing:
	if sabotaged() or parent == null or not parent.is_inside_tree() or not CASINGS.has(weapon_class) or weapon_id in NO_CASING_IDS:
		return null
	var c := FXCasing.new()
	parent.add_child(c)
	c.launch(eject, CASINGS[weapon_class])
	return c
