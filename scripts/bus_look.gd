extends Node3D
## Shared look builder for every BD BUS bus (v0.16.0).
## One folder per bus (res://buses/<id>/) holds its own model script (look.gd),
## its own design file (design.gd: livery colours, stripe, lettering, body
## style), its paint material (paint.tres) and its data (spec.cfg).
## The physics and the gears stay in scripts/bus.gd (one shared controller).
##
## This file builds the shaped coach body (bus_shell.gd), the exterior details
## (bus_details.gd) and the interior with passengers (bus_interior.gd). Each
## part is one ArrayMesh with a few surfaces, so the bus costs few draw calls.
## Small parts and the interior use LOD visibility ranges to stay cheap on
## phones. Side mirrors are real geometry on arms with a live rear-view
## texture that also shows in the driver view.

const BusMesh = preload("res://scripts/bus_mesh.gd")
const Shell = preload("res://scripts/bus_shell.gd")
const Details = preload("res://scripts/bus_details.gd")
const Interior = preload("res://scripts/bus_interior.gd")

const DRIVER_EYE := Vector3(0.62, 2.55, -3.86)
const WHEEL_RADIUS := 0.52
const DETAILS_RANGE := 90.0
const INTERIOR_RANGE := 68.0
const INTERIOR_FAR_BEGIN := 72.0
const PASSENGER_RANGE := 88.0
const LABEL_RANGE := 150.0
const MIRROR_EVERY := 3
const MIRROR_VIEW_SIZE := Vector2i(128, 72)

var _mat: Dictionary = {}
var left_lamps: Array = []
var right_lamps: Array = []
var mirror_view: SubViewport = null
var mirror_tex: ViewportTexture = null
var mirror_glass: Array = []
var design: Dictionary = {}
var info: Dictionary = {}
var _mirror_tick := 0


## Overridden by each bus folder's look.gd (it returns its design.gd data).
func _design() -> Dictionary:
	return {"operator": "BD BUS", "lettering": "BD BUS"}


func build(wheels: Array) -> void:
	design = _design()
	info = {"headlights_left": 0, "headlights_right": 0, "taillights_left": 0, "taillights_right": 0, "mirrors": 0, "markers": 0, "seats": 0, "seat_rows": 0, "passengers": 0}
	_make_materials()
	_load_own_paint()
	_apply_pbr(true)
	# Main shell: always drawn, casts the shadow.
	var body_mb = BusMesh.new()
	Shell.build(body_mb, design)
	var body = body_mb.build(self, "Body", _mat, true)
	info["body_tris"] = body_mb.tri_count()
	# Details (lights, bumpers, doors, bays, roof items, mirrors, wipers).
	var det_mb = BusMesh.new()
	Details.build(det_mb, design, info)
	var det = det_mb.build(self, "Details", _mat, false)
	det.visibility_range_end = DETAILS_RANGE
	det.visibility_range_end_margin = 8.0
	info["detail_tris"] = det_mb.tri_count()
	# Interior: full detail near, one dark block far away.
	var int_mb = BusMesh.new()
	var far_mb = BusMesh.new()
	var pax_mb = BusMesh.new()
	Interior.build(int_mb, far_mb, pax_mb, design, info)
	var inside = int_mb.build(self, "Interior", _mat, false)
	inside.visibility_range_end = INTERIOR_RANGE
	inside.visibility_range_end_margin = 4.0
	info["interior_tris"] = int_mb.tri_count()
	var far = far_mb.build(self, "InteriorFar", _mat, false)
	far.visibility_range_begin = INTERIOR_FAR_BEGIN
	far.visibility_range_begin_margin = 2.0
	var pax = pax_mb.build(self, "Passengers", _mat, false)
	pax.visibility_range_end = PASSENGER_RANGE
	pax.visibility_range_end_margin = 6.0
	info["passenger_tris"] = pax_mb.tri_count()
	# Labels: operator lettering on both sides, front and rear, destination
	# board and front logo.
	_build_text()
	_build_lamps()
	_build_mirrors()
	_build_wheels(wheels)


func _col(key: String, fallback: Color) -> Color:
	return design.get(key, fallback)


