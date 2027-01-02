extends Node3D
const BASE_URL := "https://supansarker2007.github.io/BD-BUS/map-data/"
const CACHE_DIR := "user://map_cache"
const OFFLINE_DIR := "res://data/offline_map"
const SCENERY_RADIUS := 330.0
const LABEL_RADIUS := 140.0
const MAX_LABELS := 18
const MAX_TREES := 260
const TREE_COLLISION_RADIUS := 130.0
const TREE_COLLISION_MAX := 70
const REBUILD_MOVE := 105.0
const MAX_ACTIVE := 2
const SHOP_RADIUS := 95.0
const MAX_SHOPS := 8
const TREE_GREENS := [
	Color(0.20, 0.42, 0.18), Color(0.26, 0.48, 0.20), Color(0.16, 0.36, 0.16),
	Color(0.32, 0.50, 0.22), Color(0.22, 0.45, 0.24), Color(0.40, 0.50, 0.20),
	Color(0.30, 0.42, 0.17), Color(0.24, 0.40, 0.22),
]
const LAND_COLORS := {
	"water": Color(0.14, 0.40, 0.64),
	"forest": Color(0.16, 0.34, 0.17),
	"park": Color(0.29, 0.50, 0.24),
	"grass": Color(0.38, 0.55, 0.26),
	"farmland": Color(0.50, 0.58, 0.27),
	"orchard": Color(0.33, 0.47, 0.21),
	"wetland": Color(0.30, 0.42, 0.30),
	"sand": Color(0.76, 0.68, 0.48),
	"built": Color(0.48, 0.46, 0.42),
}
var _queue: Array = []
var _active := 0
var _tiles_loaded: Array = []
var road_index: RefCounted = null
var _scenery: Dictionary = {}
var _scenery_node: Node3D = null
var _poi_node: Node3D = null
var _scenery_center := Vector3(INF, 0.0, INF)
var _scenery_dirty := true
var _tree_collider: StaticBody3D = null
var _tree_shapes := 0
var _shops_built := 0
var _building := false
var _tree_col_pts: Array = []
var _night := 0.0
var _gfx_trees := 1
var _m_land: StandardMaterial3D
var _m_water: StandardMaterial3D
var _m_tree: StandardMaterial3D
var _m_marker: StandardMaterial3D
var _m_sign: StandardMaterial3D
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
	_m_sign = StandardMaterial3D.new()
	_m_sign.vertex_color_use_as_albedo = true
	_m_sign.roughness = 0.6
	_m_sign.metallic = 0.0
	_m_sign.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_sign.emission_enabled = true
	_m_sign.emission = Color(1.0, 0.90, 0.66)
	_m_sign.emission_energy_multiplier = 0.15
func set_gfx_preset(preset: int) -> void:
	var n: int = [0, 1, 2, 2][clampi(preset, 0, 3)]
	if n != _gfx_trees:
		_gfx_trees = n
		_scenery_dirty = true
func set_night(f: float) -> void:
	_night = clampf(f, 0.0, 1.0)
	if _m_sign != null:
		_m_sign.emission_energy_multiplier = lerpf(0.15, 1.8, _night)
	if _m_marker != null:
		_m_marker.emission_energy_multiplier = lerpf(0.5, 1.9, _night)
func on_tiles_changed(keys: Array) -> void:
	_tiles_loaded = keys.duplicate()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR + "/buildings"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR + "/landcover"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR + "/poi"))
	for wkey in WaterIndex.keys():
		if not _tiles_loaded.has(wkey):
			WaterIndex.remove_tile(str(wkey))
	for key in _scenery.keys():
		if not _tiles_loaded.has(key):
			_scenery.erase(key)
			_scenery_dirty = true
	for key in _tiles_loaded:
		if _scenery.has(key):
			continue
		var rec := {"got_land": false, "got_poi": false, "land": null, "poi": null}
		_scenery[key] = rec
		var idx: int = _scenery.size()
		_enqueue(BASE_URL + "landcover/" + key + ".json.gz", CACHE_DIR + "/landcover/" + key + ".json.gz", _on_land.bind(key, rec), OFFLINE_DIR + "/landcover/" + key + ".json.gz")
		_enqueue(BASE_URL + "poi/" + key + ".json.gz", CACHE_DIR + "/poi/" + key + ".json.gz", _on_poi.bind(key, rec), OFFLINE_DIR + "/poi/" + key + ".json.gz")
	_pump()
