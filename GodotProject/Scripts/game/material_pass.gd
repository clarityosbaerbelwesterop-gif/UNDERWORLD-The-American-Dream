# UNDERWORLD - shader/material pass (T-LOOK-02). glTF cannot carry everything the look needs
# (Blender's coat layer never arrives, SSS has no glTF slot), so imported StandardMaterial3Ds
# are upgraded by NAME (TD-005 M_<asset>_<role>) right after a model is instanced:
#   *_Paint / *_DoorPaint / *_Stripe   car paint: clear coat over the metallic base
#   *_Skin                             skin: subsurface scattering (skin mode) + soft rim
#   *_Eyes                             wet cornea: clear coat
#   cloth (*_Jacket/_TShirt/_Jeans/_Suit/_Hoodie/_Shirt/_Pants/_Interior/...)   fabric sheen (rim)
#   *_Hair                             anisotropic highlight
# set_wetness() darkens + smooths asphalt / concrete / road paint for rain (NY).
# Every upgrade is idempotent (materials are shared resources: one upgrade serves all instances).
class_name MaterialPass
extends RefCounted

const CLOTH := ["_Jacket", "_TShirt", "_Jeans", "_Suit", "_Hoodie", "_Shirt", "_Pants", "_Trousers",
	"_Coat", "_Vest", "_Interior", "_Dress", "_Skirt", "_Sweater", "_Cap", "_Beanie", "_Top", "_Shorts"]
const WET_KEYS := ["asphalt", "concrete", "road", "sidewalk", "kerb", "curb", "pavement"]
## Wet film (rain): roughness without / with a roughness map, and how much of the grain's normal
## relief survives under the water.
const WET_ROUGHNESS := 0.18
const WET_ROUGHNESS_MAPPED := 0.3
const WET_NORMAL := 0.3

## Upgrades every StandardMaterial3D under `root` (surface + override materials). Returns the
## number of materials touched by a rule. UW_LOOK_SABOTAGE=1 (debug) disables it (negative control).
static func apply(root: Node) -> int:
	if root == null or _sabotaged():
		return 0
	var n := 0
	for m in _materials(root):
		if _upgrade(m):
			n += 1
	n += _terrain(root)
	return n


const TERRAIN_DIR := "res://Assets/Environment/Terrain/Shared/T_Terrain_%s_%s"

## T-TERR-01: surfaces with a *_TerrainSplat material get the splat shader (3 tiled PBR sets
## blended by vertex colour). The glTF material itself only carries the grass scan.
static func _terrain(root: Node) -> int:
	var n := 0
	var nodes: Array = [root]
	nodes.append_array(root.find_children("*", "MeshInstance3D", true, false))
	for c in nodes:
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(si)
			if m != null and m.resource_name.ends_with("_TerrainSplat"):
				var tid := m.resource_name.trim_prefix("M_").trim_suffix("_TerrainSplat")
				var tm := terrain_material(tid)
				if tm != null:
					mi.set_surface_override_material(si, tm)
					n += 1
	return n


static var _terrain_mats := {}

## The splat shader for terrain tile `tid` (its splat map sits next to its .glb).
static func terrain_material(tid: String) -> ShaderMaterial:
	if _terrain_mats.has(tid):
		return _terrain_mats[tid]
	var splat := ""
	for region in ["LA", "NY"]:
		var p := "res://Assets/Environment/%s/%s/T_%s_Splat.png" % [region, tid, tid]
		if ResourceLoader.exists(p):
			splat = p
	if splat == "" or not ResourceLoader.exists(TERRAIN_DIR % ["Grass", "D.jpg"]):
		return null
	var sm := ShaderMaterial.new()
	sm.resource_name = "M_TerrainSplat_Shader"
	sm.shader = load("res://Scripts/game/terrain_splat.gdshader") as Shader
	for layer in ["Grass", "Dry", "Rock"]:
		sm.set_shader_parameter(layer.to_lower() + "_d", load(TERRAIN_DIR % [layer, "D.jpg"]))
		sm.set_shader_parameter(layer.to_lower() + "_n", load(TERRAIN_DIR % [layer, "N.png"]))
	sm.set_shader_parameter("splat_map", load(splat))
	_terrain_mats[tid] = sm
	return sm


static func _sabotaged() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_LOOK_SABOTAGE").strip_edges() == "1"


