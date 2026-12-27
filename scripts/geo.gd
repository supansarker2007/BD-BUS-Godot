class_name Geo
extends RefCounted
## Shared geo helpers. Same projection and tile grid as the BD-BUS web game.
## 1 world unit = 1 metre. X = east, Z = south (north is -Z), Y = up.

const MAP_TILE := 0.05
const SOUTH := 20.45
const NORTH := 26.80
const WEST := 87.90
const EAST := 92.90
const ORIGIN_LAT := 23.8103
const ORIGIN_LON := 90.4125
const M_PER_DEG_LAT := 111000.0
const M_PER_DEG_LON := 93318.485


static func geo_to_world(lat: float, lon: float) -> Vector3:
	return Vector3((lon - ORIGIN_LON) * M_PER_DEG_LON, 0.0, -(lat - ORIGIN_LAT) * M_PER_DEG_LAT)


static func world_to_lat_lon(pos: Vector3) -> Vector2:
	return Vector2(ORIGIN_LAT - pos.z / M_PER_DEG_LAT, ORIGIN_LON + pos.x / M_PER_DEG_LON)


static func tile_key(lat: float, lon: float, tile_degrees: float = MAP_TILE) -> String:
	return "%d_%d" % [int(floor(lat / tile_degrees)), int(floor(lon / tile_degrees))]


static func parse_meters(value) -> float:
	if value == null:
		return NAN
	var text := str(value)
	var out := ""
	var seen_dot := false
	for ch in text:
		if ch >= "0" and ch <= "9":
			out += ch
		elif ch == "." and not seen_dot:
			out += ch
			seen_dot = true
		elif out != "":
			break
	if out == "":
		return NAN
	return float(out)


## Real lane width in metres: a standard 3.5 m lane fits a 2.5 m wide bus.
const LANE_WIDTH := 3.5


## Road width in metres from OSM: explicit width, else lane count x 3.5 m,
## else the default lane count of the road class.
static func road_width(tags: Dictionary) -> float:
	var explicit := parse_meters(tags.get("width", null))
	if is_nan(explicit):
		explicit = parse_meters(tags.get("est_width", null))
	if not is_nan(explicit) and explicit >= 2.2 and explicit <= 45.0:
		return explicit
	var lanes := _to_int(tags.get("lanes", "0"))
	if lanes <= 0:
		lanes = _to_int(tags.get("lanes:forward", "0")) + _to_int(tags.get("lanes:backward", "0"))
	if lanes <= 0:
		lanes = default_lanes(str(tags.get("highway", "unclassified")))
	lanes = clampi(lanes, 1, 10)
	return float(lanes) * LANE_WIDTH


## Default lane count when OSM has no lanes tag.
static func default_lanes(kind: String) -> int:
	match kind:
		"motorway":
			return 4
		"trunk", "trunk_link", "primary", "primary_link", "secondary", "secondary_link", "tertiary", "tertiary_link", "unclassified", "residential":
			return 2
	return 1


static func _to_int(value) -> int:
	if value == null:
		return 0
	var text := str(value).strip_edges()
	if text.is_valid_int():
		return text.to_int()
	return 0


## Tyre grip on each real road surface (used for wheel friction).
static func surface_grip(surface: String) -> float:
	match surface:
		"asphalt":
			return 1.65
		"concrete":
			return 1.55
		"brick":
			return 1.35
		"broken":
			return 1.15
		"gravel":
			return 1.0
		"dirt":
			return 0.85
		"construction":
			return 0.65
		"mud":
			return 0.5
	return 0.8


## Rolling resistance on each surface (smaller is faster).
static func surface_roll(surface: String) -> float:
	match surface:
		"asphalt":
			return 0.012
		"concrete":
			return 0.013
		"brick":
			return 0.018
		"broken":
			return 0.022
		"gravel":
			return 0.035
		"dirt":
			return 0.045
		"construction":
			return 0.06
		"mud":
			return 0.09
	return 0.03


## Pretty name for the surface (HUD).
static func surface_name(surface: String) -> String:
	match surface:
		"asphalt":
			return "Asphalt"
		"concrete":
			return "Concrete"
		"brick":
			return "Brick"
		"broken":
			return "Broken road"
		"gravel":
			return "Gravel"
		"dirt":
			return "Dirt / grass"
		"construction":
			return "Construction"
		"mud":
			return "Mud"
	return surface.capitalize()


## Surface class from OSM tags (asphalt, concrete, brick, dirt ...).
static func classify_surface(tags: Dictionary) -> String:
	var s := str(tags.get("surface", "")).strip_edges().to_lower()
	var sm := str(tags.get("smoothness", "")).strip_edges().to_lower()
	var track := str(tags.get("tracktype", "")).strip_edges().to_lower()
	var highway := str(tags.get("highway", "")).strip_edges().to_lower()
	var construction := str(tags.get("construction", "")).strip_edges().to_lower()
	if highway == "construction" or construction != "" or s == "construction" or s == "potholes":
		return "construction"
	if s == "mud" or s == "mud/clay":
		return "mud"
	if (s == "dirt" or s == "earth" or s == "ground") and (track == "grade4" or track == "grade5") and (sm == "very_bad" or sm == "horrible"):
		return "mud"
	if s == "broken_asphalt" or s == "rough_asphalt" or s == "damaged":
		return "broken"
	if s == "asphalt" and (sm == "bad" or sm == "very_bad" or sm == "horrible"):
		return "broken"
	if s == "concrete" or s == "cement":
		return "concrete"
	if s == "brick" or s == "brickwork" or s == "bricks" or s == "paving_stones" or s == "sett":
		return "brick"
	if s == "gravel" or s == "fine_gravel" or s == "pebblestone":
		return "gravel"
	if s == "dirt" or s == "earth" or s == "ground" or s == "unpaved" or s == "sand" or s == "soil" or s == "grass":
		return "dirt"
	if highway == "track":
		return "dirt"
	return "asphalt"
