extends RefCounted
## Outer shell of a Bangladeshi coach, built into a BusMesh.
## - lower body: side profile extruded across the bus, wheel arches cut into it
##   so the wheels sit in real openings; side skirts and a dark chassis below
## - upper body: tall flat side glass on a tumblehome (top leans inward)
## - roof: curved crown, front and rear roof faces
## - front: raked windscreen with A-pillars, front corner cheeks
## - rear: rear wall with rear glass
## All sizes are metres from the bus origin (y = 0 is the ground).

const HW := 1.27            # half width of the lower body
const ROOF_HW := 1.17       # half width at the roof edge (tumblehome 0.10)
const SILL_Y := 2.02        # window sill (above the wheel line)
const ROOF_EDGE_Y := 3.04   # roof edge / window top
const ROOF_CROWN_Y := 3.30  # roof centre height
const BOT_Y := 0.56         # bottom of the body shell
const CHASSIS_Y := 0.28     # bottom of the dark chassis under the floor
const Z_FRONT := -5.50
const Z_REAR := 5.50
const WS_TOP_Z := -5.12     # top of the raked windscreen
const WS_TOP_Y := 3.06
const WS_HW_BOT := 1.22
const WS_HW_TOP := 1.14
const WHEEL_Z := [-3.35, 3.25]
const WHEEL_R := 0.52
const ARCH_R := 0.66
const ARCH_CY := 0.52
const ROOF_Z0 := -5.12
const ROOF_Z1 := 5.50
const ROOF_SEGS := 6
const SIDE_FRONT_Z := -5.20
const SIDE_REAR_Z := 5.50
const PANE_Z := [-4.92, -3.95, -2.95, -1.95, -0.95, 0.05, 1.05, 2.05, 3.05, 4.05, 4.80]
const PILLAR_W := 0.10
const GLASS_Y0 := 2.06
const GLASS_Y1 := 3.00
const FILM_Y0 := 2.76


static func side_x(y: float) -> float:
	var t := clampf((y - SILL_Y) / maxf(0.01, ROOF_EDGE_Y - SILL_Y), 0.0, 1.0)
	return lerpf(HW, ROOF_HW, t)


## Point on the tumblehome side plane. out is a small offset along X.
static func spt(side: float, y: float, z: float, out: float = 0.0) -> Vector3:
	return Vector3(side * (side_x(y) + out), y, z)


static func roof_y(x: float) -> float:
	return ROOF_EDGE_Y + (ROOF_CROWN_Y - ROOF_EDGE_Y) * cos(clampf(x / ROOF_HW, -1.0, 1.0) * PI * 0.5)


static func build(mb, d: Dictionary) -> void:
	_lower_body(mb)
	_upper_sides(mb)
	_roof(mb)
	_windscreen(mb)
	_rear(mb)
	_deco(mb, d)


static func _lower_profile() -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(Vector2(Z_FRONT, BOT_Y))
	var s := clampf((BOT_Y - ARCH_CY) / ARCH_R, -1.0, 1.0)
	var a0 := PI - asin(s)
	var a1 := asin(s)
	for wz: float in WHEEL_Z:
		var cz := float(wz)
		for k in 11:
			var t := a0 + (a1 - a0) * float(k) / 10.0
			pts.append(Vector2(cz + ARCH_R * cos(t), ARCH_CY + ARCH_R * sin(t)))
	pts.append(Vector2(Z_REAR, BOT_Y))
	pts.append(Vector2(Z_REAR, SILL_Y))
	pts.append(Vector2(Z_FRONT, SILL_Y))
	return pts


