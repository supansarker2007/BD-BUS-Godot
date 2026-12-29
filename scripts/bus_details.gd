extends RefCounted
## Exterior details of the bus: bumpers, grille, two headlights per side,
## tail lights, wipers, destination board, doors, luggage bays, fuel cap,
## side markers, roof AC unit, roof rack, exhaust and mirror arms.
## Geometry goes into a BusMesh; lamp counts go into info.

const Shell = preload("res://scripts/bus_shell.gd")
const HW := 1.27
const ZF := -5.50
const ZR := 5.50
const MIRROR_X := 1.42
const MIRROR_Y := 2.66
const MIRROR_Z := -5.78
const GLASS_Z := -5.715
const WIPER_RAKE := 0.350


static func side_strip(mb, side: float, z0: float, z1: float, y0: float, y1: float, mat: String, out: float = 0.014) -> void:
	mb.quad(mat, Shell.spt(side, y0, z0, out), Shell.spt(side, y0, z1, out), Shell.spt(side, y1, z1, out), Shell.spt(side, y1, z0, out), Vector3(side, 0.12, 0.0))


static func build(mb, d: Dictionary, info: Dictionary) -> void:
	_bumpers(mb, d)
	_front(mb, d, info)
	_rear(mb, d, info)
	_glass_trim(mb, d)
	_doors(mb, d)
	_luggage(mb, d)
	_small(mb, d, info)
	_roof_items(mb, d)
	_mirrors_geo(mb, d, info)


static func _bumpers(mb, d: Dictionary) -> void:
	var mat := str(d.get("bumper_mat", "bumper"))
	# Front bumper: main beam plus wrap-around corners and a dark lower lip.
	mb.box(mat, Vector3(0.0, 0.82, -5.62), Vector3(2.58, 0.30, 0.26))
	for side: float in [-1.0, 1.0]:
		mb.box(mat, Vector3(1.21 * side, 0.82, -5.44), Vector3(0.16, 0.30, 0.44))
	mb.box("trim_dark", Vector3(0.0, 0.585, -5.62), Vector3(2.42, 0.10, 0.22))
	mb.box("plate", Vector3(0.0, 0.82, -5.757), Vector3(0.52, 0.15, 0.02))
	# Rear bumper.
	mb.box(mat, Vector3(0.0, 0.82, 5.62), Vector3(2.58, 0.30, 0.26))
	for side: float in [-1.0, 1.0]:
		mb.box(mat, Vector3(1.21 * side, 0.82, 5.44), Vector3(0.16, 0.30, 0.44))
	mb.box("trim_dark", Vector3(0.0, 0.585, 5.62), Vector3(2.42, 0.10, 0.22))
	mb.box("plate", Vector3(0.0, 0.82, 5.757), Vector3(0.52, 0.15, 0.02))


