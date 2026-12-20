## NPCController refreshes `target` from player_node() every frame. Resolve the
## crew's opponent there too, so an ally cannot fire on Jason during the briefing.
extends AllyCompanion

func player_node() -> Node3D:
	return _acquire_target()

func _combat_fire(delta: float) -> void:
	if target is MissionEnemy and target.is_in_group(&"heist_cops"):
		super._combat_fire(delta)
