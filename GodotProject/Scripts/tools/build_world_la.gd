extends SceneTree
## T-OW-01 - builds the open-world LA district from the WorldLayout grid:
##   res://Scenes/World/LA/Cell_<x>_<z>.tscn  (16 streamed cells: streets, buildings, props, parked
##                                             cars, ground + kerb collision, baked navmesh)
##   res://Scenes/World/LA/Shared/*.mesh       (painted kit meshes shared by every cell)
##   res://Data/World/LA_EastHollow.json       (buildings, parking, anchors, side jobs for runtime)
## Seeded (same seed -> same city). Run: godot --headless --path GodotProject --script res://Scripts/tools/build_world_la.gd
## Then the world root scene is written by the same run: res://Scenes/World/LA_World.tscn.

const CellCollision := preload("res://Scripts/world/cell_collision.gd")
const KIT := "res://Assets/Environment/LA/"
const KIT_NY := "res://Assets/Environment/NY/"
const VEG := "res://Assets/Environment/Vegetation/"
## T-OW-04: UW_WORLD_CITY=NY builds Brooklyn (NY kit, street trees, taxis, overcast) on the same grid.
var CITY := "LA"
var SHARED := "res://Scenes/World/LA/Shared/"
var WORLD_SCENE := "res://Scenes/World/LA_World.tscn"
const SEED := 20261130
const L := preload("res://Scripts/world/world_layout.gd")
const PARK_GAP := 7.5            # m from middle to middle of two cars at the same kerb

const ZONE_BUILDINGS := {
	"east_hollow": ["SM_LA_Bldg_ShopStucco", "SM_LA_Bldg_LiquorStore", "SM_LA_Bldg_Apartment4F", "SM_LA_Bldg_Apartment4F",
		"SM_LA_Bldg_Motel", "SM_LA_Bldg_GasStation", "SM_LA_Bldg_ShopStucco", "SM_LA_Bldg_GarageM01"],
	"downtown": ["SM_LA_Bldg_OfficeDowntown", "SM_LA_Bldg_OfficeDowntown", "SM_LA_Bldg_Apartment4F", "SM_LA_Bldg_LiquorStore"],
	"crestmont": ["SM_LA_Bldg_VillaCrestmont"],
	"harbor": ["SM_LA_Bldg_Warehouse", "SM_LA_Bldg_Warehouse", "SM_LA_Bldg_Hangar", "SM_LA_Bldg_GarageM01"],
	"park_slope": ["SM_NY_Bldg_Brownstone", "SM_NY_Bldg_Brownstone", "SM_NY_Bldg_Brownstone", "SM_NY_Bldg_Brownstone", "SM_NY_Bldg_Tenement"],
	"flatbush": ["SM_NY_Bldg_Tenement", "SM_NY_Bldg_Tenement", "SM_NY_Bldg_Bodega", "SM_NY_Bldg_Brownstone", "SM_NY_Bldg_Brownstone"],
	"bk_downtown": ["SM_NY_Bldg_Bank", "SM_NY_Bldg_Tenement", "SM_LA_Bldg_OfficeDowntown", "SM_NY_Bldg_Tenement"],
	"waterfront": ["SM_LA_Bldg_Warehouse", "SM_LA_Bldg_Warehouse", "SM_LA_Bldg_GarageM01", "SM_NY_Bldg_Tenement"],
}
const ZONE_GROUND := {   # lot surface colour behind / between buildings
	"east_hollow": Color(0.44, 0.42, 0.39), "downtown": Color(0.40, 0.40, 0.41),
	"crestmont": Color(0.42, 0.38, 0.25), "harbor": Color(0.36, 0.35, 0.33),
	"park_slope": Color(0.30, 0.29, 0.28), "flatbush": Color(0.31, 0.31, 0.32), "bk_downtown": Color(0.30, 0.30, 0.32),
	"waterfront": Color(0.28, 0.29, 0.30),
}
## T-LOOK-11: [open soil 0..1, how much grows, its colour, slab size in m]
const ZONE_LAND := {
	"east_hollow": [0.0, 0.8, Color(0.33, 0.33, 0.16), 4.5], "downtown": [0.0, 0.25, Color(0.28, 0.31, 0.16), 3.0],
	"crestmont": [1.0, 0.72, Color(0.35, 0.38, 0.18), 4.5], "harbor": [0.0, 0.9, Color(0.36, 0.34, 0.20), 7.0],
	"park_slope": [0.0, 0.7, Color(0.18, 0.25, 0.11), 3.0], "flatbush": [0.0, 0.6, Color(0.20, 0.24, 0.12), 4.5],
	"bk_downtown": [0.0, 0.2, Color(0.20, 0.24, 0.12), 3.0], "waterfront": [0.0, 0.8, Color(0.25, 0.26, 0.15), 7.0],
}
const PARK_CARS := ["VH_Sedan_01", "VH_Muscle_01", "VH_Pickup_01", "VH_Van_01", "VH_Taxi_NY_01"]

var rng := RandomNumberGenerator.new()
# These pieces were added after Brooklyn's streets and mission anchors were laid out.
# Their placement must never re-roll the next building, tree, parking spot or subway.
const NY_TRIM := ["SM_LA_Sign_Wall", "SM_LA_Sign_Projecting", "SM_LA_Awning", "SM_LA_Sign_Pole"]
var trim_rng := RandomNumberGenerator.new()
const Yards := preload("res://Scripts/tools/yard_sets.gd")
var yard_rng := RandomNumberGenerator.new()      # T-OW-21: own draws, nothing else in the city moves
var kept := PackedVector2Array()
var kit := {}          # name -> PackedScene
var aabb := {}         # name -> AABB of the visible meshes (local)
var shared := {}       # key -> Mesh (saved, external)
var mats := {}
var _mounts: Array[Dictionary] = []
var data := {"version": 1, "seed": SEED, "buildings": [], "parking": [], "yards": [], "anchors": {}, "side_jobs": [],
	"grid": {"origin": L.ORIGIN, "pitch": L.PITCH, "roads": L.ROADS}}


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	GradedWorld.suspended = true
	CITY = OS.get_environment("UW_WORLD_CITY") if OS.get_environment("UW_WORLD_CITY") != "" else "LA"
	L.set_city(CITY)
	SHARED = L.cell_dir() + "Shared/"
	WORLD_SCENE = "res://Scenes/World/%s_World.tscn" % CITY
	rng.seed = SEED + (0 if CITY == "LA" else 1)
	trim_rng.seed = SEED + 2
	yard_rng.seed = SEED + 3 + (0 if CITY == "LA" else 1)
	kept = Yards.kept_places()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(L.cell_dir()))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHARED))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://Data/World/"))
	if not _load_kit():
		quit(1)
		return
	_make_shared()
	# A single-cell build must consume the preceding blocks' random draws and
	# generated node names. Only bake and save the requested cell in this mode.
	var only := OS.get_environment("UW_WORLD_ONLY_CELL")   # e.g. "1,2"
	for cz in L.CELLS:
		for cx in L.CELLS:
			var selected := only == "%d,%d" % [cx, cz]
			await _build_cell(Vector2i(cx, cz), only == "" or selected)
			if selected:
				quit(0)
				return
	if only != "":
		push_error("[WORLD] no such cell: " + only)
		quit(1)
		return
	_anchors_and_jobs()
	var f := FileAccess.open(L.data_path(), FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	print("[WORLD] data: %d buildings, %d parking spots, %d side jobs -> %s" % [
		data["buildings"].size(), data["parking"].size(), data["side_jobs"].size(), L.data_path()])
	_build_world_root()
	quit(0)


# --- kit ------------------------------------------------------------------------------------
func _load_kit() -> bool:
	for dir in [KIT, KIT_NY, VEG]:
		for n in DirAccess.get_directories_at(dir):
			var p: String = dir + n + "/" + n + ".glb"
			if (n.begins_with("SM_LA_") or n.begins_with("SM_NY_") or n.begins_with("SM_Veg_")) and ResourceLoader.exists(p):
				kit[n] = load(p)
				if kit[n] == null:
					push_error("[WORLD] failed to load " + p)
					return false
				aabb[n] = _scene_aabb(kit[n])
	for n in ["SM_Prop_Barrel", "SM_Prop_Pallet"]:   # T-OW-21 yards
		kit[n] = load("res://Assets/Props/%s/%s.glb" % [n, n])
		aabb[n] = _scene_aabb(kit[n])
	print("[WORLD] kit: %d pieces" % kit.size())
	# Preflight before rewriting shared meshes, scenes or layout. Missing imports
	# used to produce empty cells and thousands of zero-sized building records.
	var required := ["SM_LA_Road_Straight", "SM_LA_Road_Crosswalk", "SM_LA_Road_Intersection", "SM_LA_Sidewalk_Curb"]
	for z in L.BLOCKS:
		for x in L.BLOCKS:
			required.append_array(ZONE_BUILDINGS[L.zone(x, z)])
			required.append_array(Yards.ZONES[L.zone(x, z)].wall.keys() + ["SM_LA_WoodFence"])
	for s: Dictionary in Yards.SETS.values():
		required.append_array(s.props.map(func(e): return e[0]))
	if OS.is_debug_build() and OS.get_environment("UW_KIT_SABOTAGE") == "1":
		aabb.erase("SM_LA_Road_Straight")
	for piece in required:
		if not aabb.has(piece) or not (aabb[piece] as AABB).has_volume():
			push_error("[WORLD] missing or empty kit mesh: %s. Run Godot --import first." % piece)
			return false
	return true


func _scene_aabb(ps: PackedScene) -> AABB:
	var inst := ps.instantiate()
	var out := AABB()
	var first := true
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).begins_with("UCX") or (mi as MeshInstance3D).mesh == null:
			continue
		var a: AABB = _chain(mi, inst) * (mi as MeshInstance3D).mesh.get_aabb()
		out = a if first else out.merge(a)
		first = false
	inst.free()
	return out


