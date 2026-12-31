class_name RoadShape
extends RefCounted
const ROAD_BASE_Y := 0.09
const RAMP_MAX := 40.0
const RAMP_MIN := 10.0
const RAMP_SLOPE := 0.055
## Peak approach grade stays drivable (smoothstep peak is 1.5x the base rise/length).
const MAX_SMOOTH_SLOPE := 0.09
## Approach zone around each ramp end. Ground roads that cross inside it are
## part of the landing junction and the ramp may still be at low height there.
const LANDING_ZONE := 24.0
const MIN_BRIDGE_WIDTH := 6.0
const MAX_SEG := 14.0
const MAX_BRIDGE_SEG := 8.0
static func terrain_height(x: float, z: float) -> float:
	return 0.040 * sin(x * 0.019 + z * 0.011) + 0.025 * sin(x * 0.043 - z * 0.031 + 1.3) + 0.015 * sin(z * 0.083 + x * 0.013 + 2.1)
static func surface_bump(x: float, z: float, seed_h: int) -> float:
	var f := float(seed_h % 100) * 0.01
	return 0.012 * sin(x * 0.13 + f * 7.0) * sin(z * 0.11 + f * 5.0) + 0.006 * sin(x * 0.052 - z * 0.047 + f * 3.0)
static func ground_y(x: float, z: float) -> float:
	return ROAD_BASE_Y + terrain_height(x, z)
static func is_bridge(tags: Dictionary) -> bool:
	var b := str(tags.get("bridge", "")).strip_edges().to_lower()
	return b == "yes" or b == "viaduct"
static func is_ground_profile_road(tags: Dictionary) -> bool:
	return str(tags.get("highway", "")) in ["motorway", "trunk", "primary", "secondary", "tertiary", "motorway_link", "trunk_link", "primary_link", "secondary_link", "tertiary_link", "unclassified", "residential", "living_street", "service", "road", "track", "construction"]
static func layer_of(tags: Dictionary) -> int:
	var t := str(tags.get("layer", "0")).strip_edges()
	if t.is_valid_int():
		return t.to_int()
	return 0
static func deck_rise(tags: Dictionary) -> float:
	var layer := layer_of(tags)
	if layer >= 3:
		return 8.5
	if layer >= 2:
		return 7.5
	if layer >= 1:
		return 7.0
	return 6.5
static func bridge_width(tags: Dictionary) -> float:
	return maxf(Geo.road_width(tags), MIN_BRIDGE_WIDTH)
static func bridge_style(tags: Dictionary) -> String:
	var nm := str(tags.get("name", "")).to_lower()
	if nm.contains("jamuna") or nm.contains("meghna") or nm.contains("padma"):
		return "truss"
	if nm.contains("expressway") or nm.contains("flyover") or nm.contains("overpass") or layer_of(tags) >= 2:
		return "flyover"
	return "road"
static func ground_pts(geometry: Array) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for g in geometry:
		if not (g is Dictionary):
			return PackedVector3Array()
		var p := Geo.geo_to_world(float(g.get("lat", 0.0)), float(g.get("lon", 0.0)))
		p.y = ground_y(p.x, p.z)
		pts.append(p)
	return pts
static func smooth(pts: PackedVector3Array, iterations: int = 2) -> PackedVector3Array:
	var cur := pts
	for _it in iterations:
		var n := cur.size()
		if n < 3:
			break
		var out := PackedVector3Array()
		out.append(cur[0])
		for i in n - 1:
			var a := cur[i]
			var b := cur[i + 1]
			var q := a * 0.75 + b * 0.25
			var r := a * 0.25 + b * 0.75
			if i > 0:
				out.append(q)
			out.append(r)
		out.append(cur[n - 1])
		cur = out
	return cur
static func subdivide(pts: PackedVector3Array, max_len: float = MAX_SEG, keep_y: bool = true) -> PackedVector3Array:
	var out := PackedVector3Array()
	if pts.is_empty():
		return out
	out.append(pts[0])
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var d := Vector2(b.x - a.x, b.z - a.z).length()
		if d < 0.01:
			continue
		var parts := maxi(1, int(ceil(d / max_len)))
		for k in range(1, parts + 1):
			var t := float(k) / float(parts)
			var p := a.lerp(b, t)
			if not keep_y:
				p.y = ground_y(p.x, p.z)
			out.append(p)
	return out
