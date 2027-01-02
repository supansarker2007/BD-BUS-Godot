class_name TileBuilder
extends "res://scripts/tile_builder_base.gd"
const BRIDGE_COL := Color(0.72, 0.72, 0.69)
const FLYOVER_COL := Color(0.78, 0.78, 0.75)
const TRUSS_COL := Color(0.46, 0.52, 0.57)
const PILLAR_COL := Color(0.62, 0.62, 0.60)
static func build(features: Array, context_features: Array = []) -> Dictionary:
	return Job.new().run_sync(features, context_features)


## Time-sliced tile builder: main.gd awaits run_async() so a dense tile builds
## over many frames without stopping the game on one long frame.
class Job:
	extends RefCounted
	var features: Array = []
	var context_features: Array = []
	var bridge_profiles: Dictionary = {}
	var ground_corridors: Array = []
	var buckets = {}
	var center_mark = PackedVector3Array()
	var edge_mark = PackedVector3Array()
	var kv = PackedVector3Array()
	var kn = PackedVector3Array()
	var kc = PackedColorArray()
	var fv = PackedVector3Array()
	var fn = PackedVector3Array()
	var fc = PackedColorArray()
	var pv = PackedVector3Array()
	var pn = PackedVector3Array()
	var bv = PackedVector3Array()
	var bn = PackedVector3Array()
	var bc = PackedColorArray()
	var bcol = PackedVector3Array()
	var road_count = 0
	var segment_count = 0
	var kerb_count = 0
	var foot_count = 0
	var puddle_count = 0
	var bridge_count = 0
	var tri_count = 0

	func run_sync(f: Array, ctx: Array) -> Dictionary:
		features = f
		context_features = ctx
		bridge_profiles = RoadShape.bridge_profiles(features, context_features)
		ground_corridors = TileBuilder._ground_corridors(features, context_features)
		for fi in features.size():
			_feature(fi)
		return finish()


	func run_async(f: Array, ctx: Array, tree: SceneTree, budget_usec: int = 6000) -> Dictionary:
		features = f
		context_features = ctx
		# Bridge profiles and ground corridors are pure maths over the tile data,
		# so they run on a worker thread while the main thread keeps drawing.
		var th := Thread.new()
		var err := th.start(func() -> Dictionary:
			return {"profiles": RoadShape.bridge_profiles(features, context_features), "corridors": TileBuilder._ground_corridors(features, context_features)}
		)
		if err == OK:
			while th.is_alive():
				await tree.process_frame
			var res = th.wait_to_finish()
			if res is Dictionary:
				bridge_profiles = res["profiles"]
				ground_corridors = res["corridors"]
		else:
			bridge_profiles = RoadShape.bridge_profiles(features, context_features)
			ground_corridors = TileBuilder._ground_corridors(features, context_features)
		var slice_start := Time.get_ticks_usec()
		for fi in features.size():
			_feature(fi)
			if Time.get_ticks_usec() - slice_start > budget_usec:
				await tree.process_frame
				slice_start = Time.get_ticks_usec()
		return await finish_async(tree, budget_usec)


	func _feature(feature_index: int) -> void:
		var feature = features[feature_index]
		if not (feature is Dictionary):
			return
		var tags = feature.get("tags", {})
		if not (tags is Dictionary):
			return
		var highway := str(tags.get("highway", ""))
		if TileBuilder.FOOT_CLASSES.has(highway):
			var g2: Array = feature.get("geometry", [])
			if g2.size() < 2:
				return
			var is_foot_bridge := RoadShape.is_bridge(tags)
			var fp := PackedVector3Array()
			if is_foot_bridge:
				var fb: Dictionary = RoadShape.footbridge_profile(RoadShape.ground_pts(g2), tags)
				if fb.is_empty():
					return
				fp = fb["pts"]
			else:
				fp = RoadShape.subdivide(RoadShape.ground_pts(g2), 8.0, true)
			if fp.size() < 2:
				return
			if not is_foot_bridge:
				for i in fp.size():
					fp[i].y += 0.05
			var fl: Array = TileBuilder._edge_lines(fp, 0.9)
			var lf: PackedVector3Array = fl[0]
			var rf: PackedVector3Array = fl[1]
			var acc2 := 0.0
			for i in fp.size() - 1:
				var seg_l2 := Vector2(fp[i + 1].x - fp[i].x, fp[i + 1].z - fp[i].z).length()
				var c2 := TileBuilder._block_color(TileBuilder.FOOT_COLOR, absi(hash("%d_%d_%d" % [int(fp[i].x), int(fp[i].z), int(acc2 / 2.0)])), 0.07)
				TileBuilder._emit_strip(fv, fn, fc, lf[i], rf[i], lf[i + 1], rf[i + 1], c2)
				if is_foot_bridge:
					TileBuilder._foot_rail(fv, fn, fc, lf[i], lf[i + 1], TileBuilder.TRUSS_COL)
					TileBuilder._foot_rail(fv, fn, fc, rf[i], rf[i + 1], TileBuilder.TRUSS_COL)
				acc2 += seg_l2
				foot_count += 1
			if is_foot_bridge:
				TileBuilder._foot_pillars(bv, bn, bc, bcol, fp, ground_corridors)
			return
		if not TileBuilder.ROAD_CLASSES.has(highway):
			return
		var geometry: Array = feature.get("geometry", [])
		if geometry.size() < 2:
			return
		road_count += 1
		var surface := Geo.classify_surface(tags)
		var half := Geo.road_width(tags) * 0.5
		var drivable := TileBuilder.DRIVABLE.has(highway)
		var is_b := drivable and RoadShape.is_bridge(tags)
		var pts := PackedVector3Array()
		var profile := {}
		if is_b:
			profile = bridge_profiles.get(feature_index, {})
			if profile.is_empty():
				return
			pts = profile["pts"]
			half = RoadShape.tight_bend_half(pts, RoadShape.bridge_width(tags) * 0.5)
			profile["half"] = half
			bridge_count += 1
		else:
			pts = RoadShape.ground_road(geometry)
		if pts.size() < 2:
			return
		if drivable:
			var hs := absi(hash("%s|%d|%d" % [highway, int(pts[0].x * 0.1), int(pts[0].z * 0.1)]))
			for i in pts.size():
				if is_b and (i == 0 or i == pts.size() - 1):
					continue
				pts[i].y += RoadShape.surface_bump(pts[i].x, pts[i].z, hs)
		var ribbon := TileBuilder._ribbon(pts, half)
		var verts: PackedVector3Array = ribbon[0]
		if verts.is_empty():
			return
		if not buckets.has(surface):
			buckets[surface] = {"verts": PackedVector3Array(), "normals": PackedVector3Array(), "uvs": PackedVector2Array()}
		var bucket: Dictionary = buckets[surface]
		bucket["verts"].append_array(verts)
		bucket["normals"].append_array(ribbon[1])
		bucket["uvs"].append_array(ribbon[2])
		segment_count += int(ribbon[3])
		tri_count += verts.size() / 3
		var kind := TileBuilder._marking_kind(highway, surface, half)
		if not TileBuilder.MAJOR_ROADS.has(highway):
			kind = 0
		if kind >= 1:
			TileBuilder._add_line(center_mark, pts, 0.0, 0.16, 0.03, 3.5, 5.5)
			if kind >= 2 and half >= 3.2:
				var edge_off := half - 0.45
				TileBuilder._add_line(edge_mark, pts, edge_off, 0.13, 0.03, 0.0, 0.0)
				TileBuilder._add_line(edge_mark, pts, -edge_off, 0.13, 0.03, 0.0, 0.0)
		if is_b:
			TileBuilder._add_bridge(bv, bn, bc, pts, half, profile, tags, bcol, ground_corridors)
			return
		var paved := surface == "asphalt" or surface == "concrete" or surface == "brick"
		if paved and TileBuilder.MAJOR_ROADS.has(highway):
			TileBuilder._add_kerbs(kv, kn, kc, pts, half, 0.0)
			kerb_count += 2 * (pts.size() - 1)
			var sw := str(tags.get("sidewalk", "")).strip_edges().to_lower()
			if sw == "both" or sw == "yes" or sw == "left" or sw == "right":
				var sides: Array = []
				if sw == "both" or sw == "yes":
					sides = [1.0, -1.0]
				elif sw == "left":
					sides = [1.0]
				else:
					sides = [-1.0]
				for sd in sides:
					TileBuilder._add_footpath(fv, fn, fc, pts, half, 0.0, float(sd))
					foot_count += pts.size() - 1
		if (surface == "asphalt" or surface == "concrete") and puddle_count < 36:
			for i in range(0, pts.size() - 1, 4):
				var a := pts[i]
				var b := pts[i + 1]
				var yy := a.y
				puddle_count += TileBuilder._add_puddles(pv, pn, PackedVector3Array([a, b]), half, yy)

	func finish() -> Dictionary:
		var slice_start := Time.get_ticks_usec()
		var root := Node3D.new()
		root.name = "Tile"
		var mesh := ArrayMesh.new()
		var surface_index := 0
		var all_tris := PackedVector3Array()
		for surface in TileBuilder.SURFACE_ORDER:
			if not buckets.has(surface):
				continue
			var b: Dictionary = buckets[surface]
			if b["verts"].is_empty():
				continue
			if not b["verts"].is_empty():
				all_tris.append_array(b["verts"])
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = b["verts"]
			arrays[Mesh.ARRAY_NORMAL] = b["normals"]
			arrays[Mesh.ARRAY_TEX_UV] = b["uvs"]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(surface_index, TileBuilder._surface_mat(str(surface)))
			surface_index += 1
		var roads := MeshInstance3D.new()
		roads.name = "Roads"
		roads.mesh = mesh
		roads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(roads)
		if not all_tris.is_empty():
			var body := StaticBody3D.new()
			body.name = "RoadCollider"
			body.collision_layer = 1
			body.collision_mask = 0
			var cs := CollisionShape3D.new()
			var shape := ConcavePolygonShape3D.new()
			shape.backface_collision = true
			var clean := PackedVector3Array()
			var ti := 0
			while ti + 2 < all_tris.size():
				var ta := all_tris[ti]
				var tb := all_tris[ti + 1]
				var tc := all_tris[ti + 2]
				if (tb - ta).cross(tc - ta).length_squared() > 1e-6:
					clean.append(ta)
					clean.append(tb)
					clean.append(tc)
				ti += 3
			shape.set_faces(clean)
			cs.shape = shape
			body.add_child(cs)
			root.add_child(body)
		if not bcol.is_empty():
			var bb := StaticBody3D.new()
			bb.name = "BridgeCollider"
			bb.collision_layer = 1
			bb.collision_mask = 0
			var bcs := CollisionShape3D.new()
			var bshape := ConcavePolygonShape3D.new()
			bshape.backface_collision = true
			bshape.set_faces(bcol)
			bcs.shape = bshape
			bb.add_child(bcs)
			root.add_child(bb)
		if not bv.is_empty():
			var br := TileBuilder._make_mesh(bv, bn, bc, PackedVector2Array(), TileBuilder._vc_material())
			br.name = "BridgeParts"
			br.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(br)
		if not kv.is_empty():
			var kerbs := TileBuilder._make_mesh(kv, kn, kc, PackedVector2Array(), TileBuilder._vc_material())
			kerbs.name = "Kerbs"
			kerbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(kerbs)
		if not fv.is_empty():
			var foots := TileBuilder._make_mesh(fv, fn, fc, PackedVector2Array(), TileBuilder._vc_material())
			foots.name = "Footpaths"
			foots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(foots)
		if not pv.is_empty():
			var wet := TileBuilder._make_mesh(pv, pn, PackedColorArray(), PackedVector2Array(), TileBuilder._wet_material())
			wet.name = "WetPatches"
			wet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(wet)
		if not center_mark.is_empty() or not edge_mark.is_empty():
			var mark_mesh := ArrayMesh.new()
			if not center_mark.is_empty():
				TileBuilder._add_mark_surface(mark_mesh, center_mark, Color(0.93, 0.78, 0.16))
			if not edge_mark.is_empty():
				TileBuilder._add_mark_surface(mark_mesh, edge_mark, Color(0.88, 0.88, 0.84))
			var marks := MeshInstance3D.new()
			marks.name = "Markings"
			marks.mesh = mark_mesh
			marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(marks)
		return {"node": root, "roads": road_count, "segments": segment_count, "kerbs": kerb_count, "footpaths": foot_count, "puddles": puddle_count, "bridges": bridge_count, "triangles": tri_count, "collider_tris": all_tris.size() / 3, "bridge_profiles": bridge_profiles}

	func finish_async(tree: SceneTree, budget_usec: int) -> Dictionary:
		var slice_start := Time.get_ticks_usec()
		var root := Node3D.new()
		root.name = "Tile"
		var mesh := ArrayMesh.new()
		var surface_index := 0
		var all_tris := PackedVector3Array()
		for surface in TileBuilder.SURFACE_ORDER:
			if not buckets.has(surface):
				continue
			var b: Dictionary = buckets[surface]
			if b["verts"].is_empty():
				continue
			if not b["verts"].is_empty():
				all_tris.append_array(b["verts"])
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = b["verts"]
			arrays[Mesh.ARRAY_NORMAL] = b["normals"]
			arrays[Mesh.ARRAY_TEX_UV] = b["uvs"]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(surface_index, TileBuilder._surface_mat(str(surface)))
			surface_index += 1
			if tree != null and Time.get_ticks_usec() - slice_start > budget_usec:
				await tree.process_frame
				slice_start = Time.get_ticks_usec()
		var roads := MeshInstance3D.new()
		roads.name = "Roads"
		roads.mesh = mesh
		roads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(roads)
		if not all_tris.is_empty():
			var body := StaticBody3D.new()
			body.name = "RoadCollider"
			body.collision_layer = 1
			body.collision_mask = 0
			var cs := CollisionShape3D.new()
			var shape := ConcavePolygonShape3D.new()
			shape.backface_collision = true
			var clean := PackedVector3Array()
			var ti := 0
			while ti + 2 < all_tris.size():
				var ta := all_tris[ti]
				var tb := all_tris[ti + 1]
				var tc := all_tris[ti + 2]
				if (tb - ta).cross(tc - ta).length_squared() > 1e-6:
					clean.append(ta)
					clean.append(tb)
					clean.append(tc)
				ti += 3
				if (ti % 3000) == 0 and tree != null and Time.get_ticks_usec() - slice_start > budget_usec:
					await tree.process_frame
					slice_start = Time.get_ticks_usec()
			shape.set_faces(clean)
			cs.shape = shape
			body.add_child(cs)
			root.add_child(body)
		if not bcol.is_empty():
			var bb := StaticBody3D.new()
			bb.name = "BridgeCollider"
			bb.collision_layer = 1
			bb.collision_mask = 0
			var bcs := CollisionShape3D.new()
			var bshape := ConcavePolygonShape3D.new()
			bshape.backface_collision = true
			bshape.set_faces(bcol)
			bcs.shape = bshape
			bb.add_child(bcs)
			root.add_child(bb)
		if not bv.is_empty():
			var br := TileBuilder._make_mesh(bv, bn, bc, PackedVector2Array(), TileBuilder._vc_material())
			br.name = "BridgeParts"
			br.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(br)
		if not kv.is_empty():
			var kerbs := TileBuilder._make_mesh(kv, kn, kc, PackedVector2Array(), TileBuilder._vc_material())
			kerbs.name = "Kerbs"
			kerbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(kerbs)
		if not fv.is_empty():
			var foots := TileBuilder._make_mesh(fv, fn, fc, PackedVector2Array(), TileBuilder._vc_material())
			foots.name = "Footpaths"
			foots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(foots)
		if not pv.is_empty():
			var wet := TileBuilder._make_mesh(pv, pn, PackedColorArray(), PackedVector2Array(), TileBuilder._wet_material())
			wet.name = "WetPatches"
			wet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(wet)
		if not center_mark.is_empty() or not edge_mark.is_empty():
			var mark_mesh := ArrayMesh.new()
			if not center_mark.is_empty():
				TileBuilder._add_mark_surface(mark_mesh, center_mark, Color(0.93, 0.78, 0.16))
			if not edge_mark.is_empty():
				TileBuilder._add_mark_surface(mark_mesh, edge_mark, Color(0.88, 0.88, 0.84))
			var marks := MeshInstance3D.new()
			marks.name = "Markings"
			marks.mesh = mark_mesh
			marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(marks)
		return {"node": root, "roads": road_count, "segments": segment_count, "kerbs": kerb_count, "footpaths": foot_count, "puddles": puddle_count, "bridges": bridge_count, "triangles": tri_count, "collider_tris": all_tris.size() / 3, "bridge_profiles": bridge_profiles}

