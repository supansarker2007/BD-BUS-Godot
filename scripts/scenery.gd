extends Node3D
## Scenery around the player from the real BD-BUS OSM map data:
## - landcover polygons (water, parks, fields, bare ground ...) with full colour,
##   drawn on the ground around the player;
## - trees (single trees and tree rows) as low-poly 3D trees;
## - POI name boards from the real OSM POI data.
## Landcover and POI files are small and are fetched for every loaded tile
## and cached on the device; only features near the player are drawn.
## Trees near the player get a thin trunk collider; water and landcover have
## no collider (the bus can drive into water as water).

const BASE_URL := "https://supansarker2007.github.io/BD-BUS/map-data/"
const CACHE_DIR := "user://map_cache"
const SCENERY_RADIUS := 330.0
const LABEL_RADIUS := 140.0
const MAX_LABELS := 18
const MAX_TREES := 260
const TREE_COLLISION_RADIUS := 130.0
const TREE_COLLISION_MAX := 70
const REBUILD_MOVE := 105.0
const MAX_ACTIVE := 2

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

var _queue: Array = []
var _active := 0
var _tiles_loaded: Array = []
var _scenery: Dictionary = {}
var _scenery_node: Node3D = null
var _poi_node: Node3D = null
var _scenery_center := Vector3(INF, 0.0, INF)
var _scenery_dirty := true
var _tree_collider: StaticBody3D = null
var _tree_shapes := 0

var _m_land: StandardMaterial3D
var _m_water: StandardMaterial3D
var _m_tree: StandardMaterial3D
var _m_marker: StandardMaterial3D


func _ready() -> void:
	_m_land = StandardMaterial3D.new()
	_m_land.vertex_color_use_as_albedo = true
	_m_land.roughness = 1.0
	_m_land.metallic = 0.0
	_m_land.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_water = StandardMaterial3D.new()
	_m_water.vertex_color_use_as_albedo = true
	_m_water.roughness = 0.18
	_m_water.metallic = 0.15
	_m_water.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_tree = StandardMaterial3D.new()
	_m_tree.vertex_color_use_as_albedo = true
	_m_tree.roughness = 0.95
	_m_tree.metallic = 0.0
	_m_tree.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_marker = StandardMaterial3D.new()
	_m_marker.albedo_color = Color(1.0, 0.82, 0.25)
	_m_marker.roughness = 0.5
	_m_marker.emission_enabled = true
	_m_marker.emission = Color(0.9, 0.6, 0.15)
	_m_marker.emission_energy_multiplier = 0.5


func on_tiles_changed(keys: Array) -> void:
	_tiles_loaded = keys.duplicate()
	DirAccess.make_dir_recursive_absolute(CACHE_DIR + "/buildings")
	DirAccess.make_dir_recursive_absolute(CACHE_DIR + "/landcover")
	DirAccess.make_dir_recursive_absolute(CACHE_DIR + "/poi")
	# Drop scenery for tiles that are no longer loaded.
	for key in _scenery.keys():
		if not _tiles_loaded.has(key):
			_scenery.erase(key)
			_scenery_dirty = true
	# Request landcover + POI for new tiles.
	for key in _tiles_loaded:
		if _scenery.has(key):
			continue
		var rec := {"got_land": false, "got_poi": false, "land": null, "poi": null}
		_scenery[key] = rec
		var idx: int = _scenery.size()
		_enqueue(BASE_URL + "landcover/" + key + ".json.gz", CACHE_DIR + "/landcover/" + key + ".json.gz", _on_land.bind(key, rec))
		_enqueue(BASE_URL + "poi/" + key + ".json.gz", CACHE_DIR + "/poi/" + key + ".json.gz", _on_poi.bind(key, rec))


func update(player_pos: Vector3) -> void:
	_pump()
	var moved := _scenery_center.x == INF or Vector2(player_pos.x - _scenery_center.x, player_pos.z - _scenery_center.z).length() > REBUILD_MOVE
	if _scenery_dirty or moved:
		_build_scenery(player_pos)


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


func _stable_hash(text: String) -> int:
	return absi(hash(text))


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


func _on_land(text: String, key: String, rec: Dictionary) -> void:
	if not _scenery.has(key):
		return
	rec["got_land"] = true
	if text != "":
		var parsed = JSON.parse_string(text)
		if parsed is Dictionary:
			rec["land"] = parsed
			_scenery_dirty = true


func _on_poi(text: String, key: String, rec: Dictionary) -> void:
	if not _scenery.has(key):
		return
	rec["got_poi"] = true
	if text != "":
		var parsed = JSON.parse_string(text)
		if parsed is Array:
			rec["poi"] = parsed
			_scenery_dirty = true


func _landcover_kind(tags: Dictionary) -> String:
	var natural := str(tags.get("natural", "")).strip_edges().to_lower()
	var landuse := str(tags.get("landuse", "")).strip_edges().to_lower()
	var leisure := str(tags.get("leisure", "")).strip_edges().to_lower()
	var water := str(tags.get("water", "")).strip_edges().to_lower()
	if natural == "water" or water != "" or landuse == "reservoir" or landuse == "basin":
		return "water"
	if natural == "wood" or natural == "scrub" or landuse == "forest":
		return "forest"
	if natural == "sand" or natural == "beach" or natural == "mud":
		return "sand"
	if landuse in ["residential", "commercial", "retail", "industrial", "construction", "railway", "military"]:
		return "built"
	if leisure in ["park", "playground", "pitch", "garden", "golf_course", "recreation_ground", "nature_reserve"]:
		return "grass"
	if landuse in ["grass", "meadow", "farmland", "orchard", "village_green", "recreation_ground", "cemetery", "greenfield"]:
		return "grass"
	if natural in ["grassland", "wood", "scrub", "wetland"]:
		return "grass"
	return ""