func _enqueue(url: String, cache_path: String, cb: Callable, bundled_path: String = "") -> void:
	_queue.append({"url": url, "cache": cache_path, "bundled": bundled_path, "cb": cb})
func _pump() -> void:
	while _active < MAX_ACTIVE and not _queue.is_empty():
		var item: Dictionary = _queue.pop_front()
		var text := ""
		if str(item.get("bundled", "")) != "" and FileAccess.file_exists(str(item["bundled"])):
			text = _gunzip(FileAccess.get_file_as_bytes(str(item["bundled"])))
		if text == "" and FileAccess.file_exists(item["cache"]):
			text = _gunzip(FileAccess.get_file_as_bytes(item["cache"]))
		if text != "":
			var cb: Callable = item["cb"]
			cb.call(text)
			continue
		_active += 1
		var req := HTTPRequest.new()
		req.timeout = 25.0
		req.use_threads = false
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
			_register_water(key, parsed)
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
func _register_water(key: String, land: Dictionary) -> void:
	var polys = land.get("p", [])
	if not (polys is Array):
		return
	var rings: Array = []
	for feature in polys:
		if not (feature is Dictionary):
			continue
		var tags = feature.get("t", {})
		if not (tags is Dictionary):
			continue
		var knd := _landcover_kind(tags)
		if knd != "water" and knd != "wetland":
			continue
		var g = feature.get("g", [])
		if not (g is Array) or g.size() < 8:
			continue
		var pts := PackedVector2Array()
		var i := 0
		while i + 1 < g.size():
			var p := Geo.geo_to_world(float(g[i]), float(g[i + 1]))
			i += 2
			if pts.size() > 0 and absf(p.x - pts[pts.size() - 1].x) < 0.01 and absf(p.z - pts[pts.size() - 1].y) < 0.01:
				continue
			pts.append(Vector2(p.x, p.z))
		if pts.size() >= 4 and pts[0].distance_to(pts[pts.size() - 1]) < 0.01:
			pts.remove_at(pts.size() - 1)
		if pts.size() >= 3:
			rings.append(pts)
	WaterIndex.set_tile(key, rings)
func _landcover_kind(tags: Dictionary) -> String:
	var natural := str(tags.get("natural", "")).strip_edges().to_lower()
	var landuse := str(tags.get("landuse", "")).strip_edges().to_lower()
	var leisure := str(tags.get("leisure", "")).strip_edges().to_lower()
	var water := str(tags.get("water", "")).strip_edges().to_lower()
	if natural == "water" or water != "" or landuse == "reservoir" or landuse == "basin":
		return "water"
	if natural == "wood" or natural == "scrub" or landuse == "forest":
		return "forest"
	if natural == "wetland" or landuse == "wetland" or landuse == "salt_pond":
		return "wetland"
	if natural == "sand" or natural == "beach" or natural == "mud":
		return "sand"
	if landuse in ["residential", "commercial", "retail", "industrial", "construction", "railway", "military"]:
		return "built"
	if leisure in ["park", "playground", "garden", "golf_course", "recreation_ground", "nature_reserve"]:
		return "park"
	if landuse in ["orchard", "vineyard", "allotments"]:
		return "orchard"
	if landuse in ["farmland", "farmyard", "meadow"]:
		return "farmland"
	if landuse in ["grass", "village_green", "recreation_ground", "cemetery", "greenfield"]:
		return "grass"
	if natural in ["grassland", "wood", "scrub"]:
		return "grass"
	return ""
