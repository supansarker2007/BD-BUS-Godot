extends Node3D
## BRTC-style Bangladeshi coach built from simple meshes (light for phones).
## body: green lower body, cream roof, yellow stripe, dark windows, lights,
## mirrors, destination board, bumper, seats, dashboard and steering wheel.
## Wheels are added as children of the VehicleWheel3D nodes.

var _mat: Dictionary = {}
var left_lamps: Array = []
var right_lamps: Array = []


func build(wheels: Array) -> void:
	_make_materials()
	_build_body()
	_build_interior()
	_build_wheels(wheels)


func _make_materials() -> void:
	_mat["green"] = _m(Color(0.03, 0.40, 0.20), 0.15, 0.50)
	_mat["green_dark"] = _m(Color(0.02, 0.25, 0.13), 0.10, 0.60)
	_mat["cream"] = _m(Color(0.88, 0.87, 0.82), 0.05, 0.60)
	_mat["stripe"] = _m(Color(0.96, 0.78, 0.10), 0.10, 0.50)
	_mat["red"] = _m(Color(0.68, 0.10, 0.08), 0.10, 0.55)
	_mat["glass"] = _m(Color(0.05, 0.10, 0.14), 0.35, 0.15)
	_mat["black"] = _m(Color(0.05, 0.05, 0.06), 0.10, 0.70)
	_mat["grey"] = _m(Color(0.30, 0.31, 0.33), 0.20, 0.65)
	_mat["chrome"] = _m(Color(0.72, 0.74, 0.77), 0.75, 0.28)
	_mat["tyre"] = _m(Color(0.045, 0.045, 0.05), 0.0, 0.95)
	_mat["hub"] = _m(Color(0.62, 0.63, 0.66), 0.55, 0.35)
	_mat["seat"] = _m(Color(0.22, 0.30, 0.48), 0.0, 0.85)
	_mat["floor"] = _m(Color(0.15, 0.15, 0.16), 0.0, 0.90)
	_mat["headlight"] = _m(Color(0.98, 0.94, 0.78), 0.1, 0.25)
	_mat["headlight"].emission_enabled = true
	_mat["headlight"].emission = Color(1.0, 0.92, 0.65)
	_mat["headlight"].emission_energy_multiplier = 1.4
	_mat["tail"] = _m(Color(0.72, 0.06, 0.05), 0.1, 0.35)
	_mat["tail"].emission_enabled = true
	_mat["tail"].emission = Color(0.9, 0.08, 0.05)
	_mat["tail"].emission_energy_multiplier = 0.9
	_mat["plate"] = _m(Color(0.92, 0.92, 0.88), 0.0, 0.60)
	_mat["sign"] = _m(Color(0.04, 0.04, 0.05), 0.0, 0.80)


func _m(color: Color, metallic: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = rough
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat_key: String, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = _mat[mat_key]
	mi.position = pos
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _lamp(parent: Node3D, size: Vector3, pos: Vector3, side: int) -> void:
	# Amber indicator lamp with its own material so it can blink.
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.34, 0.05)
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.55, 0.05)
	mat.emission_energy_multiplier = 0.0
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	var rec := {"mat": mat}
	if side < 0:
		left_lamps.append(rec)
	else:
		right_lamps.append(rec)


