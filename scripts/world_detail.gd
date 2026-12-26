extends Node3D
## Buildings around the player from the real BD-BUS OSM map data:
## footprints extruded to their real height, with full-colour facades and
## roofs, and doors and windows on the walls of buildings near the player.
## Buildings within 170 m also get one coarse box collision shape so the bus
## cannot drive through them. Building parts are only fetched for the tile the
## player is in, filtered by a radius around the player, and cached on the device.

const BASE_URL := "https://supansarker2007.github.io/BD-BUS/map-data/"
const CACHE_DIR := "user://map_cache"
const BUILDING_RADIUS := 380.0
const BUILDING_NEAR := 215.0
const SCENERY_RADIUS := 330.0
const LABEL_RADIUS := 140.0
const MAX_LABELS := 18
const MAX_TREES := 260
const MAX_FEATURES := 1600
const REBUILD_MOVE := 105.0
const BUILDING_REBUILD_MOVE := 140.0
const COLLISION_RADIUS := 170.0
const COLLISION_MAX := 220
const COLLISION_MAX_HEIGHT := 30.0
const MAX_ACTIVE := 2

const FACADE_COLORS := [
	Color(0.90, 0.85, 0.72), Color(0.92, 0.80, 0.56), Color(0.86, 0.63, 0.54),
	Color(0.62, 0.33, 0.26), Color(0.74, 0.47, 0.33), Color(0.63, 0.74, 0.82),
	Color(0.67, 0.78, 0.64), Color(0.92, 0.92, 0.88), Color(0.72, 0.72, 0.69),
	Color(0.83, 0.75, 0.60), Color(0.47, 0.66, 0.63), Color(0.80, 0.70, 0.52),
]
const ROOF_COLORS := [
	Color(0.58, 0.58, 0.56), Color(0.66, 0.68, 0.70), Color(0.62, 0.31, 0.24),
	Color(0.30, 0.48, 0.36), Color(0.26, 0.42, 0.60), Color(0.85, 0.82, 0.72),
	Color(0.34, 0.34, 0.36), Color(0.70, 0.52, 0.40),
]
const TREE_GREENS := [
	Color(0.20, 0.42, 0.18), Color(0.26, 0.48, 0.20), Color(0.16, 0.36, 0.16),
	Color(0.32, 0.50, 0.22), Color(0.22, 0.45, 0.24),
]
const LAND_COLORS := {
	"water": Color(0.16, 0.42, 0.66),
	"forest": Color(0.20, 0.38, 0.20),
	"grass": Color(0.36, 0.54, 0.27),
	"sand": Color(0.76, 0.68, 0.48),
	"built": Color(0.48, 0.46, 0.42),
}

var tile_manager: Node = null

var _queue: Array = []
var _active := 0
var _tiles_loaded: Array = []
var _parts_by_tile: Dictionary = {}
var _manifest_seen := false

# Buildings (current player tile only).
var _b_tile := ""
var _b_center := Vector3.ZERO
var _b_features: Array = []
var _b_pending := 0
var _b_node: Node3D = null
var _b_mesh_center := Vector3(INF, 0.0, INF)
var _b_built_count := 0
var _b_windows := 0
var _b_collider: StaticBody3D = null
var _b_shapes := 0

var _m_solid: StandardMaterial3D
var _m_open: StandardMaterial3D


func _ready() -> void:
	_m_solid = StandardMaterial3D.new()
	_m_solid.vertex_color_use_as_albedo = true
	_m_solid.roughness = 0.88
	_m_solid.metallic = 0.0
	_m_solid.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_open = StandardMaterial3D.new()
	_m_open.vertex_color_use_as_albedo = true
	_m_open.roughness = 0.35
	_m_open.metallic = 0.10
	_m_open.cull_mode = BaseMaterial3D.CULL_DISABLED


func on_manifest(manifest: Dictionary) -> void:
	_manifest_seen = true
	var parts = manifest.get("buildingParts", {})
	if parts is Dictionary:
		_parts_by_tile = parts


func on_tiles_changed(keys: Array) -> void:
	_tiles_loaded = keys.duplicate()


