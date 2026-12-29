extends RefCounted
## Bus interior: floor, dash with instrument cluster and speed gauge, steering
## wheel, ticket box, hand rails, seats with headrests, driver seat, roof
## lights and AC vents, windshield frame inside and door steps. Seated
## passengers are a separate low-poly mesh. Everything is added to BusMesh
## objects so each part is one MeshInstance3D (cheap on phones).

const Shell = preload("res://scripts/bus_shell.gd")
const FLOOR_Y := 1.10
const EYE := Vector3(0.62, 2.55, -3.86)
const DRIVER_X := 0.62
const STEER_Y := 2.13
const STEER_Z := -4.36
const ROW_Z0 := -2.55
const ROW_PITCH := 0.72
const SEAT_X := [-0.94, -0.52, 0.52, 0.94]
const CEIL_Y := 2.94
const CLOTH_MATS := ["cloth", "cloth2", "cloth3", "cloth4"]


static func build(main_mb, far_mb, pax_mb, d: Dictionary, info: Dictionary) -> void:
	var rows := int(d.get("seat_rows", 11))
	_floor(main_mb)
	_dash(main_mb)
	_steering(main_mb)
	_driver(main_mb)
	_seats(main_mb, rows)
	_roof(main_mb)
	_frame(main_mb)
	_steps(main_mb, d)
	_far(far_mb)
	_passengers(pax_mb, d, rows, info)
	info["seat_rows"] = rows
	info["seats"] = rows * 4


static func _floor(mb) -> void:
	mb.box("floor", Vector3(0.0, FLOOR_Y - 0.025, 0.0), Vector3(2.36, 0.05, 9.90))
	mb.box("aisle", Vector3(0.0, FLOOR_Y + 0.006, 1.0), Vector3(0.52, 0.012, 7.4))
	# Wheel humps over the rear axle.
	for side: float in [-1.0, 1.0]:
		mb.box("floor", Vector3(0.80 * side, FLOOR_Y + 0.10, 3.25), Vector3(0.84, 0.20, 1.36))
	# Rear engine cover inside.
	mb.box("grey", Vector3(0.0, FLOOR_Y + 0.34, 4.78), Vector3(2.20, 0.68, 0.44))
	for k in 4:
		mb.box("trim_dark", Vector3(0.0, FLOOR_Y + 0.16 + k * 0.10, 4.55), Vector3(1.30, 0.035, 0.03))


static func _dash(mb) -> void:
	# Dashboard spanning the front, top at 2.24 (in frame from the driver eye).
	mb.box("dash", Vector3(0.0, 2.07, -4.86), Vector3(2.34, 0.34, 0.40))
	mb.box("dash", Vector3(0.0, 2.25, -4.95), Vector3(2.34, 0.06, 0.62))
	# Instrument binnacle in front of the driver.
	mb.box("dash", Vector3(DRIVER_X, 2.22, -4.66), Vector3(0.62, 0.30, 0.26))
	mb.box("trim_dark", Vector3(DRIVER_X, 2.23, -4.525), Vector3(0.56, 0.24, 0.03))
	# Speed gauge (left, big) and tacho (right, small) facing the driver.
	_gauge(mb, Vector3(DRIVER_X - 0.13, 2.24, -4.505), 0.095, 0.55)
	_gauge(mb, Vector3(DRIVER_X + 0.14, 2.24, -4.505), 0.075, -0.9)
	# Small warning lights between the gauges.
	for k in 3:
		mb.box("marker", Vector3(DRIVER_X + 0.01 + k * 0.0, 2.33 - k * 0.045, -4.505), Vector3(0.035, 0.022, 0.012))
	# Center switch panel and radio slot.
	mb.box("trim_dark", Vector3(0.02, 2.18, -4.64), Vector3(0.44, 0.22, 0.04))
	for k in 4:
		mb.box("grey", Vector3(-0.12 + k * 0.09, 2.22, -4.615), Vector3(0.06, 0.05, 0.02))
	# Ticket box on the dash near the aisle with a slot on top.
	mb.box("paint2", Vector3(-0.42, 2.29, -4.70), Vector3(0.30, 0.16, 0.24))
	mb.box("trim_dark", Vector3(-0.42, 2.372, -4.70), Vector3(0.20, 0.012, 0.06))
	mb.box("chrome", Vector3(-0.42, 2.33, -4.578), Vector3(0.16, 0.03, 0.012))
	# Grab rail on the dash left of the driver.
	mb.box("chrome", Vector3(-0.20, 2.22, -4.64), Vector3(0.26, 0.035, 0.035))


