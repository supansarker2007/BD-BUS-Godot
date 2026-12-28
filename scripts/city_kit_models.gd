extends RefCounted
## Geometry builders for the 24 v0.14.0 Bangladeshi building models (CityKit).
## Kept in a separate script so CityKit holds the catalogue, materials and
## preset levels while this file holds the walls, windows, balconies, shutters,
## tin roofs, curtain walls, domes and minarets.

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

# ------------------------------------------------------------ geometry helpers
static func _quad(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, nrm: Vector3, col: Color) -> void:
	v.append(p0)
	v.append(p1)
	v.append(p2)
	v.append(p0)
	v.append(p2)
	v.append(p3)
	var cc := Color(col.r, col.g, col.b, col.a)
	for k in 6:
		n.append(nrm)
		c.append(cc)


static func _box(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, cx: float, cy: float, cz: float, sx: float, sy: float, sz: float, col: Color) -> void:
	var x0 := cx - sx * 0.5
	var x1 := cx + sx * 0.5
	var y0 := cy - sy * 0.5
	var y1 := cy + sy * 0.5
	var z0 := cz - sz * 0.5
	var z1 := cz + sz * 0.5
	_quad(v, n, c, Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(0, 0, 1), col)
	_quad(v, n, c, Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(0, 0, -1), col)
	_quad(v, n, c, Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(1, 0, 0), col)
	_quad(v, n, c, Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(-1, 0, 0), col)
	_quad(v, n, c, Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(0, 1, 0), col)


static func _hash(text: String) -> int:
	return absi(hash(text))


## Flat opening on a wall face: face 0 = +Z, 1 = -Z, 2 = +X, 3 = -X.
## `u` is the position along the wall, `y` the centre height.
static func _opening(ov: PackedVector3Array, on: PackedVector3Array, oc: PackedColorArray, face: int, u: float, y: float, half_w: float, half_d: float, w: float, h: float, col: Color, lit: bool) -> void:
	var nrm := Vector3.ZERO
	var right := Vector3.RIGHT
	var ctr := Vector3.ZERO
	match face:
		0:
			nrm = Vector3(0, 0, 1)
			ctr = Vector3(u, y, half_d)
		1:
			nrm = Vector3(0, 0, -1)
			ctr = Vector3(u, y, -half_d)
		2:
			nrm = Vector3(1, 0, 0)
			right = Vector3(0, 0, 1)
			ctr = Vector3(half_w, y, u)
		_:
			nrm = Vector3(-1, 0, 0)
			right = Vector3(0, 0, 1)
			ctr = Vector3(-half_w, y, u)
	var up := Vector3.UP
	var hw := w * 0.5
	var hh := h * 0.5
	var p0 := ctr - right * hw - up * hh + nrm * 0.045
	var p1 := ctr - right * hw + up * hh + nrm * 0.045
	var p2 := ctr + right * hw + up * hh + nrm * 0.045
	var p3 := ctr + right * hw - up * hh + nrm * 0.045
	var c2 := Color(col.r, col.g, col.b, 1.0 if lit else 0.0)
	_quad(ov, on, oc, p0, p1, p2, p3, nrm, c2)


static func _glass_col(h: int) -> Color:
	var v := 0.86 + float((h / 7) % 24) * 0.010
	match (h / 5) % 3:
		0:
			return Color(0.16 * v, 0.24 * v, 0.34 * v)
		1:
			return Color(0.15 * v, 0.29 * v, 0.30 * v)
	return Color(0.22 * v, 0.25 * v, 0.30 * v)


## Builds one model's wall and opening arrays from its catalogue spec.
static func build_arrays(spec: Dictionary, wv: PackedVector3Array, wn: PackedVector3Array, wc: PackedColorArray, ov: PackedVector3Array, on: PackedVector3Array, oc: PackedColorArray) -> void:
	match str(spec["kind"]):
		"residential":
			_make_residential(spec, wv, wn, wc, ov, on, oc)
		"shop_row":
			_make_shop_row(spec, wv, wn, wc, ov, on, oc)
		"shanty":
			_make_shanty(spec, wv, wn, wc, ov, on, oc)
		"tower":
			_make_tower(spec, wv, wn, wc, ov, on, oc)
		_:
			_make_mosque(spec, wv, wn, wc, ov, on, oc)