func update(_delta: float, player_pos: Vector3, tile_key: String) -> void:
	_pump()
	if tile_key != "" and tile_key != _b_tile:
		_start_buildings(tile_key, player_pos)
	if _b_node != null and _b_pending <= 0:
		var moved_b := _b_mesh_center.x == INF or Vector2(player_pos.x - _b_mesh_center.x, player_pos.z - _b_mesh_center.z).length() > BUILDING_REBUILD_MOVE
		if moved_b:
			_build_buildings(player_pos)


# ---------------------------------------------------------------- fetch queue

func _enqueue(url: String, cache_path: String, cb: Callable) -> void:
	_queue.append({"url": url, "cache": cache_path, "cb": cb})


func _pump() -> void:
	while _active < MAX_ACTIVE and not _queue.is_empty():
		var item: Dictionary = _queue.pop_front()
		var text := ""
		if FileAccess.file_exists(item["cache"]):
			text = _gunzip(FileAccess.get_file_as_bytes(item["cache"]))
		if text != "":
			var cb: Callable = item["cb"]
			cb.call(text)
			continue
		_active += 1
		var req := HTTPRequest.new()
		req.timeout = 25.0
		req.use_threads = true
		add_child(req)
		req.request_completed.connect(_on_http_done.bind(req, item))
		var err := req.request(item["url"])
		if err != OK:
			_active = maxi(0, _active - 1)
			req.queue_free()
			var cb2: Callable = item["cb"]
			cb2.call("")


func _on_http_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, req: HTTPRequest, item: Dictionary) -> void:
	req.queue_free()
	_active = maxi(0, _active - 1)
	var text := ""
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and body.size() > 0:
		text = _gunzip(body)
		if text != "":
			var f := FileAccess.open(item["cache"], FileAccess.WRITE)
			if f != null:
				f.store_buffer(body)
				f.close()
	var cb: Callable = item["cb"]
	cb.call(text)
	_pump()


func _gunzip(raw: PackedByteArray) -> String:
	if raw.size() < 2:
		return ""
	var out := raw
	if raw[0] == 0x1f and raw[1] == 0x8b:
		out = raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		if out.is_empty():
			return ""
	return out.get_string_from_utf8()


# ------------------------------------------------------------------ buildings

func _start_buildings(tile_key: String, player_pos: Vector3) -> void:
	_b_tile = tile_key
	_b_center = player_pos
	_b_features.clear()
	_b_pending = 0
	if not _manifest_seen:
		return
	var parts := int(_parts_by_tile.get(tile_key, 0))
	if parts <= 0:
		if _b_node != null:
			_b_node.queue_free()
			_b_node = null
		if _b_collider != null:
			_b_collider.queue_free()
			_b_collider = null
		return
	_b_pending = parts
	for part in parts:
		var name := ("%s_part%d.json.gz" % [tile_key, part]) if parts > 1 else ("%s.json.gz" % tile_key)
		_enqueue(BASE_URL + "buildings/" + name, CACHE_DIR + "/buildings/" + name, _on_building_part.bind(tile_key, part))


func _on_building_part(text: String, tile_key: String, _part: int) -> void:
	if tile_key != _b_tile:
		return
	if text != "":
		var parsed = JSON.parse_string(text)
		if parsed is Array:
			for f in parsed:
				if not (f is Dictionary):
					continue
				var g = f.get("g", [])
				if not (g is Array) or g.size() < 8:
					continue
				# Quick reject by first point before converting the whole ring.
				var p0 := Geo.geo_to_world(float(g[0]), float(g[1]))
				var qx := p0.x - _b_center.x
				var qz := p0.z - _b_center.z
				if qx * qx + qz * qz > (BUILDING_RADIUS + 90.0) * (BUILDING_RADIUS + 90.0):
					continue
				var sx := 0.0
				var sz := 0.0
				var n := 0
				var minx := INF
				var maxx := -INF
				var minz := INF
				var maxz := -INF
				var i := 0
				while i + 1 < g.size():
					var p := Geo.geo_to_world(float(g[i]), float(g[i + 1]))
					i += 2
					sx += p.x
					sz += p.z
					n += 1
					if p.x < minx:
						minx = p.x
					if p.x > maxx:
						maxx = p.x
					if p.z < minz:
						minz = p.z
					if p.z > maxz:
						maxz = p.z
				if n < 3:
					continue
				var cx := sx / float(n)
				var cz := sz / float(n)
				var dx := cx - _b_center.x
				var dz := cz - _b_center.z
				if dx * dx + dz * dz > BUILDING_RADIUS * BUILDING_RADIUS:
					continue
				_b_features.append({"t": f.get("t", {}), "g": g, "cx": cx, "cz": cz, "minx": minx, "maxx": maxx, "minz": minz, "maxz": maxz})
				if _b_features.size() >= MAX_FEATURES:
					break
	_b_pending = maxi(0, _b_pending - 1)
	if _b_pending == 0:
		_build_buildings(_b_center)


