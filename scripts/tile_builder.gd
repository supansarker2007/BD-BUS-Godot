class_name TileBuilder
extends RefCounted
## Turns the features of one OSM tile into a road mesh (one surface per
## road surface type, coloured by real OSM surface tags) plus cheap road
## markings (dashed centre line and solid edge lines on paved roads).

const ROAD_CLASSES := {
	"motorway": true, "trunk": true, "primary": true, "secondary": true, "tertiary": true,
	"motorway_link": true, "trunk_link": true, "primary_link": true, "secondary_link": true, "tertiary_link": true,
	"unclassified": true, "residential": true, "living_street": true, "service": true, "road": true,
	"track": true, "construction": true,
}

const DRIVABLE := {
	"motorway": true, "trunk": true, "primary": true, "secondary": true, "tertiary": true,
	"motorway_link": true, "trunk_link": true, "primary_link": true, "secondary_link": true, "tertiary_link": true,
	"unclassified": true, "residential": true, "living_street": true, "service": true, "road": true, "track": true,
}

const MAJOR_ROADS := {
	"motorway": true, "motorway_link": true, "trunk": true, "trunk_link": true,
	"primary": true, "primary_link": true, "secondary": true, "secondary_link": true,
	"tertiary": true, "tertiary_link": true,
}

const MINOR_ROADS := {
	"unclassified": true, "residential": true, "living_street": true, "road": true,
}

const SURFACE_COLORS := {
	"asphalt": Color(0.17, 0.18, 0.20),
	"broken": Color(0.27, 0.26, 0.24),
	"concrete": Color(0.52, 0.52, 0.50),
	"brick": Color(0.56, 0.33, 0.22),
	"gravel": Color(0.50, 0.47, 0.40),
	"dirt": Color(0.55, 0.44, 0.28),
	"mud": Color(0.34, 0.27, 0.18),
	"construction": Color(0.42, 0.37, 0.28),
}

const SURFACE_ORDER := ["dirt", "gravel", "mud", "construction", "brick", "concrete", "broken", "asphalt"]


static func build(features: Array) -> Dictionary:
	var buckets := {}
	var center_mark := PackedVector3Array()
	var edge_mark := PackedVector3Array()
	var road_count := 0
	var segment_count := 0
	for feature in features:
		if not (feature is Dictionary):
			continue
		var tags = feature.get("tags", {})
		if not (tags is Dictionary):
			continue
		var highway := str(tags.get("highway", ""))
		if not ROAD_CLASSES.has(highway):
			continue
		var geometry: Array = feature.get("geometry", [])
		if geometry.size() < 2:
			continue
		road_count += 1
		var surface := Geo.classify_surface(tags)
		var half := Geo.road_width(tags) * 0.5
		var y := _elevation(tags)
		var pts := PackedVector3Array()
		pts.resize(geometry.size())
		var ok := true
		for i in geometry.size():
			var g = geometry[i]
			if not (g is Dictionary):
				ok = false
				break
			var p := Geo.geo_to_world(float(g.get("lat", 0.0)), float(g.get("lon", 0.0)))
			p.y = y
			pts[i] = p
		if not ok:
			continue
		var ribbon := _ribbon(pts, half)
		var verts: PackedVector3Array = ribbon[0]
		if verts.is_empty():
			continue
		if not buckets.has(surface):
			buckets[surface] = {"verts": PackedVector3Array(), "normals": PackedVector3Array()}
		var bucket: Dictionary = buckets[surface]
		bucket["verts"].append_array(verts)
		bucket["normals"].append_array(ribbon[1])
		segment_count += int(ribbon[2])

		# Road markings: only on paved roads, never on tracks or mud.
		var kind := _marking_kind(highway, surface, half)
		if kind >= 1:
			_add_line(center_mark, pts, 0.0, 0.16, 0.03, 3.5, 5.5)
			if kind >= 2 and half >= 3.2:
				var edge_off := half - 0.45
				_add_line(edge_mark, pts, edge_off, 0.13, 0.03, 0.0, 0.0)
				_add_line(edge_mark, pts, -edge_off, 0.13, 0.03, 0.0, 0.0)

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
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = SURFACE_COLORS[surface]
		mat.roughness = 0.94
		mat.metallic = 0.0
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.surface_set_material(surface_index, mat)
		surface_index += 1

	var roads := MeshInstance3D.new()
	roads.name = "Roads"
	roads.mesh = mesh
	roads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(roads)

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

	return {"node": root, "roads": road_count, "segments": segment_count}


static func _add_mark_surface(mesh: ArrayMesh, verts: PackedVector3Array, color: Color) -> void:
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	mat.metallic = 0.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