static func _front(mb, d: Dictionary, info: Dictionary) -> void:
	var front := str(d.get("front", "scania"))
	var lamps := str(d.get("lamps", "swept"))
	var z := ZF - 0.012
	# Grille and badge per front style.
	match front:
		"scania":
			mb.box("trim_dark", Vector3(0.0, 1.29, ZF - 0.015), Vector3(1.02, 0.36, 0.05))
			for k in 3:
				mb.box("chrome", Vector3(0.0, 1.19 + k * 0.10, z - 0.010), Vector3(0.94, 0.035, 0.03))
		"volvo":
			mb.box("trim_dark", Vector3(0.0, 1.29, ZF - 0.015), Vector3(0.90, 0.32, 0.05))
			mb.box("chrome", Vector3(0.0, 1.29, z - 0.010), Vector3(0.96, 0.06, 0.03), Basis(Vector3(0, 0, 1), deg_to_rad(-24)))
			mb.box("chrome", Vector3(0.0, 1.29, z - 0.014), Vector3(0.17, 0.17, 0.03), Basis(Vector3(0, 0, 1), deg_to_rad(45)))
		"hyundai":
			mb.box("trim_dark", Vector3(0.0, 1.28, ZF - 0.015), Vector3(1.20, 0.42, 0.05))
			mb.box("paint2", Vector3(0.0, 1.28, z - 0.008), Vector3(0.86, 0.16, 0.03))
		"merc":
			mb.box("trim_dark", Vector3(0.0, 1.29, ZF - 0.015), Vector3(0.96, 0.34, 0.05))
			for k in 2:
				mb.box("chrome", Vector3(0.0, 1.22 + k * 0.14, z - 0.010), Vector3(0.88, 0.035, 0.03))
			mb.box("chrome", Vector3(0.0, 1.29, z - 0.014), Vector3(0.05, 0.24, 0.03))
			mb.box("chrome", Vector3(0.0, 1.29, z - 0.014), Vector3(0.05, 0.24, 0.03), Basis(Vector3(0, 0, 1), deg_to_rad(60)))
			mb.box("chrome", Vector3(0.0, 1.29, z - 0.014), Vector3(0.05, 0.24, 0.03), Basis(Vector3(0, 0, 1), deg_to_rad(-60)))
		_:
			mb.box("paint2", Vector3(0.0, 1.28, z + 0.004), Vector3(0.86, 0.26, 0.04))
			mb.box("chrome", Vector3(0.0, 1.28, z - 0.012), Vector3(0.36, 0.10, 0.03))
	# Two headlights per side (all lamps styles), with a dark bezel behind.
	var hl := 0
	match lamps:
		"round":
			for side: float in [-1.0, 1.0]:
				mb.box("trim_dark", Vector3(0.92 * side, 1.30, ZF - 0.012), Vector3(0.76, 0.30, 0.05))
				mb.prism("headlight", Vector3(1.06 * side, 1.30, ZF - 0.035), Vector3(1.06 * side, 1.30, ZF - 0.075), 0.125, 14)
				mb.prism("headlight", Vector3(0.68 * side, 1.30, ZF - 0.035), Vector3(0.68 * side, 1.30, ZF - 0.075), 0.100, 12)
				hl = 2
		"quad":
			for side: float in [-1.0, 1.0]:
				mb.box("trim_dark", Vector3(0.92 * side, 1.30, ZF - 0.012), Vector3(0.78, 0.32, 0.05))
				mb.box("headlight", Vector3(1.08 * side, 1.30, ZF - 0.045), Vector3(0.24, 0.21, 0.06))
				mb.box("headlight", Vector3(0.76 * side, 1.30, ZF - 0.045), Vector3(0.24, 0.21, 0.06))
				hl = 2
		"stack":
			for side: float in [-1.0, 1.0]:
				mb.box("trim_dark", Vector3(0.99 * side, 1.28, ZF - 0.012), Vector3(0.42, 0.50, 0.05))
				mb.box("headlight", Vector3(0.99 * side, 1.40, ZF - 0.045), Vector3(0.32, 0.16, 0.06))
				mb.box("headlight", Vector3(0.99 * side, 1.16, ZF - 0.045), Vector3(0.32, 0.16, 0.06))
				hl = 2
		_:
			# swept: one wide lamp and one smaller inner lamp per side.
			for side: float in [-1.0, 1.0]:
				mb.box("trim_dark", Vector3(0.86 * side, 1.30, ZF - 0.012), Vector3(0.90, 0.30, 0.05))
				mb.box("headlight", Vector3(1.04 * side, 1.30, ZF - 0.045), Vector3(0.34, 0.22, 0.06))
				mb.box("headlight", Vector3(0.68 * side, 1.30, ZF - 0.045), Vector3(0.24, 0.19, 0.06))
				hl = 2
	info["headlights_left"] = hl
	info["headlights_right"] = hl
	# Fog lamps in the bumper corners.
	for side: float in [-1.0, 1.0]:
		mb.box("headlight", Vector3(0.98 * side, 0.82, -5.756), Vector3(0.18, 0.10, 0.03))