func _chain(n: Node, top: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var w := n
	while w != null and w != top:
		if w is Node3D:
			xf = (w as Node3D).transform * xf
		w = w.get_parent()
	return xf


func _tex_mat(base: String, tint: Color, fallback: Color, uv_scale := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = fallback
	m.roughness = 0.9
	for ext in [".png", ".jpg"]:
		if ResourceLoader.exists(base + "_D" + ext):
			m.albedo_texture = load(base + "_D" + ext)
			m.albedo_color = tint
			break
	for ext in [".png", ".jpg"]:
		if ResourceLoader.exists(base + "_N" + ext):
			m.normal_enabled = true
			m.normal_texture = load(base + "_N" + ext)
			break
	m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	return m


## Painted kit meshes (asphalt / concrete overrides keep the lane markings), saved once and
## referenced by every cell, so a cell .tscn holds transforms, not mesh copies.
func _make_shared() -> void:
	var asphalt := _tex_mat(KIT + "SM_LA_Road_Straight/SM_LA_Road_Straight_T_LA_Asphalt", Color(0.85, 0.85, 0.85), Color(0.15, 0.15, 0.16), 2.5)
	var concrete := _tex_mat(KIT + "SM_LA_Sidewalk_Curb/SM_LA_Sidewalk_Curb_T_LA_Concrete", Color(1.05, 1.05, 1.05), Color(0.62, 0.60, 0.56))
	ResourceSaver.save(asphalt, SHARED + "M_World_Asphalt.tres")
	ResourceSaver.save(concrete, SHARED + "M_World_Concrete.tres")
	asphalt = load(SHARED + "M_World_Asphalt.tres")
	concrete = load(SHARED + "M_World_Concrete.tres")
	for entry in [["road", "SM_LA_Road_Straight", "Asphalt", asphalt], ["crosswalk", "SM_LA_Road_Crosswalk", "Asphalt", asphalt],
			["intersection", "SM_LA_Road_Intersection", "Asphalt", asphalt], ["sidewalk", "SM_LA_Sidewalk_Curb", "Concrete", concrete]]:
		var ps: PackedScene = kit.get(entry[1])
		if ps == null:
			continue
		var inst := ps.instantiate()
		var mi: MeshInstance3D = null
		for c in inst.find_children("*", "MeshInstance3D", true, false):
			if not String(c.name).begins_with("UCX") and (c as MeshInstance3D).mesh != null:
				mi = c
				break
		if mi == null:
			inst.free()
			continue
		var mesh := mi.mesh.duplicate() as Mesh
		for i in mesh.get_surface_count():
			var m = mesh.surface_get_material(i)
			if m is BaseMaterial3D and String((m as BaseMaterial3D).resource_name).contains(entry[2]):
				mesh.surface_set_material(i, entry[3])
		var path: String = SHARED + entry[0] + ".mesh"
		ResourceSaver.save(mesh, path)
		shared[entry[0]] = load(path)
		shared[entry[0] + "_xf"] = _chain(mi, inst)
		inst.free()
	var city_zones := ["east_hollow", "downtown", "crestmont", "harbor"] if CITY == "LA" else ["park_slope", "flatbush", "bk_downtown", "waterfront"]
	for z in city_zones:
		ResourceSaver.save(_land(ZONE_GROUND[z], ZONE_LAND[z]), SHARED + "M_Lot_%s.tres" % z)
		mats[z] = load(SHARED + "M_Lot_%s.tres" % z)
	print("[WORLD] shared meshes: %s" % str(shared.keys().filter(func(k): return not String(k).ends_with("_xf"))))


func _land(tint: Color, how: Array) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://Scripts/game/lot_ground.gdshader")
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("wild", how[0])
	m.set_shader_parameter("green", how[1])
	m.set_shader_parameter("growth", how[2])
	m.set_shader_parameter("slab", how[3])
	m.set_shader_parameter("grain_map", load("res://Assets/Materials/Own/MAT_Asphalt_Worn/MAT_Asphalt_Worn_normal.png"))
	return m


# --- cell -----------------------------------------------------------------------------------
var _interiors := {}

func _build_cell(c: Vector2i, write_cell: bool) -> void:
	var cell := Node3D.new()
	cell.name = "Cell_%d_%d" % [c.x, c.y]
	root.add_child(cell)
	var streets := MeshBatch.new(cell, "Streets", SHARED)
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	cell.add_child(ground)
	var buildings := Node3D.new()
	buildings.name = "Buildings"
	cell.add_child(buildings)
	var props := Node3D.new()
	props.name = "Props"
	cell.add_child(props)
	var parked := Node3D.new()
	parked.name = "Parked"
	cell.add_child(parked)
	var cc := L.cell_center(c)
	var h := L.CELL_SIZE * 0.5
	# ground: one slab under the cell (top at y = 0) + lot surfaces per block
	_box_shape(ground, Vector3(L.CELL_SIZE, 1.0, L.CELL_SIZE), cc + Vector3(0, -0.5, 0))
	# roads that belong to this cell: x road i belongs to the cell its centre line falls in
	for k in L.ROADS:
		var rc := L.road_coord(k)
		# N-S road at x = rc, E-W road at z = rc, pieces along the other axis inside this cell
		for j in L.ROADS - 1:
			var z0 := L.road_coord(j)
			for along in [true, false]:   # true: N-S road (fixed x), false: E-W road (fixed z)
				var fixed := rc
				var owner_pos := Vector3(fixed, 0, z0 + L.PITCH * 0.5) if along else Vector3(z0 + L.PITCH * 0.5, 0, fixed)
				if L.cell_of(owner_pos) != c:
					continue
				for p in 5:
					var t := z0 + L.INTERSECTION_HALF + 7.0 + 14.0 * p
					var key := "crosswalk" if p == 0 or p == 4 else "road"
					var rot := 0.0 if along else PI * 0.5
					if p == 4:
						rot += PI
					var pos := Vector3(fixed, 0, t) if along else Vector3(t, 0, fixed)
					streets.add(key, Transform3D(Basis(Vector3.UP, rot), pos) * shared.get(key + "_xf", Transform3D.IDENTITY))
				# sidewalks both sides, 66 m between the corner squares, scaled 66/70 along
				for side in [-1.0, 1.0]:
					var off: float = fixed + side * (L.ROAD_HALF + L.SIDEWALK * 0.5)
					for p in 7:
						var t2 := z0 + L.ROAD_HALF + L.SIDEWALK + (66.0 / 7.0) * (p + 0.5)
						var b := Basis(Vector3.UP, 0.0 if along else PI * 0.5) * Basis.from_scale(Vector3(1, 1, 66.0 / 70.0))
						if side < 0:
							b = Basis(Vector3.UP, PI) * b
						var pos2 := Vector3(off, 0, t2) if along else Vector3(t2, 0, off)
						streets.add("sidewalk", Transform3D(b, pos2) * shared.get("sidewalk_xf", Transform3D.IDENTITY))
					var cpos := Vector3(off, 0.08, z0 + L.PITCH * 0.5) if along else Vector3(z0 + L.PITCH * 0.5, 0.08, off)
					var csize := Vector3(L.SIDEWALK, 0.16, 66.0) if along else Vector3(66.0, 0.16, L.SIDEWALK)
					_box_shape(ground, csize, cpos)
	# intersections + corner squares owned by the cell the node falls in
	for i in L.ROADS:
		for j in L.ROADS:
			var np := L.node_pos(i, j)
			if L.cell_of(np) != c:
				continue
			streets.add("intersection", Transform3D(Basis.IDENTITY, np) * shared.get("intersection_xf", Transform3D.IDENTITY))
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var cp := np + Vector3(sx * (L.ROAD_HALF + 2.0), 0, sz * (L.ROAD_HALF + 2.0))
					streets.add("sidewalk", Transform3D(Basis.from_scale(Vector3(1, 1, 0.4)), cp) * shared.get("sidewalk_xf", Transform3D.IDENTITY))
					_box_shape(ground, Vector3(4, 0.16, 4), cp + Vector3(0, 0.08, 0))
					# traffic lights on the inner intersections, mast arm over the road
					if i > 0 and j > 0 and i < L.ROADS - 1 and j < L.ROADS - 1 and sx * sz > 0 and kit.has("SM_LA_TrafficLight"):
						var lp := np + Vector3(sx * 6.4, 0.16, sz * 6.4)
						_prop("SM_LA_TrafficLight", props, lp, atan2(-sx, 0.0))   # mast arm (+Z local) over the N-S road
	# blocks of this cell
	for bz in range(c.y * 2, c.y * 2 + 2):
		for bx in range(c.x * 2, c.x * 2 + 2):
			_block(bx, bz, cell, buildings, props, parked)
	streets.finish()
	# navmesh from the collision geometry of this cell
	var nav := NavigationRegion3D.new()
	nav.name = "NavRegion"
	cell.add_child(nav)
	var nm := NavigationMesh.new()
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 2.0
	nm.agent_max_climb = 0.25
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	# T-AI-05: cells meet in the middle of a street. Without the neighbour's half of that street the bake
	# keeps the agent radius away from the edge on both sides, and nobody can cross: one metre of gap.
	nm.border_size = NAV_BORDER
	nm.filter_baking_aabb = AABB(cc - Vector3(h + NAV_BORDER, 2, h + NAV_BORDER), Vector3(L.CELL_SIZE + NAV_BORDER * 2.0, 60, L.CELL_SIZE + NAV_BORDER * 2.0))
	if CITY == "LA":
		CellCollision.prepare(cell)
		cell.set_script(CellCollision)
	await process_frame
	await physics_frame
	_mount_on_facades(props, buildings)
	_clear_doorways(props, buildings)
	if not write_cell:
		cell.queue_free()
		await process_frame
		return
	var src := NavigationMeshSourceGeometryData3D.new()
	var fittings := _shop_fittings(cell, buildings)   # T-OW-19: people walk around the counters
	NavigationServer3D.parse_source_geometry_data(nm, src, cell)
	fittings.free()
	_street_beyond(src, c, cc, h)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	nav.navigation_mesh = nm
	_save_cell(cell, c)
	print("[WORLD] cell %d,%d: %d buildings, %d props, %d parked, navmesh %d polys" % [c.x, c.y,
		buildings.get_child_count(), props.get_child_count(), parked.get_child_count(), nm.get_polygon_count()])
	cell.queue_free()
	await process_frame


const NAV_BORDER := 1.0

## The strip of street on the far side of every edge that has a neighbour (flat road, nothing stands there).
func _street_beyond(src: NavigationMeshSourceGeometryData3D, c: Vector2i, cc: Vector3, h: float) -> void:
	const W := 3.0
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n := c + d
		if n.x < 0 or n.y < 0 or n.x >= L.CELLS or n.y >= L.CELLS:
			continue
		var along := Vector3(absf(d.y), 0, absf(d.x))
		var out := Vector3(d.x, 0, d.y)
		var a := cc + out * h - along * (h + (W if _has_cell(c + Vector2i(-absi(d.y), -absi(d.x)) + d) else 0.0))
		var b := cc + out * h + along * (h + (W if _has_cell(c + Vector2i(absi(d.y), absi(d.x)) + d) else 0.0))
		var o := out * W
		# clockwise seen from above
		var quad := PackedVector3Array([a, a + o, b, b, a + o, b + o])
		if (quad[1] - quad[0]).cross(quad[2] - quad[0]).y > 0.0:
			quad = PackedVector3Array([a, b, a + o, b, b + o, a + o])
		src.add_faces(quad, Transform3D.IDENTITY)

func _has_cell(n: Vector2i) -> bool:
	return n.x >= 0 and n.y >= 0 and n.x < L.CELLS and n.y < L.CELLS

## T-OW-19: nothing stands in front of a door one can walk (or drive) through. Street furniture there
## slides along the kerb to the side of the doorway, or goes if that spot is taken. Uses no random numbers,
## so the rest of the city stays where it is.
func _clear_doorways(props: Node3D, buildings: Node3D) -> void:
	var moved := 0
	var dropped := 0
	for b: Node3D in buildings.get_children():
		var type: Dictionary = _walk_in(b)
		if type.is_empty():
			continue
		var to_door := b.transform.affine_inverse()
		for p: Node3D in props.get_children():
			if p.position.y > 1.0:
				continue
			var l: Vector3 = to_door * p.position
			var half := 2.3 if p.scene_file_path.contains("BusStop") else 0.7
			var keep := float(type.door) + half
			var out := l.z - float(type.room[1])
			if absf(l.x) >= keep or out < -0.5 or out > 6.5:
				continue
			l.x = (keep + 0.05) * (1.0 if l.x >= 0.0 else -1.0)
			var spot: Vector3 = b.transform * l
			var free := true
			for o: Node3D in props.get_children():
				free = free and (o == p or o.position.y > 1.0 or o.position.distance_to(spot) > 1.0)
			if free:
				p.position = spot
				moved += 1
			else:
				props.remove_child(p)
				p.queue_free()
				dropped += 1
	if moved + dropped > 0:
		print("[WORLD]   doorways cleared: %d props moved, %d dropped" % [moved, dropped])


func _walk_in(b: Node3D) -> Dictionary:
	if _interiors.is_empty():
		_interiors = JSON.parse_string(FileAccess.get_file_as_string(InteriorSystem.DATA)).types
	return _interiors.get(b.scene_file_path.get_file().get_basename(), {})


## The furniture the game streams in (InteriorSystem) - only while the navmesh is baked, never saved.
func _shop_fittings(cell: Node3D, buildings: Node3D) -> Node3D:
	var out := Node3D.new()
	cell.add_child(out)
	for b: Node3D in buildings.get_children():
		var type := _walk_in(b)
		if type.has("scene"):
			var fit := (load(type.scene) as PackedScene).instantiate() as Node3D
			fit.transform = b.transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.16, 0))
			out.add_child(fit)
	return out