# ------------------------------------------------------------ residential
static func _make_residential(spec: Dictionary, wv, wn, wc, ov, on, oc) -> void:
	var floors: int = int(spec["floors"])
	var w: float = float(spec["w"])
	var d: float = float(spec["d"])
	var v: int = int(spec["variant"])
	var wall: Color = RES_WALLS[v % RES_WALLS.size()]
	var trim: Color = TRIM[v % TRIM.size()]
	var hw := w * 0.5
	var hd := d * 0.5
	var h := float(floors) * FLOOR_H
	var base := Color(wall.r * 0.80, wall.g * 0.80, wall.b * 0.80)
	_box(wv, wn, wc, 0.0, 1.3, 0.0, w, 2.6, d, base)
	_box(wv, wn, wc, 0.0, 2.6 + (h - 2.6) * 0.5, 0.0, w, h - 2.6, d, wall)
	# Plinth and roof parapet with a small stair head and water tank.
	_box(wv, wn, wc, 0.0, 0.22, 0.0, w + 0.3, 0.44, d + 0.3, trim)
	_box(wv, wn, wc, 0.0, h + 0.35, hd - 0.16, w + 0.2, 0.70, 0.32, trim)
	_box(wv, wn, wc, 0.0, h + 0.35, -hd + 0.16, w + 0.2, 0.70, 0.32, trim)
	_box(wv, wn, wc, hw - 0.16, h + 0.35, 0.0, 0.32, 0.70, d, trim)
	_box(wv, wn, wc, -hw + 0.16, h + 0.35, 0.0, 0.32, 0.70, d, trim)
	_box(wv, wn, wc, w * 0.22, h + 0.85, -d * 0.18, 2.6, 1.8, 2.4, wall)
	_box(wv, wn, wc, -w * 0.26, h + 0.62, d * 0.16, 1.6, 1.24, 1.6, Color(0.20, 0.22, 0.24))
	# Vertical concrete column strips on the front.
	for sx in [-1.0, 1.0]:
		_box(wv, wn, wc, sx * (hw - 0.28), h * 0.5, hd + 0.06, 0.36, h, 0.14, trim)
		_box(wv, wn, wc, sx * (hw - 0.28), h * 0.5, -hd - 0.06, 0.36, h, 0.14, trim)
	var cols_x: int = maxi(2, int(w / 3.4))
	var cols_z: int = maxi(1, int(d / 3.6))
	var f := 1
	while f < floors:
		var y := float(f) * FLOOR_H
		# Windows on front, back, left, right.
		var cx := 0
		while cx < cols_x:
			var u := -hw + (float(cx) + 0.5) * (w / float(cols_x))
			var lit_f := _hash("%d_%d_%d_f" % [v, f, cx]) % 100 < 26
			var lit_b := _hash("%d_%d_%d_b" % [v, f, cx]) % 100 < 26
			_opening(ov, on, oc, 0, u, y + 1.65, hw, hd, 1.35, 1.45, _glass_col(_hash("%d_%d_%d" % [v, f, cx])), lit_f)
			_opening(ov, on, oc, 1, u, y + 1.65, hw, hd, 1.35, 1.45, _glass_col(_hash("%d_%d_%d_b" % [v, f, cx])), lit_b)
			cx += 1
		var cz := 0
		while cz < cols_z:
			var u2 := -hd + (float(cz) + 0.5) * (d / float(cols_z))
			_opening(ov, on, oc, 2, u2, y + 1.65, hw, hd, 1.1, 1.35, _glass_col(_hash("%d_%d_%d_r" % [v, f, cz])), _hash("%d_%d_r%d" % [v, f, cz]) % 100 < 22)
			_opening(ov, on, oc, 3, u2, y + 1.65, hw, hd, 1.1, 1.35, _glass_col(_hash("%d_%d_%d_l" % [v, f, cz])), _hash("%d_%d_l%d" % [v, f, cz]) % 100 < 22)
			cz += 1
		# Balcony slab + railing across the front for balcony variants.
		if int(spec["balcony"]) == 1:
			_box(wv, wn, wc, 0.0, y + 0.14, hd + 0.55, w * 0.72, 0.16, 1.1, trim)
			_box(wv, wn, wc, 0.0, y + 0.62, hd + 1.05, w * 0.72, 0.80, 0.08, Color(wall.r * 0.78, wall.g * 0.78, wall.b * 0.78))
			_box(wv, wn, wc, -w * 0.36 + 0.08, y + 0.62, hd + 0.55, 0.08, 0.80, 1.0, Color(wall.r * 0.78, wall.g * 0.78, wall.b * 0.78))
			_box(wv, wn, wc, w * 0.36 - 0.08, y + 0.62, hd + 0.55, 0.08, 0.80, 1.0, Color(wall.r * 0.78, wall.g * 0.78, wall.b * 0.78))
		f += 1
	# Ground floor: door, shutter row and small windows.
	_box(wv, wn, wc, -w * 0.18, 1.35, hd + 0.05, 1.25, 2.30, 0.10, Color(0.26, 0.17, 0.11))
	_opening(ov, on, oc, 0, w * 0.18, 1.45, hw, hd, 2.1, 2.2, SHUTTER_COLS[v % SHUTTER_COLS.size()], false)
	_opening(ov, on, oc, 1, 0.0, 1.75, hw, hd, 1.2, 1.2, _glass_col(v + 3), _hash("%d_gb" % v) % 100 < 30)


