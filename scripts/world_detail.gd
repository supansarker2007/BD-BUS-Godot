extends "res://scripts/world_detail_base.gd"
## Building builder: fetches the real OSM building parts and builds walls,
## glass, lit windows and colliders around the bus.

var _b_water_skips := 0


func update(_delta: float, player_pos: Vector3, tile_key: String) -> void:
	_pump()
	if tile_key != "" and tile_key != _b_tile:
		_start_buildings(tile_key, player_pos)
	if _b_node != null and _b_pending <= 0:
		var moved_b := _b_mesh_center.x == INF or Vector2(player_pos.x - _b_mesh_center.x, player_pos.z - _b_mesh_center.z).length() > BUILDING_REBUILD_MOVE
		if moved_b:
			_build_buildings(player_pos)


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
	_b_lit = 0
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
	var gv := PackedVector3Array()
	var gn := PackedVector3Array()
	var gc := PackedColorArray()
	var guv := PackedVector2Array()
	var lv := PackedVector3Array()
	var ln := PackedVector3Array()
	var lc := PackedColorArray()
	var luv := PackedVector2Array()
	var up := Vector3.UP
	_b_water_skips = 0
	for f in _b_features:
		var t: Dictionary = f["t"] if f["t"] is Dictionary else {}
		var g: Array = f["g"]
		var cx: float = float(f["cx"])
		var cz: float = float(f["cz"])
		# Never place a building on a river, pond or wetland.
		if WaterIndex.is_water(cx, cz):
			_b_water_skips += 1
			continue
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
						var hsh := _stable_hash(seed_text + "|w%d_%d_%d" % [floor_i, col_i, k])
						_opening(ov, on, oc, a, b, normal, ct, sill + 0.65, 1.08, 1.40, 0.055, frame_w)
						if hsh % 100 < 24:
							# Lit window: warm light, brighter at night.
							var warm := 0.90 + float((hsh / 11) % 12) * 0.01
							_opening_uv(lv, ln, lc, luv, a, b, normal, ct, sill + 0.65, 0.92, 1.24, 0.085, Color(1.0 * warm, 0.86 * warm, 0.58 * warm))
							_b_lit += 1
						else:
							_opening_uv(gv, gn, gc, guv, a, b, normal, ct, sill + 0.65, 0.92, 1.24, 0.085, _glass_color(hsh))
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
	_add_mesh_uv(_b_node, "Glass", gv, gn, gc, guv, _m_glass)
	_add_mesh_uv(_b_node, "LitWindows", lv, ln, lc, luv, _m_lit)