static func _rear(mb, d: Dictionary, info: Dictionary) -> void:
	var rear := str(d.get("rear", "grille"))
	var z := ZR + 0.012
	match rear:
		"vent":
			mb.box("paint2", Vector3(0.0, 1.30, ZR + 0.010), Vector3(1.12, 0.44, 0.04))
			for k in 5:
				mb.box("grey", Vector3(0.0, 1.14 + k * 0.08, z + 0.012), Vector3(1.00, 0.035, 0.03))
		"smooth":
			mb.box("paint2", Vector3(0.0, 1.30, ZR + 0.010), Vector3(1.12, 0.44, 0.04))
		"high":
			mb.box("trim_dark", Vector3(0.0, 1.30, ZR + 0.010), Vector3(1.12, 0.48, 0.04))
			for k in 4:
				mb.box("grey", Vector3(0.0, 1.14 + k * 0.10, z + 0.012), Vector3(1.00, 0.04, 0.03))
		_:
			mb.box("trim_dark", Vector3(0.0, 1.30, ZR + 0.010), Vector3(1.12, 0.48, 0.04))
			for k in 4:
				mb.box("grey", Vector3(0.0, 1.14 + k * 0.10, z + 0.012), Vector3(1.00, 0.04, 0.03))
	# Two tail lamps per side (red) and a reversing lamp.
	var tl := 0
	for side: float in [-1.0, 1.0]:
		mb.box("trim_dark", Vector3(0.98 * side, 1.30, ZR + 0.010), Vector3(0.40, 0.46, 0.04))
		mb.box("tail", Vector3(0.98 * side, 1.42, ZR + 0.040), Vector3(0.34, 0.18, 0.05))
		mb.box("tail", Vector3(0.98 * side, 1.19, ZR + 0.040), Vector3(0.34, 0.12, 0.05))
		mb.box("plate", Vector3(1.13 * side, 1.19, ZR + 0.040), Vector3(0.10, 0.12, 0.05))
		tl = 2
	info["taillights_left"] = tl
	info["taillights_right"] = tl


static func _glass_trim(mb, d: Dictionary) -> void:
	# Windscreen rubber frame and two wipers lying on the raked glass.
	var zc := (ZF + Shell.WS_TOP_Z) * 0.5
	var yc := (Shell.SILL_Y + Shell.WS_TOP_Y) * 0.5
	var plen := Vector2(Shell.WS_TOP_Y - Shell.SILL_Y, ZF - Shell.WS_TOP_Z).length()
	var basis := Basis(Vector3(1, 0, 0), WIPER_RAKE)
	for side: float in [-1.0, 1.0]:
		mb.box("trim_dark", Vector3(side * 1.19, yc, zc - 0.015), Vector3(0.09, plen + 0.04, 0.10), basis)
	mb.box("trim_dark", Vector3(0.0, Shell.SILL_Y + 0.02, ZF - 0.012), Vector3(2.38, 0.08, 0.08))
	mb.box("trim_dark", Vector3(0.0, Shell.WS_TOP_Y - 0.01, Shell.WS_TOP_Z - 0.012), Vector3(2.30, 0.08, 0.08))
	# Wipers: pivot on the lower windscreen, arm along the glass, blade at top.
	var up := Vector3(0.0, cos(WIPER_RAKE), sin(WIPER_RAKE))
	var outn := Vector3(0.0, sin(WIPER_RAKE), -cos(WIPER_RAKE))
	for i in 2:
		var px := -0.60 if i == 0 else 0.06
		var slant := deg_to_rad(22.0 if i == 0 else -18.0)
		var wb := Basis(Vector3(1, 0, 0), WIPER_RAKE) * Basis(Vector3(0, 0, 1), slant)
		var p0 := Vector3(px, Shell.SILL_Y + 0.08, ZF + 0.03) + outn * 0.035
		var p1 := p0 + (wb * Vector3(0, 0.66, 0))
		mb.box("trim_dark", p0 + (p1 - p0) * 0.5, Vector3(0.03, 0.66, 0.03), wb)
		mb.box("trim_dark", p1 - (p1 - p0).normalized() * 0.10 + outn * 0.02, Vector3(0.50, 0.045, 0.035), wb)
		mb.prism("trim_dark", p0 - outn * 0.04, p0 + outn * 0.03, 0.035, 8)
	# Destination board above the windscreen (the text label is added by bus_look).
	mb.box("sign", Vector3(0.0, 3.25, -5.155), Vector3(2.08, 0.30, 0.08))
	mb.box("paint", Vector3(0.0, 3.41, -5.16), Vector3(2.14, 0.05, 0.12))
	# Front logo plate on the panel above the stripe.
	mb.box("paint2", Vector3(0.0, 1.84, ZF - 0.008), Vector3(0.86, 0.20, 0.02))


