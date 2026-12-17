extends SceneTree

## LOD audit tool for glTF/.glb assets.
##
## Checks every .glb directly under a directory for the P0 LOD contract
## (REQ_L12_JASON_LOD.md):
##   * LOD0 (uw_lod == 0) carries uw_visibility_range [0, X] when any LODs exist
##   * LOD n (uw_lod >= 1) carries uw_visibility_range [X, Y]
##   * every LOD surface has a material, TEXCOORD_0 (UVs) and TANGENT
##
## The GLB is parsed directly (not via Godot import) because the runtime glTF
## import does not surface EditorScenePostImport extras as node meta.
##
## Usage:
##   godot --headless --path GodotProject --script res://Tests/tools/audit_lods.gd -- <dir>
##
## Prints one [LOD-AUDIT] line per problem and a summary line.
## Exit code 0 when no problems found, 1 otherwise.

const GLB_MAGIC := 0x46546C67  # "glTF" little-endian
const CHUNK_JSON := 0x4E4F534A  # "JSON"

func _initialize() -> void:
	var args := OS.get_cmdline_args()
	var dir: String = "res://Assets/Characters"
	for a in args:
		if a == "--" or a.begins_with("-") or a == "godot":
			continue
		if a.get_file() == "audit_lods.gd":
			continue
		dir = a
		break
	_run(dir)

func _run(dir: String) -> void:
	var files: Array = _list_glbs(dir)
	var n_problems := 0
	var n_glb := files.size()
	for f in files:
		var problems: Array = _audit_glb(f)
		for p in problems:
			print("[LOD-AUDIT] %s: %s" % [f.get_file(), p])
			n_problems += 1
	print("[LOD-AUDIT] %d of %d .glb under %s have LOD problems" % [n_problems, n_glb, dir])
	quit(1 if n_problems > 0 else 0)

func _list_glbs(dir: String) -> Array:
	var res: Array = []
	var real_dir := ProjectSettings.globalize_path(dir)
	var da := DirAccess.open(real_dir)
	if da == null:
		print("[LOD-AUDIT] directory not found: ", dir, " (", real_dir, ")")
		return res
	_collect_glbs(real_dir, dir, res)
	da.list_dir_end()
	res.sort()
	return res

func _collect_glbs(real_dir: String, res_dir: String, res: Array) -> void:
	var da := DirAccess.open(real_dir)
	if da == null:
		return
	da.list_dir_begin()
	var f := da.get_next()
	while f != "":
		if f.begins_with("."):
			f = da.get_next()
			continue
		if da.current_is_dir():
			_collect_glbs(real_dir + "/" + f, res_dir + "/" + f, res)
		elif f.ends_with(".glb"):
			res.append(res_dir + "/" + f)
		f = da.get_next()
	da.list_dir_end()

func _audit_glb(path: String) -> Array:
	var problems: Array = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		problems.append("could not open file")
		return problems

	var magic := f.get_32()
	if magic != GLB_MAGIC:
		f.close()
		problems.append("not a glTF binary (bad magic)")
		return problems

	f.get_32()  # version (skip)
	f.get_32()  # bin length (skip)

	var json_str: String = ""
	while f.get_position() < f.get_length():
		var clen := f.get_32()
		var ctype := f.get_32()
		var data := f.get_buffer(clen)
		if ctype == CHUNK_JSON:
			json_str = data.get_string_from_utf8()
	f.close()

	if json_str == "":
		problems.append("no JSON chunk in glb")
		return problems

	var parsed: Variant = JSON.parse_string(json_str)
	if parsed == null or not (parsed is Dictionary):
		problems.append("could not parse glTF JSON")
		return problems
	var gltf: Dictionary = parsed

	var nodes: Array = gltf.get("nodes", [])
	var meshes: Array = gltf.get("meshes", [])
	if not (nodes is Array) or not (meshes is Array):
		return problems

	# Determine whether any LODs exist at all (any node with uw_lod >= 1).
	var has_lods := false
	for n in nodes:
		if n is Dictionary and n.has("extras"):
			var ex: Dictionary = n.get("extras")
			if ex.has("uw_lod"):
				var lv: Variant = ex.get("uw_lod")
				if lv is int and lv >= 1:
					has_lods = true
					break

	# Check each node that references a mesh.
	for n in nodes:
		if not (n is Dictionary):
			continue
		var name: String = n.get("name", "")
		if name == "":
			name = "unnamed"
		var mi: Variant = n.get("mesh")
		if mi == null or not (mi is int):
			continue
		var mesh_idx: int = mi
		if mesh_idx < 0 or mesh_idx >= meshes.size():
			continue
		var mdef: Dictionary = meshes[mesh_idx]
		if not (mdef is Dictionary):
			continue
		var prims: Array = mdef.get("primitives", [])
		if not (prims is Array):
			continue

		var ex: Variant = n.get("extras")
		var lod := -1
		var range_arr: Array = []
		if ex is Dictionary:
			if ex.has("uw_lod"):
				var lv: Variant = ex.get("uw_lod")
				if lv is int:
					lod = lv
			if ex.has("uw_visibility_range"):
				var rv: Variant = ex.get("uw_visibility_range")
				if rv is Array:
					range_arr = rv

		if lod == 0:
			# LOD0 must not be drawn at every distance once LODs exist.
			if has_lods and range_arr.size() < 2:
				problems.append("%s LOD0 is drawn at every distance (no range end) although LODs exist" % [name])
		elif lod >= 1:
			# LOD n must have a visibility range [X, Y].
			if range_arr.size() < 2:
				problems.append("%s LOD%d has no visibility range" % [name, lod])
			# Every LOD surface must carry material + UVs + tangents.
			for pi in range(prims.size()):
				var p: Dictionary = prims[pi]
				if not (p is Dictionary):
					continue
				var attrs: Variant = p.get("attributes")
				if not (attrs is Dictionary):
					attrs = {}
				var attrs_dict: Dictionary = attrs
				var has_uv := attrs_dict.has("TEXCOORD_0")
				var has_tan := attrs_dict.has("TANGENT")
				var missing: Array = []
				if not p.has("material"):
					missing.append("material")
				if not has_uv:
					missing.append("UVs")
				if not has_tan:
					missing.append("tangents")
				if missing.size() > 0:
					problems.append("%s LOD%d surface %d is missing %s" % [name, lod, pi, ", ".join(missing)])

	return problems