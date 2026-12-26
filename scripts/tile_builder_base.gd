extends RefCounted
## Shared data and helpers for the tile builder (see tile_builder.gd):
## generated grain / patch texture per road surface (no image files), kerb
## stones, footpaths where OSM has them, wet-looking patches and markings.
## Generated texture recipe per surface: base colour, grain strength, dark
## patch strength, pattern and roughness.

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

const FOOT_CLASSES := {"footway": true, "pedestrian": true, "path": true, "steps": true}

const SURFACE_ORDER := ["dirt", "gravel", "mud", "construction", "brick", "concrete", "broken", "asphalt"]

const TEX_PARAMS := {
	"asphalt": {"base": Color(0.20, 0.21, 0.235), "grain": 0.07, "patch": 0.40, "pattern": "plain", "rough": 0.76},
	"concrete": {"base": Color(0.55, 0.55, 0.52), "grain": 0.05, "patch": 0.16, "pattern": "concrete", "rough": 0.88},
	"brick": {"base": Color(0.56, 0.33, 0.23), "grain": 0.05, "patch": 0.08, "pattern": "brick", "rough": 0.86},
	"broken": {"base": Color(0.30, 0.29, 0.27), "grain": 0.09, "patch": 0.28, "pattern": "broken", "rough": 0.90},
	"gravel": {"base": Color(0.52, 0.49, 0.42), "grain": 0.10, "patch": 0.10, "pattern": "gravel", "rough": 0.95},
	"dirt": {"base": Color(0.56, 0.45, 0.29), "grain": 0.07, "patch": 0.14, "pattern": "plain", "rough": 0.97},
	"mud": {"base": Color(0.33, 0.26, 0.17), "grain": 0.07, "patch": 0.34, "pattern": "plain", "rough": 0.55},
	"construction": {"base": Color(0.46, 0.40, 0.30), "grain": 0.08, "patch": 0.18, "pattern": "plain", "rough": 0.96},
}

const TEX_SIZE := 64
const KERB_COLOR := Color(0.70, 0.70, 0.67)
const FOOT_COLOR := Color(0.62, 0.58, 0.52)

static var _tex_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _wet: StandardMaterial3D = null
static var _vc_mat: StandardMaterial3D = null


static func _blob(fx: float, fy: float, cx: float, cy: float, r: float) -> float:
	var dx := fx - cx
	var dy := fy - cy
	if dx > 0.5:
		dx -= 1.0
	elif dx < -0.5:
		dx += 1.0
	if dy > 0.5:
		dy -= 1.0
	elif dy < -0.5:
		dy += 1.0
	var d := sqrt(dx * dx + dy * dy)
	var t := clampf((r - d) / r, 0.0, 1.0)
	return t * t


static func _surface_tex(surface: String) -> ImageTexture:
	if _tex_cache.has(surface):
		return _tex_cache[surface]
	var p: Dictionary = TEX_PARAMS.get(surface, TEX_PARAMS["asphalt"])
	var base: Color = p["base"]
	var grain: float = p["grain"]
	var patch: float = p["patch"]
	var pattern: String = p["pattern"]
	var img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("bd-bus|" + surface)
	for y in TEX_SIZE:
		for x in TEX_SIZE:
			var v := 1.0 + rng.randf_range(-grain, grain)
			var fx := (float(x) + 0.5) / float(TEX_SIZE)
			var fy := (float(y) + 0.5) / float(TEX_SIZE)
			if patch > 0.0:
				var b := _blob(fx, fy, 0.25, 0.30, 0.28)
				b = maxf(b, _blob(fx, fy, 0.72, 0.70, 0.24))
				b = maxf(b, _blob(fx, fy, 0.50, 0.05, 0.16))
				v -= b * patch
			match pattern:
				"brick":
					var row := int(y / 8)
					var off := (row % 2) * 8
					var bx := (x + off) % 16
					if y % 8 == 0 or bx == 0:
						v *= 0.70
					var bh := absi(hash("b|%d|%d" % [row, (x + off) / 16])) % 100
					v *= 0.90 + float(bh) * 0.002
				"concrete":
					if x % 32 == 0 or y % 32 == 0:
						v *= 0.86
				"gravel":
					v += rng.randf_range(-0.09, 0.09)
				"broken":
					if absi(x - y) % 23 == 0 or absi(x + y - 64) % 29 == 0:
						v *= 0.72
			var c := Color(clampf(base.r * v, 0.0, 1.0), clampf(base.g * v, 0.0, 1.0), clampf(base.b * v, 0.0, 1.0))
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[surface] = tex
	return tex


