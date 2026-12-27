class_name RoadShape
extends RefCounted
## Road geometry helpers for the tile builder: rounded bends, terrain-following
## heights with small real unevenness, and OSM bridges / flyovers (deck height
## from the layer tag, drivable approach ramps, railings, pillars, styles for
## the big named bridges).

const ROAD_BASE_Y := 0.09
const RAMP_MAX := 40.0
const RAMP_MIN := 10.0
## Ramp slope: 5.5 % (about 3.1 degrees): gentle enough for the 10.5 t bus
## (9000 N engine force) to pull up the ramp and slow enough for the chassis.
const RAMP_SLOPE := 0.055
const MAX_SEG := 14.0
const MAX_BRIDGE_SEG := 8.0


## Smooth ground height (metres) under a world point: low hills and dips.
static func terrain_height(x: float, z: float) -> float:
	return 0.040 * sin(x * 0.019 + z * 0.011) + 0.025 * sin(x * 0.043 - z * 0.031 + 1.3) + 0.015 * sin(z * 0.083 + x * 0.013 + 2.1)


## Small patched spots / bumps on the road surface (visual and physics).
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


## Deck rise above the ground for a bridge way (from its OSM layer tag).
static func deck_rise(tags: Dictionary) -> float:
	var layer := layer_of(tags)
	if layer >= 3:
		return 10.5
	if layer >= 2:
		return 9.0
	if layer >= 1:
		return 5.6
	return 5.0


## Style name for bridge visuals from OSM name / layer tags.
static func bridge_style(tags: Dictionary) -> String:
	var nm := str(tags.get("name", "")).to_lower()
	if nm.contains("jamuna") or nm.contains("meghna") or nm.contains("padma"):
		return "truss"
	if nm.contains("expressway") or nm.contains("flyover") or nm.contains("overpass") or layer_of(tags) >= 2:
		return "flyover"
	return "road"


## Converts OSM geometry to world points on the ground (terrain-following).
static func ground_pts(geometry: Array) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for g in geometry:
		if not (g is Dictionary):
			return PackedVector3Array()
		var p := Geo.geo_to_world(float(g.get("lat", 0.0)), float(g.get("lon", 0.0)))
		p.y = ground_y(p.x, p.z)
		pts.append(p)
	return pts


## Chaikin corner cutting: rounds sharp elbows and keeps both end points.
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


## Splits long segments so heights and bends are sampled densely enough.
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


## Drops points on straight stretches so the mesh stays light: a point is
## kept only when the road turns (more than min_turn_deg) or after min_len.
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


## Rounds bends, samples terrain heights and keeps the polyline light: the
## base polyline for a ground road.
static func ground_road(geometry: Array) -> PackedVector3Array:
	var pts := ground_pts(geometry)
	if pts.size() < 2:
		return pts
	pts = smooth(pts, 1)
	pts = subdivide(pts, MAX_SEG, false)
	pts = simplify(pts, 6.0, 12.0)
	return pts


## Bridge deck profile: extends the ends with drivable ramps and lifts the
## deck. Returns {"pts", "ramp", "rise", "length", "deck_from", "deck_to"}.
## "deck_from"/"deck_to" is the distance range (along the extended polyline)
## where the deck is at full height (railings and pillars go there).
static func bridge_profile(pts: PackedVector3Array, tags: Dictionary) -> Dictionary:
	var n := pts.size()
	if n < 2:
		return {}
	var length := 0.0
	for i in n - 1:
		length += Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
	if length < 1.0:
		return {}
	var rise := minf(deck_rise(tags), maxf(0.7, length * 0.16))
	# Ramp length keeps the slope gentle (RAMP_SLOPE = 5.5 %) and never shorter
	# than the deck height needs.
	var ramp := maxf(rise / RAMP_SLOPE, clampf(length * 0.30, RAMP_MIN, RAMP_MAX))
	if ramp * 2.4 > length:
		ramp = maxf(RAMP_MIN, length * 0.42)
		rise = minf(rise, ramp * RAMP_SLOPE)
	# Extended polyline: straight ramps before the start and after the end.
	var d0 := Vector2(pts[1].x - pts[0].x, pts[1].z - pts[0].z)
	var d1 := Vector2(pts[n - 1].x - pts[n - 2].x, pts[n - 1].z - pts[n - 2].z)
	if d0.length() < 0.01:
		d0 = Vector2(0.0, 1.0)
	if d1.length() < 0.01:
		d1 = Vector2(1.0, 0.0)
	d0 = d0.normalized()
	d1 = d1.normalized()
	var start_pt := pts[0] - Vector3(d0.x, 0.0, d0.y) * ramp
	var end_pt := pts[n - 1] + Vector3(d1.x, 0.0, d1.y) * ramp
	var ext := PackedVector3Array()
	ext.append(start_pt)
	for p in pts:
		ext.append(p)
	ext.append(end_pt)
	ext = subdivide(ext, MAX_BRIDGE_SEG, true)
	var total := 0.0
	for i in ext.size() - 1:
		total += Vector2(ext[i + 1].x - ext[i].x, ext[i + 1].z - ext[i].z).length()
	# Height along the extended polyline: 0 at both ramp feet, rise on the deck.
	var out := PackedVector3Array()
	var dist := 0.0
	var l2 := length + 2.0 * ramp
	for i in ext.size():
		if i > 0:
			dist += Vector2(ext[i].x - ext[i - 1].x, ext[i].z - ext[i - 1].z).length()
		var base := ground_y(ext[i].x, ext[i].z)
		var up := smoothstep(0.0, ramp, dist)
		var down := smoothstep(0.0, ramp, l2 - dist)
		var prof := minf(up, down)
		var p := ext[i]
		p.y = base + rise * prof
		out.append(p)
	return {"pts": out, "ramp": ramp, "rise": rise, "length": length, "deck_from": ramp, "deck_to": ramp + length}


## True when the point (x, z) lies on an elevated bridge deck of this profile.
static func profile_height_at(profile: Dictionary, x: float, z: float) -> float:
	return float(profile.get("rise", 0.0))


## Deck half width for a bridge polyline. On tight bends (for example the
## 1-lane Kuril Flyover ramps, radius about 15 m) the deck is made wider so
## the 10.4 m bus can drive the ramp inside the deck, next to the barriers.
## The road centre line and the real road position stay the same.
## 10.4 m bus: 1.25 m half width, 5.2 m from centre to front bumper, 3.25
## from centre to rear axle.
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
		# Front outer corner sweeps out by this much on the bend.
		var outer := sqrt((radius + BUS_HALF_W) * (radius + BUS_HALF_W) + BUS_FRONT * BUS_FRONT) - radius
		# Rear inner corner cuts in by this much.
		var inner := maxf(0.0, BUS_HALF_W - (radius - sqrt(maxf(0.0, (radius - BUS_HALF_W) * (radius - BUS_HALF_W) + BUS_REAR * BUS_REAR))))
		var req := maxf(outer, inner) + 0.35
		need = maxf(need, req)
	return minf(need, WIDEN_MAX_HALF)
