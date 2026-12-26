class_name TileBuilder
extends "res://scripts/tile_builder_base.gd"
## Turns the features of one OSM tile into a road mesh: one surface per road
## surface type with a generated grain / patch texture (no image files), cheap
## road markings, kerb stones, footpaths where the OSM data has them, and a few
## dark wet-looking patches on paved roads.


static func build(features: Array) -> Dictionary:
	var buckets := {}
	var center_mark := PackedVector3Array()
	var edge_mark := PackedVector3Array()
	var kv := PackedVector3Array()
	var kn := PackedVector3Array()
	var kc := PackedColorArray()
	var fv := PackedVector3Array()
	var fn := PackedVector3Array()
	var fc := PackedColorArray()
	var pv := PackedVector3Array()
	var pn := PackedVector3Array()
	var road_count := 0
	var segment_count := 0
	var kerb_count := 0
	var foot_count := 0
	var puddle_count := 0

	for feature in features:
		if not (feature is Dictionary):
			continue
		var tags = feature.get("tags", {})
		if not (tags is Dictionary):
			continue
		var highway := str(tags.get("highway", ""))
		if FOOT_CLASSES.has(highway):
			# Separate footpath / pedestrian way from OSM.
			var g2: Array = feature.get("geometry", [])
			if g2.size() < 2:
				continue
			var fp := _polyline(g2, _elevation(tags))
			if fp.size() < 2:
				continue
			var fl: Array = _edge_lines(fp, 0.9)
			var lf: PackedVector3Array = fl[0]
			var rf: PackedVector3Array = fl[1]
			var acc2 := 0.0
			for i in fp.size() - 1:
				var seg_l2 := Vector2(fp[i + 1].x - fp[i].x, fp[i + 1].z - fp[i].z).length()
				var c2 := _block_color(FOOT_COLOR, absi(hash("%d_%d_%d" % [int(fp[i].x), int(fp[i].z), int(acc2 / 2.0)])), 0.07)
				_emit_strip(fv, fn, fc, lf[i], rf[i], lf[i + 1], rf[i + 1], c2)
				acc2 += seg_l2
				foot_count += 1
			continue
		if not ROAD_CLASSES.has(highway):
			continue
		var geometry: Array = feature.get("geometry", [])
		if geometry.size() < 2:
			continue
		road_count += 1
		var surface := Geo.classify_surface(tags)
		var half := Geo.road_width(tags) * 0.5
		var y := _elevation(tags)
		var pts := _polyline(geometry, y)
		if pts.size() < 2:
			continue
		var ribbon := _ribbon(pts, half)
		var verts: PackedVector3Array = ribbon[0]
		if verts.is_empty():
			continue
		if not buckets.has(surface):
			buckets[surface] = {"verts": PackedVector3Array(), "normals": PackedVector3Array(), "uvs": PackedVector2Array()}
		var bucket: Dictionary = buckets[surface]
		bucket["verts"].append_array(verts)
		bucket["normals"].append_array(ribbon[1])
		bucket["uvs"].append_array(ribbon[2])
		segment_count += int(ribbon[3])

		# Road markings: only on paved roads, never on tracks or mud.
		var kind := _marking_kind(highway, surface, half)
		if kind >= 1:
			_add_line(center_mark, pts, 0.0, 0.16, 0.03, 3.5, 5.5)
			if kind >= 2 and half >= 3.2:
				var edge_off := half - 0.45
				_add_line(edge_mark, pts, edge_off, 0.13, 0.03, 0.0, 0.0)
				_add_line(edge_mark, pts, -edge_off, 0.13, 0.03, 0.0, 0.0)

		# Kerb stones on both sides of paved roads, footpaths from sidewalk tags.
		var paved := surface == "asphalt" or surface == "concrete" or surface == "brick"
		if paved and (MAJOR_ROADS.has(highway) or MINOR_ROADS.has(highway)):
			_add_kerbs(kv, kn, kc, pts, half, y)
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
					_add_footpath(fv, fn, fc, pts, half, y, float(sd))
					foot_count += pts.size() - 1

		# Dark wet-looking patches on asphalt and concrete.
		if (surface == "asphalt" or surface == "concrete") and puddle_count < 36:
			puddle_count += _add_puddles(pv, pn, pts, half, y)

	var root := Node3D.new()
	root.name = "Tile"

	var mesh := ArrayMesh.new()
	var surface_index := 0
	for surface in SURFACE_ORDER:
		if not buckets.has(surface):
			continue
		var b: Dictionary = buckets[surface]
		if b["verts"].is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = b["verts"]
		arrays[Mesh.ARRAY_NORMAL] = b["normals"]
		arrays[Mesh.ARRAY_TEX_UV] = b["uvs"]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(surface_index, _surface_mat(surface))
		surface_index += 1

	var roads := MeshInstance3D.new()
	roads.name = "Roads"
	roads.mesh = mesh
	roads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(roads)

	if not kv.is_empty():
		var kerbs := _make_mesh(kv, kn, kc, PackedVector2Array(), _vc_material())
		kerbs.name = "Kerbs"
		kerbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(kerbs)
	if not fv.is_empty():
		var foots := _make_mesh(fv, fn, fc, PackedVector2Array(), _vc_material())
		foots.name = "Footpaths"
		foots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(foots)
	if not pv.is_empty():
		var wet := _make_mesh(pv, pn, PackedColorArray(), PackedVector2Array(), _wet_material())
		wet.name = "WetPatches"
		wet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(wet)

	if not center_mark.is_empty() or not edge_mark.is_empty():
		var mark_mesh := ArrayMesh.new()
		if not center_mark.is_empty():
			_add_mark_surface(mark_mesh, center_mark, Color(0.93, 0.78, 0.16))
		if not edge_mark.is_empty():
			_add_mark_surface(mark_mesh, edge_mark, Color(0.88, 0.88, 0.84))
		var marks := MeshInstance3D.new()
		marks.name = "Markings"
		marks.mesh = mark_mesh
		marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(marks)

	return {"node": root, "roads": road_count, "segments": segment_count, "kerbs": kerb_count, "footpaths": foot_count, "puddles": puddle_count}
