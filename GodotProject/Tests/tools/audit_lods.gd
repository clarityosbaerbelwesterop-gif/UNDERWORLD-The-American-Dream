extends SceneTree
## LOD audit (found on SK_Jason 2026-12-14, see Docs/Handoffs/REQ_L12_JASON_LOD.md): every LOD group
## of every .glb under a folder must draw exactly one LOD at any distance, and every LOD surface
## must have a material and UVs. Not part of the gate yet (the current Jason fails it); promote it
## to Tests/test_*.gd once the assets pass.
##   godot --headless --path GodotProject --script res://Tests/tools/audit_lods.gd -- res://Assets/Characters
## Prints one [LOD-AUDIT] line per problem and a summary; exit 1 if any asset fails.

func _initialize() -> void:
	var dir := "res://Assets/Characters"
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		dir = args[0]
	var files: PackedStringArray = []
	_collect(dir, files)
	var bad := 0
	for f in files:
		var probs := audit(f)
		if not probs.is_empty():
			bad += 1
			for p in probs:
				print("[LOD-AUDIT] %s: %s" % [f.get_file(), p])
	print("[LOD-AUDIT] %d of %d .glb under %s have LOD problems" % [bad, files.size(), dir])
	quit(1 if bad > 0 else 0)

func _collect(d: String, out: PackedStringArray) -> void:
	for sub in DirAccess.get_directories_at(d):
		_collect(d.path_join(sub), out)
	for f in DirAccess.get_files_at(d):
		if f.ends_with(".glb"):
			out.append(d.path_join(f))

## Problems of one .glb (empty = fine).
static func audit(path: String) -> PackedStringArray:
	var probs: PackedStringArray = []
	var ps := load(path) as PackedScene
	if ps == null:
		return PackedStringArray(["does not load"])
	var scene := ps.instantiate()
	var groups := {}                      # base name -> {lod: MeshInstance3D}
	var re := RegEx.create_from_string("^(.*)_LOD(\\d+)$")
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var m := re.search(String(mi.name))
		var base := m.get_string(1) if m != null else String(mi.name)
		var lod := int(m.get_string(2)) if m != null else 0
		if not groups.has(base):
			groups[base] = {}
		groups[base][lod] = mi
	for base in groups:
		var g: Dictionary = groups[base]
		if g.size() < 2:
			continue
		var lods := g.keys()
		lods.sort()
		var prev_end := 0.0
		for i in lods.size():
			var mi: MeshInstance3D = g[lods[i]]
			var b := mi.visibility_range_begin
			var e := mi.visibility_range_end
			if i < lods.size() - 1 and e <= 0.0:
				probs.append("%s LOD%d is drawn at every distance (no range end) although LOD%d exists" % [base, lods[i], lods[i + 1]])
			if i > 0 and absf(b - prev_end) > 0.5:
				probs.append("%s LOD%d starts at %.1f m, LOD%d ends at %.1f m (overlap or gap)" % [base, lods[i], b, lods[i - 1], prev_end])
			prev_end = e
			if mi.mesh == null:
				continue
			var lod0: MeshInstance3D = g[lods[0]]
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				var mat0 := lod0.get_active_material(s) if lod0.mesh != null and s < lod0.mesh.get_surface_count() else null
				if mat == null:
					probs.append("%s LOD%d surface %d has no material (draws white)" % [base, lods[i], s])
				elif i > 0 and _textured(mat0) and not _textured(mat):
					probs.append("%s LOD%d surface %d is untextured, LOD%d is textured (draws flat / white)" % [base, lods[i], s, lods[0]])
				if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_format(s) & Mesh.ARRAY_FORMAT_TEX_UV == 0:
					probs.append("%s LOD%d surface %d has no UVs" % [base, lods[i], s])
	scene.free()
	return probs

static func _textured(m: Material) -> bool:
	return m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture != null