func _building_height(tags: Dictionary) -> float:
	var h := Geo.parse_meters(tags.get("height", null))
	if not is_nan(h):
		return clampf(h, 2.6, 60.0)
	var lv := Geo.parse_meters(tags.get("building:levels", null))
	if not is_nan(lv):
		return clampf(lv * 3.1, 2.6, 60.0)
	var b := str(tags.get("building", "")).strip_edges().to_lower()
	var a := str(tags.get("amenity", "")).strip_edges().to_lower()
	if b in ["house", "detached", "semidetached_house", "bungalow", "shed", "hut", "garage", "garages", "roof", "kiosk"]:
		return 5.2
	if b in ["industrial", "warehouse", "factory", "hangar"]:
		return 8.0
	if a in ["school", "college", "university"] or b in ["school", "college", "university"]:
		return 11.0
	if a in ["hospital", "clinic"] or b == "hospital":
		return 16.0
	if a == "place_of_worship":
		return 8.0
	if b in ["apartments", "residential"]:
		return 11.0
	if b in ["commercial", "retail", "supermarket", "mall"] or tags.has("shop"):
		return 5.4
	return 6.4


func _stable_hash(text: String) -> int:
	return absi(hash(text))


func _facade_color(tags: Dictionary, seed_text: String) -> Color:
	var b := str(tags.get("building", "")).strip_edges().to_lower()
	var a := str(tags.get("amenity", "")).strip_edges().to_lower()
	var h := _stable_hash(seed_text + "|f")
	var pool: Array = FACADE_COLORS
	if b in ["industrial", "warehouse", "factory", "hangar"]:
		pool = [Color(0.62, 0.64, 0.66), Color(0.70, 0.72, 0.70), Color(0.56, 0.60, 0.64), Color(0.74, 0.70, 0.62), Color(0.50, 0.56, 0.60)]
	elif a in ["school", "college", "university"] or b in ["school", "college", "university"]:
		pool = [Color(0.88, 0.78, 0.58), Color(0.82, 0.72, 0.62), Color(0.86, 0.84, 0.72), Color(0.80, 0.66, 0.52)]
	elif a in ["hospital", "clinic"] or b == "hospital":
		pool = [Color(0.90, 0.90, 0.88), Color(0.84, 0.86, 0.84), Color(0.92, 0.86, 0.82)]
	elif a == "place_of_worship":
		pool = [Color(0.88, 0.88, 0.84), Color(0.80, 0.86, 0.82), Color(0.92, 0.90, 0.84)]
	elif b in ["house", "detached", "semidetached_house", "bungalow", "hut", "shed"]:
		pool = [Color(0.90, 0.85, 0.72), Color(0.92, 0.80, 0.56), Color(0.86, 0.63, 0.54), Color(0.74, 0.47, 0.33), Color(0.67, 0.78, 0.64), Color(0.63, 0.74, 0.82), Color(0.88, 0.86, 0.80), Color(0.47, 0.66, 0.63)]
	return pool[h % pool.size()]


func _roof_color(tags: Dictionary, seed_text: String) -> Color:
	var h := _stable_hash(seed_text + "|r")
	return ROOF_COLORS[h % ROOF_COLORS.size()]


