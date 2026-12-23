extends SceneTree
## T-PERF-08 - every picture in the game is stored the way a graphics card reads it. Before the
## uw_import plugin a headless import left all of them lossless: about 2.3 GiB of video memory with
## everything loaded, and no mipmaps on the stand-alone material maps (shimmering at a distance).
##   1. the rules: which kind a file name is, and what a .glb says about its own pictures
##   2. the imported pictures below res://Assets, one by one: compressed with mipmaps, normal maps in
##      two exact channels, terrain data untouched, review renders not in the game at all
##   3. every normal map a .glb material uses, whatever the picture is called
##   4. video memory of all pictures together stays inside the budget
## Fails on a checkout imported without the plugin (watched on e1d8d829: 1097 wrong pictures).
##   6. every file a saved mesh, material or scene names exists
##   5. no picture of a .glb is stored a second time (505 copies before shared_textures.gd)
## Negative control (debug builds only): UW_TEXIMPORT_SABOTAGE=1 decompresses one picture,
## UW_TEXIMPORT_SABOTAGE=copies looks at one picture twice -> FAIL

const Rules := preload("res://addons/uw_import/texture_rules.gd")
const Gltf := preload("res://addons/uw_import/gltf_textures.gd")
const Shared := preload("res://addons/uw_import/shared_textures.gd")
const BUDGET_MIB := 700.0
const MIN_PICTURES := 600       # 1157 before equal ones were shared
const MIN_NORMALS := 150

var fails := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("[GPTEST][PASS] ", msg)
	else:
		fails += 1
		print("[GPTEST][FAIL] ", msg)


func _initialize() -> void:
	_rules()
	_pictures()
	_materials()
	_copies()
	_leftovers()
	_references()
	print("[GPTEST] RESULT: ", "PASS" if fails == 0 else "FAIL")
	quit(0 if fails == 0 else 1)


func _rules() -> void:
	print("[GPTEST] == rules")
	var names := {
		"SK_Jason_T_Jason_Skin_D.jpg": "color", "SM_LA_Awning_T_Prop_Canvas_ORM.jpg": "color",
		"SM_LA_Awning_T_Prop_Canvas_N.jpg": "normal", "MAT_Brick_Red_normal.png": "normal",
		"MAT_Brick_Red_height.png": "skip", "T_TR_LA_SanArdo_Height.png": "data",
		"T_TR_LA_SanArdo_Splat.png": "data", "SK_Jason_preview_face_side.png": "skip",
	}
	var wrong := []
	for file: String in names:
		if Rules.kind_of("res://Assets/x/" + file) != names[file]:
			wrong.append(file)
	check(wrong.is_empty(), "file names map to the right kind %s" % str(wrong))
	var json := {
		"images": [{"name": "Skin", "mimeType": "image/jpeg"}, {"name": "Bumps", "mimeType": "image/png"},
			{"name": "Skin", "mimeType": "image/png"}, {}],
		"textures": [{"source": 0}, {"source": 1}, {"sampler": 0}],
		"materials": [{"normalTexture": {"index": 1}}, {"name": "plain"}],
	}
	check(Gltf.normal_images(json) == {1: true}, "a normal map is what a material uses as one, not a name")
	check(Gltf.extracted_paths(json, "res://Assets/x", "SM_A") == PackedStringArray(["res://Assets/x/SM_A_Skin.jpg",
			"res://Assets/x/SM_A_Bumps.png", "res://Assets/x/SM_A_Skin_2.png", "res://Assets/x/SM_A_3.png"]),
			"pictures inside a .glb are named the way Godot extracts them")


func _pictures() -> void:
	print("[GPTEST] == imported pictures")
	var sabotage := OS.is_debug_build() and OS.get_environment("UW_TEXIMPORT_SABOTAGE") == "1"
	var wrong := {}
	var bytes := 0
	var seen := 0
	for path in Rules.pictures(Rules.ROOT):
		var kind := Rules.kind_of(path)
		if kind == "skip":
			var cfg := ConfigFile.new()
			if cfg.load(path + ".import") != OK or cfg.get_value("remap", "importer", "") != "skip":
				wrong[path] = "is exported with the game"
			continue
		var texture := load(path) as Texture2D
		var image := texture.get_image() if texture != null else null
		if image == null:
			wrong[path] = "does not load"
			continue
		seen += 1
		if sabotage and seen == 1:
			image.decompress()
		bytes += image.get_data_size()
		var problem := _problem(image, kind)
		if problem != "":
			wrong[path] = problem
	check(seen >= MIN_PICTURES, "%d pictures checked (at least %d)" % [seen, MIN_PICTURES])
	check(wrong.is_empty(), "all of them are stored the right way, %d wrong" % wrong.size())
	for path: String in wrong.keys().slice(0, 8):
		print("[GPTEST]    ", path, ": ", wrong[path])
	var mib := bytes / 1048576.0
	check(mib <= BUDGET_MIB, "all pictures together take %.0f MiB of video memory (budget %.0f)" % [mib, BUDGET_MIB])


