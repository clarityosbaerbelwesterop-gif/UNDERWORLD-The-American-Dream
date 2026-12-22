# UNDERWORLD - per-instance colour variation of kit buildings in the open world (T-OW-01).
# The same eleven kit buildings repeat ~580 times; a tint per instance (wall paint, stucco,
# plaster, brick, trim accents) breaks the copy-paste look. Overrides are applied at load time
# because PackedScene never stores surface overrides inside an instanced sub-scene; tinted
# materials are cached and shared (8 palettes x wall materials).
extends Node3D

const WALLS := ["Stucco", "Plaster", "Brick", "ConcreteWall", "Corrugated"]
const ACCENTS := ["PaintGreen", "PaintRed", "PaintWhite", "Awning", "TrimBrick", "Canvas"]   # Canvas: grammar awnings (T-LOOK-07)
const WALL_TINTS := [Color(1.0, 1.0, 1.0), Color(1.08, 1.03, 0.94), Color(1.02, 0.90, 0.74), Color(1.06, 0.78, 0.64),
	Color(0.88, 0.97, 0.84), Color(0.86, 0.92, 1.04), Color(1.07, 0.88, 0.88), Color(0.82, 0.82, 0.84)]
const ACCENT_TINTS := [Color(1, 1, 1), Color(0.35, 0.55, 0.95), Color(0.95, 0.75, 0.25), Color(0.30, 0.65, 0.45),
	Color(0.85, 0.30, 0.25), Color(0.62, 0.50, 0.38), Color(0.95, 0.95, 0.92), Color(0.25, 0.25, 0.28)]
static var _cache: Dictionary = {}

func _ready() -> void:
	var v := int(get_meta(&"uw_tint", 0))
	if v == 0:
		return
	for mi in find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		if m == null:
			continue
		for i in m.get_surface_count():
			var mat := m.surface_get_material(i) as BaseMaterial3D
			if mat == null:
				continue
			var rn := String(mat.resource_name)
			var tint: Color
			if WALLS.any(func(w): return rn.contains(w)):
				tint = WALL_TINTS[v % WALL_TINTS.size()]
			elif ACCENTS.any(func(a): return rn.contains(a)):
				tint = ACCENT_TINTS[(v * 3) % ACCENT_TINTS.size()]
			else:
				continue
			(mi as MeshInstance3D).set_surface_override_material(i, _tinted(mat, tint))

static func _tinted(mat: BaseMaterial3D, tint: Color) -> BaseMaterial3D:
	var key := "%d|%s" % [mat.get_instance_id(), tint.to_html()]
	if not _cache.has(key):
		var d := mat.duplicate() as BaseMaterial3D
		# A new facade can stream in after its shared base has already been wet.
		# Preserve the tinted *dry* colour separately; never darken it twice.
		if mat.has_meta(&"uw_dry"):
			var dry: Array = mat.get_meta(&"uw_dry").duplicate()
			dry[1] = (dry[1] as Color) * tint
			d.set_meta(&"uw_dry", dry)
		d.albedo_color = mat.albedo_color * tint
		_cache[key] = d
	return _cache[key]