static func _bquad(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, normal: Vector3, col: Color) -> void:
	v.append(p0)
	v.append(p1)
	v.append(p2)
	v.append(p0)
	v.append(p2)
	v.append(p3)
	for k in 6:
		n.append(normal)
		c.append(col)
static func _vbox(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, center: Vector3, sx: float, sy: float, sz: float, col: Color) -> void:
	var x0 := center.x - sx * 0.5
	var x1 := center.x + sx * 0.5
	var y0 := center.y - sy * 0.5
	var y1 := center.y + sy * 0.5
	var z0 := center.z - sz * 0.5
	var z1 := center.z + sz * 0.5
	_bquad(v, n, c, Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(0, 0, 1), col)
	_bquad(v, n, c, Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(0, 0, -1), col)
	_bquad(v, n, c, Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(1, 0, 0), col)
	_bquad(v, n, c, Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(-1, 0, 0), col)
	_bquad(v, n, c, Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(0, 1, 0), col)
static func _tri(a: Vector3, b: Vector3, c: Vector3, out: PackedVector3Array) -> void:
	out.append(a)
	out.append(b)
	out.append(c)
static func _box_tris(out: PackedVector3Array, c: Vector3, sx: float, sy: float, sz: float) -> void:
	var x0 := c.x - sx * 0.5
	var x1 := c.x + sx * 0.5
	var y0 := c.y - sy * 0.5
	var y1 := c.y + sy * 0.5
	var z0 := c.z - sz * 0.5
	var z1 := c.z + sz * 0.5
	_tri(Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1), out)
	_tri(Vector3(x0, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), out)
	_tri(Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), out)
	_tri(Vector3(x1, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), out)
	_tri(Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), out)
	_tri(Vector3(x1, y0, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), out)
	_tri(Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), out)
	_tri(Vector3(x0, y0, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), out)
	_tri(Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3(x1, y1, z0), out)
	_tri(Vector3(x0, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y1, z1), out)
	_tri(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), out)
	_tri(Vector3(x0, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), out)
