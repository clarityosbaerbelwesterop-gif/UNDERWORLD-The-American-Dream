## The two crews Jason has tipped off actually target each other. Surviving
## guards fall back to normal perception of Jason when their rivals are gone.
extends MissionEnemy

var rival_group: StringName

func player_node() -> Node3D:
	if not (OS.is_debug_build() and OS.get_environment("UW_CH2_SABOTAGE") == "truce"):
		for guard in get_tree().get_nodes_in_group(rival_group):
			if guard is MissionEnemy and guard.active and not guard.is_dead() and guard.get_parent() == get_parent():
				return guard
	# NPCController remembers the previous target, which may be a fallen guard.
	if _person is MissionEnemy:
		_person = null
	return super.player_node()
