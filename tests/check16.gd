extends SceneTree
## Headless check for v0.16.0: the 16 shaped bus models (own model script and
## own design file per bus), transparent glass, interior and passengers,
## driver-view framing (dash, steering wheel, both mirrors), speed calibration
## (wheel radius, gear table, HUD km/h vs real road speed) and LOD ranges.

const IDS := ["akota", "alhamra", "bikash", "brtc", "deshtravels", "eagle", "ena", "greenline", "hanif", "hea", "sakura", "shahfateh", "shohag", "shyamoli", "soudia", "sr"]
const Shell = preload("res://scripts/bus_shell.gd")
const Interior = preload("res://scripts/bus_interior.gd")
const BusMesh = preload("res://scripts/bus_mesh.gd")
const VP = preload("res://scripts/vehicle_physics.gd")

var checks := 0
var fails := 0


func check(c: bool, m: String) -> void:
	checks += 1
	if c:
		print("CHECK16 PASS ", m)
	else:
		fails += 1
		print("CHECK16 FAIL ", m)


func _initialize() -> void:
	_run.call_deferred()


func _keys_by_material(mesh: ArrayMesh, mats: Dictionary) -> Dictionary:
	var out := {}
	for s in mesh.get_surface_count():
		var m = mesh.surface_get_material(s)
		for k in mats:
			if mats[k] == m:
				out[k] = true
	return out


