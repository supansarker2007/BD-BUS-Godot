extends RefCounted
## v0.14.0 graphics kit: 24 real Bangladeshi building model types built in code
## (no asset files), each with a detailed mesh (LOD 0) and a simple far mesh
## (LOD 1). Also holds the shared building materials and the per-preset
## effect levels used by the graphics pass.
## Every model type is one MultiMesh per tile, so 24 model types never become
## 24 draw calls per building.

const LOD0 := 0
const LOD1 := 1

## 24 model types: 8 concrete residential (4-8 storey, balconies),
## 4 shop rows (shutters + signboards), 4 tin-roof shanty clusters,
## 4 glass office towers, 4 mosques (dome + minaret).
const MODELS := [
	{"id": "res_4a", "kind": "residential", "floors": 4, "w": 10.0, "d": 8.0, "balcony": 1, "variant": 0},
	{"id": "res_4b", "kind": "residential", "floors": 4, "w": 12.0, "d": 8.5, "balcony": 0, "variant": 1},
	{"id": "res_5a", "kind": "residential", "floors": 5, "w": 10.0, "d": 8.0, "balcony": 1, "variant": 2},
	{"id": "res_5b", "kind": "residential", "floors": 5, "w": 13.0, "d": 9.0, "balcony": 1, "variant": 3},
	{"id": "res_6a", "kind": "residential", "floors": 6, "w": 11.0, "d": 9.0, "balcony": 1, "variant": 4},
	{"id": "res_6b", "kind": "residential", "floors": 6, "w": 12.0, "d": 8.0, "balcony": 0, "variant": 5},
	{"id": "res_7a", "kind": "residential", "floors": 7, "w": 11.0, "d": 9.5, "balcony": 1, "variant": 6},
	{"id": "res_8a", "kind": "residential", "floors": 8, "w": 12.0, "d": 9.5, "balcony": 1, "variant": 7},
	{"id": "shop_2a", "kind": "shop_row", "floors": 2, "w": 14.0, "d": 9.0, "shops": 3, "variant": 0},
	{"id": "shop_2b", "kind": "shop_row", "floors": 2, "w": 16.0, "d": 9.0, "shops": 4, "variant": 1},
	{"id": "shop_3a", "kind": "shop_row", "floors": 3, "w": 14.0, "d": 9.5, "shops": 3, "variant": 2},
	{"id": "shop_3b", "kind": "shop_row", "floors": 3, "w": 18.0, "d": 10.0, "shops": 4, "variant": 3},
	{"id": "shack_a", "kind": "shanty", "floors": 1, "w": 10.0, "d": 8.0, "variant": 0},
	{"id": "shack_b", "kind": "shanty", "floors": 1, "w": 11.0, "d": 8.0, "variant": 1},
	{"id": "shack_c", "kind": "shanty", "floors": 1, "w": 9.0, "d": 7.5, "variant": 2},
	{"id": "shack_d", "kind": "shanty", "floors": 1, "w": 12.0, "d": 9.0, "variant": 3},
	{"id": "tower_8", "kind": "tower", "floors": 8, "w": 15.0, "d": 15.0, "variant": 0},
	{"id": "tower_10", "kind": "tower", "floors": 10, "w": 16.0, "d": 16.0, "variant": 1},
	{"id": "tower_12", "kind": "tower", "floors": 12, "w": 17.0, "d": 17.0, "variant": 2},
	{"id": "tower_15", "kind": "tower", "floors": 15, "w": 18.0, "d": 18.0, "variant": 3},
	{"id": "mosque_a", "kind": "mosque", "floors": 2, "w": 14.0, "d": 14.0, "variant": 0},
	{"id": "mosque_b", "kind": "mosque", "floors": 2, "w": 12.0, "d": 12.0, "variant": 1},
	{"id": "mosque_c", "kind": "mosque", "floors": 2, "w": 16.0, "d": 14.0, "variant": 2},
	{"id": "mosque_d", "kind": "mosque", "floors": 2, "w": 13.0, "d": 13.0, "variant": 3},
]

