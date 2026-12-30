extends Node3D
const START_LAT := 23.818502
const START_LON := 90.414495
const BASE_URL := "https://supansarker2007.github.io/BD-BUS/map-data/"
const CACHE_DIR := "user://map_cache/poi"
const OFFLINE_DIR := "res://data/offline_map/poi"
const STOP_SPACING := 150.0
const ROUTE_STOPS := 6
const STOP_RADIUS := 16.0
const STOP_SPEED_KMH := 4.0
const FARE := 12
const SKIP_PENALTY := 20
const CAPACITY := 36
const BOARD_INTERVAL := 0.22
const BOARD_MIN := 3
const BOARD_MAX := 9
const POI_RADIUS := 170.0
const MARKER_RADIUS := 720.0
const MARKER_MOVE := 110.0
const MSG_TIME := 5.0
const MAX_POI_ACTIVE := 2
const DRIVE_CLASSES := {
	"primary": true, "secondary": true, "tertiary": true, "trunk": true,
	"primary_link": true, "secondary_link": true, "tertiary_link": true, "trunk_link": true,
	"unclassified": true, "residential": true, "living_street": true, "road": true, "service": true,
}
const ROAD_RANK := {
	"primary": 0.0, "secondary": 0.0, "tertiary": 0.0, "trunk": 0.0,
	"primary_link": 0.2, "secondary_link": 0.2, "tertiary_link": 0.2, "trunk_link": 0.2,
	"unclassified": 0.6, "residential": 0.6, "road": 0.6, "living_street": 0.9, "service": 1.2,
}
var bus: VehicleBody3D = null
var sound: Node = null
var door_open := false
var stops: Array = []            # [{pos, pole, dirx, dirz, name, real, half}]
var stop_index := 0
var passengers := 0
var money := 0
var stops_served := 0
var stops_skipped := 0
var served_total := 0
var boarded_total := 0
var route_loops := 0
var message := ""
var message_time := 0.0
var _roads: Dictionary = {}      # tile key -> [segments]
var _real_stops: Array = []      # [{pos, name}] from OSM POI data
var _poi_tiles: Dictionary = {}  # key -> rec
var _fuel_stations: Array = []   # v0.15.0 real fuel station POIs [{pos, name, tile}]
var route_origin: Vector3 = Vector3.ZERO  # v0.15.0 city start for the route stops
var _poi_queue: Array = []
var _poi_active := 0
var _route_built := false
var _snapped := false
var _boarding := 0
var _board_timer := 0.0
var _board_count := 0
var _board_pos := Vector3.ZERO
var _node: Node3D = null
var _marker_center := Vector3(INF, 0.0, INF)
var _marker_key := ""
var _beacon: MeshInstance3D = null
var _beacon_label: Label3D = null
var _time := 0.0
var _night := 0.0
var _rng := RandomNumberGenerator.new()
var _m_pole: StandardMaterial3D
var _m_sign: StandardMaterial3D
var _m_beacon: StandardMaterial3D
func _ready() -> void:
	_rng.seed = 7072026
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR))
	_m_pole = StandardMaterial3D.new()
	_m_pole.vertex_color_use_as_albedo = true
	_m_pole.roughness = 0.7
	_m_pole.metallic = 0.1
	_m_pole.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_sign = StandardMaterial3D.new()
	_m_sign.vertex_color_use_as_albedo = true
	_m_sign.roughness = 0.55
	_m_sign.metallic = 0.0
	_m_sign.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_sign.emission_enabled = true
	_m_sign.emission = Color(1.0, 0.86, 0.40)
	_m_sign.emission_energy_multiplier = 0.2
	_m_beacon = StandardMaterial3D.new()
	_m_beacon.albedo_color = Color(1.0, 0.84, 0.22, 0.24)
	_m_beacon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_m_beacon.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_m_beacon.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_m_beacon.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_beacon.disable_receive_shadows = true
