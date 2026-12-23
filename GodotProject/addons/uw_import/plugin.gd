@tool
extends EditorPlugin
## T-PERF-08 - applies TextureRules before Godot imports anything, in the editor and in `--import`.

const TextureRules := preload("res://addons/uw_import/texture_rules.gd")
const GltfTextures := preload("res://addons/uw_import/gltf_textures.gd")
const SharedTextures := preload("res://addons/uw_import/shared_textures.gd")

var _gltf: GLTFDocumentExtension


func _enter_tree() -> void:
	var saved := SharedTextures.prepare()
	print("uw_import: %d pictures shared instead of copied" % saved)
	var changed := TextureRules.apply_tree(TextureRules.ROOT)
	if changed > 0:
		print("uw_import: import settings written for %d pictures" % changed)
	_gltf = GltfTextures.new()
	GLTFDocument.register_gltf_document_extension(_gltf, true)


func _exit_tree() -> void:
	GLTFDocument.unregister_gltf_document_extension(_gltf)