func _make_materials() -> void:
	_make_material("paint", _col("paint", Color(0.03, 0.40, 0.20)), 0.25, 0.42)
	_make_material("paint2", _col("paint2", Color(0.02, 0.25, 0.13)), 0.15, 0.55)
	_make_material("roof", _col("roof", Color(0.90, 0.89, 0.85)), 0.10, 0.55)
	_make_material("stripe1", _col("stripe1", Color(0.96, 0.78, 0.10)), 0.20, 0.45)
	_make_material("stripe2", _col("stripe2", Color(0.68, 0.10, 0.08)), 0.15, 0.50)
	_make_material("bumper", _col("bumper", Color(0.34, 0.35, 0.37)), 0.35, 0.50)
	_make_material("trim_dark", Color(0.055, 0.055, 0.065), 0.15, 0.65)
	_make_material("grey", Color(0.33, 0.34, 0.36), 0.30, 0.55)
	_make_material("chrome", Color(0.78, 0.80, 0.83), 0.88, 0.18)
	_make_material("seat", _col("seat", Color(0.22, 0.30, 0.48)), 0.0, 0.85)
	_make_material("seat2", _col("seat2", Color(0.86, 0.85, 0.82)), 0.0, 0.85)
	_make_material("floor", Color(0.13, 0.13, 0.14), 0.0, 0.90)
	_make_material("aisle", Color(0.20, 0.20, 0.22), 0.0, 0.88)
	_make_material("dash", Color(0.10, 0.10, 0.12), 0.05, 0.75)
	_make_material("ceiling", Color(0.80, 0.80, 0.77), 0.0, 0.85)
	_make_material("skin", Color(0.66, 0.48, 0.34), 0.0, 0.85)
	_make_material("cloth", _col("driver_shirt", Color(0.20, 0.34, 0.56)), 0.0, 0.85)
	_make_material("cloth2", Color(0.62, 0.22, 0.20), 0.0, 0.85)
	_make_material("cloth3", Color(0.82, 0.76, 0.62), 0.0, 0.85)
	_make_material("cloth4", Color(0.22, 0.44, 0.34), 0.0, 0.85)
	_make_material("sign", Color(0.04, 0.04, 0.05), 0.0, 0.80)
	_make_material("plate", Color(0.92, 0.92, 0.88), 0.0, 0.60)
	_make_material("tyre", Color(0.045, 0.045, 0.05), 0.0, 0.95)
	_make_material("hub", Color(0.62, 0.63, 0.66), 0.55, 0.35)
	_make_material("gauge_face", Color(0.93, 0.92, 0.86), 0.0, 0.55)
	# Truly transparent glass: seats, passengers and the driver show through.
	var g := _make_material("glass", Color(0.52, 0.68, 0.78, 0.20), 0.25, 0.08)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	g.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	var film := _make_material("film", Color(0.05, 0.08, 0.12, 0.42), 0.10, 0.10)
	film.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	film.cull_mode = BaseMaterial3D.CULL_DISABLED
	film.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	var hl := _make_material("headlight", Color(0.98, 0.94, 0.78), 0.10, 0.22)
	hl.emission_enabled = true
	hl.emission = Color(1.0, 0.92, 0.65)
	hl.emission_energy_multiplier = 1.4
	var tl := _make_material("tail", Color(0.72, 0.06, 0.05), 0.10, 0.35)
	tl.emission_enabled = true
	tl.emission = Color(0.9, 0.08, 0.05)
	tl.emission_energy_multiplier = 0.9
	var mk := _make_material("marker", Color(0.85, 0.50, 0.06), 0.10, 0.35)
	mk.emission_enabled = true
	mk.emission = Color(1.0, 0.55, 0.05)
	mk.emission_energy_multiplier = 0.5
	var rl := _make_material("roof_light", Color(0.98, 0.95, 0.84), 0.0, 0.50)
	rl.emission_enabled = true
	rl.emission = Color(1.0, 0.94, 0.78)
	rl.emission_energy_multiplier = 0.35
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
	label.visibility_range_end = LABEL_RANGE
	parent.add_child(label)
	return label


func _build_text() -> void:
	var letter := str(design.get("lettering", "BD BUS"))
	var logo := str(design.get("logo", letter))
	var lcol: Color = _col("letter_color", Color(1.0, 0.95, 0.85))
	var lys := float(design.get("letter_y", 1.84))
	for sx: float in [-1.0, 1.0]:
		var lab := _text(self, letter, Vector3((Shell.HW + 0.02) * sx, lys, 0.35), 90.0 * sx, 96, lcol, 0.0022)
		lab.name = "Lettering"
	# Destination board above the windscreen.
	_text(self, str(design.get("dest", "DHAKA")), Vector3(0.0, 3.25, -5.202), 180.0, 64, _col("dest_color", Color(1.0, 0.78, 0.20)), 0.0030)
	# Operator logo on the front panel above the stripe and on the rear.
	var front_logo := _text(self, logo, Vector3(0.0, 1.84, -5.522), 180.0, 72, lcol, 0.0024)
	front_logo.name = "FrontLogo"
	var rear_logo := _text(self, letter, Vector3(0.0, 1.78, 5.516), 0.0, 72, lcol, 0.0026)
	rear_logo.name = "RearLogo"


