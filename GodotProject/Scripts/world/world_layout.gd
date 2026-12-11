# UNDERWORLD - open-world LA street grid (T-OW-01). One source of truth for the generated
# district: the builder (Scripts/tools/build_world_la.gd) places the cells from it, and the
# runtime systems (streaming, traffic, pedestrians, minimap, side jobs) read the same numbers
# plus the JSON the builder writes (Data/World/LA_EastHollow.json: buildings, props, anchors).
#
# Grid: 9 x 9 N-S / E-W roads, 84 m apart (one 14 m intersection + five 14 m road pieces of the
# LA kit), 8 x 8 blocks, 4 x 4 streaming cells of 2 x 2 blocks (168 m). Godot -Z = north.
# Right-hand traffic: a car driving +Z keeps to x = road - 2.0, driving -Z to x = road + 2.0.
class_name WorldLayout
extends RefCounted

const DATA_PATH := "res://Data/World/LA_EastHollow.json"     # LA (default city)
const CELL_DIR := "res://Scenes/World/LA/"
## T-OW-04: the same grid hosts more than one city. WorldRoot sets the city before any system
## reads the layout; paths, zones and the JSON cache follow it.
static var city := "LA"
const CITY_DATA := {"LA": "res://Data/World/LA_EastHollow.json", "NY": "res://Data/World/NY_Brooklyn.json"}

static func set_city(c: String) -> void:
	if c != city:
		city = c
		_data = {}

static func data_path() -> String:
	return CITY_DATA.get(city, DATA_PATH)

static func cell_dir() -> String:
	return "res://Scenes/World/%s/" % city
const ORIGIN := -336.0            # x/z of road 0
const PITCH := 84.0               # road to road
const ROADS := 9                  # roads per axis
const BLOCKS := 8
const CELLS := 4
const CELL_SIZE := 168.0
const ROAD_HALF := 5.0            # 10 m carriageway
const INTERSECTION_HALF := 7.0    # 14 m kit intersection
const SIDEWALK := 4.0
const LANE_OFFSET := 2.0      # lane centre; kerb-side parking (road edge - 1 m) stays clear
const BLOCK_INNER := PITCH - 2.0 * (ROAD_HALF + SIDEWALK)   # 66 m buildable square
const MIN_XZ := ORIGIN - ROAD_HALF - SIDEWALK
const MAX_XZ := ORIGIN + PITCH * (ROADS - 1) + ROAD_HALF + SIDEWALK

## Zones by block (bx west->east, bz north->south). Crestmont Hills to the north (villas, the
## San Ardo hills behind it), Harbor industrial to the south, Downtown towers in the east,
## East Hollow (mixed commercial / residential) in between.
static func zone(bx: int, bz: int) -> String:
	if city == "NY":
		# fictional Brooklyn: brownstone rows (north), Flatbush mixed, bank / tenement core (east),
		# the waterfront yards (south)
		if bz <= 1:
			return "park_slope"
		if bz >= 6:
			return "waterfront"
		if bx >= 6 and bz <= 4:
			return "bk_downtown"
		return "flatbush"
	if bz <= 1:
		return "crestmont"
	if bz >= 6:
		return "harbor"
	if bx >= 6 and bz <= 4:
		return "downtown"
	return "east_hollow"

static func road_coord(k: int) -> float:
	return ORIGIN + PITCH * k

## Block interior rectangle (x0, z0, x1, z1) - the land between the sidewalks.
static func block_rect(bx: int, bz: int) -> Rect2:
	var x0 := road_coord(bx) + ROAD_HALF + SIDEWALK
	var z0 := road_coord(bz) + ROAD_HALF + SIDEWALK
	return Rect2(x0, z0, BLOCK_INNER, BLOCK_INNER)

static func cell_of(pos: Vector3) -> Vector2i:
	var cx := clampi(int(floor((pos.x - ORIGIN) / CELL_SIZE)), 0, CELLS - 1)
	var cz := clampi(int(floor((pos.z - ORIGIN) / CELL_SIZE)), 0, CELLS - 1)
	return Vector2i(cx, cz)

static func cell_center(c: Vector2i) -> Vector3:
	return Vector3(ORIGIN + (c.x + 0.5) * CELL_SIZE, 0.0, ORIGIN + (c.y + 0.5) * CELL_SIZE)

static func cell_path(c: Vector2i) -> String:
	return cell_dir() + "Cell_%d_%d.tscn" % [c.x, c.y]

static func in_district(pos: Vector3, margin := 0.0) -> bool:
	return pos.x > MIN_XZ - margin and pos.x < MAX_XZ + margin and pos.z > MIN_XZ - margin and pos.z < MAX_XZ + margin

## Intersection node id <-> grid index (i = x road, j = z road).
static func node_pos(i: int, j: int) -> Vector3:
	return Vector3(road_coord(i), 0.0, road_coord(j))

static func valid_node(i: int, j: int) -> bool:
	return i >= 0 and j >= 0 and i < ROADS and j < ROADS

## Lane point on the road between node a and node b at parameter t (0..1), right-hand traffic.
static func lane_point(a: Vector2i, b: Vector2i, t: float) -> Vector3:
	var pa := node_pos(a.x, a.y)
	var pb := node_pos(b.x, b.y)
	var dir := (pb - pa).normalized()
	var right := Vector3(-dir.z, 0.0, dir.x)   # facing dir, right-hand side (y up)
	return pa.lerp(pb, t) + right * LANE_OFFSET

## Directions out of a node: +x, -x, +z, -z as grid deltas.
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## The four-way signal: N-S roads green for 11 s, amber 2 s, then E-W. `t` = seconds since start.
const SIGNAL_GREEN := 11.0
const SIGNAL_AMBER := 2.0
static func signal_green(t: float, moving_along_z: bool) -> bool:
	var cycle := 2.0 * (SIGNAL_GREEN + SIGNAL_AMBER)
	var p := fmod(t, cycle)
	var ns_green := p < SIGNAL_GREEN
	var ew_green := p >= SIGNAL_GREEN + SIGNAL_AMBER and p < 2.0 * SIGNAL_GREEN + SIGNAL_AMBER
	return ns_green if moving_along_z else ew_green

## Sidewalk walking loop around a block (pedestrian route), 2 m in from the kerb.
static func sidewalk_loop(bx: int, bz: int) -> Array[Vector3]:
	var x0 := road_coord(bx) + ROAD_HALF + 1.8
	var x1 := road_coord(bx + 1) - ROAD_HALF - 1.8
	var z0 := road_coord(bz) + ROAD_HALF + 1.8
	var z1 := road_coord(bz + 1) - ROAD_HALF - 1.8
	var pts: Array[Vector3] = []
	var n := 6
	for i in n:
		pts.append(Vector3(lerpf(x0, x1, float(i) / n), 0.0, z0))
	for i in n:
		pts.append(Vector3(x1, 0.0, lerpf(z0, z1, float(i) / n)))
	for i in n:
		pts.append(Vector3(lerpf(x1, x0, float(i) / n), 0.0, z1))
	for i in n:
		pts.append(Vector3(x0, 0.0, lerpf(z1, z0, float(i) / n)))
	return pts

static var _data: Dictionary = {}

## The builder's JSON (buildings, props, parking, anchors, side jobs). Cached.
static func data() -> Dictionary:
	if _data.is_empty() and FileAccess.file_exists(data_path()):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(data_path()))
		if parsed is Dictionary:
			_data = parsed
	return _data

static func v3(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array and a.size() >= 3 else Vector3.ZERO
