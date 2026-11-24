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
