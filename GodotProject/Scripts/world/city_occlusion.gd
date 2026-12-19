## T-PERF-02. Only closed, non-enterable shells with opaque city windows.
## Dimensions are wall-to-wall X/Y/Z in local Godot metres (props/buildings.py).
## A mesh AABB would also cover awnings, fire escapes, water tanks and signs.
extends RefCounted

const SHELLS := {
	"SM_LA_Bldg_Apartment4F": Vector3(16, 12.4, 12),
	"SM_LA_Bldg_LiquorStore": Vector3(12, 4.6, 10),
	"SM_LA_Bldg_Motel": Vector3(30, 6, 9),
	"SM_LA_Bldg_OfficeDowntown": Vector3(20, 28.8, 20),
	"SM_LA_Bldg_VillaCrestmont": Vector3(18, 6.6, 12),
	"SM_LA_Bldg_Warehouse": Vector3(30, 8, 20),
	"SM_NY_Bldg_Bank": Vector3(20, 12.5, 18),
	"SM_NY_Bldg_Bodega": Vector3(9, 6.6, 9),
	"SM_NY_Bldg_Brownstone": Vector3(6.5, 10.8, 13),
	"SM_NY_Bldg_Tenement": Vector3(15, 18.6, 18),
}

var _boxes := {}

func prepare(cell: Node3D) -> void:
	var group := cell.get_node_or_null("Buildings")
	var sabotage := OS.get_environment("UW_OCCLUSION_SABOTAGE") if OS.is_debug_build() else ""
	if group == null or sabotage == "missing":
		return
	for building in group.get_children():
		var id := building.scene_file_path.get_file().get_basename()
		if not SHELLS.has(id) or building.has_node("WallOccluder"):
			continue
		var shell: Vector3 = SHELLS[id]
		if not _boxes.has(id):
			var box := BoxOccluder3D.new()
			# Leave 60 cm clearance on each side for recessed panes and LOD changes.
			box.size = shell - Vector3(1.2, 0.6, 1.2)
			if sabotage == "oversize":
				box.size = shell * 2.0
			_boxes[id] = box
		var blocker := OccluderInstance3D.new()
		blocker.name = "WallOccluder"
		blocker.occluder = _boxes[id]
		blocker.position.y = shell.y * 0.5
		building.add_child(blocker)