static func _surface_mat(surface: String) -> StandardMaterial3D:
	if _mat_cache.has(surface):
		return _mat_cache[surface]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.albedo_texture = _surface_tex(surface)
	mat.texture_repeat = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.roughness = float(TEX_PARAMS[surface]["rough"]) if TEX_PARAMS.has(surface) else 0.9
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_cache[surface] = mat
	return mat


## Smooth dark wet patches catch the sun and the headlights.
static func _wet_material() -> StandardMaterial3D:
	if _wet == null:
		_wet = StandardMaterial3D.new()
		_wet.albedo_color = Color(0.09, 0.10, 0.13)
		_wet.roughness = 0.06
		_wet.metallic = 0.35
		_wet.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _wet


static func _vc_material() -> StandardMaterial3D:
	if _vc_mat == null:
		_vc_mat = StandardMaterial3D.new()
		_vc_mat.vertex_color_use_as_albedo = true
		_vc_mat.roughness = 0.90
		_vc_mat.metallic = 0.0
		_vc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _vc_mat


static func _block_color(base: Color, h: int, amount: float) -> Color:
	var v := 1.0 - amount + float(h % 100) * (amount * 2.0 / 100.0)
	return Color(clampf(base.r * v, 0.0, 1.0), clampf(base.g * v, 0.0, 1.0), clampf(base.b * v, 0.0, 1.0))


static func _make_mesh(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, mat: Material) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	if not c.is_empty():
		arrays[Mesh.ARRAY_COLOR] = c
	if not uv.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uv
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = mat
	return mi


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


static func _polyline(geometry: Array, y: float) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for g in geometry:
		if not (g is Dictionary):
			return PackedVector3Array()
		var p := Geo.geo_to_world(float(g.get("lat", 0.0)), float(g.get("lon", 0.0)))
		p.y = y
		pts.append(p)
	return pts


## Left and right edge lines of a polyline at the given half width, with miter.
static func _edge_lines(pts: PackedVector3Array, half: float) -> Array:
	var n := pts.size()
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
	return [left, right]


## Flat road ribbon with UVs: U across the road, V along it (one repeat = 3 m).
static func _ribbon(pts: PackedVector3Array, half: float) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var n := pts.size()
	if n < 2:
		return [verts, normals, uvs, 0]
	var lines: Array = _edge_lines(pts, half)
	var left: PackedVector3Array = lines[0]
	var right: PackedVector3Array = lines[1]
	var u1 := (2.0 * half) / 3.0
	var dist := 0.0
	var segs := 0
	for i in n - 1:
		var l0 := left[i]
		var r0 := right[i]
		var l1 := left[i + 1]
		var r1 := right[i + 1]
		var seg_len := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
		var v0 := dist / 3.0
		var v1 := (dist + seg_len) / 3.0
		verts.append(l0)
		verts.append(r0)
		verts.append(l1)
		verts.append(r0)
		verts.append(r1)
		verts.append(l1)
		uvs.append(Vector2(0.0, v0))
		uvs.append(Vector2(u1, v0))
		uvs.append(Vector2(0.0, v1))
		uvs.append(Vector2(u1, v0))
		uvs.append(Vector2(u1, v1))
		uvs.append(Vector2(0.0, v1))
		for k in 6:
			normals.append(Vector3.UP)
		dist += seg_len
		segs += 1
	return [verts, normals, uvs, segs]


static func _emit_strip(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, l0: Vector3, r0: Vector3, l1: Vector3, r1: Vector3, col: Color) -> void:
	v.append(l0)
	v.append(r0)
	v.append(r1)
	v.append(l0)
	v.append(r1)
	v.append(l1)
	for k in 6:
		n.append(Vector3.UP)
		c.append(col)


