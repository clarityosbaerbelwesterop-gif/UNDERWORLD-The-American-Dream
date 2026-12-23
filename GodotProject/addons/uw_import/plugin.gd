@tool
extends EditorPlugin
## T-PERF-08 - applies TextureRules before Godot imports anything, in the editor and in `--import`.

const TextureRules := preload("res://addons/uw_import/texture_rules.gd")
const GltfTextures := preload("res://addons/uw_import/gltf_textures.gd")
const SharedTextures := preload("res://addons/uw_import/shared_textures.gd")

var _gltf: GLTFDocumentExtension


func _enter_tree() -> void:
	var old := SharedTextures.leftovers()
	for path in old:
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(path + ".import")
	if not old.is_empty():
		print("uw_import: %d pictures of older models removed" % old.size())
	var saved := SharedTextures.prepare()
	print("uw_import: %d pictures shared instead of copied" % saved)
	var own := SharedTextures.drop_own_copies()
	if own > 0:
		print("uw_import: %d own copies of shared pictures removed" % own)
	var changed := TextureRules.apply_tree(TextureRules.ROOT)
	if changed > 0:
		print("uw_import: import settings written for %d pictures" % changed)
	_gltf = GltfTextures.new()
	GLTFDocument.register_gltf_document_extension(_gltf, true)


func _exit_tree() -> void:
	GLTFDocument.unregister_gltf_document_extension(_gltf)
