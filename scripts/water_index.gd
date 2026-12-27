class_name WaterIndex
extends RefCounted
## World-space index of OSM water and wetland polygons per tile. Buildings are
## never placed on a river, pond or wetland.

static var _tiles: Dictionary = {}   # tile key -> Array of {"pts": PackedVector2Array, "minx", "maxx", "minz", "maxz"}


static func set_tile(key: String, rings: Array) -> void:
	var polys: Array = []
	for ring in rings:
		var pts: PackedVector2Array = ring
		if pts.size() < 3:
			continue
		var minx := INF
		var maxx := -INF
		var minz := INF
		var maxz := -INF
		for p in pts:
			minx = minf(minx, p.x)
			maxx = maxf(maxx, p.x)
			minz = minf(minz, p.y)
			maxz = maxf(maxz, p.y)
		polys.append({"pts": pts, "minx": minx, "maxx": maxx, "minz": minz, "maxz": maxz})
	if polys.is_empty():
		_tiles.erase(key)
	else:
		_tiles[key] = polys


static func remove_tile(key: String) -> void:
	_tiles.erase(key)


static func keys() -> Array:
	return _tiles.keys()


static func clear() -> void:
	_tiles.clear()


static func poly_count() -> int:
	var n := 0
	for key in _tiles:
		n += (_tiles[key] as Array).size()
	return n


## True when the world point (x, z) is inside a water or wetland polygon.
static func is_water(x: float, z: float) -> bool:
	for key in _tiles:
		var polys: Array = _tiles[key]
		for poly in polys:
			if x < float(poly["minx"]) or x > float(poly["maxx"]) or z < float(poly["minz"]) or z > float(poly["maxz"]):
				continue
			var pts: PackedVector2Array = poly["pts"]
			if Geometry2D.is_point_in_polygon(Vector2(x, z), pts):
				return true
	return false