func _land_color(kind: String, cx: float, cz: float) -> Color:
	var base: Color = LAND_COLORS.get(kind, Color(0.38, 0.55, 0.26))
	var h := _stable_hash("%d_%d|l" % [int(cx * 0.5), int(cz * 0.5)])
	var v := 0.93 + float(h % 16) * 0.009
	var warm := float((h / 17) % 11) * 0.004
	return Color(clampf(base.r * v + warm, 0.0, 1.0), clampf(base.g * v, 0.0, 1.0), clampf(base.b * v - warm * 0.6, 0.0, 1.0))
func _is_shop_poi(ptype: String, pname: String) -> bool:
	var t := (ptype + " " + pname).to_lower()
	if t.contains("shop") or t.contains("market") or t.contains("bazar") or t.contains("bazaar") or t.contains("store") or t.contains("grocery") or t.contains("supermarket") or t.contains("restaurant") or t.contains("cafe") or t.contains("fast_food") or t.contains("pharmacy") or t.contains("bakery") or t.contains("butcher") or t.contains("tea") or t.contains("tailor") or t.contains("salon") or t.contains("clothes") or t.contains("electronics"):
		return true
	return false
func _add_tree(tv: PackedVector3Array, tn: PackedVector3Array, tc: PackedColorArray, x: float, z: float) -> void:
	if road_index != null and not road_index.clear_of_roads(x, z, 1.8, 0.3):
		return
	var h := _stable_hash("%d_%d|t" % [int(x), int(z)])
	var height := 3.6 + float(h % 100) * 0.032
	var trunk_h := height * 0.42
	var crown_r := 1.0 + float((h / 7) % 60) * 0.009
	var crown_h := 1.0 + float((h / 13) % 34) * 0.012
	var green: Color = TREE_GREENS[(h / 3) % TREE_GREENS.size()]
	var gv := 0.90 + float((h / 11) % 22) * 0.009
	green = Color(clampf(green.r * gv, 0.0, 1.0), clampf(green.g * gv, 0.0, 1.0), clampf(green.b * gv, 0.0, 1.0))
	var trunk_col := Color(0.36, 0.27, 0.18)
	var base_y := 0.0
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
	var cy := trunk_h + crown_r * 0.85
	var top := Vector3(x, cy + crown_r * 1.25 * crown_h, z)
	var bot := Vector3(x, cy - crown_r * 0.75 * crown_h, z)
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
	if _tree_shapes < TREE_COLLISION_MAX:
		var cdx := x - _scenery_center.x
		var cdz := z - _scenery_center.z
		if cdx * cdx + cdz * cdz <= TREE_COLLISION_RADIUS * TREE_COLLISION_RADIUS:
			_tree_shapes += 1
			_tree_col_pts.append(Vector3(x, 0.0, z))