func set_night(f: float) -> void:
	_night = clampf(f, 0.0, 1.0)
	if _m_sign != null:
		_m_sign.emission_energy_multiplier = lerpf(0.2, 1.7, _night)
	if _m_beacon != null:
		_m_beacon.albedo_color = Color(1.0, 0.84, 0.22, 0.22 + 0.16 * _night)
func add_tile(key: String, features: Array) -> void:
	remove_tile(key)
	var segs: Array = []
	for f in features:
		if not (f is Dictionary):
			continue
		var tags = f.get("tags", {})
		if not (tags is Dictionary):
			continue
		var hw := str(tags.get("highway", ""))
		if not DRIVE_CLASSES.has(hw):
			continue
		if str(tags.get("construction", "")).strip_edges() != "":
			continue
		var geometry: Array = f.get("geometry", [])
		if geometry.size() < 2:
			continue
		var half := Geo.road_width(tags) * 0.5
		var pts: Array = []
		for g in geometry:
			if not (g is Dictionary):
				pts.clear()
				break
			pts.append(Geo.geo_to_world(float(g.get("lat", 0.0)), float(g.get("lon", 0.0))))
		for i in pts.size() - 1:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var dx := b.x - a.x
			var dz := b.z - a.z
			var l := sqrt(dx * dx + dz * dz)
			if l < 2.0:
				continue
			segs.append({"a": Vector2(a.x, a.z), "b": Vector2(b.x, b.z), "len": l, "dx": dx / l, "dz": dz / l, "half": half, "cls": hw})
	_roads[key] = segs
	if stops_served == 0 and stops_skipped == 0:
		_route_built = false
	if not _poi_tiles.has(key):
		var rec := {"done": false, "key": key}
		_poi_tiles[key] = rec
		var cpath := CACHE_DIR + "/" + key + ".json.gz"
		_poi_queue.append({"url": BASE_URL + "poi/" + key + ".json.gz", "cache": cpath, "bundled": OFFLINE_DIR + "/" + key + ".json.gz", "rec": rec})
		_poll_poi()
func remove_tile(key: String) -> void:
	if _fuel_stations.size() > 0:
		var keep_f: Array = []
		for fs in _fuel_stations:
			if str(fs.get("tile", "")) != key:
				keep_f.append(fs)
		_fuel_stations = keep_f
	if _roads.has(key):
		_roads.erase(key)
		if stops_served == 0 and stops_skipped == 0:
			_route_built = false
func _build_route() -> void:
	_route_built = true
	stops.clear()
	stop_index = 0
	_boarding = 0
	var start: Vector3 = route_origin if route_origin != Vector3.ZERO else Geo.geo_to_world(START_LAT, START_LON)
	var segs := _all_segments()
	if segs.is_empty():
		return
	var best := -1
	var best_d := INF
	var best_p := Vector2(start.x, start.z)
	var best_t := 0.0
	for i in segs.size():
		var sg: Dictionary = segs[i]
		var cl := _closest_on(start.x, start.z, sg["a"], sg["b"])
		if float(cl[0]) < best_d:
			best_d = float(cl[0])
			best = i
			best_p = cl[1]
			best_t = float(cl[2])
	if best < 0:
		return
	var sg0: Dictionary = segs[best]
	var dir := Vector2(float(sg0["dx"]), float(sg0["dz"]))
	if best_t > 0.5:
		dir = -dir
	var start_dir := dir
	var cur := best
	var cpos := best_p
	var acc := 0.0
	var guard := 0
	while stops.size() < ROUTE_STOPS and guard < 90:
		guard += 1
		var sg: Dictionary = segs[cur]
		var a: Vector2 = sg["a"]
		var b: Vector2 = sg["b"]
		var far := b if dir.dot(b - a) > 0.0 else a
		var stretch := far - cpos
		var slen := stretch.length()
		if slen < 0.5:
			break
		var s := 0.0
		while stops.size() < ROUTE_STOPS and acc + (slen - s) >= STOP_SPACING:
			var need := STOP_SPACING - acc
			s += need
			acc = 0.0
			var p := cpos + stretch * (s / slen)
			_add_stop(p, dir, str(sg["cls"]), float(sg["half"]))
		acc += maxf(0.0, slen - s)
		cpos = far
		var nxt := _next_segment(segs, cpos, dir, cur)
		if nxt.is_empty():
			break
		cur = int(nxt["idx"])
		dir = nxt["dir"]
	if bus != null and stops.size() > 0:
		var bs: Vector3 = bus.global_position
		var f0: Vector3 = stops[0]["pos"]
		if Vector2(f0.x - bs.x, f0.z - bs.z).length() < STOP_SPACING + 40.0:
			bus.place(Vector3(bs.x, bs.y, bs.z), atan2(-start_dir.x, -start_dir.y))
	_snapped = false
	_marker_key = ""