func _box_shape(body: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = pos
	body.add_child(cs)


func _prop(name: String, parent: Node3D, pos: Vector3, rot_y: float) -> Node3D:
	var ps: PackedScene = kit.get(name)
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	inst.name = name.trim_prefix("SM_LA_")
	parent.add_child(inst)
	inst.position = pos
	inst.rotation.y = rot_y
	if name == "SM_LA_PalmTree":      # no two alike; by place, so that no other draw of the city moves
		inst.scale = Vector3.ONE * lerpf(0.86, 1.42, float(hash(Vector2i(Vector2(pos.x, pos.z) * 10.0)) % 1000) / 999.0)
	return inst


## Places `name` so its rotated footprint touches the street line on the street side and is
## centred on `along` (exact for off-centre kit pivots). facing = unit vector from building to street.
func _place_building(name: String, parent: Node3D, line: float, along: float, facing: Vector3, zone: String, block: Vector2i) -> float:
	var a: AABB = aabb[name]
	var rot := atan2(facing.x, facing.z)          # local +Z (the front) -> facing
	var basis := Basis(Vector3.UP, rot)
	var ra := (Transform3D(basis, Vector3.ZERO) * a)
	var pos := Vector3.ZERO
	if absf(facing.x) > 0.5:     # street to +-X: front face at x = line
		pos.x = line - (ra.end.x if facing.x > 0 else ra.position.x)
		pos.z = along - (ra.position.z + ra.size.z * 0.5)
	else:
		pos.z = line - (ra.end.z if facing.z > 0 else ra.position.z)
		pos.x = along - (ra.position.x + ra.size.x * 0.5)
	var inst := _prop(name, parent, pos, rot)
	if inst != null:
		inst.set_script(load("res://Scripts/world/building_variant.gd"))
		inst.set_meta(&"uw_tint", rng.randi() % 8)
	var fp := Transform3D(basis, pos) * a
	data["buildings"].append({"kit": name, "zone": zone, "block": [block.x, block.y], "pos": [snappedf(pos.x, 0.01), 0, snappedf(pos.z, 0.01)],
		"rot": snappedf(rot, 0.001), "rect": [snappedf(fp.position.x, 0.1), snappedf(fp.position.z, 0.1), snappedf(fp.size.x, 0.1), snappedf(fp.size.z, 0.1)],
		"height": snappedf(fp.size.y, 0.1)})
	return (ra.size.z if absf(facing.z) > 0.5 else ra.size.x)


func _block(bx: int, bz: int, cell: Node3D, buildings: Node3D, props: Node3D, parked: Node3D) -> void:
	var zone := L.zone(bx, bz)
	var r := L.block_rect(bx, bz)
	var lot := MeshInstance3D.new()
	lot.name = "Lot_%d_%d" % [bx, bz]
	var pm := PlaneMesh.new()
	pm.size = Vector2(r.size.x, r.size.y)
	lot.mesh = pm
	lot.material_override = mats[zone]
	lot.position = Vector3(r.position.x + r.size.x * 0.5, 0.012, r.position.y + r.size.y * 0.5)
	cell.add_child(lot)
	var pool: Array = ZONE_BUILDINGS[zone]
	var depth_ns := {}   # "n"/"s" -> deepest building on that side (E/W sides start behind it)
	# north side (street at z = r.position.y, facing -Z) and south side (facing +Z): full length
	for side in ["n", "s"]:
		var facing := Vector3(0, 0, -1) if side == "n" else Vector3(0, 0, 1)
		var line := r.position.y if side == "n" else r.end.y
		var x := r.position.x + rng.randf_range(0.0, 2.0)
		var deepest := 0.0
		while x < r.end.x - 6.0:
			var name: String = pool[rng.randi() % pool.size()]
			var a: AABB = aabb[name]
			var w := a.size.x
			if x + w > r.end.x:
				var fitted := pool.filter(func(n): return (aabb[n] as AABB).size.x <= r.end.x - x)
				if fitted.is_empty():
					break
				name = fitted[rng.randi() % fitted.size()]
				w = (aabb[name] as AABB).size.x
			if (aabb[name] as AABB).size.z > 30.0:
				x += 4.0
				continue
			var d := _place_building(name, buildings, line, x + w * 0.5, facing, zone, Vector2i(bx, bz))
			deepest = maxf(deepest, d)
			x += w + rng.randf_range(0.6, 3.0)
		depth_ns[side] = deepest
	for side in ["w", "e"]:
		var facing := Vector3(-1, 0, 0) if side == "w" else Vector3(1, 0, 0)
		var line := r.position.x if side == "w" else r.end.x
		var z0: float = r.position.y + float(depth_ns["n"]) + 1.0
		var z1: float = r.end.y - float(depth_ns["s"]) - 1.0
		var z := z0
		while z < z1 - 8.0:
			var name: String = pool[rng.randi() % pool.size()]
			var w := (aabb[name] as AABB).size.x
			if z + w > z1 or (aabb[name] as AABB).size.z > 28.0:
				var fitted := pool.filter(func(n): return (aabb[n] as AABB).size.x <= z1 - z and (aabb[n] as AABB).size.z <= 28.0)
				if fitted.is_empty():
					break
				name = fitted[rng.randi() % fitted.size()]
				w = (aabb[name] as AABB).size.x
			_place_building(name, buildings, line, z + w * 0.5, facing, zone, Vector2i(bx, bz))
			z += w + rng.randf_range(0.8, 3.5)
	_street_furniture(bx, bz, zone, props)
	_backlot(r, zone, props)
	_yards(r, zone, Vector2i(bx, bz), props)
	_parking(bx, bz, zone, parked)


## Block interior behind the frontage rows: service yard / gardens / storage, so the aerial view
## is not a grey slab (capture 2026-11-30).
func _backlot(r: Rect2, zone: String, props: Node3D) -> void:
	var inner := r.grow(-25.0)
	var pick: Array = {"east_hollow": [["SM_LA_Dumpster", 2], ["SM_LA_PalmTree", 2], ["SM_LA_Bush", 2], ["SM_LA_TrashCan", 2]],
		"downtown": [["SM_LA_Dumpster", 2], ["SM_LA_Bush", 3], ["SM_LA_PalmTree", 1]],
		"crestmont": [["SM_LA_PalmTree", 3], ["SM_LA_Bush", 6]],
		"harbor": [["SM_LA_Dumpster", 2], ["SM_LA_Fence_Chainlink", 4], ["SM_LA_PowerPole", 1]],
		"park_slope": [["SM_Veg_OakTree_01", 2], ["SM_LA_Bush", 3], ["SM_LA_TrashCan", 2]],
		"flatbush": [["SM_LA_Dumpster", 2], ["SM_LA_TrashCan", 3], ["SM_LA_Fence_Chainlink", 2]],
		"bk_downtown": [["SM_LA_Dumpster", 2], ["SM_LA_Bush", 2]],
		"waterfront": [["SM_LA_Dumpster", 2], ["SM_LA_Fence_Chainlink", 4], ["SM_LA_PowerPole", 1]]}[zone]
	for e in pick:
		for i in int(e[1]):
			var p := Vector3(rng.randf_range(inner.position.x, inner.end.x), 0.0, rng.randf_range(inner.position.y, inner.end.y))
			_prop(e[0], props, p, rng.randf() * TAU)
	if zone == "harbor":
		for i in 6:
			var path: String = ["res://Assets/Props/SM_Prop_Barrel/SM_Prop_Barrel.glb", "res://Assets/Props/SM_Prop_Pallet/SM_Prop_Pallet.glb"][i % 2]
			if ResourceLoader.exists(path):
				var inst := (load(path) as PackedScene).instantiate() as Node3D
				inst.name = path.get_file().get_basename()
				props.add_child(inst)
				inst.position = Vector3(rng.randf_range(inner.position.x, inner.end.x), 0.0, rng.randf_range(inner.position.y, inner.end.y))
				inst.rotation.y = rng.randf() * TAU


## T-OW-21: lived-in yards. Small scenes (yard_sets.gd) in the free middle of the block, things along the
## backs of the houses, and the places where something can be found (runtime: interior_system.gd).
func _yards(r: Rect2, zone: String, block: Vector2i, props: Node3D) -> void:
	var plan: Dictionary = Yards.ZONES[zone]
	var solid: Array[Rect2] = []
	var houses: Array = data["buildings"].filter(func(b): return Vector2i(b.block[0], b.block[1]) == block)
	for b in houses:
		solid.append(Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3]).grow(1.0))
	for p: Node3D in props.get_children():
		if r.has_point(Vector2(p.position.x, p.position.z)):
			solid.append(_footprint(p).grow(0.5))
	for k in kept:
		if r.has_point(k):
			solid.append(Rect2(k, Vector2.ZERO).grow(2.2))
	var centre := r.get_center()
	var site := {"id": "yard@%d,%d" % [block.x, block.y], "zone": zone, "pos": _arr(Vector3(centre.x, 0, centre.y)), "sets": [], "finds": []}
	var room := r.grow(-2.0)
	var picks: Array = (plan.pick as Array).duplicate()
	for n in int(plan.count):
		var id: String = picks.pop_at(picks.find(plan.first) if n == 0 and plan.has("first") else yard_rng.randi() % picks.size())
		var s: Dictionary = Yards.SETS[id]
		for attempt in 300:
			var turn := (yard_rng.randi() % 4) * PI * 0.5
			var half := Vector2(s.half[0], s.half[1]) if absf(sin(turn)) < 0.5 else Vector2(s.half[1], s.half[0])
			var at := Vector2(yard_rng.randf_range(room.position.x + half.x, room.end.x - half.x), yard_rng.randf_range(room.position.y + half.y, room.end.y - half.y))
			var area := Rect2(at - half, half * 2.0)
			if solid.any(func(o: Rect2): return o.intersects(area)):
				continue
			solid.append(area.grow(0.9))        # one walks between two of them
			_place_set(id, s, Transform3D(Basis(Vector3.UP, turn), Vector3(at.x, 0, at.y)), props, site)
			break
	for b in houses:
		_behind(b, plan, solid, r, props)
	# Nothing is hidden where nobody can go: every find needs a spot in reach that is connected to the pavement.
	var free := _walkable(r, houses, props)
	var c3 := L.v3(site.pos)
	var before: int = site.finds.size()
	site.finds = site.finds.filter(func(f): return _reach(free, r, L.v3(f) + c3))
	if site.has("grill") and not _reach(free, r, L.v3(site.grill) + c3):
		site.erase("grill")
		site.erase("cook")
	if site.finds.size() < before:
		print("[WORLD]   %s: %d of %d finds out of reach, left out" % [site.id, before - site.finds.size(), before])
	if not site.finds.is_empty():
		data["yards"].append(site)


