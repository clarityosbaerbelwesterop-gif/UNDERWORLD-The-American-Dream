@tool
extends RefCounted
## T-PERF-08 - one steel for the whole city. Every .glb carries its own copy of the pictures it uses,
## and Godot extracts and loads each copy: 505 of 1157 pictures were byte for byte the same as another
## one (about 190 MiB). A picture that occurs in more than one .glb is written once to res://Assets/Shared
## before anything is imported; GltfTextures then points the .glb at that file. Nothing in the .glb
## changes, and the folder is generated (git-ignored).

const TextureRules := preload("res://addons/uw_import/texture_rules.gd")
const GltfTextures := preload("res://addons/uw_import/gltf_textures.gd")
const DIR := "res://Assets/Shared"
## The world builder saves street meshes and materials that name the pictures of these kit pieces.
const NAMED_ELSEWHERE: PackedStringArray = ["SM_LA_Road_", "SM_LA_Sidewalk_"]

## .glb path -> {image index: shared file}. Filled by `prepare`, read while the .glb is imported.
static var files := {}


## Returns the number of copies saved.
static func prepare() -> int:
	files.clear()
	var found := {}          # hash -> [[glb, index, offset, length, name], ...]
	for glb in _models(TextureRules.ROOT):
		if keeps_own(glb):
			continue
		for image: Array in images_of(glb):
			if not found.has(image[0]):
				found[image[0]] = []
			found[image[0]].append([glb] + image.slice(1))
	var saved := 0
	var keep := {}
	# A .glb is only imported again when it changes. So a picture that was shared once stays shared
	# as long as any .glb contains it, or that .glb would point at nothing.
	var there := {}
	for file in DirAccess.get_files_at(DIR) if DirAccess.dir_exists_absolute(DIR) else PackedStringArray():
		if file.get_extension() != "import":
			there[file.get_basename().right(10)] = DIR.path_join(file)
	for hash: String in found:
		var uses: Array = found[hash]
		if uses.all(func(u): return u[0] == uses[0][0]) and not there.has(hash.left(10)):
			continue
		var first: Array = uses[0]
		var path := "%s/%s_T_%s.%s" % [DIR, String(first[4]).trim_prefix("T_"), hash.left(10), first[5]]
		path = there.get(hash.left(10), path)
		keep[path.get_file()] = true
		if not FileAccess.file_exists(path):
			DirAccess.make_dir_recursive_absolute(DIR)
			var source := FileAccess.open(first[0], FileAccess.READ)
			source.seek(first[2])
			var target := FileAccess.open(path, FileAccess.WRITE)
			target.store_buffer(source.get_buffer(first[3]))
			target.close()
		TextureRules.apply(path, "normal" if uses.any(func(u): return u[6]) else "color", false)
		for use: Array in uses:
			if not files.has(use[0]):
				files[use[0]] = {}
			files[use[0]][use[1]] = path
			saved += 1
		saved -= 1
	for file in DirAccess.get_files_at(DIR) if DirAccess.dir_exists_absolute(DIR) else PackedStringArray():
		if not keep.has(file.trim_suffix(".import")):
			DirAccess.remove_absolute(DIR.path_join(file))
	return saved


static func keeps_own(path: String) -> bool:
	for prefix in NAMED_ELSEWHERE:
		if path.get_file().begins_with(prefix):
			return true
	return false


## [hash, index, offset, length, name, extension, used as normal map] for every picture in a .glb.
static func images_of(glb: String) -> Array:
	var out := []
	var file := FileAccess.open(glb, FileAccess.READ)
	if file == null or file.get_length() < 28 or file.get_32() != 0x46546C67:
		return out                                    # not a .glb (for example a Git LFS pointer)
	file.seek(12)
	var size := file.get_32()
	file.seek(20)
	var json: Variant = JSON.parse_string(file.get_buffer(size).get_string_from_utf8())
	if not json is Dictionary:
		return out
	var normals := GltfTextures.normal_images(json)
	var images: Array = json.get("images", [])
	for i in images.size():
		if not images[i].has("bufferView"):
			continue
		var view: Dictionary = json.bufferViews[int(images[i].bufferView)]
		var offset := 20 + size + 8 + int(view.get("byteOffset", 0))
		var length := int(view.byteLength)
		file.seek(offset)
		var context := HashingContext.new()
		context.start(HashingContext.HASH_MD5)
		context.update(file.get_buffer(length))
		var stem := String(images[i].get("name", str(i))).get_file().get_basename().validate_filename()
		out.append([context.finish().hex_encode(), i, offset, length, stem,
				"jpg" if images[i].get("mimeType", "") == "image/jpeg" else "png", normals.has(i)])
	return out


static func _models(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() == "glb":
			out.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_models(dir.path_join(sub)))
	return out