static func _add_bridge(bv: PackedVector3Array, bn: PackedVector3Array, bc: PackedColorArray, pts: PackedVector3Array, half: float, profile: Dictionary, tags: Dictionary, col: PackedVector3Array, ground_corridors: Array = []) -> void:
	var style := RoadShape.bridge_style(tags)
	var rail_col := BRIDGE_COL
	var rail_h := 1.25
	if style == "flyover":
		rail_col = FLYOVER_COL
		rail_h = 1.35
	elif style == "truss":
		rail_col = TRUSS_COL
		rail_h = 0.5
	# The bus body box starts about 1.25 m above the deck, so the solid rail
	# collider must reach above that height even when the rail looks lower.
	var col_h := 1.85
	var lines: Array = _edge_lines(pts, half + 0.16)
	var lside: PackedVector3Array = lines[0]
	var rside: PackedVector3Array = lines[1]
	var deck_from := float(profile["deck_from"])
	var deck_to := float(profile["deck_to"])
	var dist := 0.0
	var next_pillar := deck_from + 8.0
	var next_post := deck_from
	var up := Vector3.UP
	var down := Vector3.DOWN
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var seg := Vector2(b.x - a.x, b.z - a.z).length()
		if seg < 0.01:
			continue
		var mid := dist + seg * 0.5
		var on_deck := mid >= deck_from and mid <= deck_to
		var cx := (a.x + b.x) * 0.5
		var cz := (a.z + b.z) * 0.5
		var mid_y := (a.y + b.y) * 0.5
		var gy_mid := RoadShape.ground_y(cx, cz)
		var clearance := maxf(0.0, mid_y - gy_mid)
		var thickness := clampf(clearance - 0.02, 0.0, 1.05)
		var has_body := thickness > 0.10
		var slab_col := Color(rail_col.r * 0.84, rail_col.g * 0.84, rail_col.b * 0.84)
		for side in 2:
			var e0: Vector3 = lside[i] if side == 0 else rside[i]
			var e1: Vector3 = lside[i + 1] if side == 0 else rside[i + 1]
			var y_top := rail_h
			if style == "truss":
				y_top = 1.0
			var dir := Vector3(b.x - a.x, 0.0, b.z - a.z)
			var dl := dir.length()
			if dl < 0.001:
				continue
			var nx := -dir.z / dl
			var nz := dir.x / dl
			var inw := Vector3(-nx, 0.0, -nz) if side == 0 else Vector3(nx, 0.0, nz)
			var outw := -inw
			var p0 := e0
			var p1 := e1
			var c2 := Color(rail_col.r * 0.9, rail_col.g * 0.9, rail_col.b * 0.9)
			_bquad(bv, bn, bc, Vector3(p0.x, p0.y, p0.z), Vector3(p0.x, p0.y + y_top, p0.z), Vector3(p1.x, p1.y + y_top, p1.z), Vector3(p1.x, p1.y, p1.z), inw, rail_col)
			_bquad(bv, bn, bc, Vector3(p0.x, p0.y, p0.z), Vector3(p0.x, p0.y + y_top, p0.z), Vector3(p0.x + outw.x * 0.30, p0.y + y_top, p0.z + outw.z * 0.30), Vector3(p0.x + outw.x * 0.30, p0.y, p0.z + outw.z * 0.30), outw, c2)
			_bquad(bv, bn, bc, Vector3(p0.x, p0.y, p0.z), Vector3(p1.x, p1.y, p1.z), Vector3(p1.x + outw.x * 0.30, p1.y, p1.z + outw.z * 0.30), Vector3(p0.x + outw.x * 0.30, p0.y, p0.z + outw.z * 0.30), outw, c2)
			_bquad(bv, bn, bc, Vector3(p0.x, p0.y + y_top, p0.z), Vector3(p0.x + outw.x * 0.30, p0.y + y_top, p0.z + outw.z * 0.30), Vector3(p1.x + outw.x * 0.30, p1.y + y_top, p1.z + outw.z * 0.30), Vector3(p1.x, p1.y + y_top, p1.z), up, c2)
			_tri(Vector3(p0.x, p0.y, p0.z), Vector3(p0.x, p0.y + col_h, p0.z), Vector3(p1.x, p1.y + col_h, p1.z), col)
			_tri(Vector3(p0.x, p0.y, p0.z), Vector3(p1.x, p1.y + col_h, p1.z), Vector3(p1.x, p1.y, p1.z), col)
			if has_body:
				_bquad(bv, bn, bc, Vector3(p0.x, p0.y - thickness, p0.z), Vector3(p0.x, p0.y, p0.z), Vector3(p1.x, p1.y, p1.z), Vector3(p1.x, p1.y - thickness, p1.z), inw, slab_col)
		if has_body:
			var l0: Vector3 = lside[i]
			var l1: Vector3 = lside[i + 1]
			var r0: Vector3 = rside[i]
			var r1: Vector3 = rside[i + 1]
			_bquad(bv, bn, bc, Vector3(l0.x, l0.y - thickness, l0.z), Vector3(l1.x, l1.y - thickness, l1.z), Vector3(r1.x, r1.y - thickness, r1.z), Vector3(r0.x, r0.y - thickness, r0.z), down, slab_col)
		if on_deck and style == "truss":
			if dist >= next_post:
				next_post = dist + 6.0
				for side in 2:
					var ep: Vector3 = lside[i] if side == 0 else rside[i]
					_vbox(bv, bn, bc, ep + Vector3(0.0, 2.6, 0.0), 0.26, 4.2, 0.26, TRUSS_COL)
					_box_tris(col, ep + Vector3(0.0, 2.6, 0.0), 0.26, 4.2, 0.26)
			for side in 2:
				var q0: Vector3 = lside[i] if side == 0 else rside[i]
				var q1: Vector3 = lside[i + 1] if side == 0 else rside[i + 1]
				var top0 := Vector3(q0.x, q0.y + 4.6, q0.z)
				var top1 := Vector3(q1.x, q1.y + 4.6, q1.z)
				var dl2 := Vector2(top1.x - top0.x, top1.z - top0.z).length()
				if dl2 > 0.01:
					var mx := (top0.x + top1.x) * 0.5
					var mz := (top0.z + top1.z) * 0.5
					var my := (top0.y + top1.y) * 0.5
					var yaw := atan2(top1.x - top0.x, top1.z - top0.z)
					_vbox_rot(bv, bn, bc, Vector3(mx, my, mz), 0.30, 0.42, dl2 + 0.2, yaw, TRUSS_COL)
		if on_deck and dist >= next_pillar:
			next_pillar = dist + 22.0
			var bottom_y := mid_y - maxf(0.55, thickness)
			var cap_h := 0.45
			var gy := RoadShape.ground_y(cx, cz)
			var ph := bottom_y - cap_h - gy
			if ph > 0.6:
				var pw := 1.15 if style != "flyover" else 1.35
				var pdir := Vector3(b.x - a.x, 0.0, b.z - a.z)
				var pdir_len := pdir.length()
				var perp := Vector3(-pdir.z / maxf(pdir_len, 0.001), 0.0, pdir.x / maxf(pdir_len, 0.001))
				var yaw := atan2(pdir.x, pdir.z)
				var placed := false
				var centre := Vector3(cx, 0.0, cz)
				if not _hits_road(centre, pw * 0.5 + 0.35, ground_corridors):
					_pillar_col(bv, bn, bc, col, cx, gy, cz, ph, pw)
					_vbox_rot(bv, bn, bc, Vector3(cx, bottom_y - cap_h * 0.5, cz), (half + 0.35) * 2.0, cap_h, 1.05, yaw, PILLAR_COL)
					placed = true
				else:
					# The column would stand in the lane of the ground road below.
					# Use a portal frame with columns at the deck edges, or move
					# the column sideways until it is beside the ground road.
					var edge_off := maxf(0.0, half - pw * 0.5 - 0.2)
					var p_pos := centre + perp * edge_off
					var p_neg := centre - perp * edge_off
					if edge_off > pw * 0.5 and not _hits_road(p_pos, pw * 0.5 + 0.3, ground_corridors) and not _hits_road(p_neg, pw * 0.5 + 0.3, ground_corridors):
						_pillar_col(bv, bn, bc, col, p_pos.x, gy, p_pos.z, ph, pw)
						_pillar_col(bv, bn, bc, col, p_neg.x, gy, p_neg.z, ph, pw)
						_vbox_rot(bv, bn, bc, Vector3(cx, bottom_y - cap_h * 0.5, cz), edge_off * 2.0 + pw + 0.3, cap_h, 1.05, yaw, PILLAR_COL)
						placed = true
					else:
						var step := 1.0
						while step <= half and not placed:
							for sign_off in [1.0, -1.0]:
								var off := edge_off * 0.0 + step
								var cand := centre + perp * (off * float(sign_off))
								if off <= half - pw * 0.3 and not _hits_road(cand, pw * 0.5 + 0.3, ground_corridors):
									_pillar_col(bv, bn, bc, col, cand.x, gy, cand.z, ph, pw)
									_vbox_rot(bv, bn, bc, Vector3(cx, bottom_y - cap_h * 0.5, cz), (half + 0.35) * 2.0, cap_h, 1.05, yaw, PILLAR_COL)
									placed = true
									break
							step += 1.0
					# No clear position under the deck: skip this pillar station.
		dist += seg