func _all_segments() -> Array:
	var out: Array = []
	for key in _roads:
		for sg in _roads[key]:
			out.append(sg)
	return out
func _next_segment(segs: Array, from: Vector2, dir: Vector2, cur: int) -> Dictionary:
	var best_score := INF
	var best := {}
	for i in segs.size():
		if i == cur:
			continue
		var sg: Dictionary = segs[i]
		var a: Vector2 = sg["a"]
		var b: Vector2 = sg["b"]
		for flip in 2:
			var p0 := a if flip == 0 else b
			if p0.distance_to(from) > 4.0:
				continue
			var sgn := 1.0 if flip == 0 else -1.0
			var ux := float(sg["dx"]) * sgn
			var uz := float(sg["dz"]) * sgn
			var dot := ux * dir.x + uz * dir.y
			if dot < -0.2:
				continue
			var ang := acos(clampf(dot, -1.0, 1.0))
			var score := ang + float(ROAD_RANK.get(str(sg["cls"]), 1.2)) * 0.45
			if score < best_score:
				best_score = score
				best = {"idx": i, "dir": Vector2(ux, uz)}
	return best
func _closest_on(x: float, z: float, a: Vector2, b: Vector2) -> Array:
	var dx := b.x - a.x
	var dz := b.y - a.y
	var l2 := dx * dx + dz * dz
	var t := 0.0
	if l2 > 0.0001:
		t = clampf(((x - a.x) * dx + (z - a.y) * dz) / l2, 0.0, 1.0)
	var p := Vector2(a.x + dx * t, a.y + dz * t)
	return [p.distance_to(Vector2(x, z)), p, t]
func _add_stop(p: Vector2, dir: Vector2, cls: String, half: float) -> void:
	var n := stops.size() + 1
	var road := "Airport Road"
	if cls != "trunk" and cls != "trunk_link" and cls != "primary" and cls != "primary_link":
		road = "Main Road"
	if cls == "residential" or cls == "living_street" or cls == "service" or cls == "unclassified" or cls == "road":
		road = "City Road"
	var left := Vector2(dir.y, -dir.x)
	var pole := p + left * (half + 1.5)
	stops.append({"pos": Vector3(p.x, 0.0, p.y), "pole": Vector3(pole.x, 0.0, pole.y), "dirx": dir.x, "dirz": dir.y, "name": "%s Stop %d" % [road, n], "real": false, "half": half})
func _poll_poi() -> void:
	while _poi_active < MAX_POI_ACTIVE and not _poi_queue.is_empty():
		var item: Dictionary = _poi_queue.pop_front()
		var rec: Dictionary = item["rec"]
		if bool(rec["done"]):
			continue
		var text := ""
		if FileAccess.file_exists(str(item.get("bundled", ""))):
			text = _gunzip(FileAccess.get_file_as_bytes(str(item["bundled"])))
		if text == "" and FileAccess.file_exists(str(item["cache"])):
			text = _gunzip(FileAccess.get_file_as_bytes(str(item["cache"])))
		if text != "":
			_parse_poi(text, rec)
			continue
		_poi_active += 1
		var req := HTTPRequest.new()
		req.timeout = 20.0
		req.use_threads = false
		add_child(req)
		req.request_completed.connect(_on_poi_http.bind(req, item))
		var err := req.request(str(item["url"]))
		if err != OK:
			_poi_active = maxi(0, _poi_active - 1)
			req.queue_free()
			rec["done"] = true
