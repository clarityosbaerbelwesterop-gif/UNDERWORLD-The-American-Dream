extends "res://Tests/test_la_wings_resume.gd"
## From profile selection to Brooklyn using joypad events, with a real flight
## and the automatic scene change. UW_AIR_SABOTAGE=1 breaks rotation.
func _use_pad() -> bool:
	return true