func _tag_color(value) -> Color:
	if value == null:
		return Color(0, 0, 0, 0)
	var s := str(value).strip_edges().to_lower()
	if s.begins_with("#") and (s.length() == 7 or s.length() == 4):
		var c := Color.html(s)
		if c.a > 0.0:
			return c
	match s:
		"white":
			return Color(0.92, 0.92, 0.88)
		"cream", "beige":
			return Color(0.90, 0.85, 0.72)
		"yellow":
			return Color(0.92, 0.80, 0.40)
		"red":
			return Color(0.62, 0.20, 0.16)
		"brown":
			return Color(0.50, 0.36, 0.26)
		"green":
			return Color(0.40, 0.58, 0.40)
		"blue":
			return Color(0.46, 0.60, 0.76)
		"grey", "gray":
			return Color(0.68, 0.68, 0.66)
		"pink":
			return Color(0.86, 0.63, 0.60)
		"orange":
			return Color(0.85, 0.52, 0.24)
	return Color(0, 0, 0, 0)


func _quad(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, normal: Vector3, col: Color) -> void:
	v.append(p0)
	v.append(p1)
	v.append(p2)
	v.append(p0)
	v.append(p2)
	v.append(p3)
	for k in 6:
		n.append(normal)
		c.append(col)


func _opening(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, a: Vector3, b: Vector3, normal: Vector3, center_t: float, y_center: float, w: float, h: float, offset: float, col: Color) -> void:
	var dx := b.x - a.x
	var dz := b.z - a.z
	var length := sqrt(dx * dx + dz * dz)
	if length < 0.01:
		return
	var tx := dx / length
	var tz := dz / length
	var cx := a.x + dx * center_t + normal.x * offset
	var cz := a.z + dz * center_t + normal.z * offset
	var hw := w * 0.5
	var hh := h * 0.5
	var p0 := Vector3(cx - tx * hw, y_center - hh, cz - tz * hw)
	var p1 := Vector3(cx - tx * hw, y_center + hh, cz - tz * hw)
	var p2 := Vector3(cx + tx * hw, y_center + hh, cz + tz * hw)
	var p3 := Vector3(cx + tx * hw, y_center - hh, cz + tz * hw)
	_quad(v, n, c, p0, p1, p2, p3, normal, col)


