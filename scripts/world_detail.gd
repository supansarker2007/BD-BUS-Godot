extends "res://scripts/world_detail_base.gd"
const KIT := preload("res://scripts/city_kit.gd")
const NEAR_LOD0 := 130.0
var _b_water_skips := 0
var _b_road_skips := 0
var road_index: RefCounted = null
var _b_lod0 := 0
var _b_lod1 := 0
var _b_multimesh_draws := 0
var _b_gfx_preset := 1
var _b_lod_mode := 2
var _b_building_dist := 190.0
var _b_gfx_dirty := false
var _b_last_stats: Dictionary = {}
var _b_building := false
var _b_build_id := 0
const BUILD_BUDGET_USEC := 6000
func _ready() -> void:
	super._ready()
	_apply_preset(1)
func set_gfx_preset(preset: int) -> void:
	preset = clampi(preset, 0, KIT.FX_PRESETS.size() - 1)
	if preset == _b_gfx_preset:
		return
	_apply_preset(preset)
func _apply_preset(preset: int) -> void:
	_b_gfx_preset = preset
	var p: Dictionary = KIT.FX_PRESETS[preset]
	_b_lod_mode = int(p["building_lod"])
	_b_building_dist = float(p["building_dist"])
	_b_gfx_dirty = true
	KIT.set_glow(1.0 if int(p["glow"]) > 0 else 0.6)
	KIT.set_night(_night)
func set_night(f: float) -> void:
	super.set_night(f)
	KIT.set_night(f)
func update(delta: float, player_pos: Vector3, tile_key: String) -> void:
	_pump()
	if tile_key != "" and tile_key != _b_tile:
		_start_buildings(tile_key, player_pos)
	if _b_node != null and _b_pending <= 0 and not _b_building:
		var moved_b := _b_gfx_dirty or _b_mesh_center.x == INF or Vector2(player_pos.x - _b_mesh_center.x, player_pos.z - _b_mesh_center.z).length() > BUILDING_REBUILD_MOVE
		if moved_b:
			_build_buildings(player_pos)
func _start_buildings(tile_key: String, player_pos: Vector3) -> void:
	_b_build_id += 1
	_b_building = false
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
					minx = minf(minx, p.x)
					maxx = maxf(maxx, p.x)
					minz = minf(minz, p.z)
					maxz = maxf(maxz, p.z)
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
func _obb(pts: Array, count: int) -> Dictionary:
	var best_area := INF
	var best := {}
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
			min_u = minf(min_u, pu)
			max_u = maxf(max_u, pu)
			min_v = minf(min_v, pv)
			max_v = maxf(max_v, pv)
		var area := (max_u - min_u) * (max_v - min_v)
		if area < best_area:
			best_area = area
			var cu := (min_u + max_u) * 0.5
			var cv := (min_v + max_v) * 0.5
			best = {"cx": a.x + ux * cu + vx * cv, "cz": a.z + uz * cu + vz * cv, "ux": ux, "uz": uz, "w": max_u - min_u, "d": max_v - min_v}
	return best