static func _lower_body(mb) -> void:
	# The shaped lower body with wheel arch cut-outs (left and right sides).
	mb.profile_x("paint", _lower_profile(), -HW, HW)
	# Dark inner arches: close the arch tunnel behind the wheels.
	for wz: float in WHEEL_Z:
		mb.box("trim_dark", Vector3(0.0, 0.86, float(wz)), Vector3(2.14, 0.72, 1.22))
	# Chassis under the floor: the visible dark gap under the body.
	mb.box("trim_dark", Vector3(0.0, 0.44, 0.0), Vector3(2.04, 0.32, 10.5))
	mb.box("grey", Vector3(0.0, 0.50, 1.9), Vector3(1.50, 0.40, 1.15))       # fuel tank
	# Side skirts between the wheels (below the luggage bays).
	for side: float in [-1.0, 1.0]:
		mb.box("paint2", Vector3(1.235 * side, 0.47, -0.05), Vector3(0.055, 0.22, 5.00))
	# Front and rear valances under the overhangs.
	mb.box("paint2", Vector3(0.0, 0.51, -4.75), Vector3(2.36, 0.14, 1.10))
	mb.box("paint2", Vector3(0.0, 0.51, 4.72), Vector3(2.36, 0.14, 1.10))


static func _upper_sides(mb) -> void:
	for side: float in [-1.0, 1.0]:
		var out_dir := Vector3(side, 0.12, 0.0)
		# Painted bands: front corner, rear corner and the pillars.
		var bands: Array = []
		bands.append([SIDE_FRONT_Z, PANE_Z[0]])
		for i in range(1, PANE_Z.size() - 1):
			bands.append([float(PANE_Z[i]) - PILLAR_W * 0.5, float(PANE_Z[i]) + PILLAR_W * 0.5])
		bands.append([PANE_Z[PANE_Z.size() - 1], SIDE_REAR_Z])
		for b: Array in bands:
			var z0: float = b[0]
			var z1: float = b[1]
			mb.quad("paint", spt(side, SILL_Y, z0, 0.004), spt(side, SILL_Y, z1, 0.004), spt(side, ROOF_EDGE_Y, z1, 0.004), spt(side, ROOF_EDGE_Y, z0, 0.004), out_dir)
		# Transparent glass panes (inset a little behind the pillars).
		for i in range(PANE_Z.size() - 1):
			var gz0 := float(PANE_Z[i]) + PILLAR_W * 0.5
			var gz1 := float(PANE_Z[i + 1]) - PILLAR_W * 0.5
			mb.quad("glass", spt(side, GLASS_Y0, gz0, -0.014), spt(side, GLASS_Y0, gz1, -0.014), spt(side, GLASS_Y1, gz1, -0.014), spt(side, GLASS_Y1, gz0, -0.014), out_dir)
			# Sun film strip at the top of each pane.
			mb.quad("film", spt(side, FILM_Y0, gz0, -0.020), spt(side, FILM_Y0, gz1, -0.020), spt(side, GLASS_Y1, gz1, -0.020), spt(side, GLASS_Y1, gz0, -0.020), out_dir)
		# Dark sill rubber and roof rain rail.
		mb.quad("trim_dark", spt(side, SILL_Y - 0.02, SIDE_FRONT_Z, 0.012), spt(side, SILL_Y - 0.02, SIDE_REAR_Z, 0.012), spt(side, SILL_Y + 0.05, SIDE_REAR_Z, 0.012), spt(side, SILL_Y + 0.05, SIDE_FRONT_Z, 0.012), out_dir)
		mb.quad("paint", spt(side, ROOF_EDGE_Y - 0.05, SIDE_FRONT_Z, 0.012), spt(side, ROOF_EDGE_Y - 0.05, SIDE_REAR_Z, 0.012), spt(side, ROOF_EDGE_Y + 0.005, SIDE_REAR_Z, 0.012), spt(side, ROOF_EDGE_Y + 0.005, SIDE_FRONT_Z, 0.012), out_dir)
		# Front corner cheek: closes the gap between the lower body corner and
		# the raked A-pillar.
		var cheek := [Vector3(side * HW, SILL_Y, SIDE_FRONT_Z), Vector3(side * HW, SILL_Y, Z_FRONT), Vector3(side * 1.13, WS_TOP_Y - 0.06, SIDE_FRONT_Z)]
		mb.tri("paint", cheek[0], cheek[1], cheek[2], Vector3(side, 0.2, -0.4))