const GRAIN := 0.25
## Cells of the block a body of 0.7 m can walk to from the pavement (0 free, 1 blocked, 2 reached).
func _walkable(r: Rect2, houses: Array, props: Node3D) -> PackedByteArray:
	var n := int(r.size.x / GRAIN)
	var g := PackedByteArray()
	g.resize(n * n)
	var block := func(o: Rect2) -> void:
		var q := Rect2(o.position - r.position, o.size).grow(0.38)
		for j in range(maxi(0, ceili(q.position.y / GRAIN - 0.5)), mini(n, floori(q.end.y / GRAIN - 0.5) + 1)):
			for i in range(maxi(0, ceili(q.position.x / GRAIN - 0.5)), mini(n, floori(q.end.x / GRAIN - 0.5) + 1)):
				g[j * n + i] = 1
	for b in houses:
		block.call(Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3]))
	for p: Node3D in props.get_children():
		if r.grow(1.0).has_point(Vector2(p.position.x, p.position.z)) and p.position.y < 1.8:
			if p.scene_file_path.contains("ContainerOpen"):      # one walks in: three walls and half a door
				for wall: Rect2 in [Rect2(-3.03, -1.22, 6.06, 0.12), Rect2(-3.03, 1.10, 6.06, 0.28), Rect2(-3.03, -1.22, 0.12, 2.44), Rect2(2.95, -1.22, 0.08, 1.22)]:
					var w: AABB = p.transform * AABB(Vector3(wall.position.x, 0, wall.position.y), Vector3(wall.size.x, 1, wall.size.y))
					block.call(Rect2(w.position.x, w.position.z, w.size.x, w.size.z))
				continue
			block.call(_footprint(p).grow(-0.3) if p.scene_file_path.contains("Tree") else _footprint(p))
	var todo := PackedInt32Array()
	for k in n:
		for e in [k, (n - 1) * n + k, k * n, k * n + n - 1]:
			if g[e] == 0:
				g[e] = 2
				todo.append(e)
	while not todo.is_empty():
		var at := todo[todo.size() - 1]
		todo.remove_at(todo.size() - 1)
		for step in [-1, 1, -n, n]:
			var to: int = at + step
			if to < 0 or to >= n * n or g[to] != 0 or (absi(step) == 1 and to / n != at / n):
				continue
			g[to] = 2
			todo.append(to)
	return g