func _on_poi_http(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, req: HTTPRequest, item: Dictionary) -> void:
	req.queue_free()
	_poi_active = maxi(0, _poi_active - 1)
	var rec: Dictionary = item["rec"]
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and body.size() > 0:
		var text := _gunzip(body)
		if text != "":
			var f := FileAccess.open(str(item["cache"]), FileAccess.WRITE)
			if f != null:
				f.store_buffer(body)
				f.close()
			_parse_poi(text, rec)
			return
	rec["done"] = true
func _gunzip(raw: PackedByteArray) -> String:
	if raw.size() < 2:
		return ""
	var out := raw
	if raw[0] == 0x1f and raw[1] == 0x8b:
		out = raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		if out.is_empty():
			return ""
	return out.get_string_from_utf8()
func _parse_poi(text: String, rec: Dictionary) -> void:
	rec["done"] = true
	var parsed = JSON.parse_string(text)
	if not (parsed is Array):
		return
	var added := 0
	for p in parsed:
		if not (p is Dictionary):
			continue
		var t = p.get("t", {})
		if not (t is Dictionary):
			continue
		var ty := str(t.get("type", "")).to_lower()
		if ty.contains("fuel") or ty.contains("petrol") or ty.contains("filling") or ty.contains("gas_station") or ty.contains("service_station"):
			var fwp := Geo.geo_to_world(float(p.get("lat", 0.0)), float(p.get("lon", 0.0)))
			_fuel_stations.append({"pos": Vector3(fwp.x, 0.0, fwp.z), "name": _clean_name(t), "tile": str(rec.get("key", ""))})
			continue
		if not (ty.contains("bus_stop") or ty.contains("bus_station")):
			continue
		var nm := _clean_name(t)
		var wp := Geo.geo_to_world(float(p.get("lat", 0.0)), float(p.get("lon", 0.0)))
		_real_stops.append({"pos": Vector3(wp.x, 0.0, wp.z), "name": nm})
		added += 1
	if added > 0:
		_snapped = false
func _is_ascii(s: String) -> bool:
	for ch in s:
		if ch.unicode_at(0) > 127:
			return false
	return true
func _clean_name(t: Dictionary) -> String:
	var nm := str(t.get("name", "")).strip_edges()
	if nm != "" and _is_ascii(nm):
		return nm
	var en := str(t.get("name:en", "")).strip_edges()
	if en != "" and _is_ascii(en):
		return en
	var out := ""
	for ch in nm:
		if ch.unicode_at(0) <= 127:
			out += ch
	out = out.strip_edges()
	if out == "":
		out = "Bus Stop"
	return out
func _try_snap_real_stops() -> void:
	if _real_stops.is_empty():
		_snapped = true
		return
	for st in stops:
		if bool(st["real"]):
			continue
		var sp: Vector3 = st["pos"]
		var near := {}
		var near_d := 140.0
		for rs in _real_stops:
			var rp: Vector3 = rs["pos"]
			var d := Vector2(rp.x - sp.x, rp.z - sp.z).length()
			if d < near_d:
				near_d = d
				near = rs
		if near.is_empty():
			continue
		var rp: Vector3 = near["pos"]
		var snap := _nearest_road_point(rp.x, rp.z)
		if snap.is_empty():
			continue
		var np: Vector2 = snap["p"]
		if np.distance_to(Vector2(sp.x, sp.z)) > 120.0:
			continue
		var dir: Vector2 = snap["dir"]
		if dir.dot(Vector2(float(st["dirx"]), float(st["dirz"]))) < 0.0:
			dir = -dir
		var half := float(st["half"])
		var left := Vector2(dir.y, -dir.x)
		var pole := np + left * (half + 1.5)
		st["pos"] = Vector3(np.x, 0.0, np.y)
		st["pole"] = Vector3(pole.x, 0.0, pole.y)
		st["dirx"] = dir.x
		st["dirz"] = dir.y
		st["name"] = str(near["name"])
		st["real"] = true
	_snapped = true