## 0 = no markings, 1 = centre line only, 2 = centre line + edge lines.
static func _marking_kind(highway: String, surface: String, half: float) -> int:
	if surface != "asphalt" and surface != "concrete":
		return 0
	if MAJOR_ROADS.has(highway):
		return 2
	if MINOR_ROADS.has(highway) and half >= 2.6:
		return 1
	return 0


## Adds a line strip (solid when dash <= 0) offset sideways from the road centre.
static func _add_line(verts: PackedVector3Array, pts: PackedVector3Array, offset: float, width: float, lift: float, dash: float, gap: float) -> void:
	var n := pts.size()
	if n < 2:
		return
	var dist := 0.0
	for i in n - 1:
		var a := pts[i]
		var b := pts[i + 1]
		a.y += lift
		b.y += lift
		var dx := b.x - a.x
		var dz := b.z - a.z
		var seg_len := sqrt(dx * dx + dz * dz)
		if seg_len < 0.01:
			continue
		var dir := Vector3(dx / seg_len, 0.0, dz / seg_len)
		var perp := Vector3(-dir.z, 0.0, dir.x)
		if dash <= 0.0:
			_emit_mark_quad(verts, a + perp * offset, b + perp * offset, perp, width)
		else:
			var period := dash + gap
			var t := 0.0
			while t < seg_len - 0.001:
				var phase := fposmod(dist + t, period)
				if phase < dash:
					var run := minf(dash - phase, seg_len - t)
					if run > 0.05:
						var p0 := a + dir * t + perp * offset
						var p1 := a + dir * (t + run) + perp * offset
						_emit_mark_quad(verts, p0, p1, perp, width)
					t += run
				else:
					t += minf(period - phase, seg_len - t)
		dist += seg_len


static func _emit_mark_quad(verts: PackedVector3Array, p0: Vector3, p1: Vector3, perp: Vector3, width: float) -> void:
	var h := perp * (width * 0.5)
	var l0 := p0 + h
	var r0 := p0 - h
	var l1 := p1 + h
	var r1 := p1 - h
	verts.append(l0)
	verts.append(r0)
	verts.append(l1)
	verts.append(r0)
	verts.append(r1)
	verts.append(l1)


static func _elevation(tags: Dictionary) -> float:
	var highway := str(tags.get("highway", ""))
	var y := 0.06
	match highway:
		"motorway", "motorway_link":
			y = 0.12
		"trunk", "trunk_link":
			y = 0.11
		"primary", "primary_link":
			y = 0.105
		"secondary", "secondary_link":
			y = 0.10
		"tertiary", "tertiary_link":
			y = 0.09
	var layer_text := str(tags.get("layer", "0")).strip_edges()
	var layer := layer_text.to_int() if layer_text.is_valid_int() else 0
	if layer > 0:
		y += float(mini(layer, 3)) * 2.5
	var bridge := str(tags.get("bridge", "")).strip_edges().to_lower()
	if bridge != "" and bridge != "no":
		y += 0.35
	return y


## Builds a flat road ribbon (left/right edge vertices) along a polyline.
static func _ribbon(pts: PackedVector3Array, half: float) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var n := pts.size()
	if n < 2:
		return [verts, normals, 0]
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	left.resize(n)
	right.resize(n)
	for i in n:
		var a := Vector3.ZERO
		var b := Vector3.ZERO
		if i > 0:
			a = pts[i] - pts[i - 1]
			a.y = 0.0
		if i < n - 1:
			b = pts[i + 1] - pts[i]
			b.y = 0.0
		var dir_in := a.normalized() if a.length() > 0.0001 else Vector3.ZERO
		var dir_out := b.normalized() if b.length() > 0.0001 else Vector3.ZERO
		var tangent := dir_in + dir_out
		if tangent.length() < 0.0001:
			tangent = dir_in if dir_in.length() > 0.0001 else dir_out
		if tangent.length() < 0.0001:
			tangent = Vector3(0.0, 0.0, -1.0)
		tangent = tangent.normalized()
		var perp := Vector3(-tangent.z, 0.0, tangent.x)
		var miter := 1.0
		if dir_in != Vector3.ZERO:
			var perp_in := Vector3(-dir_in.z, 0.0, dir_in.x)
			miter = clampf(1.0 / maxf(0.35, perp.dot(perp_in)), 1.0, 2.4)
		var off := perp * half * miter
		left[i] = pts[i] + off
		right[i] = pts[i] - off
	var segs := 0
	for i in n - 1:
		var l0 := left[i]
		var r0 := right[i]
		var l1 := left[i + 1]
		var r1 := right[i + 1]
		verts.append(l0)
		verts.append(r0)
		verts.append(l1)
		verts.append(r0)
		verts.append(r1)
		verts.append(l1)
		for k in 6:
			normals.append(Vector3.UP)
		segs += 1
	return [verts, normals, segs]