## Dhaka colours: warm concrete, ochre, pink, pale green, cream, grey.
const RES_WALLS := [
	Color(0.86, 0.82, 0.70), Color(0.88, 0.74, 0.52), Color(0.80, 0.62, 0.56),
	Color(0.68, 0.76, 0.68), Color(0.90, 0.88, 0.82), Color(0.72, 0.72, 0.70),
	Color(0.82, 0.70, 0.60), Color(0.76, 0.68, 0.78),
]
const TRIM := [Color(0.62, 0.60, 0.56), Color(0.55, 0.42, 0.34), Color(0.70, 0.68, 0.64)]
const TIN_COLS := [Color(0.56, 0.58, 0.60), Color(0.62, 0.44, 0.32), Color(0.40, 0.48, 0.56), Color(0.70, 0.62, 0.48)]
const SIGN_COLS := [Color(0.92, 0.20, 0.16), Color(0.10, 0.42, 0.72), Color(0.12, 0.56, 0.30), Color(0.94, 0.72, 0.14), Color(0.90, 0.90, 0.86)]
const MOSQUE_COLS := [Color(0.92, 0.92, 0.88), Color(0.86, 0.90, 0.86), Color(0.94, 0.88, 0.76), Color(0.82, 0.88, 0.86)]
const DOME_COLS := [Color(0.14, 0.52, 0.34), Color(0.88, 0.88, 0.84), Color(0.16, 0.44, 0.62), Color(0.90, 0.86, 0.70)]
const GLASS_COLS := [Color(0.12, 0.22, 0.34), Color(0.10, 0.28, 0.32), Color(0.18, 0.26, 0.34), Color(0.14, 0.20, 0.28)]
const SHUTTER_COLS := [Color(0.34, 0.38, 0.42), Color(0.42, 0.30, 0.22), Color(0.22, 0.46, 0.36), Color(0.52, 0.50, 0.44)]
const FLOOR_H := 3.1

const MB := preload("res://scripts/city_kit_models.gd")

static var _mesh_cache: Dictionary = {}
static var _tri_cache: Dictionary = {}
static var _m_wall: StandardMaterial3D = null
static var _m_open: ShaderMaterial = null
static var _m_lit: ShaderMaterial = null


# ------------------------------------------------------------ preset levels
## Effect level per quality preset (0 Low, 1 Medium, 2 High, 3 Ultra).
## Low / Medium are for 6 Gen 3 phones (Medium is the default: 45 fps target).
const FX_PRESETS := [
	{"building_lod": 1, "building_dist": 150.0, "trees": 0, "ground_detail": 0, "reflections": 0, "glow": 0, "light_shafts": 0, "vignette": 0, "lamp_glow": 0},
	{"building_lod": 2, "building_dist": 150.0, "trees": 1, "ground_detail": 1, "reflections": 1, "glow": 1, "light_shafts": 0, "vignette": 1, "lamp_glow": 1},
	{"building_lod": 2, "building_dist": 260.0, "trees": 2, "ground_detail": 1, "reflections": 1, "glow": 1, "light_shafts": 1, "vignette": 1, "lamp_glow": 1},
	{"building_lod": 2, "building_dist": 320.0, "trees": 2, "ground_detail": 1, "reflections": 1, "glow": 1, "light_shafts": 1, "vignette": 1, "lamp_glow": 1},
]


# ------------------------------------------------------------ materials
static func wall_material() -> StandardMaterial3D:
	if _m_wall == null:
		_m_wall = StandardMaterial3D.new()
		_m_wall.vertex_color_use_as_albedo = true
		_m_wall.roughness = 0.86
		_m_wall.metallic = 0.0
		_m_wall.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _m_wall


## Openings surface: COLOR.rgb = pane colour, COLOR.a = lit window (1 = lit).
## One shader handles dark glass, lit windows and shutters; `night` drives glow.
static func opening_material(night: float = 0.0) -> ShaderMaterial:
	if _m_open == null:
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nuniform float night = 0.0;\nuniform float glow = 1.0;\nvoid fragment() {\n\tfloat lit = COLOR.a;\n\tALBEDO = mix(COLOR.rgb, vec3(1.0, 0.86, 0.58), lit * 0.30);\n\tROUGHNESS = mix(0.14, 0.50, lit);\n\tMETALLIC = mix(0.35, 0.0, lit);\n\tEMISSION = vec3(1.0, 0.80, 0.46) * lit * (0.10 + night * 2.8) * glow;\n}\n"
		_m_open = ShaderMaterial.new()
		_m_open.shader = sh
		_m_open.set_shader_parameter("night", 0.0)
		_m_open.set_shader_parameter("glow", 1.0)
	_m_open.set_shader_parameter("night", clampf(night, 0.0, 1.0))
	return _m_open


