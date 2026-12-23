## T-LOOK-06. One mesh copy per street type and one material per surface for the
## lifetime of a streamer. Leave the imported resources and painted markings alone.
extends RefCounted

const STREET_SHADER := preload("res://Scripts/game/street_surface.gdshader")
const MAP := "res://Assets/Materials/Own/MAT_%s/MAT_%s_%s.png"

var _meshes := {}
var _materials := {}
var _wetness := 0.0
var _detailed := true

func set_wetness(amount: float) -> void:
	_wetness = clampf(amount, 0.0, 1.0)
	for mat in _materials.values():
		mat.set_shader_parameter("wetness", _wetness)

func set_quality(quality: int) -> void:
	_detailed = quality >= 2
	for mat in _materials.values():
		mat.set_shader_parameter("detailed", _detailed)

func prepare(cell: Node3D) -> void:
	if not (OS.is_debug_build() and OS.get_environment("UW_SURFACE_SABOTAGE") == "1"):
		_land(cell)
	var streets := cell.get_node_or_null("Streets")
	if streets == null or (OS.is_debug_build() and OS.get_environment("UW_SURFACE_SABOTAGE") == "1"):
		return
	# StreetBatch reads batch_mesh in _ready, so bind before the cell enters the tree.
	for batch in streets.get_children():
		if batch is MultiMeshInstance3D and "batch_mesh" in batch and batch.batch_mesh != null:
			batch.batch_mesh = _variant(batch.batch_mesh)

## T-LOOK-11: the yards get the rain and the quality level of the streets beside them.
func _land(cell: Node3D) -> void:
	for lot in cell.get_children():
		if not String(lot.name).begins_with("Lot_") or not lot is MeshInstance3D:
			continue
		var mat := lot.material_override as ShaderMaterial
		if mat != null and not _materials.has(mat):
			_materials[mat] = mat
			mat.set_shader_parameter("wetness", _wetness)
			mat.set_shader_parameter("detailed", _detailed)

func _variant(source: Mesh) -> Mesh:
	if _meshes.has(source):
		return _meshes[source]
	var result := source
	for i in source.get_surface_count():
		var old := source.surface_get_material(i)
		if old == null:
			continue
		var file := old.resource_path.get_file()
		if file != "M_World_Asphalt.tres" and file != "M_World_Concrete.tres":
			continue
		var mat := _surface(file == "M_World_Concrete.tres")
		if mat == null:
			continue
		if result == source:
			result = source.duplicate() as Mesh
		result.surface_set_material(i, mat)
	_meshes[source] = result
	return result

func _surface(sidewalk: bool) -> ShaderMaterial:
	var tile := "Sidewalk_Slab" if sidewalk else "Asphalt_Worn"
	if _materials.has(tile):
		return _materials[tile]
	var mat := ShaderMaterial.new()
	mat.shader = STREET_SHADER
	mat.resource_name = "M_Street_" + tile
	for channel in ["albedo", "normal"]:
		var path := MAP % [tile, tile, channel]
		if not ResourceLoader.exists(path):
			return null
		var tex := load(path) as Texture2D
		if tex == null:
			return null
		mat.set_shader_parameter("base_map" if channel == "albedo" else "grain_map", tex)
	mat.set_shader_parameter("sidewalk", sidewalk)
	mat.set_shader_parameter("wetness", _wetness)
	mat.set_shader_parameter("detailed", _detailed)
	mat.set_shader_parameter("origin", WorldLayout.ORIGIN)
	mat.set_shader_parameter("pitch", WorldLayout.PITCH)
	mat.set_shader_parameter("road_half", WorldLayout.ROAD_HALF)
	mat.set_shader_parameter("lane_offset", WorldLayout.LANE_OFFSET)
	_materials[tile] = mat
	return mat
