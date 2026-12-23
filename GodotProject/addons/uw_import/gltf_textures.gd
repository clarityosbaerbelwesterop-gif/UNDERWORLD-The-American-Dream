@tool
extends GLTFDocumentExtension
## T-PERF-08 - the pictures inside a .glb. Godot writes them next to the .glb and imports them right
## away, so their settings must exist before that. A normal map is what a material uses as one,
## whatever its name.

const TextureRules := preload("res://addons/uw_import/texture_rules.gd")


func _import_preflight(state: GLTFState, _extensions: PackedStringArray) -> Error:
	if not state.base_path.begins_with(TextureRules.ROOT):
		return OK
	var normals := normal_images(state.json)
	var paths := extracted_paths(state.json, state.base_path, state.filename)
	var shared: Dictionary = load("res://addons/uw_import/shared_textures.gd").files.get(state.base_path.path_join(state.filename + ".glb"), {})
	var json := state.json
	for i in paths.size():
		if shared.has(i):
			# up to res://Assets, then down to the shared file
			var up := "../".repeat(state.base_path.trim_prefix(TextureRules.ROOT).count("/"))
			json.images[i] = {"name": json.images[i].get("name", ""), "uri": up + String(shared[i]).trim_prefix(TextureRules.ROOT + "/")}
			continue
		TextureRules.apply(paths[i], "normal" if normals.has(i) else "color", true)
	state.json = json
	return OK


## Image index -> true for every image a material samples as its normal map.
static func normal_images(json: Dictionary) -> Dictionary:
	var out := {}
	var textures: Array = json.get("textures", [])
	for material: Dictionary in json.get("materials", []):
		if material.has("normalTexture"):
			var texture: Dictionary = textures[int(material.normalTexture.index)]
			out[int(texture.get("source", -1))] = true
	return out


## The file GLTFDocument extracts each image to (same naming as its _parse_images).
static func extracted_paths(json: Dictionary, base_path: String, filename: String) -> PackedStringArray:
	var out := PackedStringArray()
	var used := {}
	var images: Array = json.get("images", [])
	for i in images.size():
		var image: Dictionary = images[i]
		var stem := String(image.get("name", "")).get_file().get_basename().validate_filename()
		if stem.is_empty():
			stem = str(i)
		while used.has(stem):
			stem += "_" + str(i)
		used[stem] = true
		var ext := "jpg" if image.get("mimeType", "") == "image/jpeg" else "png"
		out.append(base_path.path_join("%s_%s.%s" % [filename, stem, ext]))
	return out
