## Validate the checkpoint embedded in the world save before spawning anything. An older world
## or a station with a changed objective layout can still start at its marker.
extends RefCounted

## T-MIS-10: every step reached is a place to go on from. Not the last one (the mission is over then), and not one the
## data marks "no_checkpoint" with a reason, because the next step cannot be started on foot.
static func resumable(station: Dictionary, index: int) -> bool:
	if OS.is_debug_build() and OS.get_environment("UW_CHECKPOINT_SABOTAGE") == "first_step":
		return false
	return index >= 0 and index < station.objectives.size() - 1 and not station.objectives[index].has("no_checkpoint")

static func layout(station: Dictionary) -> String:
	var keys := PackedStringArray()
	for o in station.objectives:
		keys.append("%s:%s:%s" % [o.kind, o.get("target", ""), o.get("group", "")])
	return "|".join(keys)

static func _finite(n: Variant) -> bool:
	return (n is float or n is int) and is_finite(n)

static func _position(pos: Variant) -> bool:
	return pos is Array and pos.size() == 3 and pos.all(_finite) and absf(pos[0]) < 1400 \
		and absf(pos[2]) < 1400 and pos[1] > -5 and pos[1] < 100

static func valid(data: Variant, station: Dictionary) -> bool:
	if not data is Dictionary or station.is_empty() or data.get("mission_id") != station.id \
			or data.get("layout") != layout(station):
		return false
	var idx: Variant = data.get("checkpoint_index")
	if not _finite(idx) or idx != floor(idx) or idx < -1 or idx >= station.objectives.size() - 1:
		return false
	if idx >= 0 and not resumable(station, int(idx)):
		return false
	if not data.get("player") is Dictionary or not _position(data.player.get("pos")) \
			or not _finite(data.player.get("health")) or data.player.health <= 0 \
			or not CampaignSlots.valid_inventory(data.get("inventory")) \
			or not _finite(data.get("elapsed")) or data.elapsed < 0 \
			or not _finite(data.get("wanted")) or data.wanted < 0 or data.wanted > 5:
		return false
	if data.has("world") and not CheckpointWorld.valid(data.world, station):
		return false
	var has_car: bool = station.set.any(func(e): return e.get("mission_car", false))
	if has_car != data.has("car"):
		return false
	if has_car:
		var car: Variant = data.car
		if not car is Dictionary or not _position(car.get("pos")) or not _finite(car.get("health")) \
				or car.health <= 0 or not car.get("basis") is Array or car.basis.size() != 9 or not car.basis.all(_finite):
			return false
		var b: Array = car.basis
		var basis := Basis(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]), Vector3(b[6], b[7], b[8]))
		if not is_equal_approx(basis.determinant(), 1.0):
			return false
	if not data.get("dead_enemies") is Array or not data.dead_enemies.all(func(n): return n is String):
		return false
	var cargo := "ON_GROUND" if station.set.any(func(e): return e.type == "package") else ""
	var consumed := false
	for i in range(int(idx) + 1):
		var o: Dictionary = station.objectives[i]
		if o.kind == "INTERACT" and station.set.any(func(e): return e.type == "package" and o.target == e.name + "/Interact"):
			cargo = "CARRIED"
		if o.kind == "DELIVER" or o.get("consume_package", false):
			consumed = true
			cargo = ""
	if data.get("consumed") != consumed:
		return false
	if cargo.is_empty():
		return not data.has("package")
	return data.get("package") is Dictionary and data.package.get("state") == cargo and _position(data.package.get("pos"))