static func simplify(pts: PackedVector3Array, min_turn_deg: float = 6.0, min_len: float = 12.0) -> PackedVector3Array:
	if pts.size() < 3:
		return pts
	var out := PackedVector3Array()
	out.append(pts[0])
	var last := pts[0]
	var cos_limit := cos(deg_to_rad(min_turn_deg))
	for i in range(1, pts.size() - 1):
		var p := pts[i]
		var nxt := pts[i + 1]
		var v1 := Vector3(p.x - last.x, 0.0, p.z - last.z)
		var v2 := Vector3(nxt.x - p.x, 0.0, nxt.z - p.z)
		var keep := v1.length() >= min_len
		if not keep and v1.length() > 0.01 and v2.length() > 0.01:
			if v1.normalized().dot(v2.normalized()) < cos_limit:
				keep = true
		if keep:
			out.append(p)
			last = p
	out.append(pts[pts.size() - 1])
	return out
static func ground_road(geometry: Array) -> PackedVector3Array:
	var pts := ground_pts(geometry)
	if pts.size() < 2:
		return pts
	pts = smooth(pts, 1)
	pts = subdivide(pts, MAX_SEG, false)
	pts = simplify(pts, 6.0, 12.0)
	return pts
## Builds one shared elevation profile for each connected component of bridge ways.
## OSM often splits a single flyover into many ways; endpoints are joined within
## 0.5 m so only the true ends of the complete chain can ramp.
static func bridge_profiles(features: Array, context_features: Array = []) -> Dictionary:
	# Profiles are calculated over the tile plus its loaded neighbours. Only
	# return records for this tile, preserving its original feature indices.
	var own_offset := context_features.size()
	var combined: Array = context_features.duplicate()
	combined.append_array(features)
	var records: Dictionary = {}
	var adjacency: Dictionary = {}
	var node_positions: Dictionary = {}
	var ground_segments: Array = []
	var ground_endpoints: Array = []
	for fi in combined.size():
		var feature = combined[fi]
		if not (feature is Dictionary):
			continue
		var tags = feature.get("tags", {})
		if not (tags is Dictionary):
			continue
		var geometry: Array = feature.get("geometry", [])
		if geometry.size() < 2:
			continue
		if is_bridge(tags) and is_ground_profile_road(tags):
			var raw := smooth(ground_pts(geometry), 1)
			if raw.size() < 2:
				continue
			var length := _polyline_length(raw)
			if length < 0.5:
				continue
			var a := _bridge_node_key(raw[0])
			var b := _bridge_node_key(raw[raw.size() - 1])
			records[fi] = {"raw": raw, "tags": tags, "a": a, "b": b, "length": length, "half": maxf(bridge_width(tags) * 0.5, 0.5)}
			node_positions[a] = raw[0]
			node_positions[b] = raw[raw.size() - 1]
			if not adjacency.has(a):
				adjacency[a] = []
			if not adjacency.has(b):
				adjacency[b] = []
			adjacency[a].append(fi)
			adjacency[b].append(fi)
		elif is_ground_profile_road(tags):
			var pts := ground_pts(geometry)
			var half := Geo.road_width(tags) * 0.5
			if pts.size() >= 2:
				ground_endpoints.append({"p": pts[0], "feature": fi})
				ground_endpoints.append({"p": pts[pts.size() - 1], "feature": fi})
			for i in range(pts.size() - 1):
				ground_segments.append({"a": pts[i], "b": pts[i + 1], "half": half, "feature": fi})
	# Spatially bucket ground segments so bridge overlap checks stay local
	# instead of scanning every road segment for every bridge sample.
	var ground_grid: Dictionary = {}
	for seg in ground_segments:
		var a: Vector3 = seg["a"]
		var b: Vector3 = seg["b"]
		var reach: float = float(seg["half"]) + 5.0
		var min_x := int(floor((minf(a.x, b.x) - reach) / 64.0))
		var max_x := int(floor((maxf(a.x, b.x) + reach) / 64.0))
		var min_z := int(floor((minf(a.z, b.z) - reach) / 64.0))
		var max_z := int(floor((maxf(a.z, b.z) + reach) / 64.0))
		for cz in range(min_z, max_z + 1):
			for cx in range(min_x, max_x + 1):
				var cell := Vector2i(cx, cz)
				if not ground_grid.has(cell):
					ground_grid[cell] = []
				ground_grid[cell].append(seg)
	var result: Dictionary = {}
	var visited: Dictionary = {}
	for seed in records.keys():
		if visited.has(seed):
			continue
		var component: Array = []
		var queue: Array = [seed]
		visited[seed] = true
		while not queue.is_empty():
			var edge_id: int = int(queue.pop_front())
			component.append(edge_id)
			var edge: Dictionary = records[edge_id]
			for node in [str(edge["a"]), str(edge["b"])]:
				for next_id in adjacency.get(node, []):
					if not visited.has(next_id):
						visited[next_id] = true
						queue.append(next_id)
		var terminals: Array = []
		for edge_id in component:
			var edge: Dictionary = records[edge_id]
			for node in [str(edge["a"]), str(edge["b"])]:
				if adjacency[node].size() == 1 and not terminals.has(node):
					terminals.append(node)
		# Every true chain terminal is a grade landing. A nearby road segment
		# passing underneath must not leave an unconnected bridge end suspended.
		var ramp_candidates: Array = terminals.duplicate()
		var landing_nodes: Dictionary = {}
		var landing_ground_ids: Dictionary = {}
		var landing_positions: Array = []
		for node in terminals:
			var p: Vector3 = node_positions[node]
			var is_landing := false
			landing_positions.append(p)
			for ground_end in ground_endpoints:
				var gp: Vector3 = ground_end["p"]
				if Vector2(p.x - gp.x, p.z - gp.z).length() <= 1.5:
					is_landing = true
					landing_ground_ids[int(ground_end["feature"])] = true
			landing_nodes[node] = is_landing
		var total_len := 0.0
		var rise_want := 0.0
		var over_ground := false
		# Sample each edge once at 4 m and keep the arc positions where a
		# ground road passes under the deck footprint.
		var edge_crossings: Dictionary = {}
		for edge_id in component:
			var edge: Dictionary = records[edge_id]
			total_len += float(edge["length"])
			rise_want = maxf(rise_want, deck_rise(edge["tags"]))
			var raw: PackedVector3Array = edge["raw"]
			var edge_half: float = float(edge.get("half", 3.0))
			var scan_points: PackedVector3Array = subdivide(raw, 4.0, true)
			var crossings: Array = []
			var scan_dist := 0.0
			for sample_i in scan_points.size():
				if sample_i > 0:
					scan_dist += Vector2(scan_points[sample_i].x - scan_points[sample_i - 1].x, scan_points[sample_i].z - scan_points[sample_i - 1].z).length()
				if _crosses_ground_road(scan_points[sample_i], ground_grid, edge_half, landing_ground_ids, landing_positions):
					crossings.append(scan_dist)
			edge_crossings[edge_id] = crossings
			if not crossings.is_empty():
				over_ground = true
		if over_ground:
			rise_want = maxf(rise_want, 7.0)
		# Tiny culverts stay almost flush and do not get a visible approach ramp.
		var short_culvert := total_len < 20.0 and not over_ground
		if short_culvert:
			rise_want = 0.05
		var ramp_starts: Array = ramp_candidates.duplicate()
		var distances_by_start: Dictionary = {}
		for start_node in ramp_starts:
			distances_by_start[str(start_node)] = _bridge_graph_distances({str(start_node): 0.0}, adjacency, records)
		var max_distance := 0.0
		if not ramp_starts.is_empty():
			for edge_id in component:
				var edge: Dictionary = records[edge_id]
				var a_key: String = str(edge["a"])
				var b_key: String = str(edge["b"])
				var e_len := float(edge["length"])
				for frac in [0.0, 0.25, 0.5, 0.75, 1.0]:
					var nearest_start_distance := INF
					for start_node in ramp_starts:
						var start_dist: Dictionary = distances_by_start[str(start_node)]
						var da: float = float(start_dist.get(a_key, INF)) + e_len * float(frac)
						var db: float = float(start_dist.get(b_key, INF)) + e_len * (1.0 - float(frac))
						nearest_start_distance = minf(nearest_start_distance, minf(da, db))
					if not is_inf(nearest_start_distance):
						max_distance = maxf(max_distance, nearest_start_distance)
		# One shared elevation for the chain. Ramps use the full span at a
		# drivable grade; a span too short for the deck height gets a lower
		# deck instead of a near-vertical wall.
		var rise := rise_want
		if ramp_starts.is_empty():
			rise = 0.05 if short_culvert else rise_want
		elif short_culvert:
			rise = 0.05
		elif over_ground:
			rise = rise_want
		else:
			rise = minf(rise_want, max_distance * MAX_SMOOTH_SLOPE)
		var ramp := 0.0
		if not ramp_starts.is_empty() and not short_culvert and rise > 0.01:
			ramp = minf(rise / RAMP_SLOPE, max_distance)
		var ramp_length_by_start: Dictionary = {}
		for start_node in ramp_starts:
			ramp_length_by_start[str(start_node)] = ramp
		# A ramp must reach full deck height before the first ground road it crosses.
		if over_ground and not short_culvert:
			for candidate_node in ramp_starts:
				var candidate_dist: Dictionary = distances_by_start[str(candidate_node)]
				var nearest_ground := INF
				for scan_edge_id in component:
					var scan_edge: Dictionary = records[scan_edge_id]
					var crossings: Array = edge_crossings.get(scan_edge_id, [])
					if crossings.is_empty():
						continue
					var da_ground: float = float(candidate_dist.get(str(scan_edge["a"]), INF))
					var db_ground: float = float(candidate_dist.get(str(scan_edge["b"]), INF))
					var edge_len: float = float(scan_edge["length"])
					for local_check in crossings:
						var source_distance := minf(da_ground + float(local_check), db_ground + edge_len - float(local_check))
						nearest_ground = minf(nearest_ground, source_distance)
				if not is_inf(nearest_ground):
					# Shorten the ramp only when it can still reach full height at a
					# drivable grade. A ground road that lies closer than that is
					# beside the approach, not under the full-height deck.
					var drivable_min := rise * 1.5 / MAX_SMOOTH_SLOPE
					var clear_length := nearest_ground - 8.0
					if clear_length >= drivable_min:
						ramp_length_by_start[str(candidate_node)] = minf(float(ramp_length_by_start[str(candidate_node)]), clear_length)
		for edge_id in component:
			var edge: Dictionary = records[edge_id]
			var raw: PackedVector3Array = edge["raw"]
			var a_key: String = str(edge["a"])
			var b_key: String = str(edge["b"])
			var dense := subdivide(raw, MAX_BRIDGE_SEG, true)
			var out := PackedVector3Array()
			var local_dist := 0.0
			for pi in dense.size():
				if pi > 0:
					local_dist += Vector2(dense[pi].x - dense[pi - 1].x, dense[pi].z - dense[pi - 1].z).length()
				var p := dense[pi]
				var distance_from_ramp := INF
				var local_ramp_length := ramp
				for start_node in ramp_starts:
					var start_dist: Dictionary = distances_by_start[str(start_node)]
					var candidate_distance := minf(float(start_dist.get(a_key, INF)) + local_dist, float(start_dist.get(b_key, INF)) + float(edge["length"]) - local_dist)
					if candidate_distance < distance_from_ramp:
						distance_from_ramp = candidate_distance
						local_ramp_length = float(ramp_length_by_start.get(str(start_node), ramp))
				var elevation := rise
				if short_culvert:
					elevation = 0.05
				elif local_ramp_length > 0.0:
					elevation *= smoothstep(0.0, local_ramp_length, distance_from_ramp)
				p.y = ground_y(p.x, p.z) + elevation
				out.append(p)
			result[edge_id] = {
				"pts": out, "ramp": ramp, "rise": rise, "length": float(edge["length"]),
				"deck_from": float(ramp_length_by_start.get(a_key, 0.0)) if ramp_starts.has(a_key) else 0.0,
				"deck_to": float(edge["length"]) - float(ramp_length_by_start.get(b_key, 0.0)) if ramp_starts.has(b_key) else float(edge["length"]),
				"ramp_a": float(ramp_length_by_start.get(a_key, 0.0)) if ramp_starts.has(a_key) else 0.0,
				"ramp_b": float(ramp_length_by_start.get(b_key, 0.0)) if ramp_starts.has(b_key) else 0.0,
				"chain_length": total_len, "over_ground": over_ground,
				"ramp_start_a": ramp_starts.has(a_key), "ramp_start_b": ramp_starts.has(b_key),
			}
	var own_result: Dictionary = {}
	for edge_id in result:
		if int(edge_id) >= own_offset and int(edge_id) < own_offset + features.size():
			own_result[int(edge_id) - own_offset] = result[edge_id]
	return own_result

