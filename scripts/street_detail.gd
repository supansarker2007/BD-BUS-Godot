extends Node3D
## Roadside detail near the bus only, built from the real OSM road lines:
## - street lamps along the main roads (pole, arm, lamp head; at night the
##   head glows and a warm light pool lies on the road under it);
## - signboards beside main roads.
## Built around the player and removed when the player moves far, so frames
## stay smooth. Lamps only stand on main roads, so at night the main roads are
## clearly brighter than the land off the road.

const NEAR_RADIUS := 135.0
const REBUILD_MOVE := 55.0
const LAMP_SPACING := 34.0
const LAMP_MAX := 48
const SIGN_SPACING := 115.0
const SIGN_MAX := 10
const LAMP_H := 7.2
const POLE_COLOR := Color(0.24, 0.25, 0.27)
const ARM_COLOR := Color(0.31, 0.32, 0.34)
const SIGN_COLORS := [Color(0.05, 0.34, 0.24), Color(0.08, 0.24, 0.48), Color(0.52, 0.10, 0.10), Color(0.62, 0.48, 0.10), Color(0.12, 0.12, 0.14)]

var _roads: Dictionary = {}
var _node: Node3D = null
var _pools: MeshInstance3D = null
var _center := Vector3(INF, 0.0, INF)
var _dirty := true
var _night := 0.0
var lamps_built := 0
var signs_built := 0

var _m_pole: StandardMaterial3D
var _m_head: StandardMaterial3D
var _m_pool: StandardMaterial3D

var _pv := PackedVector3Array()
var _pn := PackedVector3Array()
var _pc := PackedColorArray()
var _hv := PackedVector3Array()
var _hn := PackedVector3Array()
var _lv := PackedVector3Array()
var _ln := PackedVector3Array()


func _ready() -> void:
	_m_pole = StandardMaterial3D.new()
	_m_pole.vertex_color_use_as_albedo = true
	_m_pole.roughness = 0.60
	_m_pole.metallic = 0.30
	_m_pole.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_head = StandardMaterial3D.new()
	_m_head.albedo_color = Color(1.0, 0.92, 0.72)
	_m_head.roughness = 0.40
	_m_head.emission_enabled = true
	_m_head.emission = Color(1.0, 0.82, 0.50)
	_m_head.emission_energy_multiplier = 0.0
	_m_pool = StandardMaterial3D.new()
	_m_pool.albedo_color = Color(1.0, 0.80, 0.46, 0.0)
	_m_pool.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_m_pool.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_m_pool.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_m_pool.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_pool.disable_receive_shadows = true


func add_tile(key: String, features: Array) -> void:
	remove_tile(key)
	var segs: Array = []
	for f in features:
		if not (f is Dictionary):
			continue
		var tags = f.get("tags", {})
		if not (tags is Dictionary):
			continue
		var highway := str(tags.get("highway", ""))
		if not TileBuilder.ROAD_CLASSES.has(highway):
			continue
		var major := TileBuilder.MAJOR_ROADS.has(highway)
		var geometry: Array = f.get("geometry", [])
		if geometry.size() < 2:
			continue
		var half := Geo.road_width(tags) * 0.5
		var prev := Vector3.INF
		for g in geometry:
			if not (g is Dictionary):
				prev = Vector3.INF
				continue
			var p := Geo.geo_to_world(float(g.get("lat", 0.0)), float(g.get("lon", 0.0)))
			if prev != Vector3.INF:
				var dx := p.x - prev.x
				var dz := p.z - prev.z
				var length := sqrt(dx * dx + dz * dz)
				if length >= 2.0:
					segs.append({"ax": prev.x, "az": prev.z, "bx": p.x, "bz": p.z, "dx": dx / length, "dz": dz / length, "len": length, "half": half, "major": major})
			prev = p
	_roads[key] = segs
	_dirty = true


func remove_tile(key: String) -> void:
	if _roads.has(key):
		_roads.erase(key)
		_dirty = true


func set_night(f: float) -> void:
	_night = clampf(f, 0.0, 1.0)
	if _m_head != null:
		_m_head.emission_energy_multiplier = lerpf(0.0, 3.4, _night)
	if _m_pool != null:
		_m_pool.albedo_color = Color(1.0, 0.80, 0.46, 0.36 * _night)
	if _pools != null:
		_pools.visible = _night > 0.03


