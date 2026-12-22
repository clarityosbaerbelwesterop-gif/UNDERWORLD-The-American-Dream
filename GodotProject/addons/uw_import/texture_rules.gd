@tool
extends RefCounted
## T-PERF-08 - how a picture below res://Assets is imported.
##
## Godot switches a texture to graphics-card compression only when the editor first sees it on a 3D
## surface. Our imports run headless, so that never happened: every texture shipped lossless (about
## 2.3 GiB of video memory with everything loaded) and the stand-alone material maps had no mipmaps.
##
##   color   BC1/BC3 with mipmaps
##   normal  BC5 with mipmaps (two exact channels, the shader rebuilds the third)
##   data    lossless, no mipmaps: read back on the CPU as numbers (terrain height and layers)
##   skip    not part of the game: review renders and height maps no material uses

const ROOT := "res://Assets"
const EXTENSIONS: PackedStringArray = ["png", "jpg", "jpeg", "webp", "tga"]
const PARAMS := {
	"color": {"compress/mode": 2, "mipmaps/generate": true},
	"normal": {"compress/mode": 2, "compress/normal_map": 1, "mipmaps/generate": true},
	"data": {"compress/mode": 0, "mipmaps/generate": false},
}


static func kind_of(path: String) -> String:
	var stem := path.get_file().get_basename()
	if stem.contains("_preview") or stem.ends_with("_height"):
		return "skip"
	if stem.ends_with("_Height") or stem.ends_with("_Splat"):
		return "data"
	if stem.ends_with("_N") or stem.ends_with("_normal"):
		return "normal"
	return "color"


## Every picture below `dir`, as res:// paths.
static func pictures(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if EXTENSIONS.has(file.get_extension().to_lower()):
			out.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(pictures(dir.path_join(sub)))
	return out


static func apply_tree(dir: String) -> int:
	var changed := 0
	for path in pictures(dir):
		if apply(path, "normal" if _used_as_normal(path) else kind_of(path), false):
			changed += 1
	return changed


## Writes the settings into <path>.import. Returns false when they were right already, so an
## unchanged checkout is not imported again.
static func apply(path: String, kind: String, from_glb: bool) -> bool:
	var file := path + ".import"
	var cfg := ConfigFile.new()
	var known := cfg.load(file) == OK
	if kind == "skip":
		if known and cfg.get_value("remap", "importer", "") == "skip":
			return false
		cfg = ConfigFile.new()
		cfg.set_value("remap", "importer", "skip")
		return cfg.save(file) == OK
	if not known or cfg.get_value("remap", "importer", "") != "texture":
		cfg = ConfigFile.new()
		cfg.set_value("remap", "importer", "texture")
		cfg.set_value("remap", "type", "CompressedTexture2D")
		if from_glb:
			# Tells GLTFDocument that it owns the picture; any other value than the real hash works.
			cfg.set_value("remap", "generator_parameters", {"md5": ""})
		known = false
	var changed := not known
	for key: String in PARAMS[kind]:
		if not cfg.has_section_key("params", key) or cfg.get_value("params", key) != PARAMS[kind][key]:
			cfg.set_value("params", key, PARAMS[kind][key])
			changed = true
	return changed and cfg.save(file) == OK


## A .glb said so during its import, whatever the picture is called.
static func _used_as_normal(path: String) -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(path + ".import") == OK and cfg.has_section_key("remap", "generator_parameters") \
			and int(cfg.get_value("params", "compress/normal_map", 0)) == 1
