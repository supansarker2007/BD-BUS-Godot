extends SceneTree
## Real Dhaka bridge-chain regression with neighbour context and ground landings.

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
		if fixture.size() > 2 and fixture[0] == 0x1f and fixture[1] == 0x8b:
			fixture = fixture.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		if fixture.size() > 0:
			var local_data = JSON.parse_string(fixture.get_string_from_utf8())
			if local_data is Array and not local_data.is_empty():
				return local_data
	for attempt in range(3):
		var req := HTTPRequest.new()
		req.timeout = 60.0
		get_root().add_child(req)
		var err := req.request("https://supansarker2007.github.io/BD-BUS/map-data/%s.json.gz" % key)
		if err != OK:
			req.queue_free()
			continue
		var response = await req.request_completed
		req.queue_free()
		if int(response[0]) != HTTPRequest.RESULT_SUCCESS or int(response[1]) != 200:
			continue
		var raw: PackedByteArray = response[3]
		if raw.size() > 2 and raw[0] == 0x1f and raw[1] == 0x8b:
			raw = raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		var parsed = JSON.parse_string(raw.get_string_from_utf8())
		if parsed is Array and not parsed.is_empty():
			return parsed
	return []

func _dist_to_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return Vector2(p.x, p.z).distance_to(Vector2(a.x, a.z) + ab * t)

func _ground_segments(features: Array) -> Array:
	var out: Array = []
	for fi in features.size():
		var feature = features[fi]
		if not (feature is Dictionary):
			continue
		var tags = feature.get("tags", {})
		if not (tags is Dictionary) or RoadShape.is_bridge(tags):
			continue
		if not RoadShape.is_ground_profile_road(tags):
			continue
		var pts := RoadShape.ground_pts(feature.get("geometry", []))
		var half := Geo.road_width(tags) * 0.5
		for i in range(pts.size() - 1):
			out.append({"a": pts[i], "b": pts[i + 1], "half": half, "feature": fi})
	return out


func _geometry(points: Array) -> Array:
	var out: Array = []
	for p in points:
		var ll: Vector2 = Geo.world_to_lat_lon(Vector3(float(p[0]), 0.0, float(p[1])))
		out.append({"lat": ll.x, "lon": ll.y})
	return out

