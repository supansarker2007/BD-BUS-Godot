extends SceneTree
## Real tile-border bridge continuity and city start-point regressions.

var checks := 0
var fails := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok:
		print("CHECK19 PASS ", message)
	else:
		fails += 1
		print("CHECK19 FAIL ", message)

func _initialize() -> void:
	_run.call_deferred()

func _load_tile(key: String) -> Array:
	var req := HTTPRequest.new()
	req.timeout = 15.0
	get_root().add_child(req)
	var err := req.request("https://supansarker2007.github.io/BD-BUS/map-data/%s.json.gz" % key)
	if err != OK:
		req.queue_free()
		return []
	var response = await req.request_completed
	req.queue_free()
	if int(response[0]) != HTTPRequest.RESULT_SUCCESS or int(response[1]) != 200:
		return []
	var raw: PackedByteArray = response[3]
	if raw.size() > 2 and raw[0] == 0x1f and raw[1] == 0x8b:
		raw = raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	var parsed = JSON.parse_string(raw.get_string_from_utf8())
	return parsed if parsed is Array else []

func _endpoint_map(profiles: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for feature_id in profiles:
		var pts: PackedVector3Array = profiles[feature_id]["pts"]
		if pts.size() < 2:
			continue
		for end_index in [0, pts.size() - 1]:
			var p: Vector3 = pts[end_index]
			var key := RoadShape._bridge_node_key(p)
			if not out.has(key):
				out[key] = []
			out[key].append({"p": p, "pts": pts, "end": end_index})
	return out

func _check_pair(key_a: String, key_b: String) -> void:
	var fa: Array = await _load_tile(key_a)
	var fb: Array = await _load_tile(key_b)
	check(not fa.is_empty() and not fb.is_empty(), "real border tiles %s + %s loaded" % [key_a, key_b])
	if fa.is_empty() or fb.is_empty():
		return
	var pa: Dictionary = RoadShape.bridge_profiles(fa, fb)
	var pb: Dictionary = RoadShape.bridge_profiles(fb, fa)
	var ea := _endpoint_map(pa)
	var eb := _endpoint_map(pb)
	var shared := 0
	var heights_ok := true
	var road_index = preload("res://scripts/road_index.gd").new()
	road_index.add_tile("border-a", fa, fb)
	road_index.add_tile("border-b", fb, fa)
	for node_key in ea:
		if not eb.has(node_key):
			continue
		for item_a in ea[node_key]:
			for item_b in eb[node_key]:
				shared += 1
				var a: Vector3 = item_a["p"]
				var b: Vector3 = item_b["p"]
				if absf(a.y - b.y) > 0.1:
					heights_ok = false
				for item in [item_a, item_b]:
					var pts: PackedVector3Array = item["pts"]
					var ep_index := int(item["end"])
					var adjacent: Vector3 = pts[1] if ep_index == 0 else pts[pts.size() - 2]
					var sample := a.lerp(adjacent, 0.5) if item == item_a else b.lerp(adjacent, 0.5)
					var query := Vector3(sample.x, sample.y + 1.2, sample.z)
					var info: Dictionary = road_index.info_at(query)
					if not bool(info.get("on", false)) or not bool(info.get("bridge", false)):
						heights_ok = false
	check(shared > 0 and heights_ok, "%s + %s shared deck endpoints agree within 0.1 m and road lookup works on both sides (%d matches)" % [key_a, key_b, shared])
	road_index.free()

func _geometry(points: Array) -> Array:
	var out: Array = []
	for p in points:
		var ll: Vector2 = Geo.world_to_lat_lon(Vector3(float(p[0]), 0.0, float(p[1])))
		out.append({"lat": ll.x, "lon": ll.y})
	return out

func _run() -> void:
	await process_frame
	await _check_pair("475_1807", "475_1808")
	await _check_pair("446_1836", "447_1836")

	var roundabout := {
		"tags": {"highway": "primary", "junction": "roundabout", "name": "Chashara roundabout"},
		"geometry": _geometry([[-12.0, 0.0], [12.0, 0.0]])
	}
	var straight := {
		"tags": {"highway": "primary", "name": "Straight approach"},
		"geometry": _geometry([[-100.0, 50.0], [100.0, 50.0]])
	}
	var main_script = load("res://scripts/main.gd")
	var main_node = main_script.new()
	var start: Dictionary = main_node._find_start_on_roads([roundabout, straight], Vector2.ZERO)
	check(not start.is_empty() and str(start.get("name", "")) == "Straight approach", "city start skips roundabouts and prefers a >=60 m straight segment 30 m clear of junction nodes")
	main_node.free()

	print("CHECK19 SUMMARY checks=%d pass=%d fails=%d" % [checks, checks - fails, fails])
	quit(1 if fails > 0 else 0)
