# UNDERWORLD - San Ardo hills behind Crestmont (T-OW-01): the generated terrain tile (T-TERR-01)
# gets its exact heightfield collision and the seeded vegetation scatter (T-VEG-01) at runtime.
extends Node3D

func _ready() -> void:
	var t := get_node_or_null("TR_LA_SanArdo") as Node3D
	if t == null:
		return
	TerrainTile.setup(t, "TR_LA_SanArdo")
	TerrainTile.scatter(t, "TR_LA_SanArdo", 2026)