static func _roof(mb) -> void:
	for j in ROOF_SEGS:
		var x0 := -ROOF_HW + 2.0 * ROOF_HW * float(j) / float(ROOF_SEGS)
		var x1 := -ROOF_HW + 2.0 * ROOF_HW * float(j + 1) / float(ROOF_SEGS)
		var y0 := roof_y(x0)
		var y1 := roof_y(x1)
		var xm := (x0 + x1) * 0.5
		mb.quad("roof", Vector3(x0, y0, ROOF_Z0), Vector3(x1, y1, ROOF_Z0), Vector3(x1, y1, ROOF_Z1), Vector3(x0, y0, ROOF_Z1), Vector3(xm * 0.5, 1.0, 0.0))
		# Front and rear roof faces down to the roof edge line.
		mb.quad("paint", Vector3(x0, y0, ROOF_Z0), Vector3(x1, y1, ROOF_Z0), Vector3(x1, ROOF_EDGE_Y, ROOF_Z0), Vector3(x0, ROOF_EDGE_Y, ROOF_Z0), Vector3(0.0, 0.0, -1.0))
		mb.quad("paint", Vector3(x0, y0, ROOF_Z1), Vector3(x1, y1, ROOF_Z1), Vector3(x1, ROOF_EDGE_Y, ROOF_Z1), Vector3(x0, ROOF_EDGE_Y, ROOF_Z1), Vector3(0.0, 0.0, 1.0))
	# Roof drip rails along both edges.
	for side: float in [-1.0, 1.0]:
		mb.box("paint", Vector3(side * (ROOF_HW + 0.005), ROOF_EDGE_Y + 0.03, 0.19), Vector3(0.05, 0.06, 10.58))


static func _windscreen(mb) -> void:
	# Raked windscreen glass.
	var a := Vector3(-WS_HW_BOT, SILL_Y, Z_FRONT)
	var b := Vector3(WS_HW_BOT, SILL_Y, Z_FRONT)
	var c := Vector3(WS_HW_TOP, WS_TOP_Y, WS_TOP_Z)
	var d := Vector3(-WS_HW_TOP, WS_TOP_Y, WS_TOP_Z)
	mb.quad("glass", a, b, c, d, Vector3(0.0, 0.32, -1.0))
	# A-pillars along the raked edges (thick enough to hide the corners).
	var mid_y := (SILL_Y + WS_TOP_Y) * 0.5
	var mid_z := (Z_FRONT + WS_TOP_Z) * 0.5
	var pil_len := Vector2(WS_TOP_Y - SILL_Y, Z_FRONT - WS_TOP_Z).length()
	for side: float in [-1.0, 1.0]:
		var px := side * (WS_HW_BOT + WS_HW_TOP) * 0.5
		var basis := Basis(Vector3(1, 0, 0), atan2(WS_TOP_Z - Z_FRONT, WS_TOP_Y - SILL_Y))
		mb.box("paint", Vector3(px, mid_y, mid_z), Vector3(0.15, pil_len + 0.04, 0.15), basis)
	# Windscreen centre divider and lower trim (coach style: thin centre post).
	mb.box("trim_dark", Vector3(0.0, mid_y + 0.02, (Z_FRONT + WS_TOP_Z) * 0.5 - 0.03), Vector3(0.07, pil_len, 0.045), Basis(Vector3(1, 0, 0), atan2(WS_TOP_Z - Z_FRONT, WS_TOP_Y - SILL_Y)))


static func _rear(mb) -> void:
	# Rear wall from the sill to the roof edge (slight tumblehome).
	var z := Z_REAR
	var out_dir := Vector3(0.0, 0.0, 1.0)
	var w_lo := side_x(2.14)
	var w_hi := side_x(2.94)
	# Wall bands below and above the rear glass.
	mb.quad("paint", Vector3(-HW, SILL_Y, z), Vector3(HW, SILL_Y, z), Vector3(w_lo, 2.14, z), Vector3(-w_lo, 2.14, z), out_dir)
	mb.quad("paint", Vector3(-w_hi, 2.94, z), Vector3(w_hi, 2.94, z), Vector3(ROOF_HW, ROOF_EDGE_Y, z), Vector3(-ROOF_HW, ROOF_EDGE_Y, z), out_dir)
	# Rear corner pillars next to the glass.
	for side: float in [-1.0, 1.0]:
		var xb := side * 1.05
		mb.quad("paint", Vector3(xb, 2.14, z), Vector3(side * w_lo, 2.14, z), Vector3(side * w_hi, 2.94, z), Vector3(xb, 2.94, z), out_dir)
	# Rear glass (transparent), inset.
	mb.quad("glass", Vector3(-1.05, 2.14, z + 0.012), Vector3(1.05, 2.14, z + 0.012), Vector3(1.05, 2.94, z + 0.012), Vector3(-1.05, 2.94, z + 0.012), out_dir)
	mb.quad("film", Vector3(-1.05, 2.72, z + 0.016), Vector3(1.05, 2.72, z + 0.016), Vector3(1.05, 2.94, z + 0.016), Vector3(-1.05, 2.94, z + 0.016), out_dir)