## Kerb stones: a 0.26 m strip on both road edges, raised 0.14 m, with
## alternating light and dark stone blocks.
static func _add_kerbs(kv: PackedVector3Array, kn: PackedVector3Array, kc: PackedColorArray, pts: PackedVector3Array, half: float, y: float) -> void:
	var lines_in: Array = _edge_lines(pts, half)
	var lines_out: Array = _edge_lines(pts, half + 0.26)
	for side in 2:
		var inner: PackedVector3Array = lines_in[side]
		var outer: PackedVector3Array = lines_out[side]
		var acc := 0.0
		for i in pts.size() - 1:
			var seg_len := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
			var blk := int((acc + seg_len * 0.5) / 1.4)
			var col := _block_color(KERB_COLOR, absi(hash("%d_%d_%d_%d" % [side, int(pts[i].x), int(pts[i].z), blk])), 0.10)
			# Top strip.
			_emit_strip(kv, kn, kc, inner[i] + Vector3(0, 0.14, 0), outer[i] + Vector3(0, 0.14, 0), inner[i + 1] + Vector3(0, 0.14, 0), outer[i + 1] + Vector3(0, 0.14, 0), col)
			# Inner vertical face (towards the road centre).
			var dx := pts[i + 1].x - pts[i].x
			var dz := pts[i + 1].z - pts[i].z
			var sl := sqrt(dx * dx + dz * dz)
			if sl > 0.01:
				var perp := Vector3(-dz / sl, 0.0, dx / sl)
				# perp points to the left (side 0); the face normal points to the road.
				var nrm := -perp if side == 0 else perp
				var face_col := Color(col.r * 0.82, col.g * 0.82, col.b * 0.82)
				var a0 := inner[i] + Vector3(0, 0.0, 0)
				var a1 := inner[i] + Vector3(0, 0.14, 0)
				var b0 := inner[i + 1] + Vector3(0, 0.0, 0)
				var b1 := inner[i + 1] + Vector3(0, 0.14, 0)
				kv.append(a0)
				kv.append(a1)
				kv.append(b1)
				kv.append(a0)
				kv.append(b1)
				kv.append(b0)
				for k in 6:
					kn.append(nrm)
					kc.append(face_col)
			acc += seg_len


## Footpath beside a paved road where the road has a sidewalk tag.
static func _add_footpath(fv: PackedVector3Array, fn: PackedVector3Array, fc: PackedColorArray, pts: PackedVector3Array, half: float, y: float, side: float) -> void:
	var idx := 0 if side > 0.0 else 1
	var inner_off := half + 0.28
	var outer_off := half + 0.28 + 1.7
	var lines_in: Array = _edge_lines(pts, inner_off)
	var lines_out: Array = _edge_lines(pts, outer_off)
	var inner: PackedVector3Array = lines_in[idx]
	var outer: PackedVector3Array = lines_out[idx]
	var acc := 0.0
	for i in pts.size() - 1:
		var seg_len := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
		var blk := int((acc + seg_len * 0.5) / 2.2)
		var col := _block_color(FOOT_COLOR, absi(hash("%d_%d_%d" % [int(pts[i].x), int(pts[i].z), blk])), 0.08)
		_emit_strip(fv, fn, fc, inner[i] + Vector3(0, 0.13, 0), outer[i] + Vector3(0, 0.14, 0), inner[i + 1] + Vector3(0, 0.13, 0), outer[i + 1] + Vector3(0, 0.14, 0), col)
		acc += seg_len


## A few dark wet patches (glossy ellipses) on paved roads.
static func _add_puddles(pv: PackedVector3Array, pn: PackedVector3Array, pts: PackedVector3Array, half: float, y: float) -> int:
	var added := 0
	var acc := 0.0
	var up := Vector3.UP
	for i in pts.size() - 1:
		if added >= 6:
			break
		var a := pts[i]
		var b := pts[i + 1]
		var dx := b.x - a.x
		var dz := b.z - a.z
		var seg_len := sqrt(dx * dx + dz * dz)
		if seg_len < 2.0:
			continue
		var ux := dx / seg_len
		var uz := dz / seg_len
		var px := -uz
		var pz := ux
		var s := 10.0
		while s < seg_len and added < 6:
			var h := absi(hash("%d_%d_%d" % [int(a.x), int(a.z), int(s + acc)]))
			if h % 3 == 0:
				var lat := (float((h / 7) % 100) * 0.01 - 0.5) * half * 1.1
				var rx := 0.8 + float((h / 11) % 90) * 0.012
				var rz := 1.2 + float((h / 23) % 120) * 0.015
				if absf(lat) + rx > half - 0.1:
					rx = maxf(0.3, half - 0.1 - absf(lat))
				var cx := a.x + ux * s + px * lat
				var cz := a.z + uz * s + pz * lat
				var cy := y + 0.012
				var center := Vector3(cx, cy, cz)
				var prev := Vector3(cx + px * rx, cy, cz + pz * rx)
				for k in range(1, 9):
					var ang := float(k) * TAU / 8.0
					var ex := cos(ang) * rx
					var ez := sin(ang) * rz
					var pt := Vector3(cx + px * ex + ux * ez, cy, cz + pz * ex + uz * ez)
					pv.append(center)
					pv.append(prev)
					pv.append(pt)
					for q in 3:
						pn.append(up)
					prev = pt
				added += 1
			s += 16.0
		acc += seg_len
	return added