static func _zero_node_distances(nodes: Array) -> Dictionary:
	var out: Dictionary = {}
	for node in nodes:
		out[str(node)] = 0.0
	return out

static func _bridge_graph_distances(starts: Dictionary, adjacency: Dictionary, records: Dictionary) -> Dictionary:
	var distances: Dictionary = starts.duplicate()
	var pending: Array = distances.keys()
	while not pending.is_empty():
		var best_i := 0
		for i in range(1, pending.size()):
			if float(distances[pending[i]]) < float(distances[pending[best_i]]):
				best_i = i
		var node: String = str(pending.pop_at(best_i))
		var base_dist: float = float(distances[node])
		for edge_id in adjacency.get(node, []):
			var edge: Dictionary = records[edge_id]
			var other: String = str(edge["b"]) if str(edge["a"]) == node else str(edge["a"])
			var candidate := base_dist + float(edge["length"])
			if not distances.has(other) or candidate < float(distances[other]):
				distances[other] = candidate
				if not pending.has(other):
					pending.append(other)
	return distances

static func bridge_profile(pts: PackedVector3Array, tags: Dictionary) -> Dictionary:
	var feature := {"tags": tags, "geometry": []}
	for p in pts:
		feature["geometry"].append({"lat": 0.0, "lon": 0.0})
	# Compatibility fallback for callers without the source geometry.
	var length := _polyline_length(pts)
	if length < 0.5:
		return {}
	var rise := deck_rise(tags)
	var ramp := minf(rise / RAMP_SLOPE, length * 0.45)
	if length < 20.0:
		rise = 0.05
		ramp = 0.0
	var dense := subdivide(pts, MAX_BRIDGE_SEG, true)
	var out := PackedVector3Array()
	var dist := 0.0
	for i in dense.size():
		if i > 0:
			dist += Vector2(dense[i].x - dense[i - 1].x, dense[i].z - dense[i - 1].z).length()
		var p := dense[i]
		var h := rise if ramp <= 0.0 else rise * minf(smoothstep(0.0, ramp, dist), smoothstep(0.0, ramp, length - dist))
		p.y = ground_y(p.x, p.z) + h
		out.append(p)
	return {"pts": out, "ramp": ramp, "rise": rise, "length": length, "deck_from": ramp, "deck_to": length - ramp}