static func _doors(mb, d: Dictionary) -> void:
	# Front passenger door on the left side, z -4.92..-3.95: seam lines, lever
	# and the entry step. The glass pane is part of the shell.
	var z0 := -4.92
	var z1 := -3.95
	mb.box("paint2", Vector3(-1.282, 1.32, (z0 + z1) * 0.5), Vector3(0.03, 1.38, z1 - z0 - 0.03))
	mb.box("trim_dark", Vector3(-1.296, 1.32, z0), Vector3(0.03, 1.42, 0.035))
	mb.box("trim_dark", Vector3(-1.296, 1.32, z1), Vector3(0.03, 1.42, 0.035))
	mb.box("trim_dark", Vector3(-1.296, 0.63, (z0 + z1) * 0.5), Vector3(0.03, 0.035, z1 - z0))
	mb.box("trim_dark", Vector3(-1.296, 2.01, (z0 + z1) * 0.5), Vector3(0.03, 0.035, z1 - z0))
	mb.box("chrome", Vector3(-1.31, 1.66, -4.08), Vector3(0.04, 0.06, 0.22))
	side_strip(mb, -1.0, z0 - 0.025, z0 + 0.025, Shell.SILL_Y, Shell.ROOF_EDGE_Y, "trim_dark", 0.018)
	side_strip(mb, -1.0, z1 - 0.025, z1 + 0.025, Shell.SILL_Y, Shell.ROOF_EDGE_Y, "trim_dark", 0.018)
	# Entry steps below the door.
	mb.box("grey", Vector3(-1.22, 0.66, -4.15), Vector3(0.20, 0.05, 0.84))
	mb.box("grey", Vector3(-1.19, 0.92, -4.15), Vector3(0.16, 0.05, 0.80))
	if str(d.get("drive_style", "coach")) == "city":
		# City buses get a wide second door at the middle left.
		var mz0 := 0.05
		var mz1 := 1.30
		mb.box("paint2", Vector3(-1.282, 1.32, (mz0 + mz1) * 0.5), Vector3(0.03, 1.38, mz1 - mz0 - 0.03))
		mb.box("trim_dark", Vector3(-1.296, 1.32, mz0), Vector3(0.03, 1.42, 0.035))
		mb.box("trim_dark", Vector3(-1.296, 1.32, mz1), Vector3(0.03, 1.42, 0.035))
		mb.box("trim_dark", Vector3(-1.296, 0.63, (mz0 + mz1) * 0.5), Vector3(0.03, 0.035, mz1 - mz0))
		mb.box("trim_dark", Vector3(-1.296, 2.01, (mz0 + mz1) * 0.5), Vector3(0.03, 0.035, mz1 - mz0))
		side_strip(mb, -1.0, mz0 - 0.025, mz0 + 0.025, Shell.SILL_Y, Shell.ROOF_EDGE_Y, "trim_dark", 0.018)
		side_strip(mb, -1.0, mz1 - 0.025, mz1 + 0.025, Shell.SILL_Y, Shell.ROOF_EDGE_Y, "trim_dark", 0.018)
		mb.box("grey", Vector3(-1.22, 0.66, 0.675), Vector3(0.20, 0.05, 1.12))


static func _luggage(mb, d: Dictionary) -> void:
	# Luggage bay panels along both sides between the wheel arches.
	for side: float in [-1.0, 1.0]:
		var x := side * (HW + 0.012)
		for zc: float in [-1.62, 0.0, 1.62]:
			mb.box("paint2", Vector3(x, 1.08, zc), Vector3(0.020, 0.72, 1.48))
			mb.box("chrome", Vector3(x + side * 0.012, 1.36, zc + 0.56), Vector3(0.03, 0.05, 0.18))
		for zs: float in [-2.40, -2.38, -0.81, 0.81, 2.38, 2.40]:
			mb.box("trim_dark", Vector3(x, 1.08, zs), Vector3(0.024, 0.74, 0.03))
		mb.box("trim_dark", Vector3(x, 0.72, 0.0), Vector3(0.024, 0.03, 4.80))
		mb.box("trim_dark", Vector3(x, 1.44, 0.0), Vector3(0.024, 0.03, 4.80))


static func _small(mb, d: Dictionary, info: Dictionary) -> void:
	# Side marker lights (amber, static) and the fuel cap on the right side.
	var n := 0
	for side: float in [-1.0, 1.0]:
		for z: float in [-4.55, -2.15, 2.15, 4.55]:
			mb.box("marker", Vector3(side * (HW + 0.014), 1.90, z), Vector3(0.02, 0.05, 0.11))
			n += 1
	info["markers"] = n
	mb.prism("trim_dark", Vector3(HW + 0.001, 0.98, 2.48), Vector3(HW + 0.030, 0.98, 2.48), 0.075, 12)
	mb.prism("chrome", Vector3(HW + 0.026, 0.98, 2.48), Vector3(HW + 0.040, 0.98, 2.48), 0.032, 8)
	# Exhaust pipe under the rear left corner.
	mb.prism("trim_dark", Vector3(-0.95, 0.48, 5.05), Vector3(-1.30, 0.44, 5.30), 0.055, 10)
	mb.prism("chrome", Vector3(-1.29, 0.44, 5.29), Vector3(-1.36, 0.43, 5.35), 0.045, 10)


