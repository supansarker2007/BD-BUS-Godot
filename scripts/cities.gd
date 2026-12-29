extends RefCounted
## v0.15.0: every major city, town and district of the BD-BUS map data.
## Each entry has one real map-data tile; the tile key is checked against the
## manifest (buildingParts / cityChecks) to resolve the city.

const LIST := [
	{"name": "Dhaka", "lat": 23.8103, "lon": 90.4125, "tile": "476_1808"},
	{"name": "Chattogram", "lat": 22.3569, "lon": 91.7832, "tile": "447_1835"},
	{"name": "Sylhet", "lat": 24.8949, "lon": 91.8687, "tile": "497_1837"},
	{"name": "Khulna", "lat": 22.8456, "lon": 89.5403, "tile": "456_1790"},
	{"name": "Rajshahi", "lat": 24.3745, "lon": 88.6042, "tile": "487_1772"},
	{"name": "Rangpur", "lat": 25.7439, "lon": 89.2752, "tile": "514_1785"},
	{"name": "Barishal", "lat": 22.7010, "lon": 90.3538, "tile": "454_1807"},
	{"name": "Mymensingh", "lat": 24.7471, "lon": 90.4203, "tile": "494_1808"},
	{"name": "Cumilla", "lat": 23.4607, "lon": 91.1809, "tile": "469_1823"},
	{"name": "Narayanganj", "lat": 23.6238, "lon": 90.5000, "tile": "472_1810"},
	{"name": "Gazipur", "lat": 23.9999, "lon": 90.4203, "tile": "479_1808"},
	{"name": "Savar", "lat": 23.8583, "lon": 90.2667, "tile": "477_1805"},
	{"name": "Jashore", "lat": 23.1664, "lon": 89.2081, "tile": "463_1784"},
	{"name": "Cox's Bazar", "lat": 21.4272, "lon": 92.0058, "tile": "428_1840"},
	{"name": "Bogura", "lat": 24.8465, "lon": 89.3773, "tile": "496_1787"},
	{"name": "Dinajpur", "lat": 25.6217, "lon": 88.6354, "tile": "512_1772"},
	{"name": "Pabna", "lat": 24.0064, "lon": 89.2372, "tile": "480_1784"},
	{"name": "Kushtia", "lat": 23.9013, "lon": 89.1206, "tile": "478_1782"},
	{"name": "Tangail", "lat": 24.2513, "lon": 89.9167, "tile": "485_1798"},
	{"name": "Noakhali", "lat": 22.8696, "lon": 91.0995, "tile": "457_1821"},
	{"name": "Feni", "lat": 23.0159, "lon": 91.3976, "tile": "460_1827"},
	{"name": "Brahmanbaria", "lat": 23.9571, "lon": 91.1115, "tile": "479_1822"},
	{"name": "Jamalpur", "lat": 24.9375, "lon": 89.9372, "tile": "498_1798"},
	{"name": "Sirajganj", "lat": 24.4534, "lon": 89.7007, "tile": "489_1794"},
]


static func all() -> Array:
	return LIST


static func count() -> int:
	return LIST.size()


static func by_name(name: String) -> Dictionary:
	for c in LIST:
		if str(c["name"]).to_lower() == name.strip_edges().to_lower():
			return c
	return {}


static func search(text: String) -> Array:
	var q := text.strip_edges().to_lower()
	if q == "":
		return LIST.duplicate()
	var out: Array = []
	for c in LIST:
		if str(c["name"]).to_lower().contains(q):
			out.append(c)
	return out


## Tile key of a city with the manifest tile size.
static func tile_key(city: Dictionary, tile_degrees: float = 0.05) -> String:
	return Geo.tile_key(float(city["lat"]), float(city["lon"]), tile_degrees)


## World position of the city centre.
static func world_pos(city: Dictionary) -> Vector2:
	var p := Geo.geo_to_world(float(city["lat"]), float(city["lon"]))
	return Vector2(p.x, p.z)


## Resolves every city against the manifest: a city counts as resolved when
## its tile key has buildings in the manifest (buildingParts) or appears in
## the manifest cityChecks list. Returns {"resolved": [names], "missing": [names]}.
static func resolve(manifest: Dictionary) -> Dictionary:
	var td := 0.05
	if manifest.has("tileDegrees"):
		td = float(manifest["tileDegrees"])
	var bp = manifest.get("buildingParts", {})
	var checks = manifest.get("cityChecks", {})
	var resolved: Array = []
	var missing: Array = []
	for c in LIST:
		var key := tile_key(c, td)
		var ok := false
		if bp is Dictionary and bp.has(key):
			ok = true
		if checks is Dictionary and checks.has(str(c["name"])):
			ok = true
		if ok:
			resolved.append(str(c["name"]))
		else:
			missing.append(str(c["name"]))
	return {"resolved": resolved, "missing": missing}