func update(_delta: float, player_pos: Vector3, night: float) -> void:
	if absf(night - _night) > 0.001:
		set_night(night)
	var moved := _center.x == INF or Vector2(player_pos.x - _center.x, player_pos.z - _center.z).length() > REBUILD_MOVE
	if _dirty or moved:
		_build(player_pos)


func _build(player_pos: Vector3) -> void:
	if _node != null:
		_node.queue_free()
		_node = null
	_pools = null
	_node = Node3D.new()
	_node.name = "StreetDetail"
	add_child(_node)
	_center = player_pos
	_dirty = false
	lamps_built = 0
	signs_built = 0
	_pv = PackedVector3Array()
	_pn = PackedVector3Array()
	_pc = PackedColorArray()
	_hv = PackedVector3Array()
	_hn = PackedVector3Array()
	_lv = PackedVector3Array()
	_ln = PackedVector3Array()
	var r2 := NEAR_RADIUS * NEAR_RADIUS
	for key in _roads:
		for seg in _roads[key]:
			if not bool(seg["major"]):
				continue
			var ax: float = float(seg["ax"])
			var az: float = float(seg["az"])
			var bx: float = float(seg["bx"])
			var bz: float = float(seg["bz"])
			var qx := clampf(player_pos.x, minf(ax, bx), maxf(ax, bx)) - player_pos.x
			var qz := clampf(player_pos.z, minf(az, bz), maxf(az, bz)) - player_pos.z
			if qx * qx + qz * qz > r2:
				continue
			var dx: float = float(seg["dx"])
			var dz: float = float(seg["dz"])
			var length: float = float(seg["len"])
			var half: float = float(seg["half"])
			var px := -dz
			var pz := dx
			var phase := float(absi(hash("%d_%d|sl" % [int(ax), int(az)])) % 100) * 0.01 * LAMP_SPACING
			var base_h := absi(hash("%d_%d|%d_%d" % [int(ax), int(az), int(bx), int(bz)]))
			# Street lamps along the main road, alternating sides.
			var s := phase
			while s < length and lamps_built < LAMP_MAX:
				var h := absi(hash("%d|%d" % [base_h, int(s * 2.0)]))
				var side := 1.0 if (h % 2) == 0 else -1.0
				var lx := ax + dx * s + px * side * (half + 1.1)
				var lz := az + dz * s + pz * side * (half + 1.1)
				var ddx := lx - player_pos.x
				var ddz := lz - player_pos.z
				if ddx * ddx + ddz * ddz <= r2:
					_add_lamp(lx, lz, -px * side, -pz * side)
					lamps_built += 1
				s += LAMP_SPACING
			# Signboards beside the main road.
			var ss := 60.0 + phase
			while ss < length and signs_built < SIGN_MAX:
				var h2 := absi(hash("%d|sg%d" % [base_h, int(ss)]))
				var side2 := 1.0 if (h2 % 2) == 0 else -1.0
				var sx := ax + dx * ss + px * side2 * (half + 2.3)
				var sz := az + dz * ss + pz * side2 * (half + 2.3)
				var ddx2 := sx - player_pos.x
				var ddz2 := sz - player_pos.z
				if ddx2 * ddx2 + ddz2 * ddz2 <= r2:
					_add_sign(sx, sz, dx, dz, px, pz, h2)
					signs_built += 1
				ss += SIGN_SPACING
	_add_mesh("Poles", _pv, _pn, _pc, _m_pole, true)
	_add_mesh("LampHeads", _hv, _hn, PackedColorArray(), _m_head, false)
	_pools = _add_mesh("LightPools", _lv, _ln, PackedColorArray(), _m_pool, false)
	if _pools != null:
		_pools.visible = _night > 0.03


func _add_mesh(mesh_name: String, v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, mat: Material, shadows: bool) -> MeshInstance3D:
	if v.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	if not c.is_empty():
		arrays[Mesh.ARRAY_COLOR] = c
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = mesh_name
	mi.mesh = am
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.add_child(mi)
	return mi


func _quad(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, normal: Vector3, col: Color) -> void:
	v.append(p0)
	v.append(p1)
	v.append(p2)
	v.append(p0)
	v.append(p2)
	v.append(p3)
	for k in 6:
		n.append(normal)
		if not c.is_empty():
			c.append(col)