func _nearest_road_point(x: float, z: float) -> Dictionary:
	var best_d := INF
	var best := {}
	for sg in _all_segments():
		var cl := _closest_on(x, z, sg["a"], sg["b"])
		if float(cl[0]) < best_d:
			best_d = float(cl[0])
			var p: Vector2 = cl[1]
			best = {"p": p, "dir": Vector2(float(sg["dx"]), float(sg["dz"]))}
	return best
func _serve_stop() -> void:
	var stop: Dictionary = stops[stop_index]
	var nm := str(stop["name"])
	var alight := passengers
	var fare := alight * FARE
	money += fare
	passengers = 0
	stops_served += 1
	served_total += 1
	_board_pos = stop["pos"]
	_board_timer = 0.18
	var want := _rng.randi_range(BOARD_MIN, BOARD_MAX)
	var room := CAPACITY - passengers
	_boarding = mini(want, room)
	_board_count = 0
	if alight > 0:
		_set_message("Served %s - %d off, +Tk %d" % [nm, alight, fare])
	else:
		_set_message("Served %s - no fare" % nm)
	if sound != null and sound.has_method("play_door_chime"):
		sound.play_door_chime()
	_advance_stop()
func _board_one() -> void:
	passengers += 1
	boarded_total += 1
	_board_count += 1
	_boarding -= 1
	if _boarding == 0:
		_set_message("%d boarded at %s" % [_board_count, stops[stop_index - 1 if stop_index > 0 else stops.size() - 1]["name"]])
	if sound != null and sound.has_method("play_board_tick"):
		sound.play_board_tick(0.92 + float(passengers % 7) * 0.03)
func _advance_stop() -> void:
	if stops.is_empty():
		return
	stop_index += 1
	if stop_index >= stops.size():
		stop_index = 0
		route_loops += 1
	_marker_key = ""
func skip_stop() -> void:
	if stops.is_empty():
		return
	var stop: Dictionary = stops[stop_index]
	var lost := mini(money, SKIP_PENALTY)
	money -= lost
	stops_skipped += 1
	_boarding = 0
	_set_message("Skipped %s - -Tk %d" % [str(stop["name"]), SKIP_PENALTY])
	_advance_stop()
func _set_message(text: String) -> void:
	message = text
	message_time = MSG_TIME
func next_stop_name() -> String:
	if stops.is_empty():
		return ""
	return str(stops[stop_index]["name"])
func dist_to_next(bus_pos: Vector3) -> float:
	if stops.is_empty():
		return -1.0
	var p: Vector3 = stops[stop_index]["pos"]
	return Vector2(bus_pos.x - p.x, bus_pos.z - p.z).length()
func nav_text(bus_pos: Vector3) -> String:
	if stops.is_empty():
		return "Route: loading road data ..."
	var nm := next_stop_name()
	if nm.length() > 26:
		nm = nm.substr(0, 25) + "…"
	return "NEXT %d/%d  %s  -  %d m" % [stop_index + 1, stops.size(), nm, int(round(dist_to_next(bus_pos)))]
func pax_text() -> String:
	return "PASSENGERS %d  -  MONEY Tk %d%s" % [passengers, money, "  -  DOOR OPEN" if door_open else ""]
func msg_text() -> String:
	return message
func nav_angle(bus_pos: Vector3, cam_forward: Vector3) -> float:
	if stops.is_empty():
		return 0.0
	var p: Vector3 = stops[stop_index]["pos"]
	var dx := p.x - bus_pos.x
	var dz := p.z - bus_pos.z
	if dx * dx + dz * dz < 0.01:
		return 0.0
	return atan2(cam_forward.x * dz - cam_forward.z * dx, cam_forward.x * dx + cam_forward.z * dz)