func _build_scenery(player_pos: Vector3) -> void:
	if _scenery_node != null:
		_scenery_node.queue_free()
		_scenery_node = null
	if _poi_node != null:
		_poi_node.queue_free()
		_poi_node = null
	if _tree_collider != null:
		_tree_collider.queue_free()
		_tree_collider = null
	_tree_shapes = 0
	# Thin trunk colliders for nearby trees. Water and landcover stay walkable.
	_tree_collider = StaticBody3D.new()
	_tree_collider.name = "TreeColliders"
	_tree_collider.collision_layer = 1
	_tree_collider.collision_mask = 0
	add_child(_tree_collider)
	_scenery_center = player_pos
	_scenery_dirty = false
	var lv := PackedVector3Array()
	var ln := PackedVector3Array()
	var lc := PackedColorArray()
	var wv := PackedVector3Array()
	var wn := PackedVector3Array()
	var wc := PackedColorArray()
	var tv := PackedVector3Array()
	var tn := PackedVector3Array()
	var tc := PackedColorArray()
	var up := Vector3.UP
	var r2 := SCENERY_RADIUS * SCENERY_RADIUS
	var pois: Array = []
	var tree_count := 0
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
					var idx := Geometry2D.triangulate_polygon(pts)
					if idx.size() < 3:
						continue
					var col: Color = LAND_COLORS.get(kind, Color(0.36, 0.54, 0.27))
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
					if tree_count >= MAX_TREES:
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
			# Tree rows: place a tree every ~6 m along each row.
			var rows = land.get("tr", [])
			if rows is Array:
				for row in rows:
					if tree_count >= MAX_TREES:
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
									while placed < steps and tree_count < MAX_TREES:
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
	# Build scenery nodes.
	_scenery_node = Node3D.new()
	_scenery_node.name = "Scenery"
	add_child(_scenery_node)
	_add_mesh(_scenery_node, "Land", lv, ln, lc, _m_land)
	_add_mesh(_scenery_node, "Water", wv, wn, wc, _m_water)
	_add_mesh(_scenery_node, "Trees", tv, tn, tc, _m_tree)
	_poi_node = Node3D.new()
	_poi_node.name = "POI"
	add_child(_poi_node)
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


func _add_tree(tv: PackedVector3Array, tn: PackedVector3Array, tc: PackedColorArray, x: float, z: float) -> void:
	var h := _stable_hash("%d_%d|t" % [int(x), int(z)])
	var height := 3.6 + float(h % 100) * 0.032
	var trunk_h := height * 0.42
	var crown_r := 1.0 + float((h / 7) % 60) * 0.009
	var green: Color = TREE_GREENS[(h / 3) % TREE_GREENS.size()]
	var trunk_col := Color(0.36, 0.27, 0.18)
	var base_y := 0.0
	# Trunk: 4 side quads.
	var tw := 0.16 + crown_r * 0.06
	var corners := [Vector3(-tw, 0, -tw), Vector3(tw, 0, -tw), Vector3(tw, 0, tw), Vector3(-tw, 0, tw)]
	var normals := [Vector3(-0.7, 0, -0.7), Vector3(0.7, 0, -0.7), Vector3(0.7, 0, 0.7), Vector3(-0.7, 0, 0.7)]
	for i in 4:
		var c0: Vector3 = corners[i]
		var c1: Vector3 = corners[(i + 1) % 4]
		var nrm: Vector3 = normals[i]
		var p0 := Vector3(x + c0.x, base_y, z + c0.z)
		var p1 := Vector3(x + c0.x, base_y + trunk_h + 0.4, z + c0.z)
		var p2 := Vector3(x + c1.x, base_y + trunk_h + 0.4, z + c1.z)
		var p3 := Vector3(x + c1.x, base_y, z + c1.z)
		_quad(tv, tn, tc, p0, p1, p2, p3, nrm, trunk_col)
	# Crown: two 4-sided pyramids (octahedron-like).
	var cy := trunk_h + crown_r * 0.85
	var top := Vector3(x, cy + crown_r * 1.25, z)
	var bot := Vector3(x, cy - crown_r * 0.75, z)
	var dark := Color(green.r * 0.82, green.g * 0.82, green.b * 0.82)
	var ring: Array = []
	var rn: Array = []
	for i in 4:
		var ang := float(i) * PI * 0.5 + 0.6
		ring.append(Vector3(x + cos(ang) * crown_r, cy, z + sin(ang) * crown_r))
		rn.append(Vector3(cos(ang) * 0.7, 0.35, sin(ang) * 0.7).normalized())
	for i in 4:
		var r0: Vector3 = ring[i]
		var r1: Vector3 = ring[(i + 1) % 4]
		var n0: Vector3 = rn[i]
		var n1: Vector3 = rn[(i + 1) % 4]
		var nm := (n0 + n1 + Vector3.UP * 0.6).normalized()
		tv.append(r0)
		tv.append(top)
		tv.append(r1)
		tv.append(r0)
		tv.append(r1)
		tv.append(bot)
		for k in 6:
			tn.append(nm)
			tc.append(green if k < 3 else dark)
	# Thin trunk collider for trees near the player (layer 1: blocks the bus).
	if _tree_collider != null and _tree_shapes < TREE_COLLISION_MAX:
		var cdx := x - _scenery_center.x
		var cdz := z - _scenery_center.z
		if cdx * cdx + cdz * cdz <= TREE_COLLISION_RADIUS * TREE_COLLISION_RADIUS:
			_tree_shapes += 1
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.24
			cyl.height = 2.4
			cs.shape = cyl
			cs.position = Vector3(x, 1.25, z)
			_tree_collider.add_child(cs)
