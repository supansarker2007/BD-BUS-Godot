extends Node3D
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
var _major: Dictionary = {}
var _bounds: Dictionary = {}
var _building := false
const BUILD_BUDGET_USEC := 6000
var _node: Node3D = null
var _pools: MeshInstance3D = null
var _center := Vector3(INF, 0.0, INF)
var _dirty := true
var _night := 0.0
var lamps_built := 0
var signs_built := 0
var road_index: RefCounted = null
var _lamp_pts: Array = []
var _m_pole: StandardMaterial3D
var _m_head: StandardMaterial3D
var _m_pool: StandardMaterial3D
var _m_halo: StandardMaterial3D
var _m_shaft: StandardMaterial3D
var _m_tree: StandardMaterial3D
var _halos: MeshInstance3D = null
var _shafts: MeshInstance3D = null
var _trees_mi: MultiMeshInstance3D = null
var _gfx_trees := 1
var _gfx_shafts := 0
var _gfx_halo := 1
var _gv := PackedVector3Array()
var _gn := PackedVector3Array()
var _sv := PackedVector3Array()
var _sn := PackedVector3Array()
var _tree_mesh: ArrayMesh = null
var _tree_points: Array = []
const TREE_SPACING := 24.0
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
	_m_halo = StandardMaterial3D.new()
	_m_halo.albedo_color = Color(1.0, 0.82, 0.50, 0.38)
	_m_halo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_m_halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_m_halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_m_halo.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_halo.disable_receive_shadows = true
	_m_shaft = StandardMaterial3D.new()
	_m_shaft.albedo_color = Color(1.0, 0.84, 0.55, 0.075)
	_m_shaft.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_m_shaft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_m_shaft.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_m_shaft.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_shaft.disable_receive_shadows = true
	_m_tree = StandardMaterial3D.new()
	_m_tree.vertex_color_use_as_albedo = true
	_m_tree.roughness = 0.95
	_m_tree.metallic = 0.0
	_m_tree.cull_mode = BaseMaterial3D.CULL_DISABLED
func set_gfx_preset(preset: int) -> void:
	var idx := clampi(preset, 0, 3)
	var trees: int = [0, 1, 2, 2][idx]
	var shafts: int = [0, 0, 1, 1][idx]
	var halo: int = [0, 1, 1, 1][idx]
	if trees != _gfx_trees or shafts != _gfx_shafts or halo != _gfx_halo:
		_gfx_trees = trees
		_gfx_shafts = shafts
		_gfx_halo = halo
		_dirty = true
	_update_night_glow()
func _update_night_glow() -> void:
	if _m_head != null:
		_m_head.emission_energy_multiplier = lerpf(0.0, 3.4, _night)
	if _m_pool != null:
		_m_pool.albedo_color = Color(1.0, 0.80, 0.46, 0.36 * _night)
	if _pools != null:
		_pools.visible = _night > 0.03
	if _halos != null:
		_halos.visible = _night > 0.03 and _gfx_halo > 0
	if _shafts != null:
		_shafts.visible = _night > 0.03 and _gfx_shafts > 0
func add_tile(key: String, features: Array) -> void:
	remove_tile(key)
	var segs: Array = []
	var major: Array = []
	var minx := INF
	var minz := INF
	var maxx := -INF
	var maxz := -INF
	for f in features:
		if not (f is Dictionary):
			continue
		var tags = f.get("tags", {})
		if not (tags is Dictionary):
			continue
		var highway := str(tags.get("highway", ""))
		if not TileBuilder.MAJOR_ROADS.has(highway):
			continue
		var is_major := true
		var bv := str(tags.get("bridge", "")).strip_edges().to_lower()
		var is_b := bv != "" and bv != "no"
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
			minx = minf(minx, p.x)
			maxx = maxf(maxx, p.x)
			minz = minf(minz, p.z)
			maxz = maxf(maxz, p.z)
			if prev != Vector3.INF:
				var dx := p.x - prev.x
				var dz := p.z - prev.z
				var length := sqrt(dx * dx + dz * dz)
				if length >= 2.0:
					var seg := {"ax": prev.x, "az": prev.z, "bx": p.x, "bz": p.z, "dx": dx / length, "dz": dz / length, "len": length, "half": half, "major": is_major, "bridge": is_b}
					segs.append(seg)
					if is_major and not is_b:
						major.append(seg)
			prev = p
	_roads[key] = segs
	_major[key] = major
	if minx < INF:
		_bounds[key] = Rect2(minx, minz, maxx - minx, maxz - minz)
	else:
		_bounds[key] = Rect2(0.0, 0.0, 0.0, 0.0)
	_dirty = true


func remove_tile(key: String) -> void:
	if _roads.has(key):
		_roads.erase(key)
		_major.erase(key)
		_bounds.erase(key)
		_dirty = true


func set_night(f: float) -> void:
	_night = clampf(f, 0.0, 1.0)
	_update_night_glow()
