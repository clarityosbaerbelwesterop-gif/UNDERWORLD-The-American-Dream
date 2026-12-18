# UNDERWORLD - places the open-world weapon pickups (T-WPN-07, C4) from Data/Weapons/pickups.json.
# Created by WorldRoot in _enter_tree (like Respawn / WorldAudio), so no world rebuild is needed.
# Each entry names a block and an index on that block's sidewalk loop - the same loop the
# pedestrians walk, so every pickup lies on a public, walkable sidewalk, never inside a building.
class_name PickupSystem
extends Node3D

const DATA_PATH := "res://Data/Weapons/pickups.json"
const SIDEWALK_Y := 0.16     # kerb-top height of the kit sidewalks (pedestrian_system uses the same)

var pickups: Array[WeaponPickup] = []

static func entries(city: String) -> Array:
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_error("PickupSystem: cannot open %s" % DATA_PATH)
		return []
	var d = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary):
		push_error("PickupSystem: %s is not a JSON object" % DATA_PATH)
		return []
	var arr = d.get(city, [])
	return arr if arr is Array else []

## World position of an entry: its block's sidewalk loop point, on the kerb top.
static func position_of(e: Dictionary) -> Vector3:
	var b: Array = e.get("block", [0, 0])
	var loop := WorldLayout.sidewalk_loop(int(b[0]), int(b[1]))
	return loop[posmod(int(e.get("at", 0)), loop.size())] + Vector3(0, SIDEWALK_Y, 0)

func _ready() -> void:
	for e in entries(WorldLayout.city):
		var p := WeaponPickup.new()
		p.name = String(e.get("id", "Pickup"))
		p.weapon_id = String(e.get("weapon", ""))
		p.rounds = int(e.get("rounds", -1))
		p.respawn_secs = float(e.get("respawn", 300.0))
		p.position = position_of(e)
		add_child(p)
		pickups.append(p)