static func _vbox_rot(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, center: Vector3, sx: float, sy: float, sz: float, yaw: float, col: Color) -> void:
	var cs := cos(yaw)
	var sn := sin(yaw)
	var tmpv := PackedVector3Array()
	var tmpn := PackedVector3Array()
	var tmpc := PackedColorArray()
	_vbox(tmpv, tmpn, tmpc, Vector3.ZERO, sx, sy, sz, col)
	for i in tmpv.size():
		var p := tmpv[i]
		tmpv[i] = Vector3(center.x + p.x * cs + p.z * sn, center.y + p.y, center.z - p.x * sn + p.z * cs)
		var nn := tmpn[i]
		tmpn[i] = Vector3(nn.x * cs + nn.z * sn, nn.y, -nn.x * sn + nn.z * cs)
	v.append_array(tmpv)
	n.append_array(tmpn)
	c.append_array(tmpc)

static func _pillar_col(bv: PackedVector3Array, bn: PackedVector3Array, bc: PackedColorArray, col: PackedVector3Array, x: float, gy: float, z: float, ph: float, pw: float) -> void:
	var center := Vector3(x, gy + ph * 0.5, z)
	_vbox(bv, bn, bc, center, pw, ph, pw, PILLAR_COL)
	_box_tris(col, center, pw, ph, pw)