func _problem(image: Image, kind: String) -> String:
	if kind == "data":
		return "terrain data is compressed or has mipmaps" if image.is_compressed() or image.has_mipmaps() else ""
	if not image.is_compressed():
		return "lossless"
	if not image.has_mipmaps() and maxi(image.get_width(), image.get_height()) > 4:
		return "no mipmaps"
	if kind == "normal" and image.get_format() != Image.FORMAT_RGTC_RG:
		return "normal map in format %d" % image.get_format()
	return ""


func _materials() -> void:
	print("[GPTEST] == normal maps in .glb materials")
	var wrong := {}
	var seen := {}
	for path in _models(Rules.ROOT):
		var scene := (load(path) as PackedScene).instantiate()
		for node in scene.find_children("*", "MeshInstance3D", true, false):
			var mesh := (node as MeshInstance3D).mesh
			for i in mesh.get_surface_count() if mesh != null else 0:
				var material := mesh.surface_get_material(i) as BaseMaterial3D
				if material == null or material.normal_texture == null:
					continue
				var file := material.normal_texture.resource_path
				if not seen.has(file):
					seen[file] = true
					if material.normal_texture.get_image().get_format() != Image.FORMAT_RGTC_RG:
						wrong[file] = path.get_file()
		scene.free()
	check(seen.size() >= MIN_NORMALS, "%d normal maps found in models (at least %d)" % [seen.size(), MIN_NORMALS])
	check(wrong.is_empty(), "all of them keep two exact channels, %d wrong %s" % [wrong.size(), str(wrong.keys().slice(0, 4))])


func _models(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() == "glb":
			out.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_models(dir.path_join(sub)))
	return out


func _copies() -> void:
	print("[GPTEST] == copies")
	var seen := {}
	var copies := PackedStringArray()
	var paths := Rules.pictures(Rules.ROOT)
	if OS.is_debug_build() and OS.get_environment("UW_TEXIMPORT_SABOTAGE") == "copies":
		paths.append(Shared.DIR.path_join(DirAccess.get_files_at(Shared.DIR)[0].trim_suffix(".import")))
	for path in paths:
		if not path.get_file().contains("_T_") or Shared.keeps_own(path):
			continue                                   # not taken out of a .glb
		var hash := FileAccess.get_md5(path)
		if seen.has(hash):
			copies.append(path)
		seen[hash] = true
	check(seen.size() > 400 and copies.is_empty(), "%d pictures from models, none stored twice %s" % [seen.size(), str(copies.slice(0, 4))])


func _leftovers() -> void:
	print("[GPTEST] == leftovers")
	var file := "res://Assets/Characters/SK_Jason/SK_Jason_T_Nobody_D.png"        # as an older Jason would leave it
	Image.create_empty(4, 4, false, Image.FORMAT_RGB8).save_png(file)
	var found := Shared.leftovers()
	DirAccess.remove_absolute(file)
	check(found.has(file), "a picture no model contains any more is noticed")
	found.remove_at(found.find(file))
	check(found.is_empty(), "no pictures of older models lie around (%d) %s" % [found.size(), str(found.slice(0, 3))])


func _references() -> void:
	print("[GPTEST] == references")
	var missing := {}
	var count := 0
	for file in _resources("res://Scenes"):
		for entry in ResourceLoader.get_dependencies(file):
			var path := entry.get_slice("::", 2) if entry.contains("::") else entry
			count += 1
			if not ResourceLoader.exists(path):
				missing[path] = file
	check(count > 500 and missing.is_empty(), "%d references of saved scenes, meshes and materials resolve %s" % [count, str(missing.keys().slice(0, 4))])


func _resources(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() in ["tres", "mesh", "tscn", "res"]:
			out.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_resources(dir.path_join(sub)))
	return out