func _endpoint_map(profiles: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for feature_id in profiles:
		var pts: PackedVector3Array = profiles[feature_id]["pts"]
		if pts.size() < 2:
			continue
		for end_index in [0, pts.size() - 1]:
			var p: Vector3 = pts[end_index]
			var nk := RoadShape._bridge_node_key(p)
			if not out.has(nk):
				out[nk] = []
			out[nk].append({"p": p, "pts": pts, "end": end_index})
	return out

func _check_border_pair(key_a: String, key_b: String) -> void:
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
					var origin: Vector3 = item["p"]
					var adjacent: Vector3 = pts[1] if ep_index == 0 else pts[pts.size() - 2]
					var sample := origin.lerp(adjacent, 0.5)
					var info: Dictionary = road_index.info_at(Vector3(sample.x, sample.y + 1.2, sample.z))
					if not bool(info.get("on", false)) or not bool(info.get("bridge", false)):
						heights_ok = false
	check(shared > 0 and heights_ok, "%s + %s border decks agree within 0.1 m and road lookup works on both sides (%d matches)" % [key_a, key_b, shared])

func _ground_endpoints(features: Array) -> Array:
	var out: Array = []
	for fi in features.size():
		var feature = features[fi]
		if not (feature is Dictionary):
			continue
		var tags = feature.get("tags", {})
		var geom: Array = feature.get("geometry", [])
		if not (tags is Dictionary) or RoadShape.is_bridge(tags) or not RoadShape.is_ground_profile_road(tags) or geom.size() < 2:
			continue
		var pts := RoadShape.ground_pts(geom)
		if pts.size() >= 2:
			out.append({"p": pts[0], "feature": fi})
			out.append({"p": pts[pts.size() - 1], "feature": fi})
	return out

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
	check(keys.size() == 2, "two real Dhaka map-data tiles loaded: %s" % str(keys))
	var total_features := 0
	var total_bridges := 0
	var total_landing_ends := 0
	var all_landing_ends_ok := true
	var total_joints := 0
	var all_joints_ok := true
	var all_clearance_ok := true
	for key in keys:
		var features: Array = tile_data[key]
		var context: Array = []
		for other_key in keys:
			if other_key != key:
				context.append_array(tile_data[other_key])
		total_features += features.size()
		check(not features.is_empty(), "real OSM tile %s loaded (%d features)" % [key, features.size()])
		if features.is_empty():
			continue
		var built: Dictionary = TileBuilder.build(features, context)
		check(built.has("node") and built["node"] is Node3D, "tile %s builds with neighbour-aware bridge profiles" % key)
		(built["node"] as Node3D).queue_free()
		var profiles: Dictionary = built.get("bridge_profiles", {})
		total_bridges += profiles.size()
		var all_features: Array = context.duplicate()
		all_features.append_array(features)
		var ground := _ground_segments(all_features)
		var bridge_endpoint_counts: Dictionary = {}
		for feature in all_features:
			if not (feature is Dictionary):
				continue
			var tags = feature.get("tags", {})
			var geom: Array = feature.get("geometry", [])
			if not (tags is Dictionary) or not RoadShape.is_bridge(tags) or geom.size() < 2:
				continue
			var pts := RoadShape.ground_pts(geom)
			for ep in [pts[0], pts[pts.size() - 1]]:
				var nk := RoadShape._bridge_node_key(ep)
				bridge_endpoint_counts[nk] = int(bridge_endpoint_counts.get(nk, 0)) + 1
		var landing_ground_ids: Dictionary = {}
		var landing_positions: Array = []
		var ground_ends := _ground_endpoints(all_features)
		# Exclude complete ground ways whose endpoint joins any true bridge-chain
		# terminal; do not mistake a road vertex under the span for a landing.
		for feature in all_features:
			if not (feature is Dictionary):
				continue
			var tags = feature.get("tags", {})
			var geom: Array = feature.get("geometry", [])
			if not (tags is Dictionary) or not RoadShape.is_bridge(tags) or geom.size() < 2:
				continue
			var bridge_pts := RoadShape.ground_pts(geom)
			for ep in [bridge_pts[0], bridge_pts[bridge_pts.size() - 1]]:
				if int(bridge_endpoint_counts.get(RoadShape._bridge_node_key(ep), 0)) > 1:
					continue
				# All free bridge-chain terminals are landing approaches,
				# including ends without a ground-road endpoint connection.
				landing_positions.append(ep)
				for ground_end in ground_ends:
					var gp: Vector3 = ground_end["p"]
					if Vector2(ep.x - gp.x, ep.z - gp.z).length() <= 1.5:
						landing_ground_ids[int(ground_end["feature"])] = true
		for profile_id in profiles:
			var profile: Dictionary = profiles[profile_id]
			var ppts: PackedVector3Array = profile["pts"]
			if ppts.size() < 2:
				continue
			var btags = features[int(profile_id)].get("tags", {})
			var bhalf: float = RoadShape.tight_bend_half(ppts, RoadShape.bridge_width(btags) * 0.5)
			for ep_index in [0, ppts.size() - 1]:
				var ep: Vector3 = ppts[ep_index]
				var nk := RoadShape._bridge_node_key(ep)
				if int(bridge_endpoint_counts.get(nk, 0)) > 1:
					continue
				var ll := Geo.world_to_lat_lon(ep)
				var tile_parts: PackedStringArray = key.split("_")
				var south := float(int(tile_parts[0])) * 0.05
				var west := float(int(tile_parts[1])) * 0.05
				var on_border := absf(ll.x - south) < 0.00002 or absf(ll.x - (south + 0.05)) < 0.00002 or absf(ll.y - west) < 0.00002 or absf(ll.y - (west + 0.05)) < 0.00002
				var joined_ground := false
				for ground_end in ground_ends:
					var gp: Vector3 = ground_end["p"]
					if Vector2(ep.x - gp.x, ep.z - gp.z).length() <= 1.5:
						joined_ground = true
						break
				if joined_ground:
					total_landing_ends += 1
					if ep.y - RoadShape.ground_y(ep.x, ep.z) > 0.9:
						all_landing_ends_ok = false
				elif not on_border and ep.y - RoadShape.ground_y(ep.x, ep.z) > 0.9:
					all_landing_ends_ok = false
			var ramp_a := float(profile.get("ramp_a", 0.0))
			var ramp_b := float(profile.get("ramp_b", 0.0))
			var total_pts_len := 0.0
			for gi in range(ppts.size() - 1):
				total_pts_len += Vector2(ppts[gi + 1].x - ppts[gi].x, ppts[gi + 1].z - ppts[gi].z).length()
			var along := 0.0
			for pi in ppts.size():
				var p: Vector3 = ppts[pi]
				if pi > 0:
					along += Vector2(ppts[pi].x - ppts[pi - 1].x, ppts[pi].z - ppts[pi - 1].z).length()
				# Approach ramps are allowed to descend to grade. The clearance
				# rule covers the full-height deck span and the landing junction.
				if along <= ramp_a + RoadShape.LANDING_ZONE or total_pts_len - along <= ramp_b + RoadShape.LANDING_ZONE:
					continue
				var near_landing := false
				for landing in landing_positions:
					var lp: Vector3 = landing
					if Vector2(p.x - lp.x, p.z - lp.z).length() <= RoadShape.LANDING_ZONE:
						near_landing = true
						break
				if near_landing:
					continue
				for seg in ground:
					# Only a ground road whose driving lane passes under the deck
					# needs clearance. A parallel road beside the ramp does not.
					if _dist_to_segment(p, seg["a"], seg["b"]) <= bhalf - 0.25:
						if p.y - RoadShape.ground_y(p.x, p.z) < 5.5:
							all_clearance_ok = false
		for i in profiles.keys():
			var pi: PackedVector3Array = profiles[i]["pts"]
			for j in profiles.keys():
				if int(j) <= int(i):
					continue
				var pj: PackedVector3Array = profiles[j]["pts"]
				for ea in [pi[0], pi[pi.size() - 1]]:
					for eb in [pj[0], pj[pj.size() - 1]]:
						if RoadShape._bridge_node_key(ea) == RoadShape._bridge_node_key(eb):
							total_joints += 1
							if absf(ea.y - eb.y) > 0.1:
								all_joints_ok = false
	check(total_bridges > 0, "real tiles contain %d bridge ways" % total_bridges)
	check(total_landing_ends > 0 and all_landing_ends_ok, "ground-connected bridge terminals land within 0.9 m of grade (%d ends)" % total_landing_ends)
	check(all_clearance_ok, "bridge spans retain at least 5.5 m clearance over non-landing ground roads")
	check(total_joints > 0 and all_joints_ok, "neighbour-aware split bridge joints match within 0.1 m (%d joints)" % total_joints)
	check(total_features > 0, "real Dhaka data contains %d OSM features" % total_features)
	await _check_border_pair("475_1807", "475_1808")
	await _check_border_pair("446_1836", "447_1836")
	var roundabout := {"tags": {"highway": "primary", "junction": "roundabout", "name": "Chashara roundabout"}, "geometry": _geometry([[-12.0, 0.0], [12.0, 0.0]])}
	var straight := {"tags": {"highway": "primary", "name": "Straight approach"}, "geometry": _geometry([[-100.0, 50.0], [100.0, 50.0]])}
	var main_node = load("res://scripts/main.gd").new()
	var chosen: Dictionary = main_node._find_start_on_roads([roundabout, straight], Vector2.ZERO)
	check(not chosen.is_empty() and str(chosen.get("name", "")) == "Straight approach", "city start avoids roundabouts and prefers a long junction-clear segment")
	var narayanganj: Array = await _load_tile("472_1810")
	check(not narayanganj.is_empty(), "real Narayanganj tile 472_1810 loaded")
	if not narayanganj.is_empty():
		var city_world := Geo.geo_to_world(23.6238, 90.5)
		var city_start: Dictionary = main_node._find_start_on_roads(narayanganj, Vector2(city_world.x, city_world.z))
		var city_name := str(city_start.get("name", "")).to_lower()
		check(not city_start.is_empty() and not city_name.contains("roundabout"), "Narayanganj start avoids the Chashara roundabout")
	main_node.free()
	print("CHECK18 SUMMARY checks=%d pass=%d fails=%d" % [checks, checks - fails, fails])
	quit(1 if fails > 0 else 0)