func _add_shop(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, sv: PackedVector3Array, sn: PackedVector3Array, sc: PackedColorArray, x: float, z: float, h: int, player_pos: Vector3) -> void:
	var yaw := atan2(player_pos.x - x, player_pos.z - z)
	var rot := Basis(Vector3.UP, yaw)
	var org := Vector3(x, 0.0, z)
	var wall_cols := [Color(0.92, 0.86, 0.70), Color(0.84, 0.66, 0.50), Color(0.56, 0.72, 0.74), Color(0.86, 0.76, 0.42), Color(0.66, 0.78, 0.60), Color(0.80, 0.56, 0.52)]
	var roof_cols := [Color(0.55, 0.56, 0.58), Color(0.62, 0.46, 0.36), Color(0.40, 0.50, 0.58), Color(0.50, 0.32, 0.28)]
	var awn_cols := [Color(0.80, 0.16, 0.14), Color(0.14, 0.42, 0.74), Color(0.14, 0.56, 0.30), Color(0.88, 0.66, 0.14)]
	var sign_cols := [Color(0.98, 0.86, 0.30), Color(0.96, 0.95, 0.90), Color(0.95, 0.50, 0.20), Color(0.60, 0.90, 0.80)]
	var wall: Color = wall_cols[h % wall_cols.size()]
	var roof: Color = roof_cols[(h / 5) % roof_cols.size()]
	var awn: Color = awn_cols[(h / 7) % awn_cols.size()]
	var sgn: Color = sign_cols[(h / 11) % sign_cols.size()]
	var hw := 1.7
	var hd := 1.3
	var wh := 2.5
	var wall_dark := Color(wall.r * 0.82, wall.g * 0.82, wall.b * 0.82)
	_shop_quad(v, n, c, rot, org, Vector3(-hw, 0.02, hd), Vector3(-hw, wh, hd), Vector3(hw, wh, hd), Vector3(hw, 0.02, hd), Vector3(0, 0, 1), wall)
	_shop_quad(v, n, c, rot, org, Vector3(hw, 0.02, -hd), Vector3(hw, wh, -hd), Vector3(-hw, wh, -hd), Vector3(-hw, 0.02, -hd), Vector3(0, 0, -1), wall)
	_shop_quad(v, n, c, rot, org, Vector3(-hw, 0.02, -hd), Vector3(-hw, wh, -hd), Vector3(-hw, wh, hd), Vector3(-hw, 0.02, hd), Vector3(-1, 0, 0), wall_dark)
	_shop_quad(v, n, c, rot, org, Vector3(hw, 0.02, hd), Vector3(hw, wh, hd), Vector3(hw, wh, -hd), Vector3(hw, 0.02, -hd), Vector3(1, 0, 0), wall_dark)
	_shop_quad(v, n, c, rot, org, Vector3(-hw - 0.2, wh, hd + 0.2), Vector3(-hw - 0.2, wh, -hd - 0.2), Vector3(hw + 0.2, wh, -hd - 0.2), Vector3(hw + 0.2, wh, hd + 0.2), Vector3(0, 1, 0), roof)
	_shop_quad(v, n, c, rot, org, Vector3(-hw - 0.05, wh - 0.02, hd), Vector3(-hw - 0.05, wh - 0.42, hd + 0.95), Vector3(hw + 0.05, wh - 0.42, hd + 0.95), Vector3(hw + 0.05, wh - 0.02, hd), Vector3(0, 0.6, 0.8), awn)
	_shop_quad(v, n, c, rot, org, Vector3(-0.48, 0.04, hd + 0.02), Vector3(-0.48, 1.95, hd + 0.02), Vector3(0.48, 1.95, hd + 0.02), Vector3(0.48, 0.04, hd + 0.02), Vector3(0, 0, 1), Color(0.10, 0.09, 0.08))
	_shop_quad(sv, sn, sc, rot, org, Vector3(-1.45, wh + 0.05, hd + 0.10), Vector3(-1.45, wh + 0.72, hd + 0.10), Vector3(1.45, wh + 0.72, hd + 0.10), Vector3(1.45, wh + 0.05, hd + 0.10), Vector3(0, 0, 1), sgn)
	_shop_quad(sv, sn, sc, rot, org, Vector3(-1.20, wh + 0.24, hd + 0.13), Vector3(-1.20, wh + 0.54, hd + 0.13), Vector3(1.20, wh + 0.54, hd + 0.13), Vector3(1.20, wh + 0.24, hd + 0.13), Vector3(0, 0, 1), Color(0.12, 0.10, 0.10))
func _shop_quad(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, rot: Basis, org: Vector3, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, normal: Vector3, col: Color) -> void:
	_quad(v, n, c, org + rot * p0, org + rot * p1, org + rot * p2, org + rot * p3, rot * normal, col)


func _box_faces(out: PackedVector3Array, cx: float, cy: float, cz: float, sx: float, sy: float, sz: float) -> void:
	var x0 := cx - sx * 0.5
	var x1 := cx + sx * 0.5
	var y0 := cy - sy * 0.5
	var y1 := cy + sy * 0.5
	var z0 := cz - sz * 0.5
	var z1 := cz + sz * 0.5
	for q in [
		[Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1)],
		[Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0)],
		[Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0)],
		[Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1)],
		[Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1)],
		[Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1)],
	]:
		out.append(q[0]); out.append(q[1]); out.append(q[2])
		out.append(q[0]); out.append(q[2]); out.append(q[3])
