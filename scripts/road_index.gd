extends RefCounted
const CELL := 64.0
var _cells: Dictionary = {}
var _cells_by_tile: Dictionary = {}
func add_tile(tile_key: String, features: Array) -> void:
	if _cells_by_tile.has(tile_key):
		remove_tile(tile_key)
	var touched: Dictionary = {}
	for feature in features:
		if not (feature is Dictionary):
			continue
		var tags = feature.get("tags", {})
		if not (tags is Dictionary):
			continue
		var highway := str(tags.get("highway", ""))
		if not TileBuilder.ROAD_CLASSES.has(highway):
			continue
		var geometry: Array = feature.get("geometry", [])
		if geometry.size() < 2:
			continue
		var surface := Geo.classify_surface(tags)
		var bv := str(tags.get("bridge", "")).to_lower()
		var is_bridge := bv == "yes" or bv == "viaduct"
		var is_flyover := bv == "flyover" or (bv != "" and int(str(tags.get("layer", "0"))) >= 1)
		var half := Geo.road_width(tags) * 0.5
		var last := Vector3.INF
		for g in geometry:
			if not (g is Dictionary):
				last = Vector3.INF
				continue
			var p := Geo.geo_to_world(float(g.get("lat", 0.0)), float(g.get("lon", 0.0)))
			if last != Vector3.INF:
				var seg := p - last
				var length_sq := seg.x * seg.x + seg.z * seg.z
				if length_sq >= 0.01:
					var rec := {"t": tile_key, "ax": last.x, "az": last.z, "bx": p.x, "bz": p.z, "abx": seg.x, "abz": seg.z, "ab_len2": length_sq, "half": half, "surface": surface, "highway": highway, "bridge": is_bridge, "flyover": is_flyover}
					_register(rec, touched)
			last = p
	_cells_by_tile[tile_key] = touched.keys()
func remove_tile(tile_key: String) -> void:
	if not _cells_by_tile.has(tile_key):
		return
	for cell in _cells_by_tile[tile_key]:
		if not _cells.has(cell):
			continue
		var keep: Array = []
		for rec in _cells[cell]:
			if rec["t"] != tile_key:
				keep.append(rec)
		if keep.is_empty():
			_cells.erase(cell)
		else:
			_cells[cell] = keep
	_cells_by_tile.erase(tile_key)
func _register(rec: Dictionary, touched: Dictionary) -> void:
	var reach: float = float(rec["half"]) + 0.4
	var min_x := floorf((minf(rec["ax"], rec["bx"]) - reach) / CELL)
	var max_x := floorf((maxf(rec["ax"], rec["bx"]) + reach) / CELL)
	var min_z := floorf((minf(rec["az"], rec["bz"]) - reach) / CELL)
	var max_z := floorf((maxf(rec["az"], rec["bz"]) + reach) / CELL)
	for cz in range(int(min_z), int(max_z) + 1):
		for cx in range(int(min_x), int(max_x) + 1):
			var cell := Vector2i(cx, cz)
			touched[cell] = true
			if not _cells.has(cell):
				_cells[cell] = []
			_cells[cell].append(rec)
func info_at(pos: Vector3) -> Dictionary:
	var cell := Vector2i(int(floorf(pos.x / CELL)), int(floorf(pos.z / CELL)))
	var out := {"surface": "dirt", "highway": "road", "bridge": false, "flyover": false, "on": false}
	if not _cells.has(cell):
		return out
	var best := INF
	for rec in _cells[cell]:
		var apx: float = pos.x - float(rec["ax"])
		var apz: float = pos.z - float(rec["az"])
		var t := clampf((apx * float(rec["abx"]) + apz * float(rec["abz"])) / float(rec["ab_len2"]), 0.0, 1.0)
		var dx := apx - float(rec["abx"]) * t
		var dz := apz - float(rec["abz"]) * t
		var dist := sqrt(dx * dx + dz * dz)
		var margin := dist - float(rec["half"])
		if margin <= 0.4 and margin < best:
			best = margin
			out["surface"] = str(rec["surface"])
			out["highway"] = str(rec.get("highway", "road"))
			out["bridge"] = bool(rec.get("bridge", false))
			out["flyover"] = bool(rec.get("flyover", false))
			out["on"] = true
	return out
func _margin(pos: Vector3, rec: Dictionary, radius: float, shoulder: float) -> float:
	var apx: float = pos.x - float(rec["ax"])
	var apz: float = pos.z - float(rec["az"])
	var t := clampf((apx * float(rec["abx"]) + apz * float(rec["abz"])) / float(rec["ab_len2"]), 0.0, 1.0)
	var dx := apx - float(rec["abx"]) * t
	var dz := apz - float(rec["abz"]) * t
	var extra: float = float(rec["half"]) + radius + shoulder
	if bool(rec.get("bridge", false)) or bool(rec.get("flyover", false)):
		extra += 4.0
	return sqrt(dx * dx + dz * dz) - extra
func road_clearance(x: float, z: float, radius: float, shoulder: float = 0.0) -> float:
	var span := radius + shoulder + 26.0
	var c0x := int(floor((x - span) / CELL))
	var c1x := int(floor((x + span) / CELL))
	var c0z := int(floor((z - span) / CELL))
	var c1z := int(floor((z + span) / CELL))
	var best := 999.0
	var pos := Vector3(x, 0.0, z)
	for cz in range(c0z, c1z + 1):
		for cx in range(c0x, c1x + 1):
			var cell := Vector2i(cx, cz)
			if not _cells.has(cell):
				continue
			for rec in _cells[cell]:
				var m := _margin(pos, rec, radius, shoulder)
				if m < best:
					best = m
	return best
func clear_of_roads(x: float, z: float, radius: float, shoulder: float = 0.0) -> bool:
	return road_clearance(x, z, radius, shoulder) >= 0.0
func surface_at(pos: Vector3) -> String:
	return str(info_at(pos)["surface"])