## Ground road corridors (centre line + half width) used to keep pillars out of
## driving lanes and to stand foot-overbridge columns beside the road.
static func _ground_corridors(features: Array, context_features: Array) -> Array:
	var out: Array = []
	for source in [context_features, features]:
		for feature in source:
			if not (feature is Dictionary):
				continue
			var tags = feature.get("tags", {})
			if not (tags is Dictionary) or RoadShape.is_bridge(tags) or not RoadShape.is_ground_profile_road(tags):
				continue
			var geometry: Array = feature.get("geometry", [])
			if geometry.size() < 2:
				continue
			var pts := RoadShape.ground_pts(geometry)
			var half := Geo.road_width(tags) * 0.5
			for i in range(pts.size() - 1):
				out.append({"a": Vector2(pts[i].x, pts[i].z), "b": Vector2(pts[i + 1].x, pts[i + 1].z), "half": half})
	return out

static func _hits_road(pos: Vector3, radius: float, corridors: Array) -> bool:
	var p := Vector2(pos.x, pos.z)
	for c in corridors:
		var a: Vector2 = c["a"]
		var b: Vector2 = c["b"]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		if p.distance_to(a + ab * t) <= float(c["half"]) + radius:
			return true
	return false

static func _foot_rail(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, p0: Vector3, p1: Vector3, col: Color) -> void:
	var dir := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
	var dl := dir.length()
	if dl < 0.01:
		return
	var nrm := Vector3(-dir.z / dl, 0.0, dir.x / dl)
	var h := 0.95
	var a := p0
	var b := p1
	var a_top := Vector3(p0.x, p0.y + h, p0.z)
	var b_top := Vector3(p1.x, p1.y + h, p1.z)
	v.append(a)
	v.append(a_top)
	v.append(b_top)
	v.append(a)
	v.append(b_top)
	v.append(b)
	for k in 6:
		n.append(nrm)
		c.append(col)