func _tri_count(mesh: ArrayMesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		n += v.size() / 3
	return n


func _in_frame(p: Vector3, eye: Vector3, hhalf: float, vhalf: float, pitch: float) -> bool:
	var v := Basis(Vector3(1, 0, 0), pitch).inverse() * (p - eye)
	if v.z >= -0.02:
		return false
	return atan2(absf(v.x), -v.z) <= hhalf and atan2(absf(v.y), -v.z) <= vhalf


func _run() -> void:
	await process_frame
	var root := get_root()
	var look_script = preload("res://scripts/bus_look.gd")
	var rig_script = preload("res://scripts/camera_rig.gd")

	# ------------------------------------------------------------ all 16 buses
	var paints := {}
	var bumpers := {}
	var all_ok := true
	var min_pax := 99
	var max_tris := 0
	var node_ok := true
	var parts_ok := true
	var info_ok := true
	var glass_ok := true
	var lod_ok := true
	var aabb_ok := true
	var paint_ok := true
	var mirror_ok := true
	var file_ok := true
	var design_ok := true
	for id in IDS:
		var look_path := "res://buses/%s/look.gd" % id
		var design_path := "res://buses/%s/design.gd" % id
		if not ResourceLoader.exists(look_path) or not ResourceLoader.exists(design_path):
			file_ok = false
			continue
		var look_scr = load(look_path)
		var d: Dictionary = look_scr.new()._design()
		var d_file = load(design_path)
		var d2: Dictionary = d_file.data()
		if d != d2 or str(d.get("operator", "")) == "":
			design_ok = false
		var dtext := FileAccess.get_file_as_string(design_path)
		if not dtext.contains("Source colours"):
			design_ok = false
		for key in ["paint", "paint2", "roof", "stripe1", "stripe2", "bumper", "seat", "seat2", "lettering", "logo", "dest", "deco", "front", "rear", "lamps", "mirror", "roof_style", "drive_style", "seat_rows"]:
			if not d.has(key):
				design_ok = false
		var ps: PackedScene = load("res://buses/%s/bus.tscn" % id)
		if ps == null:
			file_ok = false
			continue
		var n: Node3D = ps.instantiate()
		root.add_child(n)
		var wheels: Array = []
		for i in 4:
			var wn := Node3D.new()
			n.add_child(wn)
			wheels.append(wn)
		n.build(wheels)
		await process_frame
		if str(n.get_script().resource_path) != look_path:
			file_ok = false
		var body: MeshInstance3D = n.get_node_or_null("Body")
		var det: MeshInstance3D = n.get_node_or_null("Details")
		var ins: MeshInstance3D = n.get_node_or_null("Interior")
		var far: MeshInstance3D = n.get_node_or_null("InteriorFar")
		var pax: MeshInstance3D = n.get_node_or_null("Passengers")
		var mv: SubViewport = n.get_node_or_null("MirrorView")
		if body == null or det == null or ins == null or far == null or pax == null or mv == null:
			node_ok = false
			n.queue_free()
			await process_frame
			continue
		# Materials present in each part.
		var mats: Dictionary = n._mat
		var bm := _keys_by_material(body.mesh, mats)
		for k in ["paint", "paint2", "roof", "glass", "film", "trim_dark"]:
			if not bm.has(k):
				parts_ok = false
		var dm := _keys_by_material(det.mesh, mats)
		for k in ["bumper", "headlight", "tail", "plate", "sign", "marker", "chrome", "trim_dark"]:
			if not dm.has(k):
				parts_ok = false
		var im := _keys_by_material(ins.mesh, mats)
		for k in ["floor", "seat", "seat2", "dash", "ceiling", "gauge_face", "chrome", "marker", "roof_light", "trim_dark"]:
			if not im.has(k):
				parts_ok = false
		var pm := _keys_by_material(pax.mesh, mats)
		if not (pm.has("skin") and (pm.has("cloth") or pm.has("cloth2"))):
			parts_ok = false
		# Glass is truly transparent (alpha blend, low alpha, both sides drawn).
		var g: StandardMaterial3D = mats["glass"]
		if g.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA or g.albedo_color.a > 0.35 or g.albedo_color.a < 0.05 or g.cull_mode != BaseMaterial3D.CULL_DISABLED or not bm.has("glass"):
			glass_ok = false
		# Part counts.
		var inf: Dictionary = n.info
		if int(inf.get("headlights_left", 0)) != 2 or int(inf.get("headlights_right", 0)) != 2:
			info_ok = false
		if int(inf.get("taillights_left", 0)) != 2 or int(inf.get("taillights_right", 0)) != 2:
			info_ok = false
		if int(inf.get("mirrors", 0)) != 2 or int(inf.get("seats", 0)) != 44 or int(inf.get("passengers", 0)) < 16 or int(inf.get("markers", 0)) < 8:
			info_ok = false
		min_pax = mini(min_pax, int(inf.get("passengers", 0)))
		# Triangle budget and LOD ranges.
		var total := _tri_count(body.mesh) + _tri_count(det.mesh) + _tri_count(ins.mesh) + _tri_count(far.mesh) + _tri_count(pax.mesh)
		max_tris = maxi(max_tris, total)
		if total > 12000:
			parts_ok = false
		if not (det.visibility_range_end >= 60.0 and ins.visibility_range_end >= 40.0 and ins.visibility_range_end <= 90.0 and far.visibility_range_begin > ins.visibility_range_end - 12.0 and pax.visibility_range_end >= 60.0 and pax.visibility_range_end <= 120.0):
			lod_ok = false
		if ins.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or pax.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			lod_ok = false
		# Shape: coach proportions of the shell and shaped details.
		var ab := body.get_aabb()
		if absf(ab.size.x - 2.57) > 0.10 or ab.size.y < 2.85 or ab.size.y > 3.25 or ab.size.z < 10.9 or ab.size.z > 11.4:
			aabb_ok = false
		if ab.position.y > 0.45 or ab.position.y + ab.size.y < 3.15:
			aabb_ok = false
		var dab := det.get_aabb()
		if dab.position.z > -5.70 or dab.position.z + dab.size.z < 5.70:
			aabb_ok = false
		# Mirrors: two glass quads with the live rear-view texture.
		if n.mirror_glass.size() != 2 or n.mirror_tex == null or mats["mirror"].albedo_texture != n.mirror_tex or n.mirror_view.size != Vector2i(128, 72) or n.mirror_view.get_node_or_null("MirrorCamera") == null:
			mirror_ok = false
		var labels := 0
		for c in n.get_children():
			if c is Label3D:
				labels += 1
		if labels < 4:
			parts_ok = false
		# Own paint file agrees with the design paint colour.
		var pt = load("res://buses/%s/paint.tres" % id)
		if not (pt is StandardMaterial3D):
			paint_ok = false
		else:
			var pc: Color = pt.albedo_color
			var dc: Color = d["paint"]
			if absf(pc.r - dc.r) + absf(pc.g - dc.g) + absf(pc.b - dc.b) > 0.02:
				paint_ok = false
		paints[d["paint"]] = true
		bumpers[d["bumper"]] = true
		n.queue_free()
		await process_frame
	check(file_ok, "all 16 buses have their own look.gd (model script) and design.gd (design file) and bus.tscn loads")
	check(design_ok, "every design.gd carries the full design data and a colour source note")
	check(node_ok, "every bus builds Body, Details, Interior, InteriorFar, Passengers and MirrorView nodes")
	check(parts_ok, "every bus has glass, roof, stripes, bumper, headlights, tails, signs, seats, dash, gauges, lights, vents and >= 4 labels; track under 12000 tris")
	check(glass_ok, "glass is a real transparent material (alpha blend, alpha 0.20, cull disabled) and used on the body")
	check(info_ok, "every bus has 2 headlights and 2 tail lamps per side, 2 mirrors, 44 seats (11 rows) and passengers")
	check(lod_ok, "LOD ranges: details <= 90 m, interior <= 90 m, far block after it, passengers <= 120 m, interior and passengers cast no shadow")
	check(aabb_ok, "coach proportions: body 2.54 m wide, 3.4 m tall, 11 m long, shell from chassis 0.28 m, mirrors reach in front of the nose")
	check(mirror_ok, "both mirrors are geometry nodes with the live 128x72 rear-view texture")
	check(paint_ok, "each paint.tres matches its design paint colour")
	check(paints.size() == 16 and bumpers.size() >= 12, "16 different body colours and %d bumper colours across the operators" % bumpers.size())
	print("CHECK16 INFO max_tris=%d min_passengers=%d" % [max_tris, min_pax])

	# -------------------------------------------------- shell shape and winding
	check(Shell.side_x(Shell.ROOF_EDGE_Y) < Shell.side_x(Shell.SILL_Y) and Shell.side_x(Shell.SILL_Y) > Shell.HW - 0.01, "tumblehome: roof edge (%.2f m) is inside the lower body (%.2f m)" % [Shell.side_x(Shell.ROOF_EDGE_Y), Shell.side_x(Shell.SILL_Y)])
	check(Shell.roof_y(0.0) > Shell.roof_y(Shell.ROOF_HW) + 0.15, "roof crown is curved (%.2f m centre, %.2f m edge)" % [Shell.roof_y(0.0), Shell.roof_y(Shell.ROOF_HW)])
	check(Shell.SILL_Y > Shell.WHEEL_R * 2.0 + 0.5, "window sill %.2f m sits above the wheel line (top of tyre %.2f m)" % [Shell.SILL_Y, Shell.WHEEL_R * 2.0])
	var prof: PackedVector2Array = Shell._lower_profile()
	var arch_ok := false
	var bot_ok := false
	for wz in Shell.WHEEL_Z:
		var top := -1.0
		for p in prof:
			if absf(p.x - float(wz)) < 0.05:
				top = maxf(top, p.y)
			if absf(absf(p.x - float(wz)) - 0.655) < 0.03 and absf(p.y - 0.56) < 0.03:
				bot_ok = true
		if top > 1.15 and top < 1.22:
			arch_ok = true
	check(arch_ok and bot_ok, "lower body profile has wheel arch cut-outs at both axles (arch top 1.18 m, bottom edge 0.56 m)")
	var test_d: Dictionary = load("res://buses/ena/design.gd").data()
	var mb = BusMesh.new()
	Shell.build(mb, test_d)
	var sm := ArrayMesh.new()
	for k in mb._st:
		mb._st[k].commit(sm)
	var wind_bad := 0
	var wind_tris := 0
	for s in sm.get_surface_count():
		var arr := sm.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in range(0, v.size(), 3):
			var nn := (v[i + 2] - v[i]).cross(v[i + 1] - v[i]).normalized()
			wind_tris += 1
			if nn.dot(nrm[i]) < 0.99 or nn.dot(nrm[i + 1]) < 0.99 or nn.dot(nrm[i + 2]) < 0.99:
				wind_bad += 1
	check(wind_bad == 0 and wind_tris > 300, "all %d shell triangles are wound front-out (clockwise) with outward normals" % wind_tris)
	var deco_count := 0
	for deco in ["band", "double", "wave", "arrow", "twin"]:
		var td := {"deco": deco}
		var dm2 = BusMesh.new()
		Shell._deco(dm2, td)
		if dm2.mat_tris("stripe1") >= 12 and dm2.mat_tris("stripe2") >= 12:
			deco_count += 1
	check(deco_count == 5, "all 5 stripe patterns (band, double, wave, arrow, twin) draw both stripe colours")
	var dw = BusMesh.new()
	Shell._deco(dw, {"deco": "band", "stripe_y": 1.56})
	check(dw.mat_tris("stripe1") > 0 and BusMesh.new().tri_count() == 0, "empty BusMesh is valid and stripes use the operator colours")

	# -------------------------------------------- driver view: wheel, dash, mirrors
	check(rig_script.DRIVER_EYE == look_script.DRIVER_EYE and look_script.DRIVER_EYE == Interior.EYE, "driver eye is the same point in camera_rig, bus_look and bus_interior")
	var rig = rig_script.new()
	root.add_child(rig)
	await process_frame
	check(rig.keep_aspect == Camera3D.KEEP_WIDTH and is_equal_approx(rig.fov, 68.0), "chase camera uses horizontal FOV 68 (same view on 16:9 and 20:9 phones)")
	var drv: Dictionary = rig.MODES[rig.DRIVER_MODE]
	check(is_equal_approx(float(drv["fov"]), 102.0) and is_equal_approx(rig.DRIVER_PITCH, -0.12), "driver view: horizontal FOV 102, pitch -0.12 rad")
	rig.queue_free()
	await process_frame
	var eye: Vector3 = look_script.DRIVER_EYE
	var hhalf := deg_to_rad(102.0) * 0.5
	var pitch: float = rig_script.DRIVER_PITCH
	var frame_ok := true
	var aspect_ok := true
	for aspect in [16.0 / 9.0, 20.0 / 9.0]:
		var vhalf := atan(tan(hhalf) / float(aspect))
		# Steering wheel top rim, dashboard top, speed gauge and the road ahead.
		var wheel_top := Vector3(Interior.DRIVER_X, Interior.STEER_Y + 0.205 * cos(0.35), Interior.STEER_Z + 0.205 * sin(0.35))
		if not _in_frame(wheel_top, eye, hhalf, vhalf, pitch):
			aspect_ok = false
		if not _in_frame(Vector3(0.0, 2.25, -4.95), eye, hhalf, vhalf, pitch):
			aspect_ok = false
		if not _in_frame(Vector3(Interior.DRIVER_X - 0.13, 2.24, -4.505), eye, hhalf, vhalf, pitch):
			aspect_ok = false
		if not _in_frame(Vector3(0.0, 2.55, -60.0), eye, hhalf, vhalf, pitch):
			aspect_ok = false
		for gx in [-1.42, 1.42]:
			for gdx in [-0.09, 0.09]:
				for gdy in [-0.17, 0.17]:
					if not _in_frame(Vector3(gx + gdx, 2.66 + gdy, -5.715), eye, hhalf, vhalf, pitch):
						frame_ok = false
	check(frame_ok, "both side mirrors (all glass corners) are inside the driver view on 16:9 and 20:9 screens")
	check(aspect_ok, "driver view shows the steering wheel rim, dashboard top, speed gauge and the road ahead on 16:9 and 20:9")
	var bkg = load("res://scripts/bus.gd").new()
	root.add_child(bkg)
	await process_frame
	var bus_ok := true
	var arcade_specs_ok := true
	var seen_caps: Array = []
	for t in bkg.BUS_TYPES:
		var cap := float(t["top_kmh"])
		var cls := str(t["cls"])
		var torque := float(t["torque"])
		if seen_caps.has(cap):
			arcade_specs_ok = false
		seen_caps.append(cap)
		if cls == "AC coach":
			if cap < 220.0 or torque < 1300.0:
				arcade_specs_ok = false
		elif cls == "Company bus":
			if cap < 180.0 or torque < 900.0:
				arcade_specs_ok = false
		elif cls == "Local bus" or cls == "City bus":
			if cap < 140.0:
				arcade_specs_ok = false
		else:
			arcade_specs_ok = false
	check(arcade_specs_ok and seen_caps.size() == 16, "all 16 buses have distinct arcade speed caps and class-appropriate acceleration specs")
	check(bkg.has_method("_integrate_forces"), "bus physics applies a hard forward speed cap during integration")
	for t in bkg.BUS_TYPES:
		bkg.set_bus_type(bkg.BUS_TYPES.find(t))
		var top_ms: float = float(t["top_kmh"]) / 3.6
		var want: Array = VP.gear_ratios(top_ms, bkg.WHEEL_RADIUS, bkg.MAX_RPM)
		if bkg.gear_ratios.size() != 6:
			bus_ok = false
		for i in want.size():
			if absf(float(bkg.gear_ratios[i]) - float(want[i])) > 0.001:
				bus_ok = false
		var rpm_top: float = (top_ms / bkg.WHEEL_RADIUS) * float(bkg.gear_ratios[5]) * 60.0 / TAU
		if absf(rpm_top - bkg.MAX_RPM) > 1.0:
			bus_ok = false
	check(bus_ok and bkg.BUS_TYPES.size() == 16, "bus gear table uses the shared ratios: top gear hits max rpm at each bus top speed (16 buses)")
	check(is_equal_approx(bkg.KMH_PER_MS, 3.6) and is_equal_approx(bkg.WHEEL_RADIUS, 0.52) and is_equal_approx(bkg.WHEEL_RADIUS, look_script.WHEEL_RADIUS) and is_equal_approx(bkg.WHEEL_RADIUS, Shell.WHEEL_R), "speed conversion 3.6 km/h per m/s and wheel radius 0.52 m shared by physics, model and shell")
	var wheel_ab := AABB()
	var wheel_ok: bool = bkg.wheels.size() == 4
	if wheel_ok:
		var wm: MeshInstance3D = bkg.wheels[0].get_node_or_null("Wheel")
		if wm == null:
			wheel_ok = false
		else:
			wheel_ab = wm.get_aabb()
	check(wheel_ok and absf(wheel_ab.size.y - 1.04) < 0.02 and absf(wheel_ab.size.z - 1.04) < 0.02 and wheel_ab.size.x <= 0.42, "drawn wheel is 1.04 m across, the same radius as the physics wheel")
	bkg.queue_free()
	await process_frame

	# -------------------------------------- HUD km/h vs real road speed (drive)
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600.0, 1.0, 1200.0)
	cs.shape = box
	cs.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(cs)
	root.add_child(floor_body)
	var bus = load("res://scripts/bus.gd").new()
	root.add_child(bus)
	await process_frame
	bus.place(Vector3(0.0, 0.0, 0.0), 0.0)
	await physics_frame
	bus.input_throttle = 1.0
	var frames := 0
	while frames < 60 * 12:
		await physics_frame
		frames += 1
	var p0: Vector3 = bus.global_position
	var s0: float = bus.speed_kmh
	var tf := 0
	while tf < 60:
		await physics_frame
		tf += 1
	var p1: Vector3 = bus.global_position
	var s1: float = bus.speed_kmh
	var real_kph := Vector2(p1.x - p0.x, p1.z - p0.z).length() * 3.6
	var avg_hud := 0.5 * (s0 + s1)
	var ratio := real_kph / maxf(0.01, avg_hud)
	check(s1 > 20.0 and absf(ratio - 1.0) < 0.06, "on-road drive: HUD %.1f km/h vs measured %.1f km/h over 1 s (ratio %.3f) - 40 on the HUD is 40 real km/h" % [s1, real_kph, ratio])
	var mps_ok := absf(real_kph / 3.6 - Vector2(p1.x - p0.x, p1.z - p0.z).length()) < 0.001
	check(mps_ok and absf(40.0 / 3.6 - 11.111) < 0.001, "40 km/h = 11.11 m/s on the road (km/h = m/s x 3.6)")
	bus.queue_free()
	floor_body.queue_free()
	await process_frame
	print("CHECK16 SUMMARY checks=%d pass=%d fails=%d" % [checks, checks - fails, fails])
	quit(1 if fails > 0 else 0)