func update(_delta: float, player_pos: Vector3, night: float) -> void:
	if absf(night - _night) > 0.001:
		set_night(night)
	if _building:
		return
	var moved := _center.x == INF or Vector2(player_pos.x - _center.x, player_pos.z - _center.z).length() > REBUILD_MOVE
	if _dirty or moved:
		_build(player_pos)


func _tile_near(key: String, pos: Vector3, r: float) -> bool:
	if not _bounds.has(key):
		return true
	var b: Rect2 = _bounds[key]
	var qx := clampf(pos.x, b.position.x, b.position.x + b.size.x) - pos.x
	var qz := clampf(pos.z, b.position.y, b.position.y + b.size.y) - pos.z
	return qx * qx + qz * qz <= r * r


## Builds street lamps, signs and roadside trees in time slices so driving does
## not stop for one long rebuild. Small tiles finish in the same call.
func _build(player_pos: Vector3) -> void:
	_building = true
	_center = player_pos
	_dirty = false
	lamps_built = 0
	signs_built = 0
	_lamp_pts.clear()
	_gv = PackedVector3Array()
	_gn = PackedVector3Array()
	_sv = PackedVector3Array()
	_sn = PackedVector3Array()
	_pv = PackedVector3Array()
	_pn = PackedVector3Array()
	_pc = PackedColorArray()
	_hv = PackedVector3Array()
	_hn = PackedVector3Array()
	_lv = PackedVector3Array()
	_ln = PackedVector3Array()
	var tree_xforms: Array = []
	var tree_points: Array = []
	var r2 := NEAR_RADIUS * NEAR_RADIUS
	var slice_start := Time.get_ticks_usec()
	for key in _major:
		if not _tile_near(str(key), player_pos, NEAR_RADIUS):
			continue
		for seg in _major[key]:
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
			if Time.get_ticks_usec() - slice_start > BUILD_BUDGET_USEC:
				await get_tree().process_frame
				slice_start = Time.get_ticks_usec()
	# Roadside trees in time slices.
	if _gfx_trees > 0 and _major.size() > 0:
		if _tree_mesh == null:
			_tree_mesh = _make_tree_mesh()
		var cap := 14 if _gfx_trees == 1 else 34
		for key in _major:
			if tree_xforms.size() >= cap or not _tile_near(str(key), player_pos, NEAR_RADIUS):
				continue
			for seg in _major[key]:
				if tree_xforms.size() >= cap:
					break
				var ax: float = float(seg["ax"])
				var az: float = float(seg["az"])
				var dx: float = float(seg["dx"])
				var dz: float = float(seg["dz"])
				var length: float = float(seg["len"])
				var half: float = float(seg["half"])
				var px := -dz
				var pz := dx
				var base_h := absi(hash("%d_%d|tree" % [int(ax), int(az)]))
				var s := float(base_h % 10) * 2.0 + 6.0
				while s < length and tree_xforms.size() < cap:
					var h := absi(hash("%d|t%d" % [base_h, int(s)]))
					var side := 1.0 if (h % 2) == 0 else -1.0
					var off := half + 2.4 + float(h % 7) * 0.12
					var tx := ax + dx * s + px * side * off
					var tz := az + dz * s + pz * side * off
					var qx := tx - player_pos.x
					var qz := tz - player_pos.z
					if qx * qx + qz * qz <= r2 and (road_index == null or road_index.clear_of_roads(tx, tz, 1.5, 0.3)):
						var sc := 0.82 + float(h % 40) * 0.012
						var basis := Basis(Vector3.UP, float(h % 360) * 0.01745).scaled(Vector3(sc, sc, sc))
						tree_xforms.append(Transform3D(basis, Vector3(tx, 0.0, tz)))
						tree_points.append(Vector3(tx, 0.0, tz))
					s += TREE_SPACING
				if Time.get_ticks_usec() - slice_start > BUILD_BUDGET_USEC:
					await get_tree().process_frame
					slice_start = Time.get_ticks_usec()
	# Swap in the finished node.
	var old_node := _node
	_node = Node3D.new()
	_node.name = "StreetDetail"
	add_child(_node)
	if old_node != null:
		old_node.queue_free()
	_add_mesh("Poles", _pv, _pn, _pc, _m_pole, true)
	_add_mesh("LampHeads", _hv, _hn, PackedColorArray(), _m_head, false)
	_pools = _add_mesh("LightPools", _lv, _ln, PackedColorArray(), _m_pool, false)
	_halos = _add_mesh("LampHalos", _gv, _gn, PackedColorArray(), _m_halo, false)
	_shafts = _add_mesh("LightShafts", _sv, _sn, PackedColorArray(), _m_shaft, false)
	if not _lamp_pts.is_empty():
		var lb := StaticBody3D.new()
		lb.name = "LampColliders"
		lb.collision_layer = 1
		lb.collision_mask = 0
		var lcs := CollisionShape3D.new()
		var lshape := ConcavePolygonShape3D.new()
		var faces := PackedVector3Array()
		for lp in _lamp_pts:
			_box_faces(faces, float(lp.x), LAMP_H * 0.5, float(lp.y), 0.4, LAMP_H, 0.4)
		lshape.set_faces(faces)
		lcs.shape = lshape
		lb.add_child(lcs)
		_node.add_child(lb)
	if not tree_xforms.is_empty():
		_tree_points = tree_points
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _tree_mesh
		mm.instance_count = tree_xforms.size()
		for i in tree_xforms.size():
			mm.set_instance_transform(i, tree_xforms[i])
		_trees_mi = MultiMeshInstance3D.new()
		_trees_mi.name = "RoadTrees"
		_trees_mi.multimesh = mm
		_trees_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_node.add_child(_trees_mi)
	else:
		_trees_mi = null
		_tree_points = tree_points
	_update_night_glow()
	_building = false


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
func _add_lamp(x: float, z: float, arm_x: float, arm_z: float) -> void:
	_lamp_pts.append(Vector2(x, z))
	_box(_pv, _pn, _pc, x, LAMP_H * 0.5, z, 0.20, LAMP_H, 0.20, POLE_COLOR)
	_box(_pv, _pn, _pc, x + arm_x * 0.8, LAMP_H - 0.12, z + arm_z * 0.8, absf(arm_x) * 1.6 + 0.12, 0.10, absf(arm_z) * 1.6 + 0.12, ARM_COLOR)
	var hx := x + arm_x * 1.65
	var hz := z + arm_z * 1.65
	_box(_hv, _hn, PackedColorArray(), hx, LAMP_H - 0.24, hz, 0.52, 0.16, 0.30, Color(1, 1, 1))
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
	var hy := LAMP_H - 0.24
	var hs := 1.1
	for ax in 2:
		var dx := 0.0 if ax == 0 else hs
		var dz := hs if ax == 0 else 0.0
		var nrm := Vector3(0, 0, 1) if ax == 0 else Vector3(1, 0, 0)
		_quad(_gv, _gn, PackedColorArray(), Vector3(hx - dx, hy - 0.55, hz - dz), Vector3(hx - dx, hy + 0.55, hz - dz), Vector3(hx + dx, hy + 0.55, hz + dz), Vector3(hx + dx, hy - 0.55, hz + dz), nrm, Color(1, 1, 1))
	var base_y := 1.0
	var r_bot := 1.9
	var r_top := 0.22
	var k := 0
	while k < 6:
		var a0 := float(k) * TAU / 6.0
		var a1 := float(k + 1) * TAU / 6.0
		var t0 := Vector3(hx + cos(a0) * r_top, hy, hz + sin(a0) * r_top)
		var t1 := Vector3(hx + cos(a1) * r_top, hy, hz + sin(a1) * r_top)
		var b0 := Vector3(hx + cos(a0) * r_bot, base_y, hz + sin(a0) * r_bot)
		var b1 := Vector3(hx + cos(a1) * r_bot, base_y, hz + sin(a1) * r_bot)
		var am := (a0 + a1) * 0.5
		var nrm2 := Vector3(cos(am), 0.25, sin(am)).normalized()
		_quad(_sv, _sn, PackedColorArray(), b0, t0, t1, b1, nrm2, Color(1, 1, 1))
		k += 1