# ------------------------------------------------------------ shop row
static func _make_shop_row(spec: Dictionary, wv, wn, wc, ov, on, oc) -> void:
	var floors: int = int(spec["floors"])
	var w: float = float(spec["w"])
	var d: float = float(spec["d"])
	var v: int = int(spec["variant"])
	var shops: int = int(spec["shops"])
	var wall: Color = RES_WALLS[(v + 3) % RES_WALLS.size()]
	var trim: Color = TRIM[v % TRIM.size()]
	var hw := w * 0.5
	var hd := d * 0.5
	var h := float(floors) * FLOOR_H
	_box(wv, wn, wc, 0.0, 1.6, 0.0, w, 3.2, d, Color(wall.r * 0.84, wall.g * 0.84, wall.b * 0.84))
	_box(wv, wn, wc, 0.0, 3.2 + (h - 3.2) * 0.5, 0.0, w, h - 3.2, d, wall)
	_box(wv, wn, wc, 0.0, h + 0.30, hd - 0.15, w + 0.16, 0.60, 0.30, trim)
	_box(wv, wn, wc, 0.0, h + 0.30, -hd + 0.15, w + 0.16, 0.60, 0.30, trim)
	_box(wv, wn, wc, 0.0, h + 0.80, -d * 0.2, 2.2, 1.6, 2.0, Color(0.20, 0.22, 0.24))
	var seg := w / float(shops)
	var i := 0
	while i < shops:
		var cx := -hw + (float(i) + 0.5) * seg
		# Shutter, signboard, awning strip and a dark door gap.
		var sh: Color = SHUTTER_COLS[(v + i) % SHUTTER_COLS.size()]
		_opening(ov, on, oc, 0, cx, 1.35, hw, hd, seg * 0.74, 2.35, sh, false)
		for rib in 4:
			_box(wv, wn, wc, cx, 0.45 + float(rib) * 0.55, hd + 0.07, seg * 0.74, 0.06, 0.05, Color(sh.r * 0.7, sh.g * 0.7, sh.b * 0.7))
		var sgn: Color = SIGN_COLS[(v * 3 + i) % SIGN_COLS.size()]
		_box(wv, wn, wc, cx, 2.86, hd + 0.12, seg * 0.86, 0.62, 0.10, sgn)
		_box(wv, wn, wc, cx, 2.86, hd + 0.19, seg * 0.62, 0.20, 0.04, Color(0.96, 0.94, 0.86))
		_box(wv, wn, wc, cx, 2.42, hd + 0.50, seg * 0.80, 0.08, 1.0, Color(0.76, 0.18, 0.14) if (i + v) % 2 == 0 else Color(0.12, 0.44, 0.68))
		i += 1
	# Upper floors: windows on both faces and sides.
	var cols_x: int = maxi(3, int(w / 3.2))
	var f := 1
	while f < floors:
		var y := float(f) * FLOOR_H
		var c := 0
		while c < cols_x:
			var u := -hw + (float(c) + 0.5) * (w / float(cols_x))
			_opening(ov, on, oc, 0, u, y + 1.65, hw, hd, 1.25, 1.40, _glass_col(_hash("s%d_%d_%d" % [v, f, c])), _hash("sf%d_%d_%d" % [v, f, c]) % 100 < 30)
			_opening(ov, on, oc, 1, u, y + 1.65, hw, hd, 1.25, 1.40, _glass_col(_hash("sb%d_%d_%d" % [v, f, c])), _hash("sbf%d_%d_%d" % [v, f, c]) % 100 < 26)
			c += 1
		_opening(ov, on, oc, 2, 0.0, y + 1.65, hw, hd, 1.2, 1.35, _glass_col(v + f), _hash("sr%d_%d" % [v, f]) % 100 < 24)
		_opening(ov, on, oc, 3, 0.0, y + 1.65, hw, hd, 1.2, 1.35, _glass_col(v + f + 1), _hash("sl%d_%d" % [v, f]) % 100 < 24)
		f += 1


