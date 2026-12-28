extends Node3D
## Shared look builder for every BD BUS bus. One folder per bus
## (res://buses/<id>/) holds its own scene (bus.tscn), look script (look.gd
## overriding _design()), materials (paint.tres) and data (spec.cfg).
## The physics and the gears stay in scripts/bus.gd (one shared controller).
## This file builds: body, transparent side windows / windshield / back glass,
## interior with seats and driver, front and rear per style, stripes, operator
## lettering, lamps, wheels and real working mirrors (small rear-view camera
## rendered into the mirror glass).

var _mat: Dictionary = {}
var left_lamps: Array = []
var right_lamps: Array = []
var mirror_view: SubViewport = null
var mirror_tex: ViewportTexture = null
var design: Dictionary = {}


## Overridden by each bus folder's look.gd.
func _design() -> Dictionary:
	return {"operator": "BD BUS", "lettering": "BD BUS"}


func build(wheels: Array) -> void:
	design = _design()
	_make_materials()
	_load_own_paint()
	_build_body()
	_build_interior()
	_build_mirrors()
	_build_wheels(wheels)


func _col(key: String, fallback: Color) -> Color:
	return design.get(key, fallback)


func _make_materials() -> void:
	_make_material("paint", _col("paint", Color(0.03, 0.40, 0.20)), 0.25, 0.42)
	_apply_pbr()
	_make_material("paint2", _col("paint2", Color(0.02, 0.25, 0.13)), 0.15, 0.55)
	_make_material("roof", _col("roof", Color(0.88, 0.87, 0.82)), 0.10, 0.55)
	_make_material("stripe1", _col("stripe1", Color(0.96, 0.78, 0.10)), 0.20, 0.45)
	_make_material("stripe2", _col("stripe2", Color(0.68, 0.10, 0.08)), 0.15, 0.50)
	_make_material("trim_dark", Color(0.06, 0.06, 0.07), 0.15, 0.65)
	_make_material("grey", Color(0.32, 0.33, 0.35), 0.30, 0.55)
	_make_material("chrome", Color(0.76, 0.78, 0.81), 0.85, 0.22)
	_make_material("seat", _col("seat", Color(0.22, 0.30, 0.48)), 0.0, 0.85)
	_make_material("floor", Color(0.14, 0.14, 0.15), 0.0, 0.90)
	_make_material("dash", Color(0.10, 0.10, 0.12), 0.05, 0.75)
	_make_material("skin", Color(0.68, 0.50, 0.36), 0.0, 0.85)
	_make_material("cloth", _col("driver_shirt", Color(0.20, 0.34, 0.56)), 0.0, 0.85)
	_make_material("sign", Color(0.04, 0.04, 0.05), 0.0, 0.80)
	_make_material("plate", Color(0.92, 0.92, 0.88), 0.0, 0.60)
	_make_material("tyre", Color(0.045, 0.045, 0.05), 0.0, 0.95)
	_make_material("hub", Color(0.62, 0.63, 0.66), 0.55, 0.35)
	# Transparent glass: you can see the seats and the driver inside.
	var g := _make_material("glass", Color(0.55, 0.70, 0.78, 0.20), 0.25, 0.08)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	g.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	g.roughness = 0.06
	var hl := _make_material("headlight", Color(0.98, 0.94, 0.78), 0.10, 0.22)
	hl.emission_enabled = true
	hl.emission = Color(1.0, 0.92, 0.65)
	hl.emission_energy_multiplier = 1.4
	var tl := _make_material("tail", Color(0.72, 0.06, 0.05), 0.10, 0.35)
	tl.emission_enabled = true
	tl.emission = Color(0.9, 0.08, 0.05)
	tl.emission_energy_multiplier = 0.9
	_make_material("mirror", Color(0.90, 0.92, 0.95), 0.60, 0.05)


