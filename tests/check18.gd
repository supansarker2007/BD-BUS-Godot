extends SceneTree
## Real Dhaka bridge regression: split OSM ways, ramps above ground roads,
## end connections and the generated tile mesh. Loads two live map-data tiles.

var checks := 0
var fails := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok:
		print("CHECK18 PASS ", message)
	else:
		fails += 1
		print("CHECK18 FAIL ", message)

func _initialize() -> void:
	_run.call_deferred()

func _load_tile(key: String) -> Array:
	if key == "476_1808":
		var fixture := FileAccess.get_file_as_bytes("res://tests/data/dhaka_476_1808.json.gz")
		if fixture.size() > 0:
			if fixture.size() > 2 and fixture[0] == 0x1f and fixture[1] == 0x8b:
				fixture = fixture.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
			if fixture.size() > 0:
				var local_data = JSON.parse_string(fixture.get_string_from_utf8())
				if local_data is Array and not local_data.is_empty():
					return local_data
	var url := "https://supansarker2007.github.io/BD-BUS/map-data/%s.json.gz" % key
	var req := HTTPRequest.new()
	req.timeout = 12.0
	get_root().add_child(req)
	var err := req.request(url)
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

func _dist_to_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return Vector2(p.x, p.z).distance_to(Vector2(a.x, a.z) + ab * t)

func _ground_segments(features: Array) -> Array:
	var out: Array = []
	for feature in features:
		if not (feature is Dictionary):
			continue
		var tags = feature.get("tags", {})
		if not (tags is Dictionary) or RoadShape.is_bridge(tags):
			continue
		if not TileBuilder.ROAD_CLASSES.has(str(tags.get("highway", ""))):
			continue
		var pts := RoadShape.ground_pts(feature.get("geometry", []))
		var half := Geo.road_width(tags) * 0.5
		for i in range(pts.size() - 1):
			out.append({"a": pts[i], "b": pts[i + 1], "half": half})
	return out

func _over_ground(p: Vector3, ground: Array) -> bool:
	for seg in ground:
		if _dist_to_segment(p, seg["a"], seg["b"]) <= float(seg["half"]) + 4.0:
			return true
	return false

func _run() -> void:
	await process_frame
	var keys: Array = ["476_1808"]
	var tile_data: Dictionary = {"476_1808": await _load_tile("476_1808")}
	for candidate in ["476_1809", "476_1807", "475_1808", "477_1807"]:
		if tile_data.size() >= 2:
			break
		var candidate_features: Array = await _load_tile(candidate)
		if not candidate_features.is_empty():
			keys.append(candidate)
			tile_data[candidate] = candidate_features
	var all_features := 0
	var total_bridge_ways := 0
	var total_joints := 0
	var all_joints_ok := true
	for key in keys:
		var features: Array = tile_data[key]
		all_features += features.size()
		check(features.size() > 0, "real OSM map-data tile %s loaded (%d features)" % [key, features.size()])
		if features.is_empty():
			continue
		var built: Dictionary = TileBuilder.build(features)
		check(built.has("node") and built["node"] is Node3D, "tile %s builds its road mesh" % key)
		total_bridge_ways += int(built.get("bridges", 0))
		(built["node"] as Node3D).queue_free()
		var profiles: Dictionary = built.get("bridge_profiles", {})
		var ground := _ground_segments(features)
		var joint_count := 0
		var ramp_overlap_count := 0
		var ramp_overlap_ok := true
		var end_count := 0
		var end_ok := true
		var bridge_ids: Array = profiles.keys()
		for i in bridge_ids.size():
			var id_a: int = int(bridge_ids[i])
			var fa: Dictionary = features[id_a]
			var ga: Array = fa.get("geometry", [])
			var pa: Dictionary = profiles[id_a]
			var pta: PackedVector3Array = pa["pts"]
			if pta.size() < 2:
				continue
			for end_a in [0, pta.size() - 1]:
				var endpoint: Vector3 = pta[end_a]
				var ground_here := false
				for seg in ground:
					if _dist_to_segment(endpoint, seg["a"], seg["b"]) <= float(seg["half"]) + 3.0:
						ground_here = true
						break
				if ground_here:
					end_count += 1
					var is_ramp_end := bool(pa["ramp_start_a"]) if end_a == 0 else bool(pa["ramp_start_b"])
					if is_ramp_end or endpoint.y - RoadShape.ground_y(endpoint.x, endpoint.z) < 5.5:
						end_ok = false
			for j in range(i + 1, bridge_ids.size()):
				var id_b: int = int(bridge_ids[j])
				var fb: Dictionary = features[id_b]
				var gb: Array = fb.get("geometry", [])
				var ptb: PackedVector3Array = profiles[id_b]["pts"]
				for end_a in [0, pta.size() - 1]:
					for end_b in [0, ptb.size() - 1]:
						if RoadShape._bridge_node_key(pta[end_a]) == RoadShape._bridge_node_key(ptb[end_b]):
							joint_count += 1
							if absf(pta[end_a].y - ptb[end_b].y) >= 0.1:
								all_joints_ok = false
			for p in pta:
				if _over_ground(p, ground):
					ramp_overlap_count += 1
					if p.y - RoadShape.ground_y(p.x, p.z) < 5.5:
						ramp_overlap_ok = false
		total_joints += joint_count
		check(ramp_overlap_ok, "bridge deck over ground roads keeps >=5.5 m clearance at %d sampled points" % ramp_overlap_count)
		check(end_ok, "ground-road bridge ends do not start ramps on top of the road (%d tested ends)" % end_count)
	check(keys.size() == 2, "two real Dhaka map-data tiles loaded: %s" % str(keys))
	check(total_bridge_ways > 0, "the two Dhaka tiles include %d real bridge ways" % total_bridge_ways)
	check(total_joints > 0 and all_joints_ok, "split bridge chain joints stay continuous: %d shared endpoints, no deck dip/step >= 0.1 m" % total_joints)
	check(all_features > 0, "two-tile Dhaka data set contains %d real OSM features" % all_features)
	print("CHECK18 SUMMARY checks=%d pass=%d fails=%d" % [checks, checks - fails, fails])
	quit(1 if fails > 0 else 0)