func _build_body() -> void:
	var body := Node3D.new()
	body.name = "Body"
	add_child(body)

	# Chassis and underside.
	_box(body, Vector3(2.25, 0.34, 10.5), Vector3(0, 0.62, 0), "black")
	_box(body, Vector3(1.7, 0.45, 1.3), Vector3(0.0, 0.72, 1.8), "grey")   # fuel tank
	_box(body, Vector3(0.16, 0.16, 0.5), Vector3(-1.22, 0.78, 5.35), "chrome")  # exhaust

	# Lower body (green) up to the window sill.
	_box(body, Vector3(2.5, 1.46, 11.0), Vector3(0, 1.18, 0), "green")
	_box(body, Vector3(2.53, 0.16, 11.0), Vector3(0, 1.72, 0), "stripe")
	_box(body, Vector3(2.53, 0.06, 11.0), Vector3(0, 1.84, 0), "red")
	# Skirt below the body.
	_box(body, Vector3(2.46, 0.16, 10.9), Vector3(0, 0.48, 0), "green_dark")

	# Window band glass (both sides), then green pillars over it.
	_box(body, Vector3(2.36, 1.04, 9.0), Vector3(0, 2.62, -0.15), "glass")
	_box(body, Vector3(2.5, 1.18, 0.88), Vector3(0, 2.60, -4.95), "green")    # front corner pillars / cab sides
	_box(body, Vector3(2.5, 1.18, 0.62), Vector3(0, 2.60, 4.95), "green")     # rear pillars
	var pillar_z := [-4.45, -3.45, -2.45, -1.45, -0.45, 0.55, 1.55, 2.55, 3.55, 4.55]
	for z in pillar_z:
		_box(body, Vector3(2.54, 1.20, 0.16), Vector3(0, 2.60, z), "green")
	# Window sill and top trim.
	_box(body, Vector3(2.53, 0.12, 9.2), Vector3(0, 2.06, -0.15), "green_dark")
	_box(body, Vector3(2.53, 0.10, 9.2), Vector3(0, 3.16, -0.15), "cream")

	# Roof, AC unit, roof hatch and marker lamps.
	_box(body, Vector3(2.5, 0.22, 11.0), Vector3(0, 3.31, 0), "cream")
	_box(body, Vector3(2.54, 0.08, 11.02), Vector3(0, 3.19, 0), "green")
	_box(body, Vector3(1.8, 0.28, 3.0), Vector3(0, 3.56, 1.3), "cream")
	_box(body, Vector3(1.84, 0.06, 2.2), Vector3(0, 3.43, 1.3), "grey")
	_box(body, Vector3(0.7, 0.10, 0.7), Vector3(0, 3.46, -2.6), "grey")
	for x in [-0.85, 0.0, 0.85]:
		_box(body, Vector3(0.14, 0.06, 0.10), Vector3(x, 3.45, -5.42), "stripe")

	# Windshield with frame and wipers.
	_box(body, Vector3(2.28, 1.34, 0.08), Vector3(0, 2.60, -5.49), "glass", Vector3(-5, 0, 0))
	_box(body, Vector3(2.44, 0.10, 0.12), Vector3(0, 3.30, -5.47), "black")
	_box(body, Vector3(2.44, 0.10, 0.12), Vector3(0, 1.90, -5.47), "black")
	_box(body, Vector3(0.09, 1.44, 0.12), Vector3(-1.20, 2.60, -5.47), "black")
	_box(body, Vector3(0.09, 1.44, 0.12), Vector3(1.20, 2.60, -5.47), "black")
	_box(body, Vector3(0.03, 0.03, 0.78), Vector3(-0.62, 2.02, -5.55), "black", Vector3(0, 0, 24))
	_box(body, Vector3(0.03, 0.03, 0.78), Vector3(0.62, 2.02, -5.55), "black", Vector3(0, 0, -24))

	# Destination board at the top of the windshield.
	_box(body, Vector3(1.94, 0.30, 0.07), Vector3(0, 3.44, -5.50), "sign")
	var label := Label3D.new()
	label.text = "BD BUS"
	label.font_size = 64
	label.pixel_size = 0.0030
	label.modulate = Color(1.0, 0.78, 0.20)
	label.outline_size = 0
	label.position = Vector3(0, 3.44, -5.55)
	label.rotation_degrees = Vector3(0, 180, 0)
	label.no_depth_test = false
	body.add_child(label)

	# Front: bumper, grille, headlights, fog lamps, plate, indicators.
	_box(body, Vector3(2.52, 0.34, 0.28), Vector3(0, 0.64, -5.46), "grey")
	_box(body, Vector3(1.56, 0.46, 0.08), Vector3(0, 1.26, -5.51), "black")
	for k in 3:
		_box(body, Vector3(1.44, 0.045, 0.10), Vector3(0, 1.12 + k * 0.14, -5.52), "chrome")
	for x in [-0.86, 0.86]:
		_box(body, Vector3(0.46, 0.24, 0.10), Vector3(x, 1.26, -5.52), "headlight")
		_box(body, Vector3(0.20, 0.14, 0.10), Vector3(x * 0.86, 0.70, -5.55), "headlight")
		_box(body, Vector3(0.16, 0.30, 0.10), Vector3(x * 1.20, 1.52, -5.51), "chrome")
	_box(body, Vector3(0.54, 0.17, 0.05), Vector3(0, 0.94, -5.60), "plate")
	_lamp(body, Vector3(0.20, 0.26, 0.09), Vector3(-1.06, 1.04, -5.53), -1)
	_lamp(body, Vector3(0.20, 0.26, 0.09), Vector3(1.06, 1.04, -5.53), 1)
	_lamp(body, Vector3(0.20, 0.14, 0.09), Vector3(-1.04, 1.62, -5.53), -1)
	_lamp(body, Vector3(0.20, 0.14, 0.09), Vector3(1.04, 1.62, -5.53), 1)

	# Mirrors: arm + housing + glass on both sides.
	for side in [-1, 1]:
		var sx := float(side)
		_box(body, Vector3(0.30, 0.06, 0.06), Vector3(1.36 * sx, 2.72, -5.05), "black")
		_box(body, Vector3(0.14, 0.46, 0.24), Vector3(1.55 * sx, 2.72, -5.10), "black")
		_box(body, Vector3(0.03, 0.36, 0.17), Vector3(1.55 * sx, 2.72, -4.975), "chrome")

	# Passenger door (left side, front) with glass and handle.
	_box(body, Vector3(0.05, 0.86, 0.92), Vector3(-1.255, 2.60, -3.95), "glass")
	_box(body, Vector3(0.06, 0.10, 0.92), Vector3(-1.26, 3.10, -3.95), "black")
	_box(body, Vector3(0.06, 0.10, 0.92), Vector3(-1.26, 2.10, -3.95), "black")
	_box(body, Vector3(0.06, 0.86, 0.09), Vector3(-1.26, 2.60, -4.42), "black")
	_box(body, Vector3(0.06, 0.86, 0.09), Vector3(-1.26, 2.60, -3.48), "black")
	_box(body, Vector3(0.05, 0.06, 0.24), Vector3(-1.29, 1.86, -3.72), "chrome")

	# Rear: window, engine grill, tail lights, bumper, plate.
	_box(body, Vector3(2.2, 0.98, 0.07), Vector3(0, 2.62, 5.51), "glass")
	_box(body, Vector3(2.3, 0.10, 0.10), Vector3(0, 3.16, 5.50), "black")
	_box(body, Vector3(2.3, 0.10, 0.10), Vector3(0, 2.08, 5.50), "black")
	_box(body, Vector3(0.08, 1.14, 0.10), Vector3(-1.12, 2.62, 5.50), "black")
	_box(body, Vector3(0.08, 1.14, 0.10), Vector3(1.12, 2.62, 5.50), "black")
	_box(body, Vector3(1.86, 0.52, 0.08), Vector3(0, 1.34, 5.51), "black")
	for k in 4:
		_box(body, Vector3(1.72, 0.04, 0.10), Vector3(0, 1.18 + k * 0.11, 5.52), "grey")
	for x in [-0.94, 0.94]:
		_box(body, Vector3(0.34, 0.20, 0.09), Vector3(x, 1.34, 5.52), "tail")
		_box(body, Vector3(0.34, 0.10, 0.09), Vector3(x, 1.12, 5.52), "stripe")
	_box(body, Vector3(2.52, 0.32, 0.26), Vector3(0, 0.64, 5.48), "grey")
	_box(body, Vector3(0.54, 0.17, 0.05), Vector3(0, 1.00, 5.55), "plate")
	_lamp(body, Vector3(0.20, 0.22, 0.09), Vector3(-1.10, 1.86, 5.53), -1)
	_lamp(body, Vector3(0.20, 0.22, 0.09), Vector3(1.10, 1.86, 5.53), 1)