static func _gauge(mb, c: Vector3, r: float, needle: float) -> void:
	# Round gauge: dark bezel, white face, needle and hub (axis along +Z).
	mb.prism("trim_dark", c + Vector3(0, 0, -0.012), c + Vector3(0, 0, 0.008), r * 1.16, 16)
	mb.prism("gauge_face", c + Vector3(0, 0, 0.006), c + Vector3(0, 0, 0.012), r, 16)
	var nb := Basis(Vector3(0, 0, 1), needle)
	mb.box("trim_dark", c + Vector3(sin(needle) * r * 0.38, cos(needle) * r * 0.38, 0.016), Vector3(0.016, r * 0.80, 0.008), nb)
	mb.prism("trim_dark", c + Vector3(0, 0, 0.012), c + Vector3(0, 0, 0.022), r * 0.14, 8)
	for k in 6:
		var a := TAU * float(k) / 12.0 - 2.3
		mb.box("trim_dark", c + Vector3(sin(a) * r * 0.82, cos(a) * r * 0.82, 0.014), Vector3(0.010, 0.022, 0.006), Basis(Vector3(0, 0, 1), -a))


static func _steering(mb) -> void:
	# Steering wheel, 3 spokes, hub and column, raked 20 degrees from vertical.
	var n := Vector3(0.0, sin(0.35), cos(0.35))
	var c := Vector3(DRIVER_X, STEER_Y, STEER_Z)
	mb.ring("trim_dark", c, n, 0.205, 0.024, 18, 6)
	mb.prism("trim_dark", c, c + n * 0.05, 0.062, 10)
	mb.prism("chrome", c + n * 0.05, c + n * 0.062, 0.022, 8)
	var right := Vector3(1, 0, 0)
	var up := n.cross(right).normalized() * -1.0
	for ang in [0.0, 2.0944, -2.0944]:
		var d := right * sin(ang) + up * cos(ang)
		var mid := c + d * 0.105
		mb.box("trim_dark", mid, Vector3(0.045, 0.17, 0.026), Basis(Vector3(0, 0, 1), -ang) * Basis(Vector3(1, 0, 0), -0.35))
	# Column down into the dash.
	mb.prism("trim_dark", c - n * 0.02, Vector3(DRIVER_X, 2.02, -4.56), 0.042, 8)


static func _driver(mb) -> void:
	# Driver seat (right-hand drive, like Bangladesh): pedestal, cushion,
	# backrest and headrest.
	mb.box("trim_dark", Vector3(DRIVER_X, FLOOR_Y + 0.16, -4.02), Vector3(0.44, 0.32, 0.44))
	mb.box("seat", Vector3(DRIVER_X, 1.50, -4.02), Vector3(0.50, 0.12, 0.50))
	mb.box("seat2", Vector3(DRIVER_X, 1.52, -4.02), Vector3(0.40, 0.03, 0.40))
	var back := Basis(Vector3(1, 0, 0), deg_to_rad(-8.0))
	mb.box("seat", Vector3(DRIVER_X, 1.90, -3.79), Vector3(0.48, 0.74, 0.12), back)
	mb.box("seat2", Vector3(DRIVER_X, 2.31, -3.76), Vector3(0.30, 0.20, 0.11), back)
	for side: float in [-1.0, 1.0]:
		mb.box("trim_dark", Vector3(DRIVER_X + 0.26 * side, 1.72, -3.95), Vector3(0.04, 0.05, 0.34))


static func _seats(mb, rows: int) -> void:
	var back := Basis(Vector3(1, 0, 0), deg_to_rad(-9.0))
	for row in rows:
		var z := ROW_Z0 + float(row) * ROW_PITCH
		for x in SEAT_X:
			var sx: float = float(x) + 0.0
			mb.box("trim_dark", Vector3(sx, FLOOR_Y + 0.17, z + 0.20), Vector3(0.06, 0.34, 0.06))
			mb.box("seat", Vector3(sx, 1.52, z), Vector3(0.40, 0.11, 0.44))
			mb.box("seat", Vector3(sx, 1.88, z + 0.212), Vector3(0.40, 0.62, 0.10), back)
			mb.box("seat2", Vector3(sx, 2.27, z + 0.252), Vector3(0.26, 0.20, 0.10), back)
			# Armrest on the aisle side.
			if absf(float(x)) < 0.7:
				mb.box("grey", Vector3(float(x) * 1.10, 1.70, z + 0.02), Vector3(0.035, 0.04, 0.30))


