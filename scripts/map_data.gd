extends RefCounted
## Real OSM map data store shared by the minimap and the full map screen.
## It reads the same tile features that the 3D world is built from (the
## tile_manager tiles); no extra downloads and no invented roads. Every road
## keeps its OSM surface class and width, so map colours match real roads.

signal changed

const TILE_CAP := 48

var tile_degrees := 0.05
var version := 0
var orders: Array = []          # tile keys in last-used order (oldest first)
var tiles: Dictionary = {}      # key -> {"roads": Array, "water": Array, "water_lines": Array, "rect": Rect2}

const MAJOR := {"motorway": 3, "motorway_link": 3, "trunk": 3, "trunk_link": 3, "primary": 3, "primary_link": 3}
const MID := {"secondary": 2, "secondary_link": 2, "tertiary": 2, "tertiary_link": 2}
const MINOR := {"unclassified": 1, "residential": 1, "living_street": 1, "road": 1, "service": 1, "track": 1, "construction": 1}


func set_tile_degrees(td: float) -> void:
	if td > 0.001 and td < 1.0:
		tile_degrees = td


func has_tile(key: String) -> bool:
	return tiles.has(key)


func tile_keys() -> Array:
	return tiles.keys()


func clear() -> void:
	tiles.clear()
	orders.clear()
	version += 1
	changed.emit()


## World-space rectangle (x, z) covered by a tile key like "476_1808".
func tile_rect(key: String, td: float = -1.0) -> Rect2:
	var d := tile_degrees if td <= 0.0 else td
	var parts := key.split("_")
	var iy := int(parts[0])
	var ix := int(parts[1])
	var lat_s := iy * d
	var lat_n := (iy + 1) * d
	var lon_w := ix * d
	var lon_e := (ix + 1) * d
	var x0 := (lon_w - Geo.ORIGIN_LON) * Geo.M_PER_DEG_LON
	var x1 := (lon_e - Geo.ORIGIN_LON) * Geo.M_PER_DEG_LON
	var z0 := -(lat_n - Geo.ORIGIN_LAT) * Geo.M_PER_DEG_LAT
	var z1 := -(lat_s - Geo.ORIGIN_LAT) * Geo.M_PER_DEG_LAT
	return Rect2(x0, z0, x1 - x0, z1 - z0)


func key_at_world(pos: Vector2, td: float = -1.0) -> String:
	var d := tile_degrees if td <= 0.0 else td
	var lat := Geo.ORIGIN_LAT - pos.y / Geo.M_PER_DEG_LAT
	var lon := Geo.ORIGIN_LON + pos.x / Geo.M_PER_DEG_LON
	return "%d_%d" % [int(floor(lat / d)), int(floor(lon / d))]


## Adds (or replaces) one tile from raw OSM features (same array as the 3D tile).
func add_tile(key: String, features: Array) -> void:
	var roads: Array = []
	var water: Array = []
	var water_lines: Array = []
	for f in features:
		if not (f is Dictionary):
			continue
		var tags = f.get("tags", {})
		if not (tags is Dictionary):
			continue
		var geometry: Array = f.get("geometry", [])
		if geometry.size() < 2:
			continue
		var highway := str(tags.get("highway", "")).strip_edges().to_lower()
		var natural_w := str(tags.get("natural", "")).strip_edges().to_lower()
		var waterway := str(tags.get("waterway", "")).strip_edges().to_lower()
		var landuse := str(tags.get("landuse", "")).strip_edges().to_lower()
		if highway != "" and (TileBuilder.ROAD_CLASSES.has(highway) or TileBuilder.FOOT_CLASSES.has(highway)):
			var pts := _to_world(geometry)
			if pts.size() < 1:
				continue
			var rank := 1
			if MAJOR.has(highway):
				rank = 3
			elif MID.has(highway):
				rank = 2
			elif TileBuilder.FOOT_CLASSES.has(highway):
				rank = 0
			var minx := INF
			var minz := INF
			var maxx := -INF
			var maxz := -INF
			for p in pts:
				minx = minf(minx, p.x)
				maxx = maxf(maxx, p.x)
				minz = minf(minz, p.y)
				maxz = maxf(maxz, p.y)
			roads.append({
				"pts": pts,
				"rank": rank,
				"surface": Geo.classify_surface(tags),
				"width": Geo.road_width(tags),
				"name": str(tags.get("name", highway)),
				"named": str(tags.get("name", "")).strip_edges() != "",
				"bbox": Rect2(minx, minz, maxx - minx, maxz - minz),
			})
			continue
		var is_water_area := natural_w == "water" or landuse == "reservoir" or landuse == "basin" or str(tags.get("water", "")) != ""
		var is_water_line := waterway in ["river", "canal", "stream", "drain", "ditch"]
		if is_water_area and geometry.size() >= 4:
			var ring := _to_world(geometry)
			if ring.size() >= 4 and ring[0].distance_to(ring[ring.size() - 1]) > 0.01:
				ring.append(ring[0])
			if ring.size() >= 4:
				water.append(ring)
		elif is_water_line:
			var line := _to_world(geometry)
			if line.size() >= 2:
				water_lines.append({"pts": line, "width": _water_width(waterway)})
	var rect := tile_rect(key)
	if not tiles.has(key):
		orders.append(key)
	tiles[key] = {"roads": roads, "water": water, "water_lines": water_lines, "rect": rect}
	while orders.size() > TILE_CAP:
		var old: String = orders.pop_front()
		if old != key:
			tiles.erase(old)
	version += 1
	changed.emit()