## Elevated foot overbridge profile: deck at full bridge height in the middle so
## buses pass under it, with short stair-like ramps that land at grade.
static func footbridge_profile(pts: PackedVector3Array, tags: Dictionary) -> Dictionary:
	var dense := subdivide(pts, MAX_BRIDGE_SEG, true)
	var length := _polyline_length(dense)
	if length < 2.0:
		return {}
	var rise := maxf(deck_rise(tags), 6.0)
	if length < 12.0:
		rise = minf(rise, maxf(0.05, length * 0.45))
	var ramp := minf(rise / 0.07, length * 0.42)
	if ramp < 0.5:
		ramp = length * 0.42
	var out := PackedVector3Array()
	var dist := 0.0
	for i in dense.size():
		if i > 0:
			dist += Vector2(dense[i].x - dense[i - 1].x, dense[i].z - dense[i - 1].z).length()
		var p := dense[i]
		var h := rise * minf(smoothstep(0.0, ramp, dist), smoothstep(0.0, ramp, length - dist))
		p.y = ground_y(p.x, p.z) + h
		out.append(p)
	return {"pts": out, "rise": rise, "ramp": ramp, "length": length}

static func _polyline_length(pts: PackedVector3Array) -> float:
	var length := 0.0
	for i in range(pts.size() - 1):
		length += Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
	return length

