extends SceneTree
## T-CHAR-02 - the people on the street are different people.
##   * ped_looks.json: every body model exists, every slot names a garment that body wears, tints are light
##     enough to stay visible (luminance >= 0.25), >= 40 different looks
##   * dressing changes only this person: the shared material keeps its colour, two people in the same
##     colour share one material, textures are shared
##   * 60 people in a row: >= 25 different looks, every body appears, nobody returns within RECENT people
## Negative controls: UW_PEDLOOKS_SABOTAGE=clones | repeat.

var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	print("[GPTEST] == pedestrian looks (T-CHAR-02)")
	var looks := PedLooks.new()
	check(looks.bodies.size() >= 9, "at least 9 body models (%d)" % looks.bodies.size())
	check(looks.variety() >= 40, "at least 40 different looks (%d)" % looks.variety())
	for id: String in looks.bodies:
		var path := "res://Assets/Characters/%s/%s.glb" % [id, id]
		var scene := load(path) as PackedScene if ResourceLoader.exists(path) else null
		check(scene != null, "%s: model exists" % id)
		if scene != null:
			_wardrobe(looks, id, scene)
	_sharing(looks)
	_crowd()
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)

func _wardrobe(looks: PedLooks, id: String, scene: PackedScene) -> void:
	var model := scene.instantiate()
	var slots: Dictionary = looks.bodies[id]["slots"]
	var worn := 0
	var dim := 0
	for suffix: String in slots:
		worn += 1 if looks.dress(model, {suffix: Color.GRAY}) > 0 else 0
		for tint: Color in slots[suffix]:
			dim += 1 if tint.get_luminance() < 0.25 else 0
	check(not slots.is_empty() and worn == slots.size(), "%s: every slot is a garment it wears (%d of %d)" % [id, worn, slots.size()])
	check(dim == 0, "%s: no tint swallows the garment" % id)
	model.free()

func _surface(model: Node, suffix: String) -> Array:
	for c in model.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(si).resource_name.ends_with(suffix):
				return [mi, si]
	return []

func _sharing(looks: PedLooks) -> void:
	var scene := load("res://Assets/Characters/SK_NPC_Civ_Kit/SK_NPC_Civ_Kit.glb") as PackedScene
	var a := scene.instantiate()
	var b := scene.instantiate()
	var c := scene.instantiate()
	looks.dress(a, {"TShirt": Color(0.5, 0.6, 0.9)})
	looks.dress(b, {"TShirt": Color(0.5, 0.6, 0.9)})
	looks.dress(c, {"TShirt": Color.WHITE})
	var ma: Array = _surface(a, "_TShirt")
	var mb: Array = _surface(b, "_TShirt")
	var mc: Array = _surface(c, "_TShirt")
	var ta := (ma[0] as MeshInstance3D).get_active_material(ma[1]) as StandardMaterial3D
	var tb := (mb[0] as MeshInstance3D).get_active_material(mb[1]) as StandardMaterial3D
	var tc := (mc[0] as MeshInstance3D).get_active_material(mc[1]) as StandardMaterial3D
	check(ta == tb, "same colour = one shared material")
	check(ta != tc and tc.albedo_color.is_equal_approx(Color.WHITE), "the original keeps its colour")
	check(ta.albedo_color.b > ta.albedo_color.r + 0.2, "the tint arrives (%s)" % ta.albedo_color)
	check(ta.albedo_texture == tc.albedo_texture and ta.albedo_texture != null, "no extra texture")
	for n in [a, b, c]:
		n.free()

func _crowd() -> void:
	var looks := PedLooks.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var order: Array[String] = []
	var bodies := {}
	for i in 60:
		var look := looks.pick(rng)
		order.append(look["key"])
		bodies[look["body"]] = true
	var seen := {}
	var soon := 0
	for i in order.size():
		if seen.has(order[i]) and i - int(seen[order[i]]) <= PedLooks.RECENT:
			soon += 1
		seen[order[i]] = i
	check(seen.size() >= 25, "60 people show %d different looks" % seen.size())
	check(bodies.size() == looks.bodies.size(), "every body model appears (%d of %d)" % [bodies.size(), looks.bodies.size()])
	check(soon == 0, "nobody returns within %d people (%d did)" % [PedLooks.RECENT, soon])