func remove_tile(key: String) -> void:
	if tiles.erase(key):
		orders.erase(key)
		version += 1
		changed.emit()


## Keeps only the tiles in keep_keys (for example the 3D loaded tiles when the
## full map closes, so the cache does not hold stale map-only tiles).
func prune(keep_keys: Array) -> void:
	var keep := {}
	for k in keep_keys:
		keep[str(k)] = true
	var drop: Array = []
	for k in tiles:
		if not keep.has(k):
			drop.append(k)
	for k in drop:
		tiles.erase(k)
		orders.erase(k)
	if not drop.is_empty():
		version += 1
		changed.emit()


static func _water_width(waterway: String) -> float:
	match waterway:
		"river":
			return 60.0
		"canal":
			return 12.0
		"stream":
			return 4.0
	return 3.0


static func _to_world(geometry: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for g in geometry:
		if not (g is Dictionary):
			continue
		var p := Geo.geo_to_world(float(g.get("lat", 0.0)), float(g.get("lon", 0.0)))
		if out.size() > 0 and out[out.size() - 1].distance_to(Vector2(p.x, p.z)) < 0.01:
			continue
		out.append(Vector2(p.x, p.z))
	return out


## Finds the nearest real road segment to a world point (x, z). Searches the
## given tile keys first, then all loaded tiles. Returns {} when no road
## data is loaded near the point. Score favours big roads, like the game start.
func nearest_road(target: Vector2, keys: Array = [], max_dist: float = 2500.0) -> Dictionary:
	var best := {}
	var best_score := INF
	var searched := {}
	for k in keys:
		var key := str(k)
		if searched.has(key) or not tiles.has(key):
			continue
		searched[key] = true
		var rec: Dictionary = tiles[key]
		if rec["roads"].is_empty():
			continue
		var rect: Rect2 = rec["rect"]
		# Quick reject: tile further than the search radius from the target.
		var dx := maxf(maxf(rect.position.x - target.x, target.x - (rect.position.x + rect.size.x)), 0.0)
		var dz := maxf(maxf(rect.position.y - target.y, target.y - (rect.position.y + rect.size.y)), 0.0)
		if sqrt(dx * dx + dz * dz) > max_dist:
			continue
		for road in rec["roads"]:
			var pts: PackedVector2Array = road["pts"]
			if pts.size() < 2:
				continue
			var rank: int = int(road["rank"])
			if rank == 0:
				continue
			var width: float = float(road["width"])
			for i in range(pts.size() - 1):
				var a := pts[i]
				var b := pts[i + 1]
				var ab := b - a
				var len2 := ab.length_squared()
				if len2 < 0.01:
					continue
				var t := clampf((target - a).dot(ab) / len2, 0.0, 1.0)
				var p := a + ab * t
				var dist := p.distance_to(target)
				if dist > max_dist:
					continue
				var score := dist - width * 2.0 - float(rank) * 1.5
				if score < best_score:
					best_score = score
					var dir := ab.normalized()
					best = {
						"pos": Vector3(p.x, 0.0, p.y),
						"heading": atan2(-dir.x, -dir.y),
						"name": str(road["name"]),
						"surface": str(road["surface"]),
						"width": width,
						"dist": dist,
					}
	return best


## Nearest real road in loaded tiles only, within max_dist metres. Used by the
## map screen after it has loaded the tiles around the chosen point.
func nearest_road_loaded(target: Vector2, max_dist: float = 3000.0) -> Dictionary:
	return nearest_road(target, tiles.keys(), max_dist)