func _build_buildings(center_pos: Vector3) -> void:
	_b_build_id += 1
	var gen := _b_build_id
	_b_building = true
	_b_built_count = 0
	_b_windows = 0
	_b_lit = 0
	_b_shapes = 0
	_b_lod0 = 0
	_b_lod1 = 0
	_b_multimesh_draws = 0
	var new_collider := StaticBody3D.new()
	new_collider.name = "BuildingColliders"
	new_collider.collision_layer = 1
	new_collider.collision_mask = 0
	var buckets: Dictionary = {}
	_b_water_skips = 0
	_b_road_skips = 0
	var slice_start := Time.get_ticks_usec()
	for f in _b_features:
		var t: Dictionary = f["t"] if f["t"] is Dictionary else {}
		var g: Array = f["g"]
		var cx: float = float(f["cx"])
		var cz: float = float(f["cz"])
		if WaterIndex.is_water(cx, cz):
			_b_water_skips += 1
			continue
		if float(f["maxx"]) < center_pos.x - BUILDING_RADIUS or float(f["minx"]) > center_pos.x + BUILDING_RADIUS:
			continue
		if float(f["maxz"]) < center_pos.z - BUILDING_RADIUS or float(f["minz"]) > center_pos.z + BUILDING_RADIUS:
			continue
		var dist := Vector2(cx - center_pos.x, cz - center_pos.z).length()
		if dist > BUILDING_RADIUS:
			continue
		var pts: Array = []
		var i := 0
		while i + 1 < g.size():
			var p := Geo.geo_to_world(float(g[i]), float(g[i + 1]))
			i += 2
			pts.append(p)
		if pts.size() >= 3 and pts[0].x == pts[pts.size() - 1].x and pts[0].z == pts[pts.size() - 1].z:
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
		var obb := _obb(pts, count)
		if obb.is_empty():
			continue
		if road_index != null:
			var rw := maxf(4.0, float(obb["w"]))
			var rd := maxf(4.0, float(obb["d"]))
			var rux: float = float(obb["ux"])
			var ruz: float = float(obb["uz"])
			var rvx := -ruz
			var rvz := rux
			var rcx: float = float(obb["cx"])
			var rcz: float = float(obb["cz"])
			var blocked := false
			for su in [-0.5, 0.0, 0.5]:
				for sv in [-0.5, 0.0, 0.5]:
					var qx2: float = rcx + rux * rw * float(su) + rvx * rd * float(sv)
					var qz2: float = rcz + ruz * rw * float(su) + rvz * rd * float(sv)
					if not road_index.clear_of_roads(qx2, qz2, 0.3, 0.6):
						blocked = true
						break
				if blocked:
					break
			if blocked:
				_b_road_skips += 1
				continue
		var seed_text := "%d_%d_%d" % [int(cx * 2.0), int(cz * 2.0), count]
		var model := KIT.pick_model(t, seed_text, area)
		var spec: Dictionary = KIT.MODELS[model]
		var height := _building_height(t)
		var kind := str(spec["kind"])
		if kind == "mosque":
			height = maxf(height, 24.0)
		elif kind == "tower":
			height = maxf(height, 26.0)
		elif kind == "shanty":
			height = clampf(height, 2.6, 3.4)
		elif kind == "shop_row":
			height = clampf(height, 6.4, 9.6)
		var model_h := float(int(spec["floors"])) * KIT.FLOOR_H
		if kind == "mosque":
			model_h = 26.0
		var obb_w := maxf(4.0, float(obb["w"]))
		var obb_d := maxf(4.0, float(obb["d"]))
		var sx := obb_w / float(spec["w"])
		var sz := obb_d / float(spec["d"])
		var sy := height / model_h
		var ux: float = float(obb["ux"])
		var uz: float = float(obb["uz"])
		var basis := Basis(Vector3(ux, 0.0, uz), Vector3(0.0, 1.0, 0.0), Vector3(-uz, 0.0, ux))
		basis.x *= sx
		basis.y *= sy
		basis.z *= sz
		var xform := Transform3D(basis, Vector3(float(obb["cx"]), 0.0, float(obb["cz"])))
		var lod := KIT.LOD1
		if _b_lod_mode >= 2 and dist <= minf(NEAR_LOD0, _b_building_dist):
			lod = KIT.LOD0
		var key := "%d_%d" % [model, lod]
		if not buckets.has(key):
			buckets[key] = {"model": model, "lod": lod, "xforms": []}
		(buckets[key]["xforms"] as Array).append(xform)
		if lod == KIT.LOD0:
			_b_lod0 += 1
			_b_windows += 8
			_b_lit += 2
		else:
			_b_lod1 += 1
		if dist <= COLLISION_RADIUS and _b_shapes < COLLISION_MAX:
			_b_shapes += 1
			var box_h := clampf(height, 2.6, COLLISION_MAX_HEIGHT)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(obb_w + 0.12, box_h, obb_d + 0.12)
			cs.shape = bs
			cs.position = Vector3(float(obb["cx"]), box_h * 0.5, float(obb["cz"]))
			cs.rotation.y = atan2(-uz, ux)
			new_collider.add_child(cs)
		_b_built_count += 1
		if Time.get_ticks_usec() - slice_start > BUILD_BUDGET_USEC:
			await get_tree().process_frame
			if gen != _b_build_id:
				new_collider.free()
				_b_building = false
				return
			slice_start = Time.get_ticks_usec()
	var new_node := Node3D.new()
	new_node.name = "Buildings"
	var cast := _b_lod_mode >= 2
	for key in buckets:
		var rec: Dictionary = buckets[key]
		var model := int(rec["model"])
		var lod := int(rec["lod"])
		var xforms: Array = rec["xforms"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = KIT.mesh_for(model, lod)
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%s_L%d" % [str(KIT.MODELS[model]["id"]), str(KIT.MODELS[model]["kind"]), lod]
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (cast and lod == KIT.LOD0) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		new_node.add_child(mmi)
		_b_multimesh_draws += KIT.draw_calls_per_instance(model, lod)
	# Swap in the new building set.
	if _b_node != null:
		_b_node.queue_free()
	if _b_collider != null:
		_b_collider.queue_free()
	_b_node = new_node
	_b_collider = new_collider
	add_child(_b_node)
	add_child(_b_collider)
	_b_mesh_center = center_pos
	_b_gfx_dirty = false
	_b_last_stats = {
		"preset": _b_gfx_preset,
		"buildings": _b_built_count,
		"lod0_instances": _b_lod0,
		"lod1_instances": _b_lod1,
		"multi_meshes": buckets.size(),
		"building_draw_calls": _b_multimesh_draws,
		"building_triangles": _b_tris(buckets),
		"road_skips": _b_road_skips,
	}
	_b_building = false
func _b_tris(buckets: Dictionary) -> int:
	var total := 0
	for key in buckets:
		var rec: Dictionary = buckets[key]
		total += int(KIT.triangle_count(int(rec["model"]), int(rec["lod"]))) * (rec["xforms"] as Array).size()
	return total