func _reach(g: PackedByteArray, r: Rect2, p: Vector3) -> bool:
	var n := int(r.size.x / GRAIN)
	for j in n:
		for i in n:
			if g[j * n + i] == 2 and r.position.distance_to(Vector2(p.x, p.z) - Vector2(i + 0.5, j + 0.5) * GRAIN) < 1.3:
				return true
	return false


func _place_set(id: String, s: Dictionary, xf: Transform3D, props: Node3D, site: Dictionary) -> void:
	for e: Array in s.props:
		var stacked: float = e[4] if e.size() > 4 else 0.0
		var sway := 0.0 if String(e[0]) in ["SM_LA_Pool", "SM_LA_Container", "SM_LA_ContainerOpen"] or stacked > 0.0 else yard_rng.randf_range(-0.09, 0.09)
		_prop(e[0], props, xf * Vector3(e[1], stacked, e[2]), xf.basis.get_euler().y + deg_to_rad(float(e[3])) + sway)
	site.sets.append(id)
	var c := L.v3(site.pos)
	for f: Array in s.finds:
		if site.finds.size() < 3:
			site.finds.append(_arr(xf * Vector3(f[0], f[1], f[2]) - c))
	if s.has("grill") and not site.has("grill"):
		site["grill"] = _arr(xf * L.v3(s.grill[0]) - c)
		site["cook"] = _arr(xf * L.v3(s.grill[1]) - c)


## Air conditioners and sheds on the back wall, and a board fence between two gardens.
func _behind(b: Dictionary, plan: Dictionary, solid: Array[Rect2], r: Rect2, props: Node3D) -> void:
	var rect := Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3])
	var out := Vector2(-sin(float(b.rot)), -cos(float(b.rot))).round()      # away from the street
	var side := Vector2(out.y, -out.x)
	var edge := rect.get_center() + out * (rect.size * 0.5).dot(out.abs())
	var wide := (rect.size * 0.5).dot(side.abs())
	var turn := atan2(out.x, out.y)
	for piece: String in plan.wall:
		if yard_rng.randf() >= float(plan.wall[piece]):
			continue
		var a: AABB = aabb[piece]
		var along := yard_rng.randf_range(-wide + 1.6, wide - 1.6)
		var at := edge + side * along + out * (0.12 - a.position.z)
		_lean(piece, at, turn, rect, solid, r, props)
	if yard_rng.randf() < float(plan.fence):
		for i in 3:                              # 3 m boards, end to end, straight out from the corner of the house
			var at := edge + side * (wide - 0.1) + out * (1.7 + 3.09 * i)
			if not _lean("SM_LA_WoodFence", at, turn + PI * 0.5, rect, solid, r.grow(-7.0), props):      # never out to the street
				break


## Own house excepted, nothing may be in the way. True if it stands.
func _lean(piece: String, at: Vector2, turn: float, own: Rect2, solid: Array[Rect2], r: Rect2, props: Node3D) -> bool:
	var a := Transform3D(Basis(Vector3.UP, turn), Vector3(at.x, 0, at.y)) * (aabb[piece] as AABB)
	var area := Rect2(a.position.x, a.position.z, a.size.x, a.size.z)
	var skin := own.grow(1.0)
	if not r.encloses(area) or own.intersects(area) or solid.any(func(o: Rect2): return o.intersects(area) and not o.is_equal_approx(skin)):
		return false
	_prop(piece, props, Vector3(at.x, 0, at.y), turn)
	solid.append(area if piece == "SM_LA_WoodFence" else area.grow(0.6))
	return true