static func _bridge_node_key(p: Vector3) -> String:
	return "%d_%d" % [int(round(p.x * 2.0)), int(round(p.z * 2.0))]

static func _point_segment_distance(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return Vector2(p.x, p.z).distance_to(Vector2(a.x, a.z) + ab * t)

## True when the ground road's driving lane passes under the deck footprint.
## A parallel service road that only touches the deck edge is not under it.
static func _crosses_ground_road(p: Vector3, ground_grid: Dictionary, bridge_half: float, excluded_features: Dictionary, landing_positions: Array = []) -> bool:
	var cell := Vector2i(int(floor(p.x / 64.0)), int(floor(p.z / 64.0)))
	for seg in ground_grid.get(cell, []):
		if excluded_features.has(int(seg.get("feature", -1))):
			var near_landing := false
			for landing in landing_positions:
				var lp: Vector3 = landing
				if Vector2(p.x - lp.x, p.z - lp.z).length() <= 10.0:
					near_landing = true
					break
			if near_landing:
				continue
		var a: Vector3 = seg["a"]
		var b: Vector3 = seg["b"]
		if _point_segment_distance(p, a, b) <= maxf(0.5, bridge_half - 0.25):
			# A crossing inside the ramp approach zone belongs to the junction
			# the ramp lands in, not to the full-height deck span.
			for landing in landing_positions:
				var lp: Vector3 = landing
				if Vector2(p.x - lp.x, p.z - lp.z).length() <= LANDING_ZONE:
					return false
			return true
	return false

static func _point_over_ground_road(p: Vector3, ground_grid: Dictionary, extra: float) -> bool:
	var cell := Vector2i(int(floor(p.x / 64.0)), int(floor(p.z / 64.0)))
	for seg in ground_grid.get(cell, []):
		var a: Vector3 = seg["a"]
		var b: Vector3 = seg["b"]
		if _point_segment_distance(p, a, b) <= float(seg["half"]) + extra:
			return true
	return false

static func _point_over_ground_road_except(p: Vector3, ground_grid: Dictionary, extra: float, excluded_features: Dictionary, landing_positions: Array = []) -> bool:
	var cell := Vector2i(int(floor(p.x / 64.0)), int(floor(p.z / 64.0)))
	for seg in ground_grid.get(cell, []):
		if excluded_features.has(int(seg.get("feature", -1))):
			var near_landing := false
			for landing in landing_positions:
				var lp: Vector3 = landing
				if Vector2(p.x - lp.x, p.z - lp.z).length() <= 10.0:
					near_landing = true
					break
			# Ignore only the terminal approach around the joining node. If the
			# same ground road continues under the middle of the span, it counts.
			if near_landing:
				continue
		var a: Vector3 = seg["a"]
		var b: Vector3 = seg["b"]
		if _point_segment_distance(p, a, b) <= float(seg["half"]) + extra:
			return true
	return false

static func _node_over_ground_road(p: Vector3, ground_grid: Dictionary, extra: float) -> bool:
	return _point_over_ground_road(p, ground_grid, extra)
static func profile_height_at(profile: Dictionary, x: float, z: float) -> float:
	return float(profile.get("rise", 0.0))
const BUS_HALF_W := 1.25
const BUS_FRONT := 5.2
const BUS_REAR := 3.25
const WIDEN_MAX_HALF := 3.9
static func tight_bend_half(pts: PackedVector3Array, half: float) -> float:
	var need := half
	var n := pts.size()
	if n < 3:
		return need
	for i in range(1, n - 1):
		var a := pts[i - 1]
		var b := pts[i]
		var c := pts[i + 1]
		var ab := Vector2(b.x - a.x, b.z - a.z).length()
		var bc := Vector2(c.x - b.x, c.z - b.z).length()
		var ca := Vector2(a.x - c.x, a.z - c.z).length()
		if ab < 0.5 or bc < 0.5 or ca < 0.5:
			continue
		var area2 := absf((b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z))
		if area2 < 0.001:
			continue
		var radius := ab * bc * ca / (2.0 * area2)
		if radius > 80.0:
			continue
		var outer := sqrt((radius + BUS_HALF_W) * (radius + BUS_HALF_W) + BUS_FRONT * BUS_FRONT) - radius
		var inner := maxf(0.0, BUS_HALF_W - (radius - sqrt(maxf(0.0, (radius - BUS_HALF_W) * (radius - BUS_HALF_W) + BUS_REAR * BUS_REAR))))
		var req := maxf(outer, inner) + 0.35
		need = maxf(need, req)
	return minf(need, WIDEN_MAX_HALF)
