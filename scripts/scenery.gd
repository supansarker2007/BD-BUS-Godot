extends "res://scripts/scenery_base.gd"
## Scenery builder: draws landcover, trees and small shops near the bus.


func update(player_pos: Vector3, night: float = 0.0) -> void:
	_pump()
	if _building:
		return
	if absf(night - _night) > 0.001:
		set_night(night)
	var moved := _scenery_center.x == INF or Vector2(player_pos.x - _scenery_center.x, player_pos.z - _scenery_center.z).length() > REBUILD_MOVE
	if _scenery_dirty or moved:
		_build_scenery(player_pos)


func _build_scenery(player_pos: Vector3) -> void:
	_building = true
	_scenery_center = player_pos
	_scenery_dirty = false
	_tree_shapes = 0
	_tree_col_pts = []
	var slice_start := Time.get_ticks_usec()
	var lv := PackedVector3Array()
	var ln := PackedVector3Array()
	var lc := PackedColorArray()
	var wv := PackedVector3Array()
	var wn := PackedVector3Array()
	var wc := PackedColorArray()
	var tv := PackedVector3Array()
	var tn := PackedVector3Array()
	var tc := PackedColorArray()
	var shv := PackedVector3Array()
	var shn := PackedVector3Array()
	var shc := PackedColorArray()
	var ssv := PackedVector3Array()
	var ssn := PackedVector3Array()
	var ssc := PackedColorArray()
	var up := Vector3.UP
	var r2 := SCENERY_RADIUS * SCENERY_RADIUS
	var pois: Array = []
	var shops: Array = []
	var tree_count := 0
	var max_trees := 0 if _gfx_trees <= 0 else (int(MAX_TREES * 0.45) if _gfx_trees == 1 else MAX_TREES)
	for key in _tiles_loaded:
		if not _scenery.has(key):
			continue
		var rec: Dictionary = _scenery[key]
		var land = rec.get("land", null)
		if land is Dictionary:
			var polys = land.get("p", [])
			if polys is Array:
				for feature in polys:
					if not (feature is Dictionary):
						continue
					var tags = feature.get("t", {})
					if not (tags is Dictionary):
						continue
					var kind := _landcover_kind(tags)
					if kind == "":
						continue
					var g = feature.get("g", [])
					if not (g is Array) or g.size() < 8:
						continue
					var pts := PackedVector2Array()
					var bx := 0.0
					var bz := 0.0
					var n := 0
					var minx := INF
					var maxx := -INF
					var minz := INF
					var maxz := -INF
					var i := 0
					while i + 1 < g.size():
						var p := Geo.geo_to_world(float(g[i]), float(g[i + 1]))
						i += 2
						if n > 0 and absf(p.x - pts[n - 1].x) < 0.01 and absf(p.z - pts[n - 1].y) < 0.01:
							continue
						pts.append(Vector2(p.x, p.z))
						bx += p.x
						bz += p.z
						n += 1
						minx = minf(minx, p.x)
						maxx = maxf(maxx, p.x)
						minz = minf(minz, p.z)
						maxz = maxf(maxz, p.z)
					if n < 3:
						continue
					if pts[0].distance_to(pts[n - 1]) < 0.01:
						pts.remove_at(n - 1)
						n -= 1
					if n < 3:
						continue
					var cx := bx / float(n)
					var cz := bz / float(n)
					# Rough distance check: nearest point of the bbox.
					var qx := clampf(player_pos.x, minx, maxx) - player_pos.x
					var qz := clampf(player_pos.z, minz, maxz) - player_pos.z
					if qx * qx + qz * qz > r2:
						continue
					if Vector2(cx - player_pos.x, cz - player_pos.z).length() > SCENERY_RADIUS + 200.0:
						# Very large polygons (whole neighbourhoods) still count if their box is near.
						if (maxx - minx) < 250.0 and (maxz - minz) < 250.0:
							continue
					if Time.get_ticks_usec() - slice_start > 5000:
						await get_tree().process_frame
						slice_start = Time.get_ticks_usec()
					var idx := Geometry2D.triangulate_polygon(pts)
					if idx.size() < 3:
						continue
					var col: Color = _land_color(kind, cx, cz)
					var y := 0.020 if kind != "built" else 0.008
					var is_water := kind == "water"
					var ti := 0
					while ti + 2 < idx.size():
						var i0 := idx[ti]
						var i1 := idx[ti + 1]
						var i2 := idx[ti + 2]
						ti += 3
						if i0 < 0 or i1 < 0 or i2 < 0 or i0 >= n or i1 >= n or i2 >= n:
							continue
						var p0 := Vector3(pts[i0].x, y, pts[i0].y)
						var p1 := Vector3(pts[i1].x, y, pts[i1].y)
						var p2 := Vector3(pts[i2].x, y, pts[i2].y)
						if is_water:
							wv.append(p0)
							wv.append(p1)
							wv.append(p2)
							for q in 3:
								wn.append(up)
								wc.append(col)
						else:
							lv.append(p0)
							lv.append(p1)
							lv.append(p2)
							for q in 3:
								ln.append(up)
								lc.append(col)
			# Single trees.
			var trees = land.get("t", [])
			if trees is Array:
				for tree in trees:
					if tree_count >= max_trees:
						break
					if not (tree is Dictionary):
						continue
					var tp := Geo.geo_to_world(float(tree.get("lat", 0.0)), float(tree.get("lon", 0.0)))
					var tx := tp.x - player_pos.x
					var tz := tp.z - player_pos.z
					if tx * tx + tz * tz > r2:
						continue
					_add_tree(tv, tn, tc, tp.x, tp.z)
					tree_count += 1
					if Time.get_ticks_usec() - slice_start > 5000:
						await get_tree().process_frame
						slice_start = Time.get_ticks_usec()
			# Tree rows: place a tree every ~6 m along each row.
			var rows = land.get("tr", [])
			if rows is Array:
				for row in rows:
					if tree_count >= max_trees:
						break
					if not (row is Array) or row.size() < 4:
						continue
					var prev := Vector3.INF
					var acc := 0.0
					var ri := 0
					while ri + 1 < row.size():
						var rp := Geo.geo_to_world(float(row[ri]), float(row[ri + 1]))
						ri += 2
						if prev != Vector3.INF:
							var seg_len := Vector2(rp.x - prev.x, rp.z - prev.z).length()
							if seg_len > 0.1:
								var travelled := 6.0 - acc
								if travelled > seg_len:
									acc += seg_len
								else:
									var steps := int(floor((seg_len - travelled) / 6.0)) + 1
									var placed := 0
									while placed < steps and tree_count < max_trees:
										var tpos := travelled + float(placed) * 6.0
										var fx := prev.x + (rp.x - prev.x) * (tpos / seg_len)
										var fz := prev.z + (rp.z - prev.z) * (tpos / seg_len)
										var ddx := fx - player_pos.x
										var ddz := fz - player_pos.z
										if ddx * ddx + ddz * ddz <= r2:
											_add_tree(tv, tn, tc, fx, fz)
											tree_count += 1
										placed += 1
									acc = seg_len - (travelled + float(steps - 1) * 6.0)
						prev = rp
						if Time.get_ticks_usec() - slice_start > 5000:
							await get_tree().process_frame
							slice_start = Time.get_ticks_usec()
		# POIs.
		var plist = rec.get("poi", null)
		if plist is Array:
			var lr2 := LABEL_RADIUS * LABEL_RADIUS
			for p in plist:
				if not (p is Dictionary):
					continue
				var pp := Geo.geo_to_world(float(p.get("lat", 0.0)), float(p.get("lon", 0.0)))
				var px := pp.x - player_pos.x
				var pz := pp.z - player_pos.z
				var d2 := px * px + pz * pz
				if d2 > lr2:
					continue
				var pt = p.get("t", {})
				if not (pt is Dictionary):
					continue
				var pname := str(pt.get("name", "")).strip_edges()
				var ptype := str(pt.get("type", "")).strip_edges()
				if pname == "" and ptype == "":
					continue
				pois.append({"x": pp.x, "z": pp.z, "d": d2, "name": pname, "type": ptype})
				if Time.get_ticks_usec() - slice_start > 5000:
					await get_tree().process_frame
					slice_start = Time.get_ticks_usec()
				if d2 <= SHOP_RADIUS * SHOP_RADIUS and _is_shop_poi(ptype, pname):
					shops.append({"x": pp.x, "z": pp.z, "d": d2, "h": absi(hash("%d_%d|sh" % [int(pp.x), int(pp.z)]))})
	# Small shops at shop POIs near the bus (nearest first, capped).
	shops.sort_custom(func(a, b): return int(a["d"]) < int(b["d"]))
	var shop_n := mini(shops.size(), MAX_SHOPS)
	for si in shop_n:
		var sh: Dictionary = shops[si]
		_add_shop(shv, shn, shc, ssv, ssn, ssc, float(sh["x"]), float(sh["z"]), int(sh["h"]), player_pos)
	_shops_built = shop_n
	# Build scenery nodes and swap them in when finished.
	var old_scenery := _scenery_node
	var old_poi := _poi_node
	var old_collider := _tree_collider
	_scenery_node = Node3D.new()
	_scenery_node.name = "Scenery"
	add_child(_scenery_node)
	if old_scenery != null:
		old_scenery.queue_free()
	if old_collider != null:
		old_collider.queue_free()
	_add_mesh(_scenery_node, "Land", lv, ln, lc, _m_land)
	_add_mesh(_scenery_node, "Water", wv, wn, wc, _m_water)
	_add_mesh(_scenery_node, "Trees", tv, tn, tc, _m_tree)
	_add_mesh(_scenery_node, "Shops", shv, shn, shc, _m_tree)
	var sign_mi := _add_mesh(_scenery_node, "ShopSigns", ssv, ssn, ssc, _m_sign)
	if sign_mi != null:
		sign_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_poi_node = Node3D.new()
	_poi_node.name = "POI"
	add_child(_poi_node)
	if old_poi != null:
		old_poi.queue_free()
	# Thin trunk colliders for nearby trees: one body and one shape for all trees.
	if not _tree_col_pts.is_empty():
		_tree_collider = StaticBody3D.new()
		_tree_collider.name = "TreeColliders"
		_tree_collider.collision_layer = 1
		_tree_collider.collision_mask = 0
		var tcs := CollisionShape3D.new()
		var tshape := ConcavePolygonShape3D.new()
		var faces := PackedVector3Array()
		for tp2 in _tree_col_pts:
			_box_faces(faces, float(tp2.x), 1.25, float(tp2.z), 0.48, 2.4, 0.48)
		tshape.set_faces(faces)
		tcs.shape = tshape
		_tree_collider.add_child(tcs)
		add_child(_tree_collider)
	else:
		_tree_collider = null
	_tree_col_pts = []
	_building = false
	pois.sort_custom(func(a, b): return int(a["d"]) < int(b["d"]))
	var shown := mini(pois.size(), MAX_LABELS)
	for i in shown:
		var p: Dictionary = pois[i]
		var label := Label3D.new()
		var text: String = str(p["name"])
		if text == "":
			text = str(p["type"]).replace("=", " ").replace("_", " ").capitalize()
		if text.length() > 26:
			text = text.substr(0, 25) + "…"
		label.text = text
		label.font_size = 48
		label.pixel_size = 0.028
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = Color(1.0, 0.96, 0.80)
		label.outline_size = 12
		label.outline_modulate = Color(0.05, 0.04, 0.03, 0.85)
		label.no_depth_test = false
		label.position = Vector3(float(p["x"]), 8.4, float(p["z"]))
		_poi_node.add_child(label)
		var marker := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.45, 0.45, 0.45)
		marker.mesh = bm
		marker.material_override = _m_marker
		marker.position = Vector3(float(p["x"]), 7.8, float(p["z"]))
		_poi_node.add_child(marker)
