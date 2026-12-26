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


## Road width in metres, same rules as the web game.
static func road_width(tags: Dictionary) -> float:
	var explicit := parse_meters(tags.get("width", null))
	if is_nan(explicit):
		explicit = parse_meters(tags.get("est_width", null))
	if not is_nan(explicit) and explicit >= 2.2 and explicit <= 45.0:
		return explicit
	var lanes := _to_int(tags.get("lanes", "0"))
	if lanes <= 0:
		lanes = _to_int(tags.get("lanes:forward", "0")) + _to_int(tags.get("lanes:backward", "0"))
	lanes = clampi(lanes, 0, 8)
	if lanes > 0:
		return float(lanes) * 3.65
	var kind := str(tags.get("highway", "unclassified"))
	match kind:
		"motorway":
			return 14.6
		"trunk", "primary":
			return 7.3
		"secondary":
			return 6.2
		"tertiary", "unclassified":
			return 5.5
		"residential":
			return 4.5
		"living_street", "road":
			return 4.2
		"service", "track":
			return 3.2
	return 4.2


static func _to_int(value) -> int:
	if value == null:
		return 0
	var text := str(value).strip_edges()
	if text.is_valid_int():
		return text.to_int()
	return 0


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