func _footprint(p: Node3D) -> Rect2:
	var piece := p.scene_file_path.get_file().get_basename()
	var at := Vector2(p.position.x, p.position.z)
	if piece.contains("Tree"):                   # one stands under a crown
		return Rect2(at, Vector2.ZERO).grow(0.6)
	var a: AABB = p.transform * (aabb.get(piece, AABB(Vector3(-0.5, 0, -0.5), Vector3.ONE)) as AABB)
	return Rect2(a.position.x, a.position.z, a.size.x, a.size.z)


## Kerb-side furniture on the four sidewalks of a block (the sidewalk of the block side).
func _street_furniture(bx: int, bz: int, zone: String, props: Node3D) -> void:
	var r := L.block_rect(bx, bz)
	var sides := [
		[Vector3(r.position.x, 0, r.position.y - L.SIDEWALK), Vector3(1, 0, 0), Vector3(0, 0, -1)],   # north sidewalk, runs +X
		[Vector3(r.position.x, 0, r.end.y + L.SIDEWALK), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(r.position.x - L.SIDEWALK, 0, r.position.y), Vector3(0, 0, 1), Vector3(-1, 0, 0)],
		[Vector3(r.end.x + L.SIDEWALK, 0, r.position.y), Vector3(0, 0, 1), Vector3(1, 0, 0)],
	]
	for s in sides:
		var start: Vector3 = s[0]
		var run: Vector3 = s[1]
		var to_road: Vector3 = s[2]
		var kerb := start + to_road * 0.0     # outer edge = kerb line (start sits on it)
		var rot_road := atan2(to_road.x, to_road.z)
		# streetlights every 22 m, 0.6 m in from the kerb, arm over the road
		for i in 3:
			var p: Vector3 = kerb - to_road * 0.6 + run * (11.0 + 22.0 * i) + Vector3(0, 0.16, 0)
			_prop("SM_LA_Streetlight" if zone not in ["harbor"] else "SM_LA_PowerPole", props, p, rot_road)
		# NY: street trees in pits on the kerb side, no palms
		if CITY == "NY" and zone != "waterfront" and kit.has("SM_Veg_PlaneTree_01"):
			for i in 3:
				if rng.randf() < 0.75:
					var pt: Vector3 = kerb - to_road * 1.0 + run * (22.0 + 22.0 * i + rng.randf_range(-2.0, 2.0)) + Vector3(0, 0.16, 0)
					# T-LOOK-13: London planes (REQ_L9_NY_STREET_TREE), crown to the road. Same two draws as before.
					var tree := _prop("SM_Veg_PlaneTree_01", props, pt, rot_road + lerpf(-0.17, 0.17, rng.randf()))
					if tree != null:
						tree.scale = Vector3.ONE * lerpf(0.76, 0.85, inverse_lerp(0.55, 0.75, rng.randf_range(0.55, 0.75)))
		# T-LOOK-12: palms stand in the strip along the kerb, between the street lamps (at 11, 33, 55 m).
		# They stood 1.1 m off the walls before, with half the crown inside the taller houses.
		if zone in ["east_hollow", "crestmont", "downtown"] and kit.has("SM_LA_PalmTree"):
			for i in 4:
				if rng.randf() < (0.85 if zone != "downtown" else 0.45):
					var p2: Vector3 = kerb - to_road * 1.0 + run * (float([4.0, 22.0, 44.0, 62.0][i]) + rng.randf_range(-1.0, 1.0)) + Vector3(0, 0.16, 0)
					_prop("SM_LA_PalmTree", props, p2, rng.randf() * TAU)
		var extras: Array = []
		match zone:
			"east_hollow":
				extras = ["SM_LA_Hydrant", "SM_LA_TrashCan", "SM_LA_NewspaperBox", "SM_LA_ParkingMeter", "SM_LA_PhoneBooth", "SM_LA_BusStop", "SM_LA_Sign_Wall", "SM_LA_Sign_Projecting", "SM_LA_Awning"]
			"downtown":
				extras = ["SM_LA_Hydrant", "SM_LA_TrashCan", "SM_LA_NewspaperBox", "SM_LA_BusStop", "SM_LA_StreetSign", "SM_LA_Sign_Wall", "SM_LA_Sign_Projecting", "SM_LA_Awning"]
			"crestmont":
				extras = ["SM_LA_Hydrant", "SM_LA_Bush", "SM_LA_Bush", "SM_LA_TrashCan", "SM_LA_Sign_Wall", "SM_LA_Awning"]
			"harbor":
				extras = ["SM_LA_Hydrant", "SM_LA_Dumpster", "SM_LA_Fence_Chainlink", "SM_LA_TrashCan", "SM_LA_Sign_Pole"]
			"park_slope":
				extras = ["SM_LA_Hydrant", "SM_LA_TrashCan", "SM_LA_TrashCan", "SM_LA_StreetSign", "SM_LA_Sign_Wall", "SM_LA_Awning"]
			"flatbush":
				extras = ["SM_LA_Hydrant", "SM_LA_TrashCan", "SM_LA_NewspaperBox", "SM_LA_PhoneBooth", "SM_NY_SubwayEntrance", "SM_LA_BusStop", "SM_LA_Sign_Projecting"]
			"bk_downtown":
				extras = ["SM_LA_Hydrant", "SM_LA_NewspaperBox", "SM_NY_SubwayEntrance", "SM_LA_StreetSign", "SM_LA_BusStop", "SM_LA_Sign_Projecting"]
			"waterfront":
				extras = ["SM_LA_Hydrant", "SM_LA_Dumpster", "SM_LA_Fence_Chainlink", "SM_LA_PowerPole", "SM_LA_Sign_Pole"]
		for e in extras:
			var draws := trim_rng if CITY == "NY" and e in NY_TRIM else rng
			if not kit.has(e) or draws.randf() < 0.35:
				continue
			var t := draws.randf_range(4.0, 62.0)
			var inset := 0.5 if e in ["SM_LA_Hydrant", "SM_LA_ParkingMeter"] else (L.SIDEWALK - 0.6)
			var p3: Vector3 = kerb - to_road * inset + run * t + Vector3(0, 0.16, 0)
			if e == "SM_NY_SubwayEntrance":
				p3 = kerb - to_road * 2.0 + run * t + Vector3(0, 0.16, 0)
			if e == "SM_LA_BusStop":
				p3 = kerb - to_road * 3.05 + run * t + Vector3(0, 0.16, 0)
			# Consume the original seeded draw so the next block keeps its layout.
			var angle := rot_road if e in ["SM_LA_BusStop", "SM_LA_NewspaperBox", "SM_LA_PhoneBooth"] else draws.randf() * TAU
			if e in ["SM_LA_Sign_Wall", "SM_LA_Sign_Projecting", "SM_LA_Awning"]:
				_mounts.append({"piece": e, "kerb": kerb + run * t, "out": to_road, "angle": rot_road})
				continue
			if e in ["SM_LA_Fence_Chainlink", "SM_LA_Dumpster"]:
				angle = rot_road
			# Flatbush west pavement: keep the walk from the room to M06 clear.
			# The stairwell is 5.2 m long: align it with the pavement between the
			# oak at z=31 and the lamp at z=42. Leave a walking lane along the
			# facade and point the open end north. Keep the booth above the oak.
			if CITY == "NY" and bx == 3 and bz == 4 and to_road == Vector3.LEFT \
					and not (OS.is_debug_build() and OS.get_environment("UW_WORLD_SABOTAGE") == "m06"):
				if e == "SM_NY_SubwayEntrance":
					p3.x = kerb.x + 1.55
					p3.z = kerb.z + 28.0
					angle = PI
				elif e == "SM_LA_PhoneBooth":
					p3.z = kerb.z + 17.0
			_prop(e, props, p3, angle)