func _build_interior() -> void:
	var inside := Node3D.new()
	inside.name = "Interior"
	add_child(inside)

	# Floor and dashboard.
	_box(inside, Vector3(2.3, 0.05, 10.3), Vector3(0, 1.93, 0.1), "floor")
	_box(inside, Vector3(2.24, 0.34, 0.50), Vector3(0, 2.16, -4.92), "grey")
	_box(inside, Vector3(0.60, 0.20, 0.16), Vector3(0.66, 2.42, -4.70), "black")
	# Driver (right-hand drive, like Bangladesh).
	_box(inside, Vector3(0.46, 0.10, 0.46), Vector3(0.66, 2.06, -4.35), "seat")
	_box(inside, Vector3(0.46, 0.70, 0.10), Vector3(0.66, 2.46, -4.10), "seat")
	_box(inside, Vector3(0.28, 0.20, 0.10), Vector3(0.66, 2.92, -4.10), "seat")
	# Steering wheel (torus), column and pedals.
	var wheel_mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.17
	torus.outer_radius = 0.22
	torus.rings = 16
	torus.ring_segments = 8
	wheel_mi.mesh = torus
	wheel_mi.material_override = _mat["black"]
	wheel_mi.position = Vector3(0.66, 2.56, -4.42)
	wheel_mi.rotation_degrees = Vector3(68, 0, 0)
	inside.add_child(wheel_mi)
	var col_mi := MeshInstance3D.new()
	var col := CylinderMesh.new()
	col.top_radius = 0.035
	col.bottom_radius = 0.045
	col.height = 0.42
	col_mi.mesh = col
	col_mi.material_override = _mat["black"]
	col_mi.position = Vector3(0.66, 2.46, -4.62)
	col_mi.rotation_degrees = Vector3(-68, 0, 0)
	inside.add_child(col_mi)
	_box(inside, Vector3(0.10, 0.18, 0.04), Vector3(0.50, 2.02, -4.68), "black")
	_box(inside, Vector3(0.10, 0.18, 0.04), Vector3(0.84, 2.02, -4.68), "black")
	# Step at the passenger door.
	_box(inside, Vector3(0.24, 0.06, 1.0), Vector3(-1.14, 1.72, -3.95), "grey")

	# Passenger seats: 11 rows, 2 + 2 with a centre aisle.
	var row_z := -3.10
	for row in 11:
		for x in [-0.90, -0.47, 0.47, 0.90]:
			_box(inside, Vector3(0.40, 0.10, 0.44), Vector3(x, 2.06, row_z), "seat")
			_box(inside, Vector3(0.40, 0.62, 0.09), Vector3(x, 2.42, row_z + 0.20), "seat")
		row_z += 0.72
	# Rear engine cover inside.
	_box(inside, Vector3(2.2, 0.52, 0.42), Vector3(0, 2.02, 5.00), "grey")


