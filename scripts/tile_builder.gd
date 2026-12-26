class_name TileBuilder
extends RefCounted
## Turns the features of one OSM tile into a single road mesh (one surface per
## road surface type, coloured by real OSM surface tags).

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

	var node := MeshInstance3D.new()
	node.name = "Roads"
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return {"node": node, "roads": road_count, "segments": segment_count}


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
