# UNDERWORLD - puts a vest on a body (T-CHAR-03).
#
# The vests are drawn on the mean torso of Data/Content/torso.json. Here every point moves by the difference between this
# man's dressed torso and the mean: outwards around the body, up or down on the shoulders. The result is kept per vest
# and body, so a second man of the same kind costs nothing; warm() does it behind the loading screen.
class_name ArmorFit
extends RefCounted

const PATH := "res://Data/Content/torso.json"
const BASE := 0.075                  ## height of the vest's lower edge over the hips, as in props/armor.py
static var _d := {}
static var _made := {}               ## "asset|body|mesh" -> Mesh

static func data() -> Dictionary:
	if _d.is_empty():
		_d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _d

static func _sabotaged() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_ARMOR_SABOTAGE") == "onesize"

## The vest in the space of the skeleton: +Z front, origin of the figure. `model` keeps its place in the tree.
static func dress(model: Node3D, asset: String, body: String, sk: Skeleton3D) -> Transform3D:
	var d := data()
	var hips := sk.get_bone_global_rest(sk.find_bone("Hips")).origin
	var joint := sk.get_bone_global_rest(sk.find_bone("LeftUpperArm")).origin
	var k: float = (joint.y - hips.y) / float(d.joint)
	if d.bodies.has(body) and not _sabotaged():
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var key := "%s|%s|%s" % [asset, body, mi.name]
			if not _made.has(key):
				_made[key] = _pull(mi.mesh, _to_root(mi, model), d.ref, d.bodies[body])
			mi.mesh = _made[key]
	return Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, k, 1.0)), Vector3(0.0, hips.y + BASE * k, 0.0))

static func _to_root(n: Node3D, top: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != null and n != top:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t

static func _slot(v: float, xs: Array) -> Vector2:
	v = clampf(v, xs[0], xs[-1])
	var i := 0
	while i < xs.size() - 2 and v > xs[i + 1]:
		i += 1
	return Vector2(i, (v - xs[i]) / (xs[i + 1] - xs[i]))

static func _read(grid: Array, a: Vector2, b: Vector2) -> float:
	var i := int(a.x)
	var j := int(b.x)
	return lerpf(lerpf(grid[i][j], grid[i][j + 1], b.y), lerpf(grid[i + 1][j], grid[i + 1][j + 1], b.y), a.y)

## How far a point (height over the hips, +Z front) moves from the mean body to this one.
static func shift(p: Vector3, ref: Dictionary, man: Dictionary) -> Vector3:
	var d := data()
	var away := Vector2(p.x, p.z + float(d.axis))         # the axis lies behind the middle: Blender +Y = Godot -Z
	var deg := rad_to_deg(atan2(absf(away.x), away.y))
	var h := _slot(p.y, d.heights)
	var a := _slot(deg, d.angles)
	var out := _read(man.ring, h, a) - _read(ref.ring, h, a)
	var x := _slot(absf(p.x), d.xs)
	var y := _slot(-p.z, d.ys)
	var up := _read(man.shoulder, x, y) - _read(ref.shoulder, x, y)
	var top := smoothstep(0.42, 0.49, p.y)
	var dir := away.normalized() if away.length() > 0.001 else Vector2.ZERO
	return Vector3(dir.x * out * (1.0 - top), up * top, dir.y * out * (1.0 - top))

static func _pull(mesh: Mesh, at: Transform3D, ref: Dictionary, man: Dictionary) -> Mesh:
	var out := ArrayMesh.new()
	var back := at.affine_inverse()
	var seen := {}
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in points.size():
			var v := points[i]
			if not seen.has(v):
				var p := at * v + Vector3(0, BASE, 0)
				seen[v] = back * (p + shift(p, ref, man) - Vector3(0, BASE, 0))
			points[i] = seen[v]
		arrays[Mesh.ARRAY_VERTEX] = points
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out

## Sews the vests of a gang (or the police) before anybody needs them.
static func warm(factions: Array) -> int:
	var n := 0
	for f: String in factions:
		var roster: Dictionary = (CombatDB.data().factions.get(f, {}) as Dictionary).get("roster", {})
		for role: String in roster:
			for body: String in roster[role]:
				for asset: String in CombatDB.worn(role).values():
					var path := "res://Assets/Props/%s/%s.glb" % [asset, asset]
					if data().bodies.has(body) and ResourceLoader.exists(path) and not asset.contains("Helmet"):
						var m := (load(path) as PackedScene).instantiate() as Node3D
						for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
							var key := "%s|%s|%s" % [asset, body, mi.name]
							if not _made.has(key):
								_made[key] = _pull(mi.mesh, _to_root(mi, m), data().ref, data().bodies[body])
								n += 1
						m.free()
	return n