# ------------------------------------------------------------ tin shanty
static func _make_shanty(spec: Dictionary, wv, wn, wc, ov, on, oc) -> void:
	var w: float = float(spec["w"])
	var d: float = float(spec["d"])
	var v: int = int(spec["variant"])
	var hw := w * 0.5
	var hd := d * 0.5
	# Two or three small tin huts with a gap between them.
	var huts := [
		[-w * 0.24, -d * 0.20, w * 0.42, 2.7, d * 0.46],
		[w * 0.24, -d * 0.16, w * 0.40, 2.9, d * 0.44],
		[-w * 0.02, d * 0.26, w * 0.50, 2.5, d * 0.38],
	]
	var count: int = 2 + (v % 2)
	var i := 0
	while i < count:
		var hut: Array = huts[(i + v) % huts.size()]
		var cx: float = float(hut[0])
		var cz: float = float(hut[1])
		var sx: float = float(hut[2])
		var sh: float = float(hut[3])
		var sz: float = float(hut[4])
		var col: Color = TIN_COLS[(v + i) % TIN_COLS.size()]
		var col2 := Color(col.r * 0.86, col.g * 0.86, col.b * 0.86)
		_box(wv, wn, wc, cx, sh * 0.5, cz, sx, sh, sz, col2)
		# Corrugated roof: two shallow sloped boxes with an overhang.
		_box(wv, wn, wc, cx, sh + 0.10, cz, sx + 0.5, 0.14, sz + 0.5, col)
		_box(wv, wn, wc, cx, sh + 0.30, cz, sx * 0.94, 0.22, sz * 0.9, col2)
		# Door and a small window on the front and side faces.
		var face_z := cz + sz * 0.5
		_opening(ov, on, oc, 0, cx - sx * 0.16, 1.05, cx + sx * 0.5, face_z, sx * 0.28, 1.9, Color(0.10, 0.09, 0.08), false)
		_opening(ov, on, oc, 0, cx + sx * 0.24, 1.55, cx + sx * 0.5, face_z, sx * 0.22, 0.7, _glass_col(v + i), _hash("k%d_%d" % [v, i]) % 100 < 35)
		_opening(ov, on, oc, 1, cx, 1.5, hw, cz - sz * 0.5, sx * 0.3, 0.7, _glass_col(v + i + 2), _hash("kb%d_%d" % [v, i]) % 100 < 28)
		i += 1
	# A bamboo pole and a small water drum beside the huts.
	_box(wv, wn, wc, hw - 0.5, 1.6, hd - 0.4, 0.12, 3.2, 0.12, Color(0.46, 0.38, 0.24))
	_box(wv, wn, wc, -hw + 0.7, 0.45, hd - 0.5, 0.7, 0.9, 0.7, Color(0.16, 0.34, 0.48))


