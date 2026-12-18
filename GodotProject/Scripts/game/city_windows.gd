## Open-world facade glass. Reuse one pane lookup per imported mesh surface,
## including its LODs, regardless of how many buildings stream in or out.
extends RefCounted

const GLASS := preload("res://Scripts/game/city_window.gdshader")
# The Audio autoload compiles the streamer before PNG imports on a new checkout.
const GRIME_PATH := "res://Assets/Materials/Own/MAT_Window_Glass_Dirty/MAT_Window_Glass_Dirty_orm.png"
var _grime: Texture2D
const ROLES := ["WindowGlass", "CurtainGlass", "StoreGlass"]
var _variants := {}
var _night := 0.0
var _detailed := true

func set_night(amount: float) -> void:
	var value := clampf(amount, 0.0, 1.0)
	if is_equal_approx(value, _night):
		return
	_night = value
	for surfaces: Dictionary in _variants.values():
		for mat: ShaderMaterial in surfaces.values():
			mat.set_shader_parameter("night", value)

func set_quality(quality: int) -> void:
	_detailed = quality >= 2
	for surfaces: Dictionary in _variants.values():
		for mat: ShaderMaterial in surfaces.values():
			mat.set_shader_parameter("detailed", _detailed)

func prepare(cell: Node3D) -> void:
	var buildings := cell.get_node_or_null("Buildings")
	if buildings == null or (OS.is_debug_build() and OS.get_environment("UW_WINDOWS_SABOTAGE") == "1"):
		return
	for node in buildings.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		if not _variants.has(mi.mesh):
			_variants[mi.mesh] = _make_overrides(mi.mesh)
		var surfaces: Dictionary = _variants[mi.mesh]
		for index: int in surfaces:
			mi.set_surface_override_material(index, surfaces[index])

func _make_overrides(mesh: Mesh) -> Dictionary:
	var surfaces := {}
	for index in mesh.get_surface_count():
		var source := mesh.surface_get_material(index)
		if source == null:
			continue
		var role := source.resource_name.get_slice("_", source.resource_name.count("_"))
		if role not in ROLES:
			continue
		var lookup := _pane_lookup(mesh.surface_get_arrays(index))
		if lookup == null:
			continue
		var mat := ShaderMaterial.new()
		mat.shader = GLASS
		mat.resource_name = "M_City_" + role
		mat.set_shader_parameter("panes", lookup)
		if _grime == null:
			_grime = load(GRIME_PATH) as Texture2D
		if not (OS.is_debug_build() and OS.get_environment("UW_WINDOWS_SABOTAGE") == "grime"):
			mat.set_shader_parameter("grime", _grime)
		mat.set_shader_parameter("office", role == "CurtainGlass")
		mat.set_shader_parameter("night", _night)
		mat.set_shader_parameter("detailed", _detailed)
		surfaces[index] = mat
	return surfaces

## Imported UVs tile across multiple windows. Both triangles of each rectangular
## pane span its full width and height. Encode corner UV + dimensions by vertex ID.
## Narrow side faces and simplified triangles keep plain reflective glass.
static func _pane_lookup(arrays: Array) -> Texture2D:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if vertices.is_empty() or indices.is_empty() or normals.size() != vertices.size():
		return null
	var image := Image.create(vertices.size(), 1, false, Image.FORMAT_RGBAF)
	image.fill(Color(0, 0, 0, 0))
	for j in range(0, indices.size(), 3):
		var n := normals[indices[j]]
		if absf(n.y) > 0.1:
			continue
		var right := Vector3.UP.cross(n).normalized()
		var a := vertices[indices[j]]
		var b := vertices[indices[j + 1]]
		var c := vertices[indices[j + 2]]
		var lo := minf(a.dot(right), minf(b.dot(right), c.dot(right)))
		var bottom := minf(a.y, minf(b.y, c.y))
		var width := maxf(a.dot(right), maxf(b.dot(right), c.dot(right))) - lo
		var height := maxf(a.y, maxf(b.y, c.y)) - bottom
		if width < 0.24 or height < 0.3:
			continue
		for k in range(j, j + 3):
			var id := indices[k]
			var v := vertices[id]
			image.set_pixel(id, 0, Color((v.dot(right) - lo) / width, (v.y - bottom) / height, width, height))
	return ImageTexture.create_from_image(image)