static func _foot_pillars(bv: PackedVector3Array, bn: PackedVector3Array, bc: PackedColorArray, col: PackedVector3Array, pts: PackedVector3Array, corridors: Array) -> void:
	var dist := 0.0
	var next_col := 10.0
	var total := 0.0
	for i in range(pts.size() - 1):
		total += Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var seg := Vector2(b.x - a.x, b.z - a.z).length()
		if seg < 0.01:
			continue
		if dist + seg * 0.5 >= next_col and dist + seg * 0.5 < total - 4.0:
			next_col = dist + seg * 0.5 + 12.0
			var mid := Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, (a.z + b.z) * 0.5)
			if mid.y - RoadShape.ground_y(mid.x, mid.z) > 1.2:
				var dir := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
				var perp := Vector3(-dir.z, 0.0, dir.x)
				var gy := RoadShape.ground_y(mid.x, mid.z)
				var ph := mid.y - gy
				var pw := 0.42
				var offsets := [0.0, 1.5, -1.5, 2.6, -2.6]
				for off in offsets:
					var cand := Vector3(mid.x + perp.x * float(off), 0.0, mid.z + perp.z * float(off))
					if not _hits_road(cand, pw * 0.5 + 0.3, corridors):
						_pillar_col(bv, bn, bc, col, cand.x, gy, cand.z, ph, pw)
						break
		dist += seg
