# UNDERWORLD - pedestrian looks (T-CHAR-02): body model + clothing tints from Data/World/ped_looks.json.
# Nine bodies, each with light garment textures that are tinted per person, give well over 40 different
# people without another texture. Tinted materials are shared between everybody who wears the same colour.
class_name PedLooks
extends RefCounted

const DATA := "res://Data/World/ped_looks.json"
const FALLBACK := "SK_NPC_Civ_Kit"
const RECENT := 12                       # a look does not come back within this many people

var bodies: Dictionary = {}              # id -> {weight, slots: {suffix: [Color]}}
var _total := 0.0
var _recent: Array[String] = []
var _shared: Dictionary = {}             # source material id + tint -> StandardMaterial3D

## Negative controls (debug builds): UW_PEDLOOKS_SABOTAGE=clones (nobody is tinted, first body only),
## =repeat (the same look may come straight back).
static func sabotage() -> String:
	return OS.get_environment("UW_PEDLOOKS_SABOTAGE").strip_edges() if OS.is_debug_build() else ""

func _init(path := DATA) -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var src: Dictionary = (raw as Dictionary).get("bodies", {}) if raw is Dictionary else {}
	for id: String in src:
		var entry: Dictionary = src[id]
		var slots := {}
		for suffix: String in entry.get("slots", {}):
			var tints: Array[Color] = []
			for c: Variant in entry["slots"][suffix]:
				tints.append(Color.from_string(String(c), Color.WHITE))
			slots[suffix] = tints
		bodies[id] = {"weight": maxf(0.0, float(entry.get("weight", 1.0))), "slots": slots}
		_total += float(bodies[id]["weight"])
	if bodies.is_empty():
		push_error("[PedLooks] %s has no bodies - falling back to %s" % [path, FALLBACK])
		bodies[FALLBACK] = {"weight": 1.0, "slots": {}}
		_total = 1.0

## How many different people the data can make.
func variety() -> int:
	var n := 0
	for id: String in bodies:
		var k := 1
		for suffix: String in bodies[id]["slots"]:
			k *= maxi(1, (bodies[id]["slots"][suffix] as Array).size())
		n += k
	return n

## {"body": id, "tints": {suffix: Color}, "key": String}
func pick(rng: RandomNumberGenerator) -> Dictionary:
	var look := {}
	for attempt in 8:
		look = _roll(rng)
		if sabotage() == "repeat" or not _recent.has(look["key"]):
			break
	_recent.append(look["key"])
	if _recent.size() > RECENT:
		_recent.pop_front()
	return look

func _roll(rng: RandomNumberGenerator) -> Dictionary:
	var id: String = bodies.keys()[0]
	var tints := {}
	var key := id
	if sabotage() != "clones":
		var at := rng.randf() * _total
		for b: String in bodies:
			id = b
			at -= float(bodies[b]["weight"])
			if at <= 0.0:
				break
		key = id
		for suffix: String in bodies[id]["slots"]:
			var list: Array = bodies[id]["slots"][suffix]
			if not list.is_empty():
				var i := rng.randi() % list.size()
				tints[suffix] = list[i]
				key += "/%s%d" % [suffix, i]
	return {"body": id, "tints": tints, "key": key}

## Puts the tints on an instanced model. Returns the number of surfaces changed.
func dress(model: Node, tints: Dictionary) -> int:
	var n := 0
	if model == null or tints.is_empty():
		return n
	for c in model.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(si) as StandardMaterial3D
			if m == null:
				continue
			for suffix: String in tints:
				if m.resource_name.ends_with("_" + suffix):
					mi.set_surface_override_material(si, _tinted(m, tints[suffix]))
					n += 1
	return n

func _tinted(m: StandardMaterial3D, tint: Color) -> StandardMaterial3D:
	if tint == Color.WHITE:
		return m
	var key := "%d/%s" % [m.get_instance_id(), tint.to_html(false)]
	if not _shared.has(key):
		var t := m.duplicate() as StandardMaterial3D      # shares every texture with the original
		t.albedo_color = Color(m.albedo_color.r * tint.r, m.albedo_color.g * tint.g, m.albedo_color.b * tint.b, m.albedo_color.a)
		_shared[key] = t
	return _shared[key]
