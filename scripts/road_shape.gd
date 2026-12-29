class_name RoadShape
extends RefCounted
const ROAD_BASE_Y := 0.09
const RAMP_MAX := 40.0
const RAMP_MIN := 10.0
const RAMP_SLOPE := 0.055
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
	return b != "" and b != "no"
static func layer_of(tags: Dictionary) -> int:
	var t := str(tags.get("layer", "0")).strip_edges()
	if t.is_valid_int():
		return t.to_int()
	return 0
static func deck_rise(tags: Dictionary) -> float:
	var layer := layer_of(tags)
	if layer >= 3:
		return 10.5
	if layer >= 2:
		return 9.0
	if layer >= 1:
		return 5.6
	return 5.0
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
static func bridge_profile(pts: PackedVector3Array, tags: Dictionary) -> Dictionary:
	var n := pts.size()
	if n < 2:
		return {}
	var length := 0.0
	for i in n - 1:
		length += Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
	if length < 1.0:
		return {}
	var rise_want := deck_rise(tags)
	var ramp := clampf(rise_want / RAMP_SLOPE, 6.0, length * 0.45)
	if length < 12.0:
		ramp = length * 0.45
	var rise := minf(rise_want, ramp * RAMP_SLOPE)
	var dense := subdivide(pts, MAX_BRIDGE_SEG, true)
	var out := PackedVector3Array()
	var dist := 0.0
	for i in dense.size():
		if i > 0:
			dist += Vector2(dense[i].x - dense[i - 1].x, dense[i].z - dense[i - 1].z).length()
		var p := dense[i]
		var base := ground_y(p.x, p.z)
		var up := smoothstep(0.0, ramp, dist)
		var down := smoothstep(0.0, ramp, length - dist)
		p.y = base + rise * minf(up, down)
		out.append(p)
	return {"pts": out, "ramp": ramp, "rise": rise, "length": length, "deck_from": ramp, "deck_to": length - ramp}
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
