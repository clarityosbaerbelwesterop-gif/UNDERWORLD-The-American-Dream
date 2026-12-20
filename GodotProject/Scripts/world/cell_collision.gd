## Static kit pieces with recesses, open frames or projecting features that their
## box hulls do not follow. Share one collision shape per mesh across the district.
extends Node3D

const DETAILED := [
	"SM_LA_BusStop", "SM_LA_Dumpster", "SM_LA_TrashCan", "SM_Prop_Barrel",
	"SM_LA_StreetSign", "SM_LA_PowerPole", "SM_LA_Sign_Pole"
]

var _prepared := false

func _ready() -> void:
	prepare_for_stream()

## Replace the many provisional bodies before they enter the physics space.
## Standalone scenes and the world builder still use the same collision recipe.
func prepare_for_stream() -> void:
	if not _prepared:
		prepare(self)
		_prepared = true

static func prepare(cell: Node3D) -> void:
	for group in ["Buildings", "Props"]:
		for item in cell.get_node(group).get_children():
			var id := item.scene_file_path.get_file().get_basename()
			if id.begins_with("SM_LA_Bldg_") or id in DETAILED:
				_replace_hulls(item)

static func _replace_hulls(item: Node3D) -> void:
	var hulls := item.find_children("UCX_*", "StaticBody3D", true, false)
	if hulls.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "UCX_Detail"
	body.collision_layer = (hulls[0] as StaticBody3D).collision_layer
	body.collision_mask = (hulls[0] as StaticBody3D).collision_mask
	for node in item.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.visibility_range_begin > 0.0 or not mi.visible or mi.name.begins_with("UCX"):
			continue
		if not mi.mesh.has_meta(&"uw_static_shape"):
			var shape := mi.mesh.create_trimesh_shape()
			if shape == null:
				body.free()
				return
			mi.mesh.set_meta(&"uw_static_shape", shape)
		var cs := CollisionShape3D.new()
		cs.shape = mi.mesh.get_meta(&"uw_static_shape")
		cs.transform = mi.transform
		var ancestor := mi.get_parent()
		while ancestor != item:
			if ancestor is Node3D:
				cs.transform = ancestor.transform * cs.transform
			ancestor = ancestor.get_parent()
		body.add_child(cs)
	if body.get_child_count() == 0:
		body.free()
		return
	for hull in hulls:
		hull.free()
	item.add_child(body)