func _build_wheels(wheels: Array) -> void:
	for w in wheels:
		var tyre := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.52
		cyl.bottom_radius = 0.52
		cyl.height = 0.34
		cyl.radial_segments = 20
		cyl.rings = 1
		tyre.mesh = cyl
		tyre.material_override = _mat["tyre"]
		tyre.rotation_degrees = Vector3(0, 0, 90)
		w.add_child(tyre)
		var hub := MeshInstance3D.new()
		var hcyl := CylinderMesh.new()
		hcyl.top_radius = 0.27
		hcyl.bottom_radius = 0.27
		hcyl.height = 0.36
		hcyl.radial_segments = 14
		hcyl.rings = 1
		hub.mesh = hcyl
		hub.material_override = _mat["hub"]
		hub.rotation_degrees = Vector3(0, 0, 90)
		w.add_child(hub)


## indicator: -1 left, 0 off, 1 right. phase: blink on/off.
func set_indicator(indicator: int, phase: bool) -> void:
	var left_on := phase and indicator == -1
	var right_on := phase and indicator == 1
	for rec in left_lamps:
		rec["mat"].emission_energy_multiplier = 2.2 if left_on else 0.0
	for rec in right_lamps:
		rec["mat"].emission_energy_multiplier = 2.2 if right_on else 0.0