func _build_buildings(center_pos: Vector3) -> void:
	if _b_node != null:
		_b_node.queue_free()
		_b_node = null
	if _b_collider != null:
		_b_collider.queue_free()
		_b_collider = null
	_b_mesh_center = center_pos
	_b_built_count = 0
	_b_windows = 0
	_b_shapes = 0
	# One static body with one coarse box shape per nearby building (bus blocks on it).
	_b_collider = StaticBody3D.new()
	_b_collider.name = "BuildingColliders"
	_b_collider.collision_layer = 1
	_b_collider.collision_mask = 0
	add_child(_b_collider)
	var sv := PackedVector3Array()
	var sn := PackedVector3Array()
	var sc := PackedColorArray()
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	var oc := PackedColorArray()
	var up := Vector3.UP
	for f in _b_features:
		var t: Dictionary = f["t"] if f["t"] is Dictionary else {}
		var g: Array = f["g"]
		var cx: float = float(f["cx"])
		var cz: float = float(f["cz"])
		# Skip buildings that are fully outside the current radius.
		if float(f["maxx"]) < center_pos.x - BUILDING_RADIUS or float(f["minx"]) > center_pos.x + BUILDING_RADIUS:
			continue
		if float(f["maxz"]) < center_pos.z - BUILDING_RADIUS or float(f["minz"]) > center_pos.z + BUILDING_RADIUS:
			continue
		var pts: Array = []
		var i := 0
		while i + 1 < g.size():
			var p := Geo.geo_to_world(float(g[i]), float(g[i + 1]))
			i += 2
			pts.append(p)
		if pts.size() < 3:
			continue
		if pts[0].x == pts[pts.size() - 1].x and pts[0].z == pts[pts.size() - 1].z:
			pts.pop_back()
		var count := pts.size()
		if count < 3:
			continue
		var area2 := 0.0
		for k in count:
			var pa: Vector3 = pts[k]
			var pb: Vector3 = pts[(k + 1) % count]
			area2 += pa.x * pb.z - pb.x * pa.z
		var area := absf(area2) * 0.5
		if area < 9.0 or area > 60000.0:
			continue
		var ccw := area2 > 0.0
		var height := _building_height(t)
		var seed_text := "%d_%d_%d" % [int(cx * 2.0), int(cz * 2.0), count]
		var facade := _facade_color(t, seed_text)
		var explicit_facade := _tag_color(t.get("building:colour", t.get("colour", null)))
		if explicit_facade.a > 0.0:
			facade = explicit_facade
		var roof := _roof_color(t, seed_text)
		var explicit_roof := _tag_color(t.get("roof:colour", null))
		if explicit_roof.a > 0.0:
			roof = explicit_roof
		var dist := Vector2(cx - center_pos.x, cz - center_pos.z).length()
		if dist > BUILDING_RADIUS:
			continue
		var near := dist <= BUILDING_NEAR
		if dist <= COLLISION_RADIUS and _b_shapes < COLLISION_MAX:
			_b_shapes += 1
			_add_building_collider(pts, count, height)
		var bottom_col := Color(facade.r * 0.76, facade.g * 0.76, facade.b * 0.76)
		var top_col := Color(minf(1.0, facade.r * 1.04), minf(1.0, facade.g * 1.04), minf(1.0, facade.b * 1.04))
		var roof_col := Color(roof.r, roof.g, roof.b)
		# Door goes on the longest wall.
		var door_wall := -1
		var door_len := 0.0
		if near and height >= 2.8:
			for k in count:
				var wa: Vector3 = pts[k]
				var wb: Vector3 = pts[(k + 1) % count]
				var wl := Vector2(wb.x - wa.x, wb.z - wa.z).length()
				if wl > door_len:
					door_len = wl
					door_wall = k
		for k in count:
			var a: Vector3 = pts[k]
			var b: Vector3 = pts[(k + 1) % count]
			var dx := b.x - a.x
			var dz := b.z - a.z
			var wl := sqrt(dx * dx + dz * dz)
			if wl < 0.4:
				continue
			var nx := (dz / wl) if ccw else (-dz / wl)
			var nz := (-dx / wl) if ccw else (dx / wl)
			var normal := Vector3(nx, 0.0, nz)
			var a0 := Vector3(a.x, 0.0, a.z)
			var b0 := Vector3(b.x, 0.0, b.z)
			var a1 := Vector3(a.x, height, a.z)
			var b1 := Vector3(b.x, height, b.z)
			_quad(sv, sn, sc, a0, a1, b1, b0, normal, top_col)
			# Vertical gradient: a darker quad at the base for depth.
			var g0 := Vector3(a.x + nx * 0.03, 0.0, a.z + nz * 0.03)
			var h0 := Vector3(b.x + nx * 0.03, 0.0, b.z + nz * 0.03)
			var low := minf(1.1, height * 0.3)
			var g1 := Vector3(a.x + nx * 0.03, low, a.z + nz * 0.03)
			var h1 := Vector3(b.x + nx * 0.03, low, b.z + nz * 0.03)
			_quad(sv, sn, sc, g0, g1, h1, h0, normal, bottom_col)
			if not near:
				continue
			# Door.
			if k == door_wall and wl >= 2.3:
				var frame_col := Color(0.86, 0.84, 0.78)
				var door_col := Color(0.30, 0.19, 0.11)
				if _stable_hash(seed_text + "|d") % 3 == 0:
					door_col = Color(0.10, 0.34, 0.40)
				_opening(ov, on, oc, a, b, normal, 0.5, 1.12, 1.26, 2.24, 0.055, frame_col)
				_opening(ov, on, oc, a, b, normal, 0.5, 1.06, 1.06, 2.08, 0.085, door_col)
			# Windows (grid on each wall for the first floors near the ground).
			if wl >= 2.0 and height >= 2.9:
				var cols := clampi(int(round(wl / 2.9)), 1, 10)
				var frame_w := Color(0.88, 0.86, 0.80)
				for floor_i in 4:
					var sill := 1.25 + float(floor_i) * 3.1
					if sill + 1.3 > height - 0.15:
						break
					for col_i in cols:
						var ct := (float(col_i) + 0.5) / float(cols)
						if k == door_wall and absf(ct - 0.5) * wl < 0.95:
							continue
						var hsh := _stable_hash(seed_text + "|w%d_%d_%d" % [floor_i, col_i, k]) % 100
						var glass := Color(0.20, 0.28, 0.36)
						if hsh < 16:
							glass = Color(0.98, 0.86, 0.55)
						elif hsh < 40:
							glass = Color(0.26, 0.36, 0.44)
						_opening(ov, on, oc, a, b, normal, ct, sill + 0.65, 1.08, 1.40, 0.055, frame_w)
						_opening(ov, on, oc, a, b, normal, ct, sill + 0.65, 0.92, 1.24, 0.085, glass)
						_b_windows += 1
		# Roof cap.
		var poly := PackedVector2Array()
		for k in count:
			var p: Vector3 = pts[k]
			poly.append(Vector2(p.x, p.z))
		var idx := Geometry2D.triangulate_polygon(poly)
		if idx.size() >= 3:
			var t_i := 0
			while t_i + 2 < idx.size():
				var i0 := idx[t_i]
				var i1 := idx[t_i + 1]
				var i2 := idx[t_i + 2]
				t_i += 3
				if i0 < 0 or i1 < 0 or i2 < 0 or i0 >= count or i1 >= count or i2 >= count:
					continue
				var r0: Vector3 = pts[i0]
				var r1: Vector3 = pts[i1]
				var r2: Vector3 = pts[i2]
				sv.append(Vector3(r0.x, height, r0.z))
				sv.append(Vector3(r1.x, height, r1.z))
				sv.append(Vector3(r2.x, height, r2.z))
				for q in 3:
					sn.append(up)
					sc.append(roof_col)
		_b_built_count += 1
	_b_node = Node3D.new()
	_b_node.name = "Buildings"
	add_child(_b_node)
	_add_mesh(_b_node, "Walls", sv, sn, sc, _m_solid)
	_add_mesh(_b_node, "Openings", ov, on, oc, _m_open)