func _make_tree_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var trunk := Color(0.34, 0.26, 0.18)
	var green := Color(0.22, 0.42, 0.18)
	var green2 := Color(0.28, 0.48, 0.21)
	for i in 4:
		var a0 := float(i) * PI * 0.5 + 0.3
		var a1 := float(i + 1) * PI * 0.5 + 0.3
		var p0 := Vector3(cos(a0) * 0.18, 0.0, sin(a0) * 0.18)
		var p1 := Vector3(cos(a1) * 0.18, 0.0, sin(a1) * 0.18)
		var p2 := Vector3(cos(a1) * 0.14, 2.0, sin(a1) * 0.14)
		var p3 := Vector3(cos(a0) * 0.14, 2.0, sin(a0) * 0.14)
		var nrm := Vector3(cos((a0 + a1) * 0.5), 0.15, sin((a0 + a1) * 0.5)).normalized()
		v.append(p0)
		v.append(p1)
		v.append(p2)
		v.append(p0)
		v.append(p2)
		v.append(p3)
		for k in 6:
			n.append(nrm)
			c.append(trunk)
	for tier in 2:
		var y0 := 1.7 + float(tier) * 1.1
		var y1 := y0 + 1.9 - float(tier) * 0.25
		var r := 1.5 - float(tier) * 0.35
		var col := green if tier == 0 else green2
		for i in 6:
			var a0 := float(i) * TAU / 6.0
			var a1 := float(i + 1) * TAU / 6.0
			var b0 := Vector3(cos(a0) * r, y0, sin(a0) * r)
			var b1 := Vector3(cos(a1) * r, y0, sin(a1) * r)
			var top := Vector3(0.0, y1, 0.0)
			v.append(b0)
			v.append(top)
			v.append(b1)
			var nrm := Vector3(cos((a0 + a1) * 0.5) * 0.7, 0.5, sin((a0 + a1) * 0.5) * 0.7).normalized()
			for k in 3:
				n.append(nrm)
				c.append(col)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	am.surface_set_material(0, _m_tree)
	return am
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