static func set_night(night: float) -> void:
	opening_material(night)


static func set_glow(glow: float) -> void:
	opening_material(0.0)
	if _m_open != null:
		_m_open.set_shader_parameter("glow", clampf(glow, 0.0, 1.5))


# ------------------------------------------------------------ model builders
## Returns {walls: [v,n,c], open: [v,n,c]} arrays of one model.
static func _hash(text: String) -> int:
	return absi(hash(text))


static func _quad(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, nrm: Vector3, col: Color) -> void:
	MB._quad(v, n, c, p0, p1, p2, p3, nrm, col)


static func _box(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, cx: float, cy: float, cz: float, sx: float, sy: float, sz: float, col: Color) -> void:
	MB._box(v, n, c, cx, cy, cz, sx, sy, sz, col)


static func _build_arrays(index: int) -> Dictionary:
	var spec: Dictionary = MODELS[index]
	var wv := PackedVector3Array()
	var wn := PackedVector3Array()
	var wc := PackedColorArray()
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	var oc := PackedColorArray()
	MB.build_arrays(spec, wv, wn, wc, ov, on, oc)
	return {"wv": wv, "wn": wn, "wc": wc, "ov": ov, "on": on, "oc": oc, "h": float(spec["floors"]) * FLOOR_H}


## Detailed mesh (LOD 0): 2 surfaces (walls/roofs + openings) = 2 draw calls.
## Far mesh (LOD 1): 1 surface (walls + painted window bands) = 1 draw call.
static func mesh_for(index: int, lod: int = 0) -> ArrayMesh:
	var key := "%d_%d" % [index, lod]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var b := _build_arrays(index)
	var h: float = float(b["h"])
	var w: float = float(MODELS[index]["w"])
	var d: float = float(MODELS[index]["d"])
	var am := ArrayMesh.new()
	if lod == LOD0:
		var wall := _surface(b["wv"], b["wn"], b["wc"], false)
		if not (b["wv"] as PackedVector3Array).is_empty():
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, wall)
		if not (b["ov"] as PackedVector3Array).is_empty():
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _surface(b["ov"], b["on"], b["oc"], true))
			am.surface_set_material(am.get_surface_count() - 1, opening_material())
		am.surface_set_material(0, wall_material())
	else:
		var spec: Dictionary = MODELS[index]
		var kind := str(spec["kind"])
		var base: Color = RES_WALLS[int(spec.get("variant", 0)) % RES_WALLS.size()]
		if kind == "shanty":
			base = TIN_COLS[int(spec.get("variant", 0)) % TIN_COLS.size()]
		elif kind == "tower":
			base = GLASS_COLS[int(spec.get("variant", 0)) % GLASS_COLS.size()]
		elif kind == "mosque":
			base = MOSQUE_COLS[int(spec.get("variant", 0)) % MOSQUE_COLS.size()]
		elif kind == "shop_row":
			base = RES_WALLS[(int(spec.get("variant", 0)) + 3) % RES_WALLS.size()]
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var c := PackedColorArray()
		_box(v, n, c, 0.0, h * 0.5, 0.0, w, h, d, base)
		# Painted window bands on the four faces (cheap far detail).
		var band := Color(0.17, 0.24, 0.33)
		var floors: int = maxi(1, int(spec["floors"]))
		var step := h / float(floors)
		var f := 0
		while f < floors:
			var y0 := f * step + step * 0.30
			var y1 := y0 + step * 0.42
			if y0 + 0.2 < h - 0.3 and not (kind == "shanty" and f > 0):
				var inset := 0.02
				var x0 := -w * 0.5 + w * 0.10
				var x1 := w * 0.5 - w * 0.10
				var z0 := -d * 0.5 + d * 0.10
				var z1 := d * 0.5 - d * 0.10
				_quad(v, n, c, Vector3(x0, y0, d + inset), Vector3(x0, y1, d + inset), Vector3(x1, y1, d + inset), Vector3(x1, y0, d + inset), Vector3(0, 0, 1), band)
				_quad(v, n, c, Vector3(x1, y0, -d - inset), Vector3(x1, y1, -d - inset), Vector3(x0, y1, -d - inset), Vector3(x0, y0, -d - inset), Vector3(0, 0, -1), band)
				_quad(v, n, c, Vector3(w + inset, y0, z1), Vector3(w + inset, y1, z1), Vector3(w + inset, y1, z0), Vector3(w + inset, y0, z0), Vector3(1, 0, 0), band)
				_quad(v, n, c, Vector3(-w - inset, y0, z0), Vector3(-w - inset, y1, z0), Vector3(-w - inset, y1, z1), Vector3(-w - inset, y0, z1), Vector3(-1, 0, 0), band)
			f += 1
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _surface(v, n, c, false))
		am.surface_set_material(0, wall_material())
	_mesh_cache[key] = am
	return am