## The kit pivots are at the bottom of the mesh. Seat the bracket against
## the actual frontage and leave a gap in the row wherever there is no wall.
func _mount_on_facades(props: Node3D, buildings: Node3D) -> void:
	var space := props.get_world_3d().direct_space_state
	for mount in _mounts:
		var piece: String = mount.piece
		var outward: Vector3 = mount.out
		var height := 2.8 if piece == "SM_LA_Awning" else 3.5
		var start: Vector3 = mount.kerb + Vector3.UP * height
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, start - outward * 9.0, 1))
		if hit.is_empty() or not buildings.is_ancestor_of(hit.collider) or outward.dot(hit.normal) < 0.8:
			continue
		var angle: float = mount.angle
		if piece == "SM_LA_Sign_Projecting":
			angle -= PI * 0.5
		_prop(piece, props, hit.position - Vector3.UP * 0.12, angle)
	_mounts.clear()


## Parking: kerb-side spots on the road along the block (lane - 2.4 m), recorded in the JSON.
## Real, enterable cars are placed for a few spots per block (the rest stay free for traffic).
func _parking(bx: int, bz: int, zone: String, parked: Node3D) -> void:
	var r := L.block_rect(bx, bz)
	var n := 2 if zone in ["east_hollow", "downtown"] else 1
	for i in n:
		var side := rng.randi() % 4
		var t := rng.randf_range(12.0, 54.0)
		var pos := Vector3.ZERO
		var rot := 0.0
		match side:
			0: # north road, park on the south kerb (driving -X lane side? kerb lane = road + 4.0)
				pos = Vector3(r.position.x + t, 0.05, r.position.y - L.SIDEWALK - 1.0); rot = PI * 0.5
			1:
				pos = Vector3(r.position.x + t, 0.05, r.end.y + L.SIDEWALK + 1.0); rot = -PI * 0.5
			2:
				pos = Vector3(r.position.x - L.SIDEWALK - 1.0, 0.05, r.position.y + t); rot = PI
			3:
				pos = Vector3(r.end.x + L.SIDEWALK + 1.0, 0.05, r.position.y + t); rot = 0.0
		# T-OW-23: two draws may hit the same kerb (three pairs in Los Angeles stood in and on top of each other).
		# The later one moves up along its kerb, towards the middle of the block; the dice stay as they are.
		var along := Vector3(1, 0, 0) if side < 2 else Vector3(0, 0, 1)
		var step := PARK_GAP if t < 33.0 else -PARK_GAP
		while _kerb_taken(pos):
			pos += along * step
		var car_id: String = PARK_CARS[rng.randi() % PARK_CARS.size()]
		if CITY == "NY":
			car_id = ["VH_Taxi_NY_01", "VH_Taxi_NY_01", "VH_Sedan_01", "VH_Van_01", "VH_Pickup_01"][rng.randi() % 5]
		if zone in ["harbor", "waterfront"]:
			car_id = ["VH_Pickup_01", "VH_Van_01"][rng.randi() % 2]
		data["parking"].append({"pos": [snappedf(pos.x, 0.01), 0.05, snappedf(pos.z, 0.01)], "rot": snappedf(rot, 0.001), "car": car_id})
		var holder := Node3D.new()
		holder.name = "ParkedSpot"
		holder.set_meta(&"uw_car", car_id)
		holder.position = pos
		holder.rotation.y = rot
		parked.add_child(holder)


## Another kerb car already stands within a car length and a bit of this place.
func _kerb_taken(pos: Vector3) -> bool:
	return data["parking"].any(func(s: Dictionary) -> bool:
		return Vector2(pos.x - float(s["pos"][0]), pos.z - float(s["pos"][2])).length() < PARK_GAP - 0.01)


func _save_cell(cell: Node3D, c: Vector2i) -> void:
	# street batches fill their MultiMesh in _ready (which ran here, headless, with an empty
	# buffer): never save that runtime MultiMesh - a sub-resource with instance_count but no
	# buffer broke threaded loading ("Parse Error" on Cell_3_1 in test_world_systems)
	for n in cell.find_children("MM_*", "MultiMeshInstance3D", true, false):
		(n as MultiMeshInstance3D).multimesh = null
	_own(cell, cell)
	var ps := PackedScene.new()
	var err := ps.pack(cell)
	if err == OK and CITY == "NY":
		err = _stable_ny_ids(ps)
	if err == OK:
		err = ResourceSaver.save(ps, L.cell_path(c))
	if err != OK:
		push_error("[WORLD] save %s failed: %d" % [L.cell_path(c), err])


## Godot 4.7 generates new IDs on every pack. Use the complete scene path, as
## different branches of a cell can contain nodes with the same name.
func _stable_ny_ids(ps: PackedScene) -> Error:
	var state := ps.get_state()
	var bundle := ps._bundled
	var ids := PackedInt32Array()
	for i in state.get_node_count():
		var path := state.get_node_path(i)
		var id := String(path).hash() & 0x7fffffff
		if id == 0 or ids.has(id):
			push_error("[WORLD] duplicate scene ID at %s" % path)
			return ERR_INVALID_DATA
		ids.append(id)
	bundle["node_ids"] = ids
	ps._bundled = bundle
	return OK


func _own(n: Node, o: Node) -> void:
	for ch in n.get_children():
		ch.owner = o
		if ch.scene_file_path == "":
			_own(ch, o)


# --- anchors, side jobs, world root --------------------------------------------------------
func _anchors_and_jobs() -> void:
	if CITY == "NY":
		_anchors_ny()
		return
	# safehouse / spawn: East Hollow, kerb of road (3, 4) area
	var spawn := L.node_pos(3, 4) + Vector3(L.ROAD_HALF + 2.0, 0.2, 18.0)
	data["anchors"]["spawn"] = [spawn.x, spawn.y, spawn.z]
	var car := L.node_pos(3, 4) + Vector3(L.ROAD_HALF - 1.0, 0.05, 24.0)
	data["anchors"]["spawn_car"] = [car.x, car.y, car.z]
	data["anchors"]["police_station"] = _arr(L.node_pos(5, 3) + Vector3(9.0, 0, 9.0))
	data["anchors"]["hospital"] = _arr(L.node_pos(2, 5) + Vector3(9.0, 0, 9.0))
	# side jobs (DRAFT - owner review, Docs/Design/SIDE_JOBS_LA.md): start markers on sidewalks
	data["side_jobs"] = [
		{"id": "SJ_Courier_01", "type": "courier", "title": "Hot Parcel", "giver": "Tía Rosa (bodega)",
			"start": _arr(L.node_pos(4, 4) + Vector3(-8.0, 0.16, 20.0)), "pickup": _arr(L.node_pos(4, 4) + Vector3(-8.0, 0.16, 22.0)),
			"dropoff": _arr(L.node_pos(7, 7) + Vector3(8.0, 0.16, -20.0)), "time_limit": 95.0, "reward": 600},
		{"id": "SJ_Bounty_01", "type": "bounty", "title": "Crows on the Corner", "giver": "Marco (phone)",
			"start": _arr(L.node_pos(2, 6) + Vector3(8.0, 0.16, 16.0)), "target": _arr(L.node_pos(2, 6) + Vector3(20.0, 0.16, 30.0)),
			"count": 4, "reward": 1200},
		{"id": "SJ_Repo_01", "type": "repo", "title": "Repo: The Blue Coupe", "giver": "Eddie's Auto Recovery",
			"start": _arr(L.node_pos(5, 5) + Vector3(-8.0, 0.16, -30.0)), "car": "VH_Muscle_01",
			"car_pos": _arr(L.node_pos(1, 2) + Vector3(L.ROAD_HALF - 1.4, 0.05, 30.0)),
			"dropoff": _arr(L.node_pos(5, 5) + Vector3(-3.0, 0.05, -40.0)), "min_health": 0.55, "reward": 900},
		{"id": "SJ_Courier_02", "type": "courier", "title": "Downtown Envelope", "giver": "Sam's office",
			"start": _arr(L.node_pos(7, 3) + Vector3(-8.0, 0.16, 25.0)), "pickup": _arr(L.node_pos(7, 3) + Vector3(-8.0, 0.16, 27.0)),
			"dropoff": _arr(L.node_pos(1, 1) + Vector3(8.0, 0.16, 30.0)), "time_limit": 120.0, "reward": 750},
	]



