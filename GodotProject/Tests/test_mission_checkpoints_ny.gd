extends "res://Tests/test_mission_checkpoints.gd"
## T-MIS-10 - the Brooklyn half of the checkpoint table: every step of the New York stations fails and goes on, and
## every step is saved and loaded into a new world. The other half and the rules are in test_mission_checkpoints.gd.

func gate_part() -> String:
	return "NY"
