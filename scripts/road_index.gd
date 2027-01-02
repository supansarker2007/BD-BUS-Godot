extends RefCounted
const CELL := 64.0
var _cells: Dictionary = {}
var _cells_by_tile: Dictionary = {}
var _info_cache: Dictionary = {}
func add_tile(tile_key: String, features: Array, context_features: Array = [], profiles_override = null) -> void:
	if _cells_by_tile.has(tile_key):
		remove_tile(tile_key)
	_info_cache.clear()
	var touched: Dictionary = {}
	var bridge_profiles: Dictionary = profiles_override if profiles_override is Dictionary else RoadShape.bridge_profiles(features, context_features)
	for feature_index in features.size():
		_add_feature(feature_index, features, tile_key, bridge_profiles, touched)
	_cells_by_tile[tile_key] = touched.keys()


func add_tile_async(tile_key: String, features: Array, context_features: Array, profiles_override, tree: SceneTree, budget_usec: int = 6000) -> void:
	if _cells_by_tile.has(tile_key):
		remove_tile(tile_key)
	_info_cache.clear()
	var touched: Dictionary = {}
	var bridge_profiles: Dictionary = profiles_override if profiles_override is Dictionary else RoadShape.bridge_profiles(features, context_features)
	var slice_start := Time.get_ticks_usec()
	for feature_index in features.size():
		_add_feature(feature_index, features, tile_key, bridge_profiles, touched)
		if Time.get_ticks_usec() - slice_start > budget_usec:
			await tree.process_frame
			slice_start = Time.get_ticks_usec()
	_cells_by_tile[tile_key] = touched.keys()


func _add_feature(feature_index: int, features: Array, tile_key: String, bridge_profiles: Dictionary, touched: Dictionary) -> void:
	var feature = features[feature_index]
	if not (feature is Dictionary):
		return
	var tags = feature.get("tags", {})
	if not (tags is Dictionary):
		return
	var highway := str(tags.get("highway", ""))
	if not TileBuilder.ROAD_CLASSES.has(highway):
		return
	var geometry: Array = feature.get("geometry", [])
	if geometry.size() < 2:
		return
	var surface := Geo.classify_surface(tags)
	var is_bridge := RoadShape.is_bridge(tags)
	var is_flyover := is_bridge and RoadShape.bridge_style(tags) == "flyover"
	var half := Geo.road_width(tags) * 0.5
	var pts := PackedVector3Array()
	if is_bridge:
		var profile: Dictionary = bridge_profiles.get(feature_index, {})
		if profile.is_empty():
			return
		pts = profile["pts"]
		half = RoadShape.tight_bend_half(pts, RoadShape.bridge_width(tags) * 0.5)
	else:
		pts = RoadShape.ground_pts(geometry)
	if pts.size() < 2:
		return
	if TileBuilder.DRIVABLE.has(highway):
		var hs := absi(hash("%s|%d|%d" % [highway, int(pts[0].x * 0.1), int(pts[0].z * 0.1)]))
		for i in pts.size():
			if is_bridge and (i == 0 or i == pts.size() - 1):
				continue
			pts[i].y += RoadShape.surface_bump(pts[i].x, pts[i].z, hs)
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var seg := b - a
		var length_sq := seg.x * seg.x + seg.z * seg.z
		if length_sq < 0.01:
			continue
		var rec := {
			"t": tile_key, "ax": a.x, "az": a.z, "ay": a.y,
			"bx": b.x, "bz": b.z, "by": b.y,
			"abx": seg.x, "abz": seg.z, "ab_len2": length_sq,
			"half": half, "surface": surface, "highway": highway,
			"bridge": is_bridge, "flyover": is_flyover,
		}
		_register(rec, touched)



func remove_tile(tile_key: String) -> void:
	_info_cache.clear()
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
	var cache_key := Vector3i(int(floorf(pos.x * 2.0)), int(floorf(pos.y * 2.0)), int(floorf(pos.z * 2.0)))
	if _info_cache.has(cache_key):
		return _info_cache[cache_key]
	if _info_cache.size() > 4096:
		_info_cache.clear()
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
		var road_y := lerpf(float(rec.get("ay", 0.0)), float(rec.get("by", 0.0)), t)
		# Bus body and wheel anchor points sit above the road surface.
		var vertical := absf((pos.y - 1.2) - road_y) if absf(pos.y) > 0.001 else 0.0
		var score := margin + vertical * 2.0
		if margin <= 0.4 and score < best:
			best = score
			out["surface"] = str(rec["surface"])
			out["highway"] = str(rec.get("highway", "road"))
			out["bridge"] = bool(rec.get("bridge", false))
			out["flyover"] = bool(rec.get("flyover", false))
			out["on"] = true
	_info_cache[cache_key] = out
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