# ------------------------------------------------------------ glass tower
static func _make_tower(spec: Dictionary, wv, wn, wc, ov, on, oc) -> void:
	var floors: int = int(spec["floors"])
	var w: float = float(spec["w"])
	var d: float = float(spec["d"])
	var v: int = int(spec["variant"])
	var hw := w * 0.5
	var hd := d * 0.5
	var h := float(floors) * FLOOR_H
	var glass: Color = GLASS_COLS[v % GLASS_COLS.size()]
	var podium := 9.3
	# Podium (3 floors of concrete shops) and the glass shaft above it.
	_box(wv, wn, wc, 0.0, podium * 0.5, 0.0, w, podium, d, Color(0.80, 0.78, 0.72))
	_box(wv, wn, wc, 0.0, podium + 0.25, 0.0, w + 0.5, 0.5, d + 0.5, Color(0.62, 0.62, 0.60))
	var sw := w * 0.86
	var sd := d * 0.86
	var sh := h - podium
	_box(wv, wn, wc, 0.0, podium + sh * 0.5, 0.0, sw, sh, sd, Color(glass.r * 0.72, glass.g * 0.72, glass.b * 0.72))
	# Curtain wall: glass panels and mullions on all four faces for each floor.
	var f := 0
	var floor_i := 0
	while podium + float(f + 1) * FLOOR_H <= h + 0.01:
		var y := podium + float(f) * FLOOR_H
		var nc := maxi(3, int(sw / 2.6))
		var c := 0
		while c < nc:
			var u := -sw * 0.5 + (float(c) + 0.5) * (sw / float(nc))
			var lit := _hash("t%d_%d_%d" % [v, floor_i, c]) % 100 < 32
			_opening(ov, on, oc, 0, u, y + 1.75, sw * 0.5, sd * 0.5, sw / float(nc) * 0.86, 2.05, glass, lit)
			_opening(ov, on, oc, 1, u, y + 1.75, sw * 0.5, sd * 0.5, sw / float(nc) * 0.86, 2.05, glass, _hash("tb%d_%d_%d" % [v, floor_i, c]) % 100 < 28)
			c += 1
		var nz := maxi(3, int(sd / 2.6))
		var cz := 0
		while cz < nz:
			var u2 := -sd * 0.5 + (float(cz) + 0.5) * (sd / float(nz))
			_opening(ov, on, oc, 2, u2, y + 1.75, sw * 0.5, sd * 0.5, sd / float(nz) * 0.86, 2.05, glass, _hash("tr%d_%d_%d" % [v, floor_i, cz]) % 100 < 26)
			_opening(ov, on, oc, 3, u2, y + 1.75, sw * 0.5, sd * 0.5, sd / float(nz) * 0.86, 2.05, glass, _hash("tl%d_%d_%d" % [v, floor_i, cz]) % 100 < 26)
			cz += 1
		# Spandrel band between floors.
		_box(wv, wn, wc, 0.0, y + 0.15, 0.0, sw + 0.12, 0.30, sd + 0.12, Color(0.66, 0.68, 0.70))
		f += 1
		floor_i += 1
	# Roof crown and antenna.
	_box(wv, wn, wc, 0.0, h + 0.5, 0.0, sw * 0.7, 1.0, sd * 0.7, Color(0.56, 0.58, 0.62))
	_box(wv, wn, wc, 0.0, h + 3.2, 0.0, 0.22, 4.4, 0.22, Color(0.70, 0.72, 0.75))
	_box(wv, wn, wc, 0.0, h + 5.4, 0.0, 0.5, 0.16, 0.5, Color(0.90, 0.20, 0.16))
	# Podium shop fronts.
	var shops := maxi(3, int(w / 4.2))
	var si := 0
	while si < shops:
		var sx := -hw + (float(si) + 0.5) * (w / float(shops))
		_opening(ov, on, oc, 0, sx, 1.55, hw, hd, w / float(shops) * 0.78, 2.5, Color(0.14, 0.18, 0.22), _hash("ts%d" % si) % 100 < 40)
		_box(wv, wn, wc, sx, 3.25, hd + 0.12, w / float(shops) * 0.84, 0.62, 0.10, SIGN_COLS[(v + si) % SIGN_COLS.size()])
		si += 1


