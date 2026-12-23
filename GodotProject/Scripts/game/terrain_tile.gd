# UNDERWORLD - terrain tile runtime setup (T-TERR-01). A TR_* tile ships T_<id>_Height.png (exact
# height grid, 16 bit in R/G) next to its .glb; setup() turns it into a HeightMapShape3D (exact at
# every grid point, cheaper than a trimesh) and switches the coarse UCX fallback hull off.
class_name TerrainTile
extends RefCounted

## Builds the heightfield collision for the tile instanced at `root`. Returns the body or null.
static func setup(root: Node3D, tid: String = "") -> StaticBody3D:
	if root == null:
		return null
	if tid == "":
		tid = String(root.name)
	var ext: Dictionary = root.get_meta("extras", {}) if root.has_meta("extras") else {}
	var path := ""
	for region in ["LA", "NY"]:
		var p := "res://Assets/Environment/%s/%s/T_%s_Height.png" % [region, tid, tid]
		if ResourceLoader.exists(p):
			path = p
	if path == "":
		return null
	var img := (load(path) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var n := img.get_width()
	var hmax := float(ext.get("uw_height_max_m", 0.0))
	var mesh_top := _mesh_top(root)
	if hmax <= 0.0:
		hmax = mesh_top
	var data := PackedFloat32Array()
	data.resize(n * n)
	for z in n:
		for x in n:
			var c := img.get_pixel(x, z)
			var q := roundi(c.r * 255.0) * 256 + roundi(c.g * 255.0)
			data[z * n + x] = float(q) / 65535.0 * hmax
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = data
	var size := _mesh_size(root)
	var cell := size / float(n - 1)
	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3(cell, 1.0, cell)
	body.add_child(cs)
	root.add_child(body)
	# the coarse authored hull would double up and deviate on the ridges
	for c in root.find_children("UCX_*", "StaticBody3D", true, false):
		var sb := c as StaticBody3D
		sb.collision_layer = 0
		sb.collision_mask = 0
	return body


static func _mesh_size(root: Node) -> float:
	for c in root.find_children("SM_*", "MeshInstance3D", true, false):
		if not String(c.name).contains("LOD"):
			return (c as MeshInstance3D).get_aabb().size.x
	return 512.0


static func _mesh_top(root: Node) -> float:
	for c in root.find_children("SM_*", "MeshInstance3D", true, false):
		if not String(c.name).contains("LOD"):
			return (c as MeshInstance3D).get_aabb().end.y
	return 100.0


# --- vegetation scatter (T-VEG-01) ----------------------------------------------------------
## mesh id -> [instances per m2, preferred layer ("grass"/"dry"/"any"), max slope deg, view range m]
const VEGETATION := {
	"SM_Veg_ChaparralBush_01": [0.0040, "any", 30.0, 700.0],
	"SM_Veg_ChaparralBush_02": [0.0018, "dry", 28.0, 700.0],
	"SM_Veg_OakTree_01": [0.00030, "grass", 18.0, 2500.0],
}

## Scatters the vegetation set over the tile from its splat + height maps (never on rock, never on
## steep slopes). Seeded: the same tile always grows the same. Returns the number of instances.
static func scatter(root: Node3D, tid: String = "", seed_value := 1971) -> int:
	if tid == "":
		tid = String(root.name)
	var base := ""
	for region in ["LA", "NY"]:
		var d := "res://Assets/Environment/%s/%s/" % [region, tid]
		if ResourceLoader.exists(d + "T_%s_Height.png" % tid):
			base = d + "T_%s_" % tid
	if base == "":
		return 0
	var himg := (load(base + "Height.png") as Texture2D).get_image()
	var simg := (load(base + "Splat.png") as Texture2D).get_image()
	for im in [himg, simg]:
		if im.is_compressed():
			im.decompress()
	var size := _mesh_size(root)
	var hmax := _mesh_top(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var total := 0
	for id in VEGETATION:
		var spec: Array = VEGETATION[id]
		var mesh := _veg_mesh(id)
		if mesh == null:
			continue
		var want := int(float(spec[0]) * size * size)
		var xforms: Array[Transform3D] = []
		for attempt in want * 4:
			if xforms.size() >= want:
				break
			var u := rng.randf()
			var v := rng.randf()
			var w := simg.get_pixel(int(u * (simg.get_width() - 1)), int(v * (simg.get_height() - 1)))
			if w.g > 0.25:
				continue                                           # rock
			if spec[1] == "grass" and w.b < 0.5 or spec[1] == "dry" and w.r < 0.4:
				continue
			var y := _height(himg, u, v, hmax)
			var e := 1.0 / float(himg.get_width() - 1)
			var cell := size / float(himg.get_width() - 1)
			var dx := (_height(himg, minf(u + e, 1.0), v, hmax) - y) / cell
			var dz := (_height(himg, u, minf(v + e, 1.0), hmax) - y) / cell
			if rad_to_deg(atan(sqrt(dx * dx + dz * dz))) > float(spec[2]):
				continue
			var s := rng.randf_range(0.75, 1.35)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.15), s))
			xforms.append(Transform3D(b, Vector3((u - 0.5) * size, y - 0.05 * s, (v - 0.5) * size)))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Scatter_" + id
		mmi.multimesh = mm
		# the instance buffer lives in the RenderingServer (zeros under --headless): keep the points
		var pts := PackedVector3Array()
		for x in xforms:
			pts.append(x.origin)
		mmi.set_meta("uw_points", pts)
		mmi.visibility_range_end = float(spec[3])
		root.add_child(mmi)
		total += xforms.size()
	return total