static func _roof(mb) -> void:
	# Ceiling panel and centre AC duct.
	mb.box("ceiling", Vector3(0.0, CEIL_Y + 0.02, 0.0), Vector3(2.24, 0.04, 9.90))
	mb.box("ceiling", Vector3(0.0, CEIL_Y - 0.04, 0.5), Vector3(0.56, 0.10, 8.6))
	# Roof lights: two long warm strips along the aisle.
	for side: float in [-1.0, 1.0]:
		mb.box("roof_light", Vector3(0.66 * side, CEIL_Y - 0.012, 0.6), Vector3(0.11, 0.03, 7.4))
	# AC vents along the duct (6 per side).
	for i in 6:
		var z := -2.6 + float(i) * 1.36
		for side: float in [-1.0, 1.0]:
			mb.box("trim_dark", Vector3(0.34 * side, CEIL_Y - 0.095, z), Vector3(0.20, 0.02, 0.30))
			mb.box("grey", Vector3(0.58 * side, CEIL_Y - 0.06, z), Vector3(0.14, 0.02, 0.26))
	# Hand rails: a vertical pole at the door and an overhead rail along the aisle.
	mb.prism("chrome", Vector3(-0.72, FLOOR_Y, -4.36), Vector3(-0.72, CEIL_Y, -4.36), 0.020, 8)
	mb.prism("chrome", Vector3(-0.70, FLOOR_Y, -3.52), Vector3(-0.70, CEIL_Y, -3.52), 0.020, 8)
	mb.prism("chrome", Vector3(0.0, CEIL_Y - 0.16, -2.4), Vector3(0.0, CEIL_Y - 0.16, 4.3), 0.020, 8)
	for z in [-2.2, 0.4, 3.0, 4.3]:
		mb.prism("chrome", Vector3(0.0, CEIL_Y - 0.16, z), Vector3(0.0, CEIL_Y - 0.08, z), 0.018, 6)


static func _frame(mb) -> void:
	# Interior windshield frame: top header, A-pillar trims and the dash cowl.
	mb.box("ceiling", Vector3(0.0, 2.98, -5.02), Vector3(2.18, 0.10, 0.26))
	for side: float in [-1.0, 1.0]:
		var basis := Basis(Vector3(1, 0, 0), atan2(-(Shell.WS_TOP_Z - Shell.Z_FRONT), Shell.WS_TOP_Y - Shell.SILL_Y))
		mb.box("ceiling", Vector3(1.13 * side, 2.52, -5.27), Vector3(0.07, 1.06, 0.11), basis)
	mb.box("ceiling", Vector3(0.0, 2.02, -5.30), Vector3(2.24, 0.08, 0.30))


static func _steps(mb, d: Dictionary) -> void:
	# Door steps inside the front door (and the middle door of a city bus).
	mb.box("grey", Vector3(-0.90, 0.98, -4.15), Vector3(0.54, 0.05, 0.90))
	mb.box("trim_dark", Vector3(-0.62, 0.86, -4.15), Vector3(0.04, 0.26, 0.90))
	mb.box("grey", Vector3(-0.90, 0.70, -4.15), Vector3(0.42, 0.05, 0.84))
	if str(d.get("drive_style", "coach")) == "city":
		mb.box("grey", Vector3(-0.90, 0.98, 0.675), Vector3(0.54, 0.05, 1.20))


static func _passengers(mb, d: Dictionary, rows: int, info: Dictionary) -> void:
	# Seated low-poly figures in some seats: torso, shoulders and head.
	var picks := [
		[0, 0], [0, 2], [1, 1], [1, 3], [2, 0], [2, 2], [3, 3], [4, 0],
		[4, 2], [5, 1], [5, 2], [6, 0], [6, 3], [7, 1], [8, 0], [8, 2],
		[9, 3], [10, 0], [10, 2], [10, 3],
	]
	var n := 0
	for i in picks.size():
		var r := int(picks[i][0])
		var c := int(picks[i][1])
		if r >= rows:
			continue
		var x := float(SEAT_X[c])
		var z := ROW_Z0 + float(r) * ROW_PITCH + 0.05
		var cloth := str(CLOTH_MATS[i % CLOTH_MATS.size()])
		var lean := 0.06 * float((i % 3) - 1)
		mb.box(cloth, Vector3(x, 1.86, z + 0.21 + lean), Vector3(0.34, 0.50, 0.24))
		mb.box(cloth, Vector3(x, 2.10, z + 0.21 + lean), Vector3(0.42, 0.12, 0.24))
		mb.box("skin", Vector3(x, 2.24, z + 0.21 + lean), Vector3(0.19, 0.22, 0.19))
		mb.box("trim_dark", Vector3(x, 2.34, z + 0.20 + lean), Vector3(0.21, 0.07, 0.21))
		n += 1
	info["passengers"] = n


static func _far(mb) -> void:
	# One dark block that stands in for the interior at long distance.
	mb.box("floor", Vector3(0.0, 1.62, 0.0), Vector3(2.30, 1.00, 9.70))
	mb.box("dash", Vector3(0.0, 2.10, -4.86), Vector3(2.30, 0.34, 0.40))