# ------------------------------------------------------------ mosque
static func _make_mosque(spec: Dictionary, wv, wn, wc, ov, on, oc) -> void:
	var w: float = float(spec["w"])
	var d: float = float(spec["d"])
	var v: int = int(spec["variant"])
	var wall: Color = MOSQUE_COLS[v % MOSQUE_COLS.size()]
	var dome: Color = DOME_COLS[v % DOME_COLS.size()]
	var hw := w * 0.5
	var hd := d * 0.5
	var hall_h := 6.4 + float(v % 2) * 0.8
	_box(wv, wn, wc, 0.0, 0.25, 0.0, w + 0.6, 0.5, d + 0.6, Color(0.78, 0.78, 0.74))
	_box(wv, wn, wc, 0.0, hall_h * 0.5 + 0.5, 0.0, w, hall_h, d, wall)
	_box(wv, wn, wc, 0.0, hall_h + 0.62, 0.0, w + 0.5, 0.24, d + 0.5, dome)
	# Parapet band under the dome.
	_box(wv, wn, wc, 0.0, hall_h + 0.95, hd - 0.1, w, 0.46, 0.2, wall)
	_box(wv, wn, wc, 0.0, hall_h + 0.95, -hd + 0.1, w, 0.46, 0.2, wall)
	# Dome: octagonal drum + stepped dome + finial.
	var drum_r := minf(w, d) * 0.24
	_box(wv, wn, wc, 0.0, hall_h + 1.25, 0.0, drum_r * 2.0, 0.6, drum_r * 2.0, wall)
	var prev_r := drum_r
	var dy := hall_h + 1.55
	var li := 0
	while li < 5:
		var r := drum_r * (1.0 - float(li) * 0.19) if li < 4 else 0.22
		var rh := 0.62 if li < 4 else 0.85
		_box(wv, wn, wc, 0.0, dy + rh * 0.5, 0.0, r * 2.0, rh, r * 2.0, dome)
		dy += rh
		prev_r = r
		li += 1
	_box(wv, wn, wc, 0.0, dy + 0.35, 0.0, 0.12, 0.7, 0.12, Color(0.92, 0.78, 0.30))
	# Minaret at the front-right corner.
	var mx := hw - 1.3
	var mz := hd - 1.3
	var mh := 17.5 + float(v % 3) * 1.6
	_box(wv, wn, wc, mx, mh * 0.5, mz, 1.8, mh, 1.8, wall)
	_box(wv, wn, wc, mx, 4.2, mz, 2.2, 0.28, 2.2, dome)
	_box(wv, wn, wc, mx, mh * 0.72, mz, 2.1, 0.26, 2.1, dome)
	_box(wv, wn, wc, mx, mh + 0.25, mz, 2.05, 0.5, 2.05, dome)
	_box(wv, wn, wc, mx, mh + 1.0, mz, 1.4, 1.0, 1.4, dome)
	_box(wv, wn, wc, mx, mh + 1.85, mz, 0.5, 0.7, 0.5, dome)
	_box(wv, wn, wc, mx, mh + 2.45, mz, 0.1, 0.55, 0.1, Color(0.92, 0.78, 0.30))
	# Arched entrances on the front: central arch with two windows each side.
	var arch := Color(0.16, 0.26, 0.34)
	var arch_c := _hash("m%d" % v)
	_opening(ov, on, oc, 0, 0.0, 2.45, hw, hd, 2.2, 3.4, arch, arch_c % 100 < 32)
	_opening(ov, on, oc, 0, 0.0, 4.95, hw, hd, 1.5, 1.3, arch, arch_c % 100 < 40)
	var side := 1
	while side <= 2:
		var u := float(side) * (w * 0.28)
		var sgn := 1.0 if side == 1 else -1.0
		_opening(ov, on, oc, 0, u, 2.55, hw, hd, 1.15, 2.9, arch, false)
		_opening(ov, on, oc, 0, -u, 2.55, hw, hd, 1.15, 2.9, arch, false)
		_opening(ov, on, oc, 0, u, 4.95, hw, hd, 1.1, 1.25, arch, _hash("mw%d_%d" % [v, side]) % 100 < 30)
		_opening(ov, on, oc, 0, -u, 4.95, hw, hd, 1.1, 1.25, arch, _hash("mwb%d_%d" % [v, side]) % 100 < 30)
		_opening(ov, on, oc, 1, u, 2.6, hw, hd, 1.15, 2.8, arch, false)
		_opening(ov, on, oc, 1, -u, 2.6, hw, hd, 1.15, 2.8, arch, false)
		_opening(ov, on, oc, 1, u, 4.95, hw, hd, 1.1, 1.2, arch, _hash("mb%d_%d" % [v, side]) % 100 < 26)
		_opening(ov, on, oc, 2, sgn * d * 0.18, 2.6, hw, hd, 1.05, 2.7, arch, false)
		_opening(ov, on, oc, 3, sgn * d * 0.18, 2.6, hw, hd, 1.05, 2.7, arch, false)
		side += 1