func _box(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, cx: float, cy: float, cz: float, sx: float, sy: float, sz: float, col: Color) -> void:
	var hx := sx * 0.5
	var hy := sy * 0.5
	var hz := sz * 0.5
	var x0 := cx - hx
	var x1 := cx + hx
	var y0 := cy - hy
	var y1 := cy + hy
	var z0 := cz - hz
	var z1 := cz + hz
	_quad(v, n, c, Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(0, 0, 1), col)
	_quad(v, n, c, Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(0, 0, -1), col)
	_quad(v, n, c, Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(1, 0, 0), col)
	_quad(v, n, c, Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(-1, 0, 0), col)
	_quad(v, n, c, Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(0, 1, 0), col)


## One street lamp: pole, arm toward the road, lamp head and a light pool.
func _add_lamp(x: float, z: float, arm_x: float, arm_z: float) -> void:
	_box(_pv, _pn, _pc, x, LAMP_H * 0.5, z, 0.20, LAMP_H, 0.20, POLE_COLOR)
	_box(_pv, _pn, _pc, x + arm_x * 0.8, LAMP_H - 0.12, z + arm_z * 0.8, absf(arm_x) * 1.6 + 0.12, 0.10, absf(arm_z) * 1.6 + 0.12, ARM_COLOR)
	var hx := x + arm_x * 1.65
	var hz := z + arm_z * 1.65
	_box(_hv, _hn, PackedColorArray(), hx, LAMP_H - 0.24, hz, 0.52, 0.16, 0.30, Color(1, 1, 1))
	# Warm light pool on the road at night (octagon on the ground).
	var py := 0.17
	var radius := 4.4
	var cx := x + arm_x * 2.4
	var cz := z + arm_z * 2.4
	var prev := Vector3(cx + radius, py, cz)
	for i in range(1, 9):
		var ang := float(i) * TAU / 8.0
		var cur := Vector3(cx + cos(ang) * radius, py, cz + sin(ang) * radius)
		_lv.append(Vector3(cx, py, cz))
		_lv.append(prev)
		_lv.append(cur)
		for q in 3:
			_ln.append(Vector3.UP)
		prev = cur


## One signboard: two posts and a coloured board with a pale text strip,
## facing along the road (two-sided so it is seen from both directions).
func _add_sign(x: float, z: float, dx: float, dz: float, px: float, pz: float, h: int) -> void:
	_box(_pv, _pn, _pc, x + px * 0.75, 1.1, z + pz * 0.75, 0.10, 2.2, 0.10, ARM_COLOR)
	_box(_pv, _pn, _pc, x - px * 0.75, 1.1, z - pz * 0.75, 0.10, 2.2, 0.10, ARM_COLOR)
	var col: Color = SIGN_COLORS[h % SIGN_COLORS.size()]
	var hw := 1.0
	var y0 := 2.05
	var y1 := 2.95
	var nx := dx
	var nz := dz
	var off := 0.6 if (h % 3) == 0 else 0.0
	var cxm := x + px * off
	var czm := z + pz * off
	for face in 2:
		var sgn := 1.0 if face == 0 else -1.0
		var normal := Vector3(nx * sgn, 0.0, nz * sgn)
		var ox := nx * 0.03 * sgn
		var oz := nz * 0.03 * sgn
		var a := Vector3(cxm - px * hw + ox, y0, czm - pz * hw + oz)
		var b := Vector3(cxm - px * hw + ox, y1, czm - pz * hw + oz)
		var c := Vector3(cxm + px * hw + ox, y1, czm + pz * hw + oz)
		var d := Vector3(cxm + px * hw + ox, y0, czm + pz * hw + oz)
		_quad(_pv, _pn, _pc, a, b, c, d, normal, col)
		var ox2 := nx * 0.06 * sgn
		var oz2 := nz * 0.06 * sgn
		var t0 := Vector3(cxm - px * 0.78 + ox2, y0 + 0.24, czm - pz * 0.78 + oz2)
		var t1 := Vector3(cxm - px * 0.78 + ox2, y0 + 0.62, czm - pz * 0.78 + oz2)
		var t2 := Vector3(cxm + px * 0.78 + ox2, y0 + 0.62, czm + pz * 0.78 + oz2)
		var t3 := Vector3(cxm + px * 0.78 + ox2, y0 + 0.24, czm + pz * 0.78 + oz2)
		_quad(_pv, _pn, _pc, t0, t1, t2, t3, normal, Color(0.93, 0.92, 0.86))