static func _materials(root: Node) -> Array:
	var out: Array = []
	var seen := {}
	var nodes: Array = [root]
	nodes.append_array(root.find_children("*", "GeometryInstance3D", true, false))
	for c in nodes:
		var mats: Array = []
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.mesh != null:
				for si in mi.mesh.get_surface_count():
					mats.append(mi.get_active_material(si))
		if c is GeometryInstance3D and (c as GeometryInstance3D).material_override != null:
			mats.append((c as GeometryInstance3D).material_override)
		for m in mats:
			if m is StandardMaterial3D and not seen.has(m):
				seen[m] = true
				out.append(m)
	return out


static func _upgrade(m: StandardMaterial3D) -> bool:
	var nm := m.resource_name
	if nm.ends_with("_Paint") or nm.ends_with("_DoorPaint") or nm.ends_with("_Stripe"):
		m.clearcoat_enabled = true
		m.clearcoat = 0.9
		m.clearcoat_roughness = 0.06
		m.roughness = clampf(m.roughness, 0.28, 0.45)      # base coat under the lacquer
		return true
	if nm.ends_with("_Skin"):
		m.subsurf_scatter_enabled = true
		m.subsurf_scatter_skin_mode = true
		m.subsurf_scatter_strength = 0.35
		m.rim_enabled = true
		m.rim = 0.18
		m.rim_tint = 0.75
		return true
	if nm.ends_with("_Eyes"):
		m.clearcoat_enabled = true
		m.clearcoat = 1.0
		m.clearcoat_roughness = 0.02
		return true
	if nm.ends_with("_Hair") or nm.ends_with("_Beard"):
		m.anisotropy_enabled = true
		m.anisotropy = 0.45
		return true
	for k in CLOTH:
		if nm.ends_with(k):
			m.rim_enabled = true
			m.rim = 0.28
			m.rim_tint = 0.55
			return true
	return false


## Rain (NY chapter): asphalt / concrete / road paint get darker and glossy. `amount` 0..1.
## The dry values are remembered in metadata, so wetness can go back to 0.
static func set_wetness(root: Node, amount: float) -> int:
	if root == null or _sabotaged():
		return 0
	var selected := wet_materials(root)
	for mat in selected:
		wet(mat, amount)
	return selected.size()

## Streamed cells have immutable surface assignments once their building tints
## are ready. Keep references, not copies, so shared and overridden materials work.
static func wet_materials(root: Node) -> Array[StandardMaterial3D]:
	var selected: Array[StandardMaterial3D] = []
	for m in _materials(root):
		var low := (m as StandardMaterial3D).resource_name.to_lower()
		for k in WET_KEYS:
			if low.contains(k):
				selected.append(m)
				break
	return selected

## One material's wet film (T-OW-07 weather also wets the open world's shared street materials,
## which are drawn by MultiMeshes and have no resource name for the key rules above).
static func wet(mat: StandardMaterial3D, amount: float) -> void:
	if mat == null or _sabotaged():
		return
	amount = clampf(amount, 0.0, 1.0)
	if not mat.has_meta("uw_dry"):
		mat.set_meta("uw_dry", [mat.roughness, mat.albedo_color, mat.metallic_specular, mat.normal_scale])
	var dry: Array = mat.get_meta("uw_dry")
	# C1 GPU acceptance (shot 05): a mirror film (0.08) over the full asphalt-grain normal map made
	# every street lamp a field of golden glitter. Water fills the grain: the normals flatten to 30 %,
	# the film is glossy but not a mirror, and it reflects like water (specular 0.5 = F0 4 %).
	# The lamps then draw long, coherent reflections down the road instead of sparkles.
	mat.roughness = lerpf(float(dry[0]), WET_ROUGHNESS, amount)
	if mat.roughness_texture != null:
		# the scalar multiplies a roughness map (~0.6-0.9 here): a higher scalar, same wet look
		mat.roughness = lerpf(float(dry[0]), WET_ROUGHNESS_MAPPED, amount)
	mat.albedo_color = (dry[1] as Color).darkened(0.45 * amount)
	mat.metallic_specular = lerpf(float(dry[2]), 0.5, amount)
	if dry.size() > 3:
		mat.normal_scale = float(dry[3]) * lerpf(1.0, WET_NORMAL, amount)