## Coarse oriented box around a footprint: tests each wall direction and keeps
## the smallest enclosing rectangle. Cheap: one BoxShape3D per building.
func _add_building_collider(pts: Array, count: int, height: float) -> void:
	if _b_collider == null:
		return
	var best_area := INF
	var best_ux := 1.0
	var best_uz := 0.0
	var best_cx := 0.0
	var best_cz := 0.0
	var best_w := 0.0
	var best_d := 0.0
	for k in count:
		var a: Vector3 = pts[k]
		var b: Vector3 = pts[(k + 1) % count]
		var ex := b.x - a.x
		var ez := b.z - a.z
		var el := sqrt(ex * ex + ez * ez)
		if el < 0.5:
			continue
		var ux := ex / el
		var uz := ez / el
		var vx := -uz
		var vz := ux
		var min_u := INF
		var max_u := -INF
		var min_v := INF
		var max_v := -INF
		for m in count:
			var p: Vector3 = pts[m]
			var rx := p.x - a.x
			var rz := p.z - a.z
			var pu := rx * ux + rz * uz
			var pv := rx * vx + rz * vz
			if pu < min_u:
				min_u = pu
			if pu > max_u:
				max_u = pu
			if pv < min_v:
				min_v = pv
			if pv > max_v:
				max_v = pv
		var area := (max_u - min_u) * (max_v - min_v)
		if area < best_area:
			best_area = area
			best_ux = ux
			best_uz = uz
			var cu := (min_u + max_u) * 0.5
			var cv := (min_v + max_v) * 0.5
			best_cx = a.x + ux * cu + vx * cv
			best_cz = a.z + uz * cu + vz * cv
			best_w = max_u - min_u
			best_d = max_v - min_v
	if best_area == INF:
		return
	var box_h := clampf(height, 2.6, COLLISION_MAX_HEIGHT)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(best_w + 0.12, box_h, best_d + 0.12)
	cs.shape = bs
	cs.position = Vector3(best_cx, box_h * 0.5, best_cz)
	cs.rotation.y = atan2(-best_uz, best_ux)
	_b_collider.add_child(cs)


func _add_mesh(parent: Node3D, mesh_name: String, v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, mat: Material) -> MeshInstance3D:
	if v.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = mesh_name
	mi.mesh = am
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi
