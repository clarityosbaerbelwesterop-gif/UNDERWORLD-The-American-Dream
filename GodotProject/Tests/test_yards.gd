extends SceneTree
## T-OW-21 - the yards behind the houses are lived in: small scenes in the middle of every block, nothing stands
## in a wall, and what is hidden there can be found, taken and comes back later; a neighbour serves food.
## Negative controls (debug builds only): UW_YARD_SABOTAGE=1 pushes every piece 6 m sideways -> FAIL;
## UW_INTERIOR_SABOTAGE=nostream | free (interior_system.gd) -> FAIL.
const SLOT := "campaign3_world_la"
const PIECES := ["SM_LA_Clothesline", "SM_LA_PicnicTable", "SM_LA_LawnChair", "SM_LA_Grill", "SM_LA_Shed", "SM_LA_RaisedBed",
	"SM_LA_Hoop", "SM_LA_TirePile", "SM_LA_WoodFence", "SM_LA_ACUnit", "SM_LA_Pool", "SM_LA_Container", "SM_LA_ContainerOpen"]

var fails := 0
var boxes := {}


func check(ok: bool, what: String) -> void:
	print("[GPTEST][%s] %s" % ["PASS" if ok else "FAIL", what])
	fails += int(not ok)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func until(cond: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if cond.call():
			return true
		await physics_frame
	return cond.call()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("[GPTEST] == yards (T-OW-21)")
	for city in ["LA", "NY"]:
		_layout(city)
	WorldLayout.set_city("LA")
	await _play()
	print("[GPTEST] RESULT: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)


func _box(path: String, n: Node3D) -> AABB:
	if not boxes.has(path):
		var out := AABB()
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var t := m.transform
			var up := m.get_parent()
			while up != n:
				t = (up as Node3D).transform * t
				up = up.get_parent()
			out = t * m.get_aabb() if not out.has_volume() else out.merge(t * m.get_aabb())
		boxes[path] = out
	return boxes[path]


func _layout(city: String) -> void:
	WorldLayout.set_city(city)
	var data := WorldLayout.data()
	var yards: Array = data.get("yards", [])
	var sets := {}
	var finds := 0
	for y: Dictionary in yards:
		finds += (y.finds as Array).size()
		for s: String in y.sets:
			sets[s] = int(sets.get(s, 0)) + 1
	check(yards.size() >= 48, "%s: %d of 64 blocks have a yard with something in it" % [city, yards.size()])
	check(finds >= 100 and sets.size() >= 7, "%s: %d places to look, %d kinds of scene %s" % [city, finds, sets.size(), sets])
	var push := 6.0 if OS.is_debug_build() and OS.get_environment("UW_YARD_SABOTAGE") == "1" else 0.0
	var seen := {}
	var inside := PackedStringArray()
	var count := 0
	for cx in WorldLayout.CELLS:
		for cz in WorldLayout.CELLS:
			var cell := (load(WorldLayout.cell_dir() + "Cell_%d_%d.tscn" % [cx, cz]) as PackedScene).instantiate() as Node3D
			for p: Node3D in cell.get_node("Props").get_children():
				var piece := p.scene_file_path.get_file().get_basename()
				if piece not in PIECES:
					continue
				seen[piece] = true
				count += 1
				var a := p.transform * _box(p.scene_file_path, p)
				var area := Rect2(a.position.x + push, a.position.z, a.size.x, a.size.z)
				area = area.grow(-minf(0.05, minf(area.size.x, area.size.y) * 0.25))   # touching is fine; a fence is thin
				for b: Dictionary in data.buildings:
					if Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3]).intersects(area):
						inside.append("%s %s in %s" % [piece, p.position, b.kit])
			cell.free()
	check(count >= 400 and seen.size() >= 11, "%s: %d pieces of %d kinds stand in the yards" % [city, count, seen.size()])
	check(inside.is_empty(), "%s: none of them in a wall (%d) %s" % [city, inside.size(), inside.slice(0, 3)])


func _play() -> void:
	CampaignSlots.active = 3
	SaveGame.delete(SLOT)
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	root.add_child(w)
	await frames(60)
	var it := w.get_node("Interiors") as InteriorSystem
	var yard: Dictionary = {}
	for y: Dictionary in WorldLayout.data().yards:
		if y.has("grill") and (y.finds as Array).any(func(f): return it.find_at(y.id, "find_" + "abc"[(y.finds as Array).find(f)]) != "none"):
			yard = y
			break
	check(not yard.is_empty(), "a yard with a grill and something to find")
	if yard.is_empty():
		return
	var centre := WorldLayout.v3(yard.pos)
	w.player.health.invulnerable = true
	w.player.global_position = centre + WorldLayout.v3(yard.grill) + Vector3(0, 0.1, 0)
	await until(func(): return it.open_sites.has(yard.id), 20.0)
	check(it.open_sites.has(yard.id), "the yard comes alive when the player is there")
	if not it.open_sites.has(yard.id):
		return
	var site: Dictionary = it.open_sites[yard.id]
	# what lies there can be stood next to and picked up
	var space := w.get_world_3d().direct_space_state
	var body := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.8
	body.shape = capsule
	body.collision_mask = 1
	var stand := func(p: Vector3) -> Vector3:
		for ring: float in [0.7, 1.0, 1.3]:
			for k in 12:
				var at := Vector3(p.x, 0, p.z) + Vector3(ring, 0, 0).rotated(Vector3.UP, TAU * k / 12.0)
				body.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 0.98, 0))
				if space.intersect_shape(body, 1).is_empty():
					return at
		return Vector3.INF
	var got := 0
	var laid: int = site.finds.size()
	var point := ""
	for p: String in site.finds.keys():
		var at: Vector3 = stand.call(centre + (site.points[p] as Vector3))
		if at == Vector3.INF:
			continue
		if site.finds[p].what == "medkit":
			w.player.health.health = 20.0
		w.player.global_position = at + Vector3(0, 0.05, 0)
		w.player.velocity = Vector3.ZERO
		await frames(6)
		if it._nearest(InteriorSystem.REACH).get("point", "") == p and w.player.try_interact() == true:
			got += 1
			point = p
	check(laid > 0 and got == laid, "%d of %d things found can be picked up" % [got, laid])
	it._close(yard.id)
	await until(func(): return it.open_sites.has(yard.id), 10.0)
	check(point != "" and not it.open_sites[yard.id].finds.has(point), "it does not lie there again at once")
	# the neighbour at the grill
	site = it.open_sites[yard.id]
	var cook: bool = await until(func(): return is_instance_valid(it.open_sites[yard.id].clerk), 20.0)
	check(cook, "a neighbour stands at the grill")
	if cook:
		w.player.global_position = stand.call(centre + WorldLayout.v3(yard.grill)) + Vector3(0, 0.05, 0)
		w.player.health.health = 30.0
		await frames(60)
		var had: float = w.player.health.health
		check(it._clerk_serves(site), "and is at ease (%s)" % (site.clerk as NPCController).fsm.state)
		w.player.try_interact()
		check(w.player.health.health >= had + 30.0, "a hot dog helps (%d -> %d)" % [int(had), int(w.player.health.health)])
		check(not it.options(site).any(func(o): return o.point == "grill"), "one is enough for now")
	w.queue_free()
	await frames(3)
	SaveGame.delete(SLOT)
