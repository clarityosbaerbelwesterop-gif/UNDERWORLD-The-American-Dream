## T-OW-21 - what stands in the yards behind the houses. Used by build_world_la.gd only.
## A set is a small scene: "half" = half its footprint (x, z), "props" = [piece, x, z, turn in degrees, y],
## "finds" = places where something can lie, "grill" = [where the food is, where the neighbour stands].
## "zones" = districts and how many sets a block gets; "wall" = what leans on the backs of the houses.
extends RefCounted

const SETS := {
	"pool": {"half": [4.1, 3.0], "props": [["SM_LA_Pool", 0.0, -1.0, 0], ["SM_LA_LawnChair", -2.6, 2.1, 170], ["SM_LA_LawnChair", -1.3, 2.2, 188],
		["SM_LA_LawnChair", 2.4, 2.0, 205]], "finds": [[-1.95, 0.03, 2.3]]},
	"cookout": {"half": [3.9, 2.4], "props": [["SM_LA_PicnicTable", -1.2, 0.0, 0], ["SM_LA_Grill", 2.0, -1.2, 0], ["SM_LA_LawnChair", 2.9, 1.3, 215],
		["SM_LA_LawnChair", 1.4, 1.7, 175]], "finds": [[-0.75, 0.77, 0.1]], "grill": [[2.0, 1.0, -1.2], [2.0, 0.0, -0.45]]},
	"garden": {"half": [4.1, 2.9], "props": [["SM_LA_RaisedBed", -2.3, 1.5, 0], ["SM_LA_RaisedBed", -2.3, -0.6, 180], ["SM_LA_Shed", 2.3, -1.3, 0],
		["SM_LA_LawnChair", 1.0, 1.7, 235]], "finds": [[3.0, 0.03, 0.4], [0.0, 0.03, -2.0]]},
	"laundry": {"half": [3.0, 2.2], "props": [["SM_LA_Clothesline", 0.0, 0.0, 0], ["SM_LA_LawnChair", -2.3, 1.5, 150]], "finds": [[2.0, 0.03, 1.2]]},
	"hoop": {"half": [3.2, 3.6], "props": [["SM_LA_Hoop", 0.0, -2.9, 0], ["SM_LA_LawnChair", 2.5, 1.6, 240], ["SM_LA_LawnChair", 2.7, 0.4, 268],
		["SM_LA_TrashCan", 2.8, -1.4, 0]], "finds": [[2.5, 0.03, 2.4]]},
	"tyres": {"half": [2.6, 1.8], "props": [["SM_LA_TirePile", -1.3, 0.0, 0], ["SM_LA_TirePile", 1.2, -0.6, 150], ["SM_Prop_Barrel", 0.0, -1.0, 30],
		["SM_Prop_Pallet", 1.3, 1.1, 12]], "finds": [[0.1, 0.03, 0.6]]},
	"corner": {"half": [2.2, 1.7], "props": [["SM_LA_LawnChair", -0.9, 0.5, 125], ["SM_LA_LawnChair", 0.9, 0.6, 232], ["SM_Prop_Barrel", 0.0, -0.4, 0],
		["SM_Prop_Pallet", 1.4, -1.1, 95]], "finds": [[0.0, 0.89, -0.4]]},
	"containers": {"half": [3.9, 3.9], "props": [["SM_LA_ContainerOpen", 0.0, -2.2, 0], ["SM_LA_Container", 0.2, 0.5, 180], ["SM_LA_Container", 0.1, -0.9, 0, 2.59],
		["SM_Prop_Barrel", 2.6, 2.4, 0], ["SM_Prop_Barrel", 1.9, 2.6, 60]], "finds": [[-2.1, 0.19, -2.2], [-2.4, 0.03, 2.4]]},
	"pallets": {"half": [2.4, 1.6], "props": [["SM_Prop_Pallet", -1.2, 0.0, 0], ["SM_Prop_Pallet", -1.18, 0.02, 3, 0.144], ["SM_Prop_Pallet", -1.22, -0.02, 357, 0.288],
		["SM_Prop_Pallet", -1.2, 0.01, 2, 0.432], ["SM_Prop_Barrel", 0.5, -0.5, 0], ["SM_Prop_Barrel", 1.2, -0.6, 90], ["SM_Prop_Barrel", 0.9, 0.1, 200]],
		"finds": [[-1.2, 0.60, 0.0]]},
}
const ZONES := {
	"crestmont": {"count": 3, "first": "pool", "pick": ["pool", "cookout", "garden", "laundry"], "wall": {"SM_LA_ACUnit": 0.6}, "fence": 0.5},
	"east_hollow": {"count": 4, "pick": ["cookout", "laundry", "hoop", "tyres", "corner", "garden"], "wall": {"SM_LA_ACUnit": 0.4, "SM_LA_Shed": 0.2}, "fence": 0.5},
	"downtown": {"count": 3, "pick": ["pallets", "corner", "pallets"], "wall": {"SM_LA_ACUnit": 0.9}, "fence": 0.0},
	"harbor": {"count": 4, "pick": ["containers", "pallets", "tyres", "containers"], "wall": {"SM_LA_ACUnit": 0.3}, "fence": 0.0},
	"park_slope": {"count": 4, "pick": ["garden", "laundry", "cookout", "garden", "corner"], "wall": {"SM_LA_ACUnit": 0.3, "SM_LA_Shed": 0.15}, "fence": 0.7},
	"flatbush": {"count": 4, "pick": ["hoop", "laundry", "corner", "cookout", "tyres"], "wall": {"SM_LA_ACUnit": 0.4}, "fence": 0.5},
	"bk_downtown": {"count": 3, "pick": ["pallets", "corner", "pallets"], "wall": {"SM_LA_ACUnit": 0.8}, "fence": 0.0},
	"waterfront": {"count": 4, "pick": ["containers", "pallets", "tyres", "containers"], "wall": {"SM_LA_ACUnit": 0.3}, "fence": 0.0},
}


## Places in the mission and world data that must stay free ([x, y, z] anywhere in the files).
static func kept_places() -> PackedVector2Array:
	var out := PackedVector2Array()
	for dir in ["res://Data/Missions/", "res://Data/World/"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".json"):
				var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + f))
				if d is Dictionary:
					(d as Dictionary).erase("buildings")
					(d as Dictionary).erase("yards")
				_places(d, out)
	return out


static func _places(v: Variant, out: PackedVector2Array) -> void:
	if v is Dictionary:
		for k in v:
			_places(v[k], out)
	elif v is Array:
		if v.size() == 3 and v.all(func(e): return e is float or e is int):
			out.append(Vector2(v[0], v[2]))
		else:
			for e in v:
				_places(e, out)
