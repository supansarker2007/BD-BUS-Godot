extends Node3D
## Buildings around the player from the real BD-BUS OSM map data:
## footprints extruded to their real height, with full-colour facades and
## roofs, doors and windows on the walls of buildings near the player.
## Windows use a small generated pane texture, with cool colour variation and
## warm lit windows that glow at night. Buildings within 170 m also get one
## coarse box collision shape so the bus cannot drive through them. Building
## parts are only fetched for the tile the player is in, filtered by a radius
## around the player, and cached on the device.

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
var _b_lit := 0
var _b_collider: StaticBody3D = null
var _b_shapes := 0

var _m_solid: StandardMaterial3D
var _m_open: StandardMaterial3D
var _m_glass: StandardMaterial3D
var _m_lit: StandardMaterial3D
var _glass_tex: ImageTexture
var _night := 0.0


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
	# Window glass with a small generated pane texture; lit windows glow at night.
	_glass_tex = _make_glass_texture()
	_m_glass = StandardMaterial3D.new()
	_m_glass.vertex_color_use_as_albedo = true
	_m_glass.albedo_texture = _glass_tex
	_m_glass.roughness = 0.22
	_m_glass.metallic = 0.30
	_m_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_lit = StandardMaterial3D.new()
	_m_lit.vertex_color_use_as_albedo = true
	_m_lit.albedo_texture = _glass_tex
	_m_lit.roughness = 0.30
	_m_lit.metallic = 0.05
	_m_lit.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_lit.emission_enabled = true
	_m_lit.emission = Color(1.0, 0.80, 0.42)
	_m_lit.emission_energy_multiplier = 0.2


## 0 = day, 1 = full night: lit windows glow brighter after dark.
func set_night(f: float) -> void:
	_night = clampf(f, 0.0, 1.0)
	if _m_lit != null:
		_m_lit.emission_energy_multiplier = lerpf(0.20, 2.4, _night)


func _make_glass_texture() -> ImageTexture:
	# 32x32 pane texture: four panes with small brightness changes, a thin
	# cross mullion, a dark frame edge and a light diagonal reflection streak.
	var s := 32
	var img := Image.create(s, s, false, Image.FORMAT_RGB8)
	var pane_gain := [0.95, 1.05, 0.88, 1.00]
	for y in s:
		for x in s:
			var pane := (x / 16) + 2 * (y / 16)
			var v := (0.90 + float(15 - y) * 0.011) * float(pane_gain[pane])
			if x <= 0 or x >= s - 1 or y <= 0 or y >= s - 1:
				v = 0.14
			elif x == 16 or y == 16:
				v = 0.20
			var streak := (x + y) % 40
			if streak >= 30 and streak <= 33 and x > 2 and x < 29 and y > 2 and y < 29:
				v = minf(1.0, v * 1.16)
			img.set_pixel(x, y, Color(v, v, minf(1.0, v * 1.04)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Cool glass colour with slight variation (bluish, teal or grey).
func _glass_color(h: int) -> Color:
	var v := 0.86 + float((h / 7) % 26) * 0.010
	var t := (h / 5) % 3
	if t == 0:
		return Color(0.17 * v, 0.25 * v, 0.36 * v)
	elif t == 1:
		return Color(0.16 * v, 0.30 * v, 0.31 * v)
	return Color(0.24 * v, 0.27 * v, 0.32 * v)


func on_manifest(manifest: Dictionary) -> void:
	_manifest_seen = true
	var parts = manifest.get("buildingParts", {})
	if parts is Dictionary:
		_parts_by_tile = parts


func on_tiles_changed(keys: Array) -> void:
	_tiles_loaded = keys.duplicate()


func _enqueue(url: String, cache_path: String, cb: Callable) -> void:
	_queue.append({"url": url, "cache": cache_path, "cb": cb})


func _pump() -> void:
	# Offline building parts are read straight from the bundled map, so cap the
	# work per frame: a tile has up to 27 parts and must not stall the frame.
	var budget := 2
	while _active < MAX_ACTIVE and not _queue.is_empty():
		var item: Dictionary = _queue.pop_front()
		var text := ""
		if FileAccess.file_exists(item["cache"]):
			text = _gunzip(FileAccess.get_file_as_bytes(item["cache"]))
		if text != "":
			var cb: Callable = item["cb"]
			cb.call(text)
			budget -= 1
			if budget <= 0:
				return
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


func _opening_uv(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, a: Vector3, b: Vector3, normal: Vector3, center_t: float, y_center: float, w: float, h: float, offset: float, col: Color) -> void:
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
	uv.append(Vector2(0, 1))
	uv.append(Vector2(0, 0))
	uv.append(Vector2(1, 0))
	uv.append(Vector2(0, 1))
	uv.append(Vector2(1, 0))
	uv.append(Vector2(1, 1))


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


func _add_mesh_uv(parent: Node3D, mesh_name: String, v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, mat: Material) -> MeshInstance3D:
	if v.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = mesh_name
	mi.mesh = am
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