## Brooklyn: a rented room in Flatbush, the taxi garage, a taxi job (canon: Jason drives a cab in NY).
func _anchors_ny() -> void:
	var spawn := L.node_pos(3, 4) + Vector3(L.ROAD_HALF + 2.0, 0.2, 18.0)
	data["anchors"]["spawn"] = _arr(spawn)
	data["anchors"]["spawn_car"] = _arr(L.node_pos(3, 4) + Vector3(L.ROAD_HALF - 1.0, 0.05, 24.0))
	data["anchors"]["room"] = _arr(spawn)
	data["anchors"]["taxi_garage"] = _arr(L.node_pos(5, 6) + Vector3(-8.0, 0.16, 20.0))
	data["side_jobs"] = [
		{"id": "SJ_Taxi_01", "type": "taxi", "title": "Night Shift - Yellow Cab", "giver": "Ozzie's Garage",
			"start": _arr(L.node_pos(5, 6) + Vector3(-8.0, 0.16, 20.0)), "car": "VH_Taxi_NY_01",
			"car_pos": _arr(L.node_pos(5, 6) + Vector3(-L.ROAD_HALF + 1.0, 0.05, 26.0)), "fares": 3, "fare_reward": 180,
			"time_per_fare": 75.0},
		{"id": "SJ_Courier_NY_01", "type": "courier", "title": "Bodega Run", "giver": "Mr. Kim (bodega)",
			"start": _arr(L.node_pos(2, 3) + Vector3(8.0, 0.16, 20.0)), "pickup": _arr(L.node_pos(2, 3) + Vector3(8.0, 0.16, 22.0)),
			"dropoff": _arr(L.node_pos(6, 2) + Vector3(-8.0, 0.16, 30.0)), "time_limit": 90.0, "reward": 350},
	]

func _arr(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


func _build_world_root() -> void:
	var w := Node3D.new()
	w.name = "LA_World"      # built detached: no _ready (the streamer would load cells while we save them)
	w.set_script(load("res://Scripts/world/world_root.gd"))
	w.set("city", CITY)
	w.set("save_slot", "world_" + CITY.to_lower())
	w.name = CITY + "_World"
	var lighting := Node3D.new()
	lighting.name = "Lighting"
	w.add_child(lighting)
	var preset := "golden_hour" if CITY == "LA" else "ny_overcast"
	lighting.add_child(SunPreset.make_sun(preset))
	var we := GradedWorld.new()
	we.name = "WorldEnvironment"
	we.preset = preset
	we.environment = SunPreset.environment(preset)
	lighting.add_child(we)
	# outskirts: dry scrub ground around the district (cells sit on top of it at y = 0), so the
	# city never ends at a void and the San Ardo hills stand on ground (capture 2026-11-30)
	var out := StaticBody3D.new()
	out.name = "Outskirts"
	w.add_child(out)
	_box_shape(out, Vector3(2800, 2.0, 2800), Vector3(0, -1.03, -200))
	var om := MeshInstance3D.new()
	om.name = "OutskirtsGround"
	var opm := PlaneMesh.new()
	opm.size = Vector2(2800, 2800)
	om.mesh = opm
	ResourceSaver.save(_land(Color(0.46, 0.40, 0.30), [1.0, 0.45, Color(0.36, 0.34, 0.18), 6.0]), SHARED + "M_Outskirts.tres")
	om.material_override = load(SHARED + "M_Outskirts.tres")
	om.position = Vector3(0, -0.03, -200)
	out.add_child(om)
	var streamer := Node3D.new()
	streamer.name = "WorldStreamer"
	streamer.set_script(load("res://Scripts/world/world_streamer.gd"))
	w.add_child(streamer)
	# San Ardo hills north of Crestmont (generated terrain tile, T-TERR-01)
	var tp := "res://Assets/Environment/LA/TR_LA_SanArdo/TR_LA_SanArdo.glb"
	if CITY == "LA" and ResourceLoader.exists(tp):
		var hills := Node3D.new()
		hills.name = "Hills_SanArdo"
		hills.set_script(load("res://Scripts/world/world_terrain.gd"))
		# the tile's edges stand ~30 m high (mean edge height 0.3 x 105 m): sink it so the
		# foothills grow out of the outskirts ground instead of floating as a cliff (capture)
		hills.position = Vector3(0.0, -26.0, L.MIN_XZ - 256.0 + 40.0)
		w.add_child(hills)
		var t := (load(tp) as PackedScene).instantiate()
		t.name = "TR_LA_SanArdo"
		hills.add_child(t)
	var spawn := L.v3(data["anchors"]["spawn"])
	var player := (load("res://Scenes/Player/Player.tscn") as PackedScene).instantiate() as Node3D
	player.name = "Player"
	player.position = spawn
	w.add_child(player)
	var car := (load("res://Scenes/Vehicles/VH_Sedan_01.tscn") as PackedScene).instantiate() as Node3D
	car.name = "PlayerCar"
	car.position = L.v3(data["anchors"]["spawn_car"])
	car.rotation.y = PI          # kerb of the -Z lane, nose north
	w.add_child(car)
	var hud := CanvasLayer.new()
	hud.name = "HUD"
	hud.set_script(load("res://Scripts/ui/hud.gd"))
	hud.set_meta(&"uw_runtime_children", true)
	w.add_child(hud)
	for sys in [["Traffic", "res://Scripts/world/traffic_system.gd"], ["Pedestrians", "res://Scripts/world/pedestrian_system.gd"],
			["Wanted", "res://Scripts/world/wanted_system.gd"], ["SideJobs", "res://Scripts/world/side_job_manager.gd"],
			["Barks", "res://Scripts/world/bark_system.gd"], ["Story", "res://Scripts/world/story_missions.gd"],
			["TimeOfDay", "res://Scripts/world/time_of_day.gd"], ["Weather", "res://Scripts/world/weather.gd"]]:
		var n := Node.new()
		n.name = sys[0]
		n.set_script(load(sys[1]))
		w.add_child(n)
	var whud := CanvasLayer.new()
	whud.name = "WorldHUD"
	whud.set_script(load("res://Scripts/ui/world_hud.gd"))
	whud.set_meta(&"uw_runtime_children", true)
	w.add_child(whud)
	var pause := CanvasLayer.new()
	pause.name = "PauseMenu"
	pause.set_script(load("res://Scripts/ui/pause_menu.gd"))
	pause.set_meta(&"uw_runtime_children", true)
	w.add_child(pause)
	for ch in w.get_children():
		ch.owner = w
		if ch.scene_file_path == "" and not ch.has_meta(&"uw_runtime_children"):
			_own(ch, w)
	var ps := PackedScene.new()
	var err := ps.pack(w)
	if err == OK and CITY == "NY":
		err = _stable_ny_ids(ps)
	if err == OK:
		err = ResourceSaver.save(ps, WORLD_SCENE)
	print("[WORLD] world root -> %s err=%d" % [WORLD_SCENE, err])
	w.free()


## MultiMesh batches per shared street mesh (one draw per mesh per cell).
class MeshBatch:
	var parent: Node3D
	var name: String
	var shared_dir: String
	var xforms := {}
	func _init(p: Node3D, n: String, dir: String) -> void:
		parent = p
		name = n
		shared_dir = dir
	func add(key: String, xf: Transform3D) -> void:
		if not xforms.has(key):
			xforms[key] = []
		xforms[key].append(xf)
	func finish() -> void:
		var holder := Node3D.new()
		holder.name = name
		parent.add_child(holder)
		for key in xforms:
			var mesh: Mesh = load(shared_dir + key + ".mesh") if ResourceLoader.exists(shared_dir + key + ".mesh") else null
			if mesh == null:
				continue
			var flat := PackedFloat32Array()
			for xf in xforms[key]:
				var t: Transform3D = xf
				flat.append_array([t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z,
					t.basis.z.x, t.basis.z.y, t.basis.z.z, t.origin.x, t.origin.y, t.origin.z])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "MM_" + key
			mmi.set_script(load("res://Scripts/world/street_batch.gd"))
			mmi.set("batch_mesh", mesh)
			mmi.set("xforms", flat)
			holder.add_child(mmi)