func _build_lamps() -> void:
	# Blinking indicator lamps (front and rear, both sides).
	var defs := [
		[Vector3(-1.14, 0.82, -5.756), Vector3(0.16, 0.20, 0.03), -1],
		[Vector3(1.14, 0.82, -5.756), Vector3(0.16, 0.20, 0.03), 1],
		[Vector3(-1.14, 0.82, 5.756), Vector3(0.16, 0.20, 0.03), -1],
		[Vector3(1.14, 0.82, 5.756), Vector3(0.16, 0.20, 0.03), 1],
	]
	for df in defs:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.55, 0.34, 0.05)
		mat.roughness = 0.35
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.55, 0.05)
		mat.emission_energy_multiplier = 0.0
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = df[1]
		mi.mesh = box
		mi.material_override = mat
		mi.position = df[0]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = DETAILS_RANGE
		add_child(mi)
		var rec := {"mat": mat}
		if int(df[2]) < 0:
			left_lamps.append(rec)
		else:
			right_lamps.append(rec)


func _build_mirrors() -> void:
	# Small rear-view camera renders what is behind the bus into the glass of
	# both mirrors. It updates every third frame (20 Hz) to save phone GPU time.
	mirror_view = SubViewport.new()
	mirror_view.name = "MirrorView"
	mirror_view.size = MIRROR_VIEW_SIZE
	mirror_view.own_world_3d = false
	mirror_view.transparent_bg = false
	mirror_view.msaa_3d = Viewport.MSAA_DISABLED
	mirror_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(mirror_view)
	var mcam := Camera3D.new()
	mcam.name = "MirrorCamera"
	mcam.fov = 52.0
	mcam.near = 0.25
	mcam.far = 180.0
	mcam.position = Vector3(0.0, 4.35, -2.40)
	mcam.rotation_degrees = Vector3(-9.0, 180.0, 0.0)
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
	var style := str(design.get("mirror", "standard"))
	var gsize := Vector2(0.17, 0.32)
	if style == "coach":
		gsize = Vector2(0.18, 0.34)
	elif style == "city":
		gsize = Vector2(0.13, 0.40)
	for sx: float in [-1.0, 1.0]:
		var gi := MeshInstance3D.new()
		gi.name = "MirrorGlass"
		var quad := QuadMesh.new()
		quad.size = gsize
		gi.mesh = quad
		gi.material_override = mm
		gi.position = Vector3(Details.MIRROR_X * sx, Details.MIRROR_Y, Details.GLASS_Z)
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gi.visibility_range_end = DETAILS_RANGE
		add_child(gi)
		mirror_glass.append(gi)
		if style == "coach":
			var spot := MeshInstance3D.new()
			spot.name = "MirrorSpot"
			var sq := QuadMesh.new()
			sq.size = Vector2(0.10, 0.11)
			spot.mesh = sq
			spot.material_override = mm
			spot.position = Vector3(Details.MIRROR_X * sx, 2.36, Details.GLASS_Z + 0.012)
			spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			spot.visibility_range_end = DETAILS_RANGE
			add_child(spot)


func _mirror_glass_visible_to_driver() -> bool:
	if mirror_view == null or mirror_glass.is_empty():
		return false
	var vp := get_viewport()
	if vp == null:
		return false
	var active_cam := vp.get_camera_3d()
	if active_cam == null or not active_cam.has_method("view_name"):
		return false
	# Never pay for a second render pass in chase, far-chase or top view.
	if str(active_cam.call("view_name")) != "Driver":
		return false
	for glass in mirror_glass:
		if is_instance_valid(glass) and glass.visible and active_cam.is_position_in_frustum(glass.global_position):
			return true
	return false


func _process(_delta: float) -> void:
	if mirror_view == null:
		return
	if not _mirror_glass_visible_to_driver():
		mirror_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_mirror_tick = 0
		return
	_mirror_tick += 1
	if _mirror_tick % MIRROR_EVERY == 0:
		mirror_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _build_wheels(wheels: Array) -> void:
	for w in wheels:
		var wm = BusMesh.new()
		wm.prism("tyre", Vector3(-0.17, 0.0, 0.0), Vector3(0.17, 0.0, 0.0), WHEEL_RADIUS, 20)
		wm.prism("hub", Vector3(-0.176, 0.0, 0.0), Vector3(0.176, 0.0, 0.0), 0.27, 14)
		wm.prism("trim_dark", Vector3(-0.18, 0.0, 0.0), Vector3(0.18, 0.0, 0.0), 0.11, 10)
		wm.build(w, "Wheel", _mat, false)


## indicator: -1 left, 0 right, phase: blink on/off.
func set_indicator(indicator: int, phase: bool) -> void:
	var left_on := phase and indicator == -1
	var right_on := phase and indicator == 1
	for rec in left_lamps:
		rec["mat"].emission_energy_multiplier = 2.2 if left_on else 0.0
	for rec in right_lamps:
		rec["mat"].emission_energy_multiplier = 2.2 if right_on else 0.0