static func _roof_items(mb, d: Dictionary) -> void:
	var style := str(d.get("roof_style", "ac"))
	var crown := Shell.ROOF_CROWN_Y
	if style == "sleeper":
		# Raised sleeper coaches get a long roof pod with the AC on top.
		mb.box("paint", Vector3(0.0, crown + 0.05, 0.0), Vector3(1.62, 0.24, 8.60))
		mb.box("stripe1", Vector3(0.0, crown + 0.05, -4.305), Vector3(1.58, 0.16, 0.03))
		mb.box("roof", Vector3(0.0, crown + 0.22, 1.60), Vector3(1.34, 0.18, 2.40))
		mb.box("grey", Vector3(0.0, crown + 0.32, 1.60), Vector3(1.10, 0.03, 1.70))
	elif style == "ac":
		mb.box("roof", Vector3(0.0, crown + 0.12, 1.50), Vector3(1.56, 0.22, 2.60))
		mb.box("grey", Vector3(0.0, crown + 0.24, 1.50), Vector3(1.28, 0.03, 1.90))
		for k in 3:
			mb.box("trim_dark", Vector3(0.0, crown + 0.10, 0.75 + k * 0.75), Vector3(1.58, 0.035, 0.36))
	else:
		mb.box("roof", Vector3(0.0, crown + 0.08, 1.60), Vector3(1.38, 0.16, 2.00))
		mb.box("grey", Vector3(0.0, crown + 0.17, 1.60), Vector3(1.10, 0.03, 1.50))
	# Roof rack: two rails with legs and three cross bars.
	for side: float in [-1.0, 1.0]:
		mb.box("grey", Vector3(0.92 * side, 3.20, -0.2), Vector3(0.05, 0.05, 6.20))
		for z: float in [-3.0, -1.0, 1.0, 2.6]:
			mb.box("trim_dark", Vector3(0.92 * side, 3.14, z), Vector3(0.04, 0.10, 0.04))
	for z: float in [-2.6, -0.2, 2.2]:
		mb.box("trim_dark", Vector3(0.0, 3.225, z), Vector3(1.88, 0.04, 0.05))
	# Roof marker lamps: three amber at the front, two red at the rear.
	for x: float in [-0.58, 0.0, 0.58]:
		mb.box("marker", Vector3(x, 3.35, -5.105), Vector3(0.13, 0.06, 0.05))
	for x: float in [-0.80, 0.80]:
		mb.box("tail", Vector3(x, 3.16, 5.515), Vector3(0.11, 0.07, 0.04))


static func _mirrors_geo(mb, d: Dictionary, info: Dictionary) -> void:
	var style := str(d.get("mirror", "standard"))
	for side: float in [-1.0, 1.0]:
		var sx := float(side)
		var x := MIRROR_X * sx
		# Two arms from the front corner / A-pillar out to the housing.
		mb.prism("trim_dark", Vector3(1.18 * sx, 3.00, -5.24), Vector3(x, 2.84, MIRROR_Z), 0.024, 8)
		mb.prism("trim_dark", Vector3(1.23 * sx, 2.44, -5.44), Vector3(x, 2.52, MIRROR_Z + 0.01), 0.022, 8)
		mb.box("trim_dark", Vector3(x, 2.92, MIRROR_Z + 0.02), Vector3(0.06, 0.08, 0.08))
		if style == "city":
			mb.box("trim_dark", Vector3(x, MIRROR_Y, MIRROR_Z), Vector3(0.15, 0.48, 0.10))
			mb.box("trim_dark", Vector3(x, MIRROR_Y - 0.26, MIRROR_Z), Vector3(0.13, 0.08, 0.09))
		elif style == "coach":
			mb.box("trim_dark", Vector3(x, MIRROR_Y, MIRROR_Z), Vector3(0.20, 0.40, 0.11))
			mb.box("trim_dark", Vector3(x, 2.36, MIRROR_Z + 0.01), Vector3(0.16, 0.14, 0.09))
		else:
			mb.box("trim_dark", Vector3(x, MIRROR_Y, MIRROR_Z), Vector3(0.19, 0.38, 0.10))
	info["mirrors"] = 2