## v0.14.0 paint and glass finish: painted panels get a metallic clearcoat
## feel with sky reflections and a fresnel sheen; glass gets a sharper gloss.
func _apply_pbr(on: bool = true) -> void:
	var p: StandardMaterial3D = _mat.get("paint", null)
	if p != null:
		p.metallic = 0.62 if on else 0.25
		p.roughness = 0.26 if on else 0.42
		p.clearcoat_enabled = on
		p.clearcoat = 0.75 if on else 0.0
		p.clearcoat_roughness = 0.10
		p.rim_enabled = on
		p.rim = 0.38 if on else 0.0
		p.rim_tint = 0.65
		p.metallic_specular = 0.62
	var g: StandardMaterial3D = _mat.get("glass", null)
	if g != null:
		g.roughness = 0.04 if on else 0.06
		g.metallic = 0.25 if on else 0.05
		g.metallic_specular = 0.75
	var c: StandardMaterial3D = _mat.get("chrome", null)
	if c != null:
		c.roughness = 0.14 if on else 0.22
		c.metallic = 0.92 if on else 0.85


## Called from the graphics preset: switches the PBR finish and paint sheen.
func apply_gfx(rv: Dictionary) -> void:
	var on := int(rv.get("bus_pbr", 0)) > 0
	_apply_pbr(on)
	var refl := int(rv.get("reflections", 0)) > 0
	var p: StandardMaterial3D = _mat.get("paint", null)
	if p != null:
		# Reflections are on only for the bus paint and glass: a sky reflection
		# look on the metallic paint, switched from the preset.
		p.metallic = 0.62 if (on and refl) else (0.25 if not on else 0.45)
		p.rim = 0.42 if (on and refl) else (0.0 if not on else 0.2)


## Each bus folder has its own paint material file next to look.gd.
func _load_own_paint() -> void:
	var sp := ""
	var scr = get_script()
	if scr != null:
		sp = str(scr.resource_path)
	if sp == "":
		return
	var paint_path := sp.get_base_dir() + "/paint.tres"
	if ResourceLoader.exists(paint_path):
		var res = load(paint_path)
		if res is StandardMaterial3D:
			_mat["paint"] = res


