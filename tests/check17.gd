extends SceneTree
## Deterministic bridge-profile unit checks. Real map coverage lives in check18.

var checks := 0
var fails := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok:
		print("CHECK17 PASS ", message)
	else:
		fails += 1
		print("CHECK17 FAIL ", message)

func _initialize() -> void:
	_run.call_deferred()

func _geometry(points: Array) -> Array:
	var out: Array = []
	for p in points:
		var ll: Vector2 = Geo.world_to_lat_lon(Vector3(float(p[0]), 0.0, float(p[1])))
		out.append({"lat": ll.x, "lon": ll.y})
	return out

func _road(points: Array, tags: Dictionary) -> Dictionary:
	return {"tags": tags, "geometry": _geometry(points)}

func _run() -> void:
	await process_frame
	check(RoadShape.is_bridge({"bridge": "yes"}) and RoadShape.is_bridge({"bridge": "viaduct"}), "bridge=yes and bridge=viaduct are elevated bridge types")
	check(not RoadShape.is_bridge({"bridge": "covered"}) and not RoadShape.is_bridge({"bridge": "low_water_crossing"}) and not RoadShape.is_bridge({"bridge": "no"}), "covered, low_water_crossing and bridge=no remain ground roads")

	var chain := [
		_road([[0.0, 0.0], [200.0, 0.0]], {"highway": "primary", "bridge": "yes", "layer": "1", "name": "Test Flyover"}),
		_road([[200.0, 0.0], [400.0, 0.0]], {"highway": "primary", "bridge": "yes", "layer": "1", "name": "Test Flyover"}),
		_road([[200.0, -40.0], [200.0, 40.0]], {"highway": "primary", "name": "Ground road"}),
	]
	var profiles: Dictionary = RoadShape.bridge_profiles(chain)
	check(profiles.size() == 2, "two connected OSM bridge ways produce two shared chain profiles")
	if profiles.size() == 2:
		var a: PackedVector3Array = profiles[0]["pts"]
		var b: PackedVector3Array = profiles[1]["pts"]
		check(absf(a[a.size() - 1].y - b[0].y) < 0.1, "split bridge joint has no vertical step or return to ground")
		var mid_y := a[a.size() - 1].y
		check(mid_y - RoadShape.ground_y(200.0, 0.0) >= 5.5, "bridge crossing a ground road keeps at least 5.5 m deck clearance")
		check(bool(profiles[0]["ramp_start_a"]) and not bool(profiles[0]["ramp_start_b"]), "only a real free chain end is a ramp start on the first way")
		check(not bool(profiles[1]["ramp_start_a"]) and bool(profiles[1]["ramp_start_b"]), "only a real free chain end is a ramp start on the second way")
		var road_index = preload("res://scripts/road_index.gd").new()
		road_index.add_tile("bridge-check", chain)
		var deck_info: Dictionary = road_index.info_at(Vector3(200.0, mid_y + 1.2, 0.0))
		var ground_info: Dictionary = road_index.info_at(Vector3(200.0, RoadShape.ground_y(200.0, 0.0) + 1.2, 0.0))
		check(bool(deck_info["bridge"]) and not bool(ground_info["bridge"]), "road index selects the bridge deck above and ground road below by height")
		var traffic = preload("res://scripts/traffic.gd").new()
		traffic.add_tile("bridge-check", chain)
		var traffic_joint_ok := traffic.way_count() == 3
		if traffic_joint_ok:
			var npc_a: PackedVector3Array = traffic._ways[0]["pts"]
			var npc_b: PackedVector3Array = traffic._ways[1]["pts"]
			traffic_joint_ok = absf(npc_a[npc_a.size() - 1].y - npc_b[0].y) < 0.1 and npc_a[npc_a.size() - 1].y - RoadShape.ground_y(200.0, 0.0) >= 5.5
		check(traffic_joint_ok, "NPC traffic way profiles preserve the same continuous elevated bridge deck")
		var max_grade := 0.0
		for prof in [profiles[0], profiles[1]]:
			var gpts: PackedVector3Array = prof["pts"]
			for gi in range(gpts.size() - 1):
				var run := Vector2(gpts[gi + 1].x - gpts[gi].x, gpts[gi + 1].z - gpts[gi].z).length()
				if run > 0.05:
					max_grade = maxf(max_grade, absf(gpts[gi + 1].y - gpts[gi].y) / run)
		check(max_grade > 0.0 and max_grade <= 0.16, "bridge approach ramps stay at a drivable grade (max %.3f)" % max_grade)
		var widths := RoadShape.bridge_width({"highway": "motorway_link"})
		check(widths >= RoadShape.MIN_BRIDGE_WIDTH, "single-lane flyover links get a bus-wide deck")
		traffic.free()

	var culvert := [_road([[300.0, 0.0], [310.0, 0.0]], {"highway": "tertiary", "bridge": "yes", "layer": "1"})]
	var cp: Dictionary = RoadShape.bridge_profiles(culvert)
	var culvert_ok := cp.size() == 1
	if culvert_ok:
		var cpts: PackedVector3Array = cp[0]["pts"]
		culvert_ok = float(cp[0]["rise"]) <= 0.1 and absf(cpts[0].y - RoadShape.ground_y(cpts[0].x, cpts[0].z)) < 0.1 and absf(cpts[cpts.size() - 1].y - RoadShape.ground_y(cpts[cpts.size() - 1].x, cpts[cpts.size() - 1].z)) < 0.1
	check(culvert_ok, "very short culvert stays near ground with no visible ramp")

	var endpoint_over_road := [
		_road([[400.0, 0.0], [500.0, 0.0]], {"highway": "primary", "bridge": "viaduct", "layer": "1"}),
		_road([[400.0, -30.0], [400.0, 30.0]], {"highway": "secondary"})
	]
	var ep: Dictionary = RoadShape.bridge_profiles(endpoint_over_road)
	var endpoint_ok := ep.size() == 1
	if endpoint_ok:
		var epts: PackedVector3Array = ep[0]["pts"]
		endpoint_ok = bool(ep[0]["ramp_start_a"]) and epts[0].y - RoadShape.ground_y(400.0, 0.0) < 0.9
	check(endpoint_ok, "an unconnected bridge terminal over a ground road still ramps to grade")

	var landing := [
		_road([[600.0, 0.0], [700.0, 0.0]], {"highway": "primary", "bridge": "yes", "layer": "1"}),
		_road([[600.0, -35.0], [600.0, 0.0]], {"highway": "secondary", "name": "Joining ground road"})
	]
	var lp: Dictionary = RoadShape.bridge_profiles(landing)
	var landing_ok := lp.size() == 1
	if landing_ok:
		var lpts: PackedVector3Array = lp[0]["pts"]
		landing_ok = bool(lp[0]["ramp_start_a"]) and lpts[0].y - RoadShape.ground_y(lpts[0].x, lpts[0].z) < 0.9
	check(landing_ok, "a bridge terminal shared with a ground-road endpoint ramps down to grade")
	print("CHECK17 SUMMARY checks=%d pass=%d fails=%d" % [checks, checks - fails, fails])
	quit(1 if fails > 0 else 0)