static func _surface(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, needs_alpha: bool) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	return arrays


static func triangle_count(index: int, lod: int = 0) -> int:
	var key := "%d_%d" % [index, lod]
	if _tri_cache.has(key):
		return int(_tri_cache[key])
	var m := mesh_for(index, lod)
	var total := 0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		total += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	_tri_cache[key] = total
	return total


static func draw_calls_per_instance(index: int, lod: int) -> int:
	if lod == LOD0:
		var m := mesh_for(index, LOD0)
		return m.get_surface_count()
	return 1


static func model_count() -> int:
	return MODELS.size()


## Deterministic model pick from building tags and footprint.
static func pick_model(tags: Dictionary, seed_text: String, area: float) -> int:
	var b := str(tags.get("building", "")).strip_edges().to_lower()
	var a := str(tags.get("amenity", "")).strip_edges().to_lower()
	var h := _hash(seed_text + "|m")
	if a == "place_of_worship" or b in ["mosque", "church", "temple"]:
		return 20 + h % 4
	if b in ["house", "hut", "shed", "kiosk", "bungalow", "garage", "garages", "roof", "shack", "slum"] or area < 45.0:
		return 12 + h % 4
	if a in ["bank", "office"] or b in ["office", "commercial"] and (h % 3 == 0 or area > 220.0):
		return 16 + h % 4
	if b in ["commercial", "retail", "supermarket", "mall"] or tags.has("shop"):
		return 8 + h % 4
	if b in ["apartments", "residential", "hospital", "hotel", "dormitory"] or area > 90.0:
		var pool := [0, 1, 2, 3, 4, 5, 6, 7]
		return pool[h % pool.size()]
	return 12 + h % 4 if area < 70.0 else 8 + h % 4


# ------------------------------------------------------------ report helpers
## Model counts and cost per preset, using the same LOD split as the game.
static func preset_cost(preset: int) -> Dictionary:
	var p: Dictionary = FX_PRESETS[clampi(preset, 0, FX_PRESETS.size() - 1)]
	var lod_mode := int(p["building_lod"])
	var lod0_n := 0
	var lod1_n := 0
	var tris_detail := 0
	var tris_far := 0
	var dc_detail := 0
	var dc_far := 0
	for i in MODELS.size():
		tris_detail += triangle_count(i, LOD0)
		tris_far += triangle_count(i, LOD1)
		dc_detail += draw_calls_per_instance(i, LOD0)
		dc_far += draw_calls_per_instance(i, LOD1)
		lod0_n += 1
		lod1_n += 1
	return {
		"preset": preset,
		"model_types": MODELS.size(),
		"lod0_models": lod0_n,
		"lod1_models": lod1_n,
		"lod0_tris": tris_detail,
		"lod1_tris": tris_far,
		"lod0_draw_calls": dc_detail,
		"lod1_draw_calls": dc_far,
		"building_lod": lod_mode,
		"building_dist": float(p["building_dist"]),
	}