## Operator livery deco on both sides, the front and the rear.
static func _deco(mb, d: Dictionary) -> void:
	var deco := str(d.get("deco", "band"))
	var y := float(d.get("stripe_y", 1.56))
	for side: float in [-1.0, 1.0]:
		var x := side * (HW + 0.008)
		var out_dir := Vector3(side, 0.0, 0.0)
		_side_band(mb, deco, x, side, y, out_dir)
	# Bands also wrap the front lower panel and the rear.
	_front_band(mb, deco, y)
	_rear_band(mb, deco, y)


static func _side_band(mb, deco: String, x: float, side: float, y: float, out_dir: Vector3) -> void:
	var zc := 0.0
	var len_z := 10.94
	match deco:
		"band":
			mb.box("stripe1", Vector3(x, y, zc), Vector3(0.016, 0.20, len_z))
			mb.box("stripe2", Vector3(x + side * 0.004, y + 0.15, zc), Vector3(0.016, 0.05, len_z))
		"double":
			mb.box("stripe1", Vector3(x, y + 0.10, zc), Vector3(0.016, 0.10, len_z))
			mb.box("stripe2", Vector3(x, y - 0.08, zc), Vector3(0.016, 0.10, len_z))
		"wave":
			mb.box("stripe1", Vector3(x, y, zc), Vector3(0.016, 0.16, len_z))
			var b1 := Basis(Vector3(1, 0, 0), deg_to_rad(-2.2))
			var b2 := Basis(Vector3(1, 0, 0), deg_to_rad(2.2))
			mb.box("stripe2", Vector3(x, y + 0.22, -1.2), Vector3(0.016, 0.08, 8.5), b1)
			mb.box("stripe2", Vector3(x, y + 0.22, 1.2), Vector3(0.016, 0.08, 8.5), b2)
		"arrow":
			mb.box("stripe1", Vector3(x, y, 0.3), Vector3(0.016, 0.26, 9.4))
			var ba := Basis(Vector3(1, 0, 0), deg_to_rad(34.0 * side))
			mb.box("stripe2", Vector3(x, y, 4.85), Vector3(0.016, 0.26, 1.2), ba)
		"twin":
			mb.box("stripe2", Vector3(x, y, zc), Vector3(0.016, 0.32, len_z))
			mb.box("stripe1", Vector3(x + side * 0.004, y, zc), Vector3(0.016, 0.08, len_z))
		_:
			mb.box("stripe1", Vector3(x, y, zc), Vector3(0.016, 0.14, len_z))


static func _front_band(mb, deco: String, _y: float) -> void:
	# Front lower panel stripe below the grille area.
	if deco == "twin":
		mb.box("stripe2", Vector3(0.0, 1.60, Z_FRONT - 0.008), Vector3(2.46, 0.20, 0.016))
		mb.box("stripe1", Vector3(0.0, 1.60, Z_FRONT - 0.014), Vector3(2.46, 0.05, 0.016))
	else:
		mb.box("stripe1", Vector3(0.0, 1.60, Z_FRONT - 0.008), Vector3(2.46, 0.14, 0.016))


static func _rear_band(mb, deco: String, y: float) -> void:
	if deco == "twin":
		mb.box("stripe2", Vector3(0.0, y, Z_REAR + 0.008), Vector3(2.46, 0.26, 0.016))
		mb.box("stripe1", Vector3(0.0, y, Z_REAR + 0.014), Vector3(2.46, 0.07, 0.016))
	else:
		mb.box("stripe1", Vector3(0.0, y, Z_REAR + 0.008), Vector3(2.46, 0.16, 0.016))