static func _texel_h(img: Image, x: int, y: int, hmax: float) -> float:
	var c := img.get_pixel(clampi(x, 0, img.get_width() - 1), clampi(y, 0, img.get_height() - 1))
	return float(roundi(c.r * 255.0) * 256 + roundi(c.g * 255.0)) / 65535.0 * hmax


## Bilinear height at (u, v) in 0..1 (plants sit ON the ground between grid points, too).
static func _height(img: Image, u: float, v: float, hmax: float) -> float:
	var fx := u * (img.get_width() - 1)
	var fy := v * (img.get_height() - 1)
	var x0 := int(floor(fx))
	var y0 := int(floor(fy))
	var tx := fx - x0
	var ty := fy - y0
	var a := lerpf(_texel_h(img, x0, y0, hmax), _texel_h(img, x0 + 1, y0, hmax), tx)
	var b := lerpf(_texel_h(img, x0, y0 + 1, hmax), _texel_h(img, x0 + 1, y0 + 1, hmax), tx)
	return lerpf(a, b, ty)


## One mesh of all parts (wood and leaves) for the MultiMesh. The hills are far away, so every part gives its
## first coarser level where it has one (T-LOOK-13: the levels are parts of the scene, not of the mesh).
static func _veg_mesh(id: String) -> Mesh:
	var p := "res://Assets/Environment/Vegetation/%s/%s.glb" % [id, id]
	if not ResourceLoader.exists(p):
		return null
	var inst := (load(p) as PackedScene).instantiate()
	var parts := {}
	for c in inst.find_children("SM_*", "MeshInstance3D", true, false):
		var part := String(c.name).get_slice("_LOD", 0)
		if not String(c.name).contains("_LOD"):
			parts[part] = parts.get(part, (c as MeshInstance3D).mesh)
		elif String(c.name).ends_with("_LOD1"):
			parts[part] = (c as MeshInstance3D).mesh
	inst.free()
	if parts.is_empty():
		return null
	var out := ArrayMesh.new()
	for part in parts:
		var m := parts[part] as Mesh
		for s in m.get_surface_count():
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(s))
			out.surface_set_material(out.get_surface_count() - 1, m.surface_get_material(s))
	return out