func _make_material(key: String, color: Color, metallic: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = rough
	_mat[key] = m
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


func _text(parent: Node3D, text: String, pos: Vector3, rot_y: float, size: int, color: Color, pixel: float = 0.0032) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = pixel
	label.modulate = color
	label.outline_size = 0
	label.position = pos
	label.rotation_degrees = Vector3(0, rot_y, 0)
	label.no_depth_test = false
	parent.add_child(label)
	return label


func _build_body() -> void:
	var body := Node3D.new()
	body.name = "Body"
	add_child(body)
	var drive := str(design.get("drive_style", "coach"))
	var stripe_y := float(design.get("stripe_y", 1.72))

	# Chassis, underside, fuel tank and exhaust.
	_box(body, Vector3(2.25, 0.34, 10.5), Vector3(0, 0.62, 0), "trim_dark")
	_box(body, Vector3(1.7, 0.45, 1.3), Vector3(0.0, 0.72, 1.8), "grey")
	_box(body, Vector3(0.16, 0.16, 0.5), Vector3(-1.22, 0.78, 5.35), "chrome")

	# Lower body in the operator paint, skirt below it.
	_box(body, Vector3(2.5, 1.46, 11.0), Vector3(0, 1.18, 0), "paint")
	_box(body, Vector3(2.46, 0.16, 10.9), Vector3(0, 0.48, 0), "paint2")
	# Stripes: each operator picks its own layout (band, double, wave, arrow).
	var deco := str(design.get("deco", "band"))
	match deco:
		"band":
			_box(body, Vector3(2.53, 0.20, 11.0), Vector3(0, stripe_y, 0), "stripe1")
			_box(body, Vector3(2.53, 0.05, 11.0), Vector3(0, stripe_y + 0.15, 0), "stripe2")
		"double":
			_box(body, Vector3(2.53, 0.10, 11.0), Vector3(0, stripe_y + 0.12, 0), "stripe1")
			_box(body, Vector3(2.53, 0.10, 11.0), Vector3(0, stripe_y - 0.06, 0), "stripe2")
		"wave":
			_box(body, Vector3(2.53, 0.16, 11.0), Vector3(0, stripe_y, 0), "stripe1")
			_box(body, Vector3(2.53, 0.08, 11.0), Vector3(0, stripe_y + 0.24, -1.2), "stripe2", Vector3(0, 0, 2.2))
			_box(body, Vector3(2.53, 0.08, 11.0), Vector3(0, stripe_y + 0.24, 1.2), "stripe2", Vector3(0, 0, -2.2))
		"arrow":
			_box(body, Vector3(2.53, 0.26, 9.6), Vector3(0, stripe_y, 0.3), "stripe1")
			for sx in [-1.0, 1.0]:
				_box(body, Vector3(0.04, 0.26, 1.2), Vector3(1.26 * sx, stripe_y, 4.9), "stripe2", Vector3(0, 38.0 * sx, 0))
		"twin":
			_box(body, Vector3(2.53, 0.32, 11.0), Vector3(0, stripe_y, 0), "stripe2")
			_box(body, Vector3(2.53, 0.08, 11.0), Vector3(0, stripe_y, 0), "stripe1")
		_:
			_box(body, Vector3(2.53, 0.12, 11.0), Vector3(0, stripe_y, 0), "stripe1")

	# Window band glass is transparent so the interior shows through.
	_box(body, Vector3(2.36, 1.04, 9.0), Vector3(0, 2.62, -0.15), "glass")
	_box(body, Vector3(2.5, 1.18, 0.88), Vector3(0, 2.60, -4.95), "paint")
	_box(body, Vector3(2.5, 1.18, 0.62), Vector3(0, 2.60, 4.95), "paint")
	var pillar_z := [-4.45, -3.45, -2.45, -1.45, -0.45, 0.55, 1.55, 2.55, 3.55, 4.55]
	for z in pillar_z:
		_box(body, Vector3(2.54, 1.20, 0.16), Vector3(0, 2.60, z), "paint")
	_box(body, Vector3(2.53, 0.12, 9.2), Vector3(0, 2.06, -0.15), "paint2")
	_box(body, Vector3(2.53, 0.10, 9.2), Vector3(0, 3.16, -0.15), "roof")

	# Roof: flat, AC pod or sleeper coach roof, plus marker lamps.
	_box(body, Vector3(2.5, 0.22, 11.0), Vector3(0, 3.31, 0), "roof")
	_box(body, Vector3(2.54, 0.08, 11.02), Vector3(0, 3.19, 0), "paint")
	var roof_style := str(design.get("roof_style", "ac"))
	if roof_style == "ac":
		_box(body, Vector3(1.8, 0.28, 3.0), Vector3(0, 3.56, 1.3), "roof")
		_box(body, Vector3(1.84, 0.06, 2.2), Vector3(0, 3.43, 1.3), "grey")
	elif roof_style == "sleeper":
		_box(body, Vector3(2.3, 0.26, 9.6), Vector3(0, 3.50, 0.2), "paint")
		_box(body, Vector3(2.34, 0.07, 9.0), Vector3(0, 3.40, 0.2), "stripe1")
		_box(body, Vector3(1.8, 0.24, 2.6), Vector3(0, 3.72, 1.6), "roof")
	_box(body, Vector3(0.7, 0.10, 0.7), Vector3(0, 3.46 if roof_style != "sleeper" else 3.66, -2.6), "grey")
	for x in [-0.85, 0.0, 0.85]:
		_box(body, Vector3(0.14, 0.06, 0.10), Vector3(x, 3.45, -5.42), "stripe1")

	# Operator lettering on both sides and on the rear.
	var letter := str(design.get("lettering", "BD BUS"))
	var lcol: Color = _col("letter_color", Color(1.0, 0.95, 0.85))
	var lys := float(design.get("letter_y", 1.34))
	for sx in [-1.0, 1.0]:
		var lab := _text(body, letter, Vector3(1.272 * sx, lys, 0.2), 90.0 * sx, 96, lcol, 0.0029)
		lab.name = "Lettering"

	# Transparent windshield with frame and wipers.
	_box(body, Vector3(2.28, 1.34, 0.08), Vector3(0, 2.60, -5.49), "glass", Vector3(-5, 0, 0))
	_box(body, Vector3(2.44, 0.10, 0.12), Vector3(0, 3.30, -5.47), "trim_dark")
	_box(body, Vector3(2.44, 0.10, 0.12), Vector3(0, 1.90, -5.47), "trim_dark")
	_box(body, Vector3(0.09, 1.44, 0.12), Vector3(-1.20, 2.60, -5.47), "trim_dark")
	_box(body, Vector3(0.09, 1.44, 0.12), Vector3(1.20, 2.60, -5.47), "trim_dark")
	_box(body, Vector3(0.03, 0.03, 0.78), Vector3(-0.62, 2.02, -5.55), "trim_dark", Vector3(0, 0, 24))
	_box(body, Vector3(0.03, 0.03, 0.78), Vector3(0.62, 2.02, -5.55), "trim_dark", Vector3(0, 0, -24))

	# Destination board at the top of the windshield.
	_box(body, Vector3(1.94, 0.30, 0.07), Vector3(0, 3.44, -5.50), "sign")
	_text(body, str(design.get("dest", "DHAKA")), Vector3(0, 3.44, -5.55), 180.0, 64, _col("dest_color", Color(1.0, 0.78, 0.20)), 0.0030)
	_text(body, letter, Vector3(0, 1.22, 5.56), 0.0, 72, lcol, 0.0030)

	_build_front(body)
	_build_rear(body)

	# Passenger door (left side, front) with glass and handle.
	_box(body, Vector3(0.05, 0.86, 0.92), Vector3(-1.255, 2.60, -3.95), "glass")
	_box(body, Vector3(0.06, 0.10, 0.92), Vector3(-1.26, 3.10, -3.95), "trim_dark")
	_box(body, Vector3(0.06, 0.10, 0.92), Vector3(-1.26, 2.10, -3.95), "trim_dark")
	_box(body, Vector3(0.06, 0.86, 0.09), Vector3(-1.26, 2.60, -4.42), "trim_dark")
	_box(body, Vector3(0.06, 0.86, 0.09), Vector3(-1.26, 2.60, -3.48), "trim_dark")
	_box(body, Vector3(0.05, 0.06, 0.24), Vector3(-1.29, 1.86, -3.72), "chrome")
	if drive == "city":
		# City buses get a second, wider door at the middle left.
		_box(body, Vector3(0.05, 1.25, 1.25), Vector3(-1.255, 2.45, 0.2), "glass")
		_box(body, Vector3(0.06, 0.09, 1.25), Vector3(-1.26, 3.10, 0.2), "trim_dark")
		_box(body, Vector3(0.06, 0.09, 1.25), Vector3(-1.26, 1.82, 0.2), "trim_dark")


func _build_front(body: Node3D) -> void:
	var front := str(design.get("front", "scania"))
	# Bumper, grille and plate are common, the mask and lamps are per operator.
	_box(body, Vector3(2.52, 0.34, 0.28), Vector3(0, 0.64, -5.46), "grey")
	_box(body, Vector3(0.54, 0.17, 0.05), Vector3(0, 0.94, -5.60), "plate")
	var lamps := str(design.get("lamps", "swept"))
	var lamp_x := 0.86
	match front:
		"scania":
			_box(body, Vector3(1.56, 0.46, 0.08), Vector3(0, 1.26, -5.51), "trim_dark")
			for k in 3:
				_box(body, Vector3(1.44, 0.045, 0.10), Vector3(0, 1.12 + k * 0.14, -5.52), "chrome")
		"volvo":
			_box(body, Vector3(1.20, 0.34, 0.08), Vector3(0, 1.28, -5.51), "trim_dark")
			_box(body, Vector3(1.30, 0.07, 0.10), Vector3(0, 1.28, -5.53), "chrome", Vector3(0, 0, -24))
			_box(body, Vector3(0.24, 0.24, 0.10), Vector3(0, 1.28, -5.55), "chrome", Vector3(0, 0, 45))
		"hyundai":
			_box(body, Vector3(2.10, 0.52, 0.06), Vector3(0, 1.18, -5.50), "trim_dark")
			_box(body, Vector3(1.10, 0.22, 0.09), Vector3(0, 1.22, -5.53), "paint2")
			_box(body, Vector3(1.10, 0.24, 0.08), Vector3(0, 0.60, -5.62), "trim_dark")
		"merc":
			_box(body, Vector3(1.50, 0.40, 0.08), Vector3(0, 1.26, -5.51), "trim_dark")
			for k in 2:
				_box(body, Vector3(1.38, 0.04, 0.10), Vector3(0, 1.18 + k * 0.16, -5.52), "chrome")
			_box(body, Vector3(0.05, 0.34, 0.10), Vector3(0, 1.26, -5.55), "chrome")
			_box(body, Vector3(0.05, 0.34, 0.10), Vector3(0, 1.26, -5.55), "chrome", Vector3(0, 0, 60))
			_box(body, Vector3(0.05, 0.34, 0.10), Vector3(0, 1.26, -5.55), "chrome", Vector3(0, 0, -60))
		_:
			# Flat / local bus face: painted panel with a small badge.
			_box(body, Vector3(1.00, 0.26, 0.07), Vector3(0, 1.24, -5.51), "paint2")
			_box(body, Vector3(0.40, 0.12, 0.09), Vector3(0, 1.24, -5.53), "chrome")
	# Headlight clusters per lamp layout.
	match lamps:
		"round":
			for sx in [-1.0, 1.0]:
				var mi := MeshInstance3D.new()
				var cyl := CylinderMesh.new()
				cyl.top_radius = 0.15
				cyl.bottom_radius = 0.15
				cyl.height = 0.10
				cyl.radial_segments = 14
				mi.mesh = cyl
				mi.material_override = _mat["headlight"]
				mi.rotation_degrees = Vector3(90, 0, 0)
				mi.position = Vector3(lamp_x * sx, 1.26, -5.53)
				body.add_child(mi)
				_box(body, Vector3(0.22, 0.14, 0.10), Vector3(lamp_x * 0.86 * sx, 0.70, -5.55), "headlight")
		"quad":
			for sx in [-1.0, 1.0]:
				for k in 2:
					_box(body, Vector3(0.24, 0.19, 0.10), Vector3((0.95 - 0.32 * k) * sx, 1.26, -5.53), "headlight")
				_box(body, Vector3(0.22, 0.14, 0.10), Vector3(lamp_x * 0.86 * sx, 0.70, -5.55), "headlight")
		"stack":
			for sx in [-1.0, 1.0]:
				_box(body, Vector3(0.30, 0.16, 0.10), Vector3(0.98 * sx, 1.36, -5.53), "headlight")
				_box(body, Vector3(0.30, 0.14, 0.10), Vector3(0.98 * sx, 1.14, -5.53), "headlight")
				_box(body, Vector3(0.22, 0.14, 0.10), Vector3(lamp_x * 0.86 * sx, 0.70, -5.55), "headlight")
		_:
			# Swept: two wide lamps under a clear cover.
			for sx in [-1.0, 1.0]:
				_box(body, Vector3(0.46, 0.24, 0.10), Vector3(lamp_x * sx, 1.26, -5.52), "headlight")
				_box(body, Vector3(0.20, 0.14, 0.10), Vector3(lamp_x * 0.86 * sx, 0.70, -5.55), "headlight")
	# Indicators.
	if lamps == "stack":
		for sx in [-1.0, 1.0]:
			_lamp(body, Vector3(0.12, 0.20, 0.09), Vector3(1.14 * sx, 1.36, -5.53), int(sx))
			_lamp(body, Vector3(0.20, 0.14, 0.09), Vector3(1.04 * sx, 1.62, -5.53), int(sx))
	else:
		for sx in [-1.0, 1.0]:
			_lamp(body, Vector3(0.20, 0.26, 0.09), Vector3(1.06 * sx, 1.04, -5.53), int(sx))
			_lamp(body, Vector3(0.20, 0.14, 0.09), Vector3(1.04 * sx, 1.62, -5.53), int(sx))


func _build_rear(body: Node3D) -> void:
	var rear := str(design.get("rear", "grille"))
	# Back glass is transparent too (you can see the last seats).
	_box(body, Vector3(2.2, 0.98, 0.07), Vector3(0, 2.62, 5.51), "glass")
	_box(body, Vector3(2.3, 0.10, 0.10), Vector3(0, 3.16, 5.50), "trim_dark")
	_box(body, Vector3(2.3, 0.10, 0.10), Vector3(0, 2.08, 5.50), "trim_dark")
	_box(body, Vector3(0.08, 1.14, 0.10), Vector3(-1.12, 2.62, 5.50), "trim_dark")
	_box(body, Vector3(0.08, 1.14, 0.10), Vector3(1.12, 2.62, 5.50), "trim_dark")
	match rear:
		"vent":
			_box(body, Vector3(1.86, 0.44, 0.08), Vector3(0, 1.38, 5.51), "paint2")
			for k in 5:
				_box(body, Vector3(1.56, 0.035, 0.10), Vector3(0, 1.22 + k * 0.08, 5.52), "grey")
			for x in [-0.94, 0.94]:
				_box(body, Vector3(0.30, 0.34, 0.09), Vector3(x, 1.40, 5.52), "tail")
				_box(body, Vector3(0.30, 0.10, 0.09), Vector3(x, 1.12, 5.52), "stripe1")
		"smooth":
			_box(body, Vector3(1.86, 0.44, 0.08), Vector3(0, 1.40, 5.51), "paint2")
			for x in [-0.88, 0.88]:
				_box(body, Vector3(0.46, 0.16, 0.09), Vector3(x, 1.40, 5.52), "tail")
		"high":
			_box(body, Vector3(1.86, 0.50, 0.08), Vector3(0, 1.36, 5.51), "trim_dark")
			for k in 4:
				_box(body, Vector3(1.72, 0.04, 0.10), Vector3(0, 1.18 + k * 0.11, 5.52), "grey")
			for x in [-0.94, 0.94]:
				_box(body, Vector3(0.34, 0.22, 0.09), Vector3(x, 1.72, 5.52), "tail")
				_box(body, Vector3(0.34, 0.10, 0.09), Vector3(x, 1.12, 5.52), "stripe1")
		_:
			# grille
			_box(body, Vector3(1.86, 0.52, 0.08), Vector3(0, 1.34, 5.51), "trim_dark")
			for k in 4:
				_box(body, Vector3(1.72, 0.04, 0.10), Vector3(0, 1.18 + k * 0.11, 5.52), "grey")
			for x in [-0.94, 0.94]:
				_box(body, Vector3(0.34, 0.20, 0.09), Vector3(x, 1.34, 5.52), "tail")
				_box(body, Vector3(0.34, 0.10, 0.09), Vector3(x, 1.12, 5.52), "stripe1")
	_box(body, Vector3(2.52, 0.32, 0.26), Vector3(0, 0.64, 5.48), "grey")
	_box(body, Vector3(0.54, 0.17, 0.05), Vector3(0, 1.00, 5.55), "plate")
	for sx in [-1.0, 1.0]:
		_lamp(body, Vector3(0.20, 0.22, 0.09), Vector3(1.10 * sx, 1.90, 5.53), int(sx))


func _build_interior() -> void:
	var inside := Node3D.new()
	inside.name = "Interior"
	add_child(inside)
	_box(inside, Vector3(2.3, 0.05, 10.3), Vector3(0, 1.93, 0.1), "floor")
	_box(inside, Vector3(2.24, 0.34, 0.50), Vector3(0, 2.16, -4.92), "dash")
	_box(inside, Vector3(0.60, 0.20, 0.16), Vector3(0.66, 2.42, -4.70), "trim_dark")
	# Driver (right-hand drive, like Bangladesh): seat, body, head, arms.
	_box(inside, Vector3(0.46, 0.10, 0.46), Vector3(0.66, 2.06, -4.35), "seat")
	_box(inside, Vector3(0.46, 0.70, 0.10), Vector3(0.66, 2.46, -4.10), "seat")
	_box(inside, Vector3(0.28, 0.20, 0.10), Vector3(0.66, 2.92, -4.10), "seat")
	_box(inside, Vector3(0.42, 0.52, 0.28), Vector3(0.66, 2.36, -4.34), "cloth")
	_box(inside, Vector3(0.24, 0.26, 0.24), Vector3(0.66, 2.80, -4.32), "skin")
	for sx in [-0.24, 0.24]:
		_box(inside, Vector3(0.11, 0.11, 0.46), Vector3(0.66 + sx, 2.52, -4.50), "cloth")
	# Steering wheel (torus), column and pedals.
	var wheel_mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.17
	torus.outer_radius = 0.22
	torus.rings = 16
	torus.ring_segments = 8
	wheel_mi.mesh = torus
	wheel_mi.material_override = _mat["trim_dark"]
	wheel_mi.position = Vector3(0.66, 2.56, -4.42)
	wheel_mi.rotation_degrees = Vector3(68, 0, 0)
	inside.add_child(wheel_mi)
	var col_mi := MeshInstance3D.new()
	var col := CylinderMesh.new()
	col.top_radius = 0.035
	col.bottom_radius = 0.045
	col.height = 0.42
	col_mi.mesh = col
	col_mi.material_override = _mat["trim_dark"]
	col_mi.position = Vector3(0.66, 2.46, -4.62)
	col_mi.rotation_degrees = Vector3(-68, 0, 0)
	inside.add_child(col_mi)
	_box(inside, Vector3(0.10, 0.18, 0.04), Vector3(0.50, 2.02, -4.68), "trim_dark")
	_box(inside, Vector3(0.10, 0.18, 0.04), Vector3(0.84, 2.02, -4.68), "trim_dark")
	_box(inside, Vector3(0.24, 0.06, 1.0), Vector3(-1.14, 1.72, -3.95), "grey")
	# Passenger seats: 11 rows, 2 + 2 with a centre aisle.
	var rows: int = int(design.get("seat_rows", 11))
	var row_z := -3.10
	for row in rows:
		for x in [-0.90, -0.50, 0.50, 0.90]:
			_box(inside, Vector3(0.40, 0.10, 0.44), Vector3(x, 2.06, row_z), "seat")
			_box(inside, Vector3(0.40, 0.62, 0.09), Vector3(x, 2.42, row_z + 0.20), "seat")
		row_z += 0.72
	_box(inside, Vector3(2.2, 0.52, 0.42), Vector3(0, 2.02, 5.00), "grey")


func _build_mirrors() -> void:
	# Small rear-view camera: renders what is behind the bus into the glass
	# of both mirrors. One 160x90 viewport (cheap on phones), no extra world.
	mirror_view = SubViewport.new()
	mirror_view.name = "MirrorView"
	mirror_view.size = Vector2i(160, 90)
	mirror_view.own_world_3d = false
	mirror_view.transparent_bg = false
	mirror_view.msaa_3d = Viewport.MSAA_DISABLED
	mirror_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(mirror_view)
	var mcam := Camera3D.new()
	mcam.name = "MirrorCamera"
	mcam.fov = 52.0
	mcam.near = 0.25
	mcam.far = 320.0
	mcam.position = Vector3(0.0, 3.05, -1.6)
	mcam.rotation_degrees = Vector3(-7.0, 180.0, 0.0)
	mirror_view.add_child(mcam)
	mcam.current = true
	mirror_tex = mirror_view.get_texture()
	var mm: StandardMaterial3D = _mat["mirror"]
	mm.albedo_texture = mirror_tex
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	mm.cull_mode = BaseMaterial3D.CULL_DISABLED
	mm.metallic = 0.0
	mm.roughness = 0.2
	var body := get_node("Body")
	var style := str(design.get("mirror", "coach"))
	for sx in [-1.0, 1.0]:
		var x: float = 1.55 * sx
		if style == "city":
			# City bus: short arm, tall narrow mirror.
			_box(body, Vector3(0.22, 0.06, 0.06), Vector3(1.38 * sx, 2.80, -5.05), "trim_dark")
			_box(body, Vector3(0.12, 0.52, 0.22), Vector3(x, 2.72, -5.08), "trim_dark")
		elif style == "coach":
			# Coach: long forward arm, big mirror with a convex spot mirror.
			_box(body, Vector3(0.36, 0.06, 0.06), Vector3(1.40 * sx, 2.86, -5.05), "trim_dark")
			_box(body, Vector3(0.06, 0.44, 0.06), Vector3(x, 2.62, -5.05), "trim_dark")
			_box(body, Vector3(0.14, 0.50, 0.24), Vector3(x, 2.62, -5.10), "trim_dark")
			_box(body, Vector3(0.10, 0.12, 0.05), Vector3(x, 2.28, -5.10), "trim_dark")
		else:
			# Standard: straight arm and a square mirror.
			_box(body, Vector3(0.28, 0.06, 0.06), Vector3(1.40 * sx, 2.76, -5.05), "trim_dark")
			_box(body, Vector3(0.14, 0.46, 0.24), Vector3(x, 2.72, -5.10), "trim_dark")
		# Mirror glass faces the driver (rearward, +Z) and shows the camera.
		var glass := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.11 if style == "city" else 0.17, 0.36 if style == "city" else (0.30 if style == "coach" else 0.34))
		glass.mesh = quad
		glass.material_override = mm
		glass.position = Vector3(x, 2.72 if style == "city" else 2.62, -4.975)
		body.add_child(glass)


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
