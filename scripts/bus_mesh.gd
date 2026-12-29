extends RefCounted
## Triangle accumulator for the bus models.
## All geometry of one bus part goes into one ArrayMesh with one surface per
## material. A whole bus body is then a few MeshInstance3D nodes, which keeps
## the draw calls low on phones.

var _st: Dictionary = {}
var _tris := 0
var _by_mat: Dictionary = {}


func _tool(mat: String) -> SurfaceTool:
	if not _st.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[mat] = st
	return _st[mat]


func is_empty() -> bool:
	return _st.is_empty()


func tri_count() -> int:
	return _tris


func mat_tris(mat: String) -> int:
	return int(_by_mat.get(mat, 0))


func used_mats() -> Array:
	return _by_mat.keys()


## Adds one triangle. out_dir is the outward side; the winding is fixed to
## match Godot's clockwise front faces, so callers only give the shape.
func tri(mat: String, a: Vector3, b: Vector3, c: Vector3, out_dir: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	if out_dir.length_squared() > 0.0 and n.dot(out_dir) < 0.0:
		n = -n
		var t := b
		b = c
		c = t
	var st := _tool(mat)
	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(b)
	st.set_normal(n)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(c)
	_tris += 1
	_by_mat[mat] = int(_by_mat.get(mat, 0)) + 1


func quad(mat: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out_dir: Vector3) -> void:
	tri(mat, a, b, c, out_dir)
	tri(mat, a, c, d, out_dir)


static func _bi(x: float, y: float, z: float) -> int:
	return (4 if x > 0.0 else 0) + (2 if y > 0.0 else 0) + (1 if z > 0.0 else 0)


## Axis-aligned or rotated box.
func box(mat: String, center: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var h := size * 0.5
	var pts: Array = []
	for ix in [-1.0, 1.0]:
		for iy in [-1.0, 1.0]:
			for iz in [-1.0, 1.0]:
				pts.append(center + basis * Vector3(h.x * ix, h.y * iy, h.z * iz))
	quad(mat, pts[_bi(1, -1, -1)], pts[_bi(1, 1, -1)], pts[_bi(1, 1, 1)], pts[_bi(1, -1, 1)], basis.x)
	quad(mat, pts[_bi(-1, -1, -1)], pts[_bi(-1, 1, -1)], pts[_bi(-1, 1, 1)], pts[_bi(-1, -1, 1)], -basis.x)
	quad(mat, pts[_bi(-1, 1, -1)], pts[_bi(1, 1, -1)], pts[_bi(1, 1, 1)], pts[_bi(-1, 1, 1)], basis.y)
	quad(mat, pts[_bi(-1, -1, -1)], pts[_bi(1, -1, -1)], pts[_bi(1, -1, 1)], pts[_bi(-1, -1, 1)], -basis.y)
	quad(mat, pts[_bi(-1, -1, 1)], pts[_bi(1, -1, 1)], pts[_bi(1, 1, 1)], pts[_bi(-1, 1, 1)], basis.z)
	quad(mat, pts[_bi(-1, -1, -1)], pts[_bi(1, -1, -1)], pts[_bi(1, 1, -1)], pts[_bi(-1, 1, -1)], -basis.z)


## Round prism (cylinder / cone) from point a to point b.
func prism(mat: String, a: Vector3, b: Vector3, radius: float, segs: int = 10, caps: bool = true, radius_b: float = -1.0) -> void:
	var rb := radius if radius_b < 0.0 else radius_b
	var axis := b - a
	var h := axis.length()
	if h < 1e-6:
		return
	axis /= h
	var ref := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u := axis.cross(ref).normalized()
	var v := axis.cross(u).normalized()
	var ra: Array = []
	var rbb: Array = []
	for i in segs:
		var ang := TAU * float(i) / float(segs)
		var d := u * cos(ang) + v * sin(ang)
		ra.append(a + d * radius)
		rbb.append(b + d * rb)
	for i in segs:
		var j := (i + 1) % segs
		var ang := TAU * (float(i) + 0.5) / float(segs)
		var outd := u * cos(ang) + v * sin(ang)
		quad(mat, ra[i], ra[j], rbb[j], rbb[i], outd)
		if caps:
			tri(mat, a, ra[i], ra[j], -axis)
			tri(mat, b, rbb[i], rbb[j], axis)


## Ring (steering wheel, mirror rim) around axis normal n.
func ring(mat: String, center: Vector3, n: Vector3, radius: float, tube: float, segs: int = 16, tube_segs: int = 6) -> void:
	var nn := n.normalized()
	var ref := Vector3.UP if absf(nn.y) < 0.9 else Vector3.RIGHT
	var u := nn.cross(ref).normalized()
	var v := nn.cross(u).normalized()
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := center + (u * cos(a0) + v * sin(a0)) * radius
		var c1 := center + (u * cos(a1) + v * sin(a1)) * radius
		for j in tube_segs:
			var b0 := TAU * float(j) / float(tube_segs)
			var b1 := TAU * float(j + 1) / float(tube_segs)
			var d0 := u * cos(a0) + v * sin(a0)
			var d1 := u * cos(a1) + v * sin(a1)
			var p00 := c0 + (d0 * cos(b0) + nn * sin(b0)) * tube
			var p01 := c0 + (d0 * cos(b1) + nn * sin(b1)) * tube
			var p10 := c1 + (d1 * cos(b0) + nn * sin(b0)) * tube
			var p11 := c1 + (d1 * cos(b1) + nn * sin(b1)) * tube
			var outd := d0 * cos((b0 + b1) * 0.5) + nn * sin((b0 + b1) * 0.5)
			quad(mat, p00, p01, p11, p10, outd)


## Extrudes a side-view polygon (points are Vector2(z, y)) across X from x0
## to x1. Used for the lower body: the wheel arches are cut into the shape.
## The top edge can be left open (the cabin floor sits there).
func profile_x(mat: String, poly: PackedVector2Array, x0: float, x1: float, skip_top: bool = true) -> void:
	var n := poly.size()
	if n < 3:
		return
	var area := 0.0
	for i in n:
		var p0 := poly[i]
		var q0 := poly[(i + 1) % n]
		area += p0.x * q0.y - q0.x * p0.y
	var sgn := 1.0 if area > 0.0 else -1.0
	var idx := Geometry2D.triangulate_polygon(poly)
	for i in range(0, idx.size(), 3):
		var p0 := poly[idx[i]]
		var p1 := poly[idx[i + 1]]
		var p2 := poly[idx[i + 2]]
		tri(mat, Vector3(x1, p0.y, p0.x), Vector3(x1, p1.y, p1.x), Vector3(x1, p2.y, p2.x), Vector3(1, 0, 0))
		tri(mat, Vector3(x0, p0.y, p0.x), Vector3(x0, p1.y, p1.x), Vector3(x0, p2.y, p2.x), Vector3(-1, 0, 0))
	for i in n:
		var p := poly[i]
		var q := poly[(i + 1) % n]
		var ez := q.x - p.x
		var ey := q.y - p.y
		if absf(q.x - p.x) + absf(ey) < 1e-6:
			continue
		var nz := sgn * ey
		var ny := -sgn * ez
		var ln := sqrt(nz * nz + ny * ny)
		nz /= ln
		ny /= ln
		if skip_top and ny > 0.6:
			continue
		quad(mat, Vector3(x0, p.y, p.x), Vector3(x0, q.y, q.x), Vector3(x1, q.y, q.x), Vector3(x1, p.y, p.x), Vector3(0.0, ny, nz))


## Builds the mesh onto a new MeshInstance3D under parent.
func build(parent: Node3D, node_name: String, mats: Dictionary, shadow: bool = true) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	var keys := _st.keys()
	keys.sort()
	for k in keys:
		var st: SurfaceTool = _st[k]
		st.commit(mesh)
		var si := mesh.get_surface_count() - 1
		if mats.has(k):
			mesh.surface_set_material(si, mats[k])
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	if not shadow:
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst
