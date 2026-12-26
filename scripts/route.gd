extends "res://scripts/route_base.gd"
## Route markers, beacon and per-frame update (derived part of route.gd).

func update(delta: float, bus_pos: Vector3, speed_kmh: float, night: float) -> void:
	_time += delta
	if absf(night - _night) > 0.001:
		set_night(night)
	if not _route_built and _roads.size() > 0:
		_build_route()
	_poll_poi()
	if not _snapped:
		_try_snap_real_stops()
	if message_time > 0.0:
		message_time -= delta
		if message_time <= 0.0:
			message = ""
	if stops.is_empty():
		return
	var moved := _marker_center.x == INF or Vector2(bus_pos.x - _marker_center.x, bus_pos.z - _marker_center.z).length() > MARKER_MOVE
	if moved or _marker_key != _next_key():
		_build_markers(bus_pos)
	_animate()
	if bus == null:
		return
	var stop: Dictionary = stops[stop_index]
	var sp: Vector3 = stop["pos"]
	var d := Vector2(bus_pos.x - sp.x, bus_pos.z - sp.z).length()
	var slow := absf(speed_kmh) <= STOP_SPEED_KMH
	if d <= STOP_RADIUS and slow and door_open:
		_serve_stop()
	if _boarding > 0:
		var bd := Vector2(bus_pos.x - _board_pos.x, bus_pos.z - _board_pos.z).length()
		if bd <= STOP_RADIUS and slow and door_open:
			_board_timer -= delta
			while _board_timer <= 0.0 and _boarding > 0 and passengers < CAPACITY:
				_board_one()
				_board_timer += BOARD_INTERVAL
			if passengers >= CAPACITY:
				_boarding = 0
		elif bd > STOP_RADIUS + 4.0:
			_set_message("%d passengers left behind" % _boarding)
			_boarding = 0

# --------------------------------------------------------------- route, stops

func _next_key() -> String:
	return "%d|%d|%s" % [stop_index, _real_stops.size(), str(_snapped)]

func _build_markers(bus_pos: Vector3) -> void:
	if _node != null:
		_node.queue_free()
		_node = null
	_beacon = null
	_beacon_label = null
	_node = Node3D.new()
	_node.name = "RouteMarkers"
	add_child(_node)
	_marker_center = bus_pos
	_marker_key = _next_key()
	var pv := PackedVector3Array()
	var pn := PackedVector3Array()
	var pc := PackedColorArray()
	var sv := PackedVector3Array()
	var sn := PackedVector3Array()
	var sc := PackedColorArray()
	var used_real: Array = []
	for i in stops.size():
		var st: Dictionary = stops[i]
		var pole: Vector3 = st["pole"]
		var on_route_next := i == stop_index
		var dp := Vector2(pole.x - bus_pos.x, pole.z - bus_pos.z).length()
		if dp > MARKER_RADIUS and not on_route_next:
			continue
		var col := Color(0.08, 0.28, 0.62)
		if bool(st["real"]):
			col = Color(0.05, 0.40, 0.20)
		if on_route_next:
			col = Color(0.92, 0.62, 0.10)
		_add_pole(pv, pn, pc, pole, 3.4, 0.16, Color(0.34, 0.35, 0.38))
		# Sign board at the top of the pole, facing along the road.
		var dx := float(st["dirx"])
		var dz := float(st["dirz"])
		_add_board(sv, sn, sc, pole + Vector3(0.0, 2.95, 0.0), Vector3(dx, 0.0, dz), 1.15, 0.78, col, Color(0.96, 0.96, 0.92))
		if bool(st["real"]):
			used_real.append(st)
		if on_route_next:
			var bm := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.5, 22.0, 0.5)
			bm.mesh = box
			bm.material_override = _m_beacon
			bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bm.position = pole + Vector3(0.0, 11.0, 0.0)
			_node.add_child(bm)
			_beacon = bm
			_beacon_label = _make_label("NEXT STOP\n" + str(st["name"]), pole + Vector3(0.0, 6.6, 0.0), Color(1.0, 0.95, 0.60))
			_node.add_child(_beacon_label)
	# Real OSM bus stops near the bus that are not a route stop: pole, sign, name.
	for rs in _real_stops:
		var rp: Vector3 = rs["pos"]
		var dr := Vector2(rp.x - bus_pos.x, rp.z - bus_pos.z).length()
		if dr > POI_RADIUS:
			continue
		var dup := false
		for st2 in used_real:
			var p2: Vector3 = st2["pos"]
			if Vector2(p2.x - rp.x, p2.z - rp.z).length() < 12.0:
				dup = true
				break
		if dup:
			continue
		var rpole := rp + Vector3(1.2, 0.0, 0.0)
		_add_pole(pv, pn, pc, rpole, 3.4, 0.16, Color(0.34, 0.35, 0.38))
		_add_board(sv, sn, sc, rpole + Vector3(0.0, 2.95, 0.0), Vector3(0.0, 0.0, 1.0), 1.15, 0.78, Color(0.05, 0.40, 0.20), Color(0.96, 0.96, 0.92))
		_node.add_child(_make_label(str(rs["name"]), rpole + Vector3(0.0, 4.2, 0.0), Color(0.85, 1.0, 0.85)))
	if not pv.is_empty():
		_node.add_child(_mesh("StopPoles", pv, pn, pc, _m_pole, false))
	if not sv.is_empty():
		_node.add_child(_mesh("StopSigns", sv, sn, sc, _m_sign, false))

func _make_label(text: String, pos: Vector3, col: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = 0.034
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = col
	label.outline_size = 14
	label.outline_modulate = Color(0.04, 0.04, 0.04, 0.9)
	label.position = pos
	return label

func _mesh(mesh_name: String, v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, mat: Material, shadows: bool) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = mesh_name
	mi.mesh = am
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _quad(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, normal: Vector3, col: Color) -> void:
	v.append(p0)
	v.append(p1)
	v.append(p2)
	v.append(p0)
	v.append(p2)
	v.append(p3)
	for k in 6:
		n.append(normal)
		c.append(col)

func _box(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, center: Vector3, sx: float, sy: float, sz: float, col: Color) -> void:
	var x0 := center.x - sx * 0.5
	var x1 := center.x + sx * 0.5
	var y0 := center.y - sy * 0.5
	var y1 := center.y + sy * 0.5
	var z0 := center.z - sz * 0.5
	var z1 := center.z + sz * 0.5
	_quad(v, n, c, Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(0, 0, 1), col)
	_quad(v, n, c, Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(0, 0, -1), col)
	_quad(v, n, c, Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(1, 0, 0), col)
	_quad(v, n, c, Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(-1, 0, 0), col)
	_quad(v, n, c, Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(0, 1, 0), col)

func _add_pole(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, base: Vector3, height: float, thick: float, col: Color) -> void:
	_box(v, n, c, base + Vector3(0.0, height * 0.5, 0.0), thick, height, thick, col)

## Two-sided sign board on top of a pole: coloured board with a pale strip.

func _add_board(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, center: Vector3, dir: Vector3, width: float, height: float, col: Color, strip: Color) -> void:
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() < 0.01:
		d = Vector3(0.0, 0.0, 1.0)
	d = d.normalized()
	var side := Vector3(-d.z, 0.0, d.x)
	var hw := width * 0.5
	var hh := height * 0.5
	for face in 2:
		var sgn := 1.0 if face == 0 else -1.0
		var nrm := d * sgn
		var o := nrm * 0.05
		var p0 := center + o - side * hw + Vector3(0, -hh, 0)
		var p1 := center + o - side * hw + Vector3(0, hh, 0)
		var p2 := center + o + side * hw + Vector3(0, hh, 0)
		var p3 := center + o + side * hw + Vector3(0, -hh, 0)
		_quad(v, n, c, p0, p1, p2, p3, nrm, col)
		var o2 := nrm * 0.09
		var s0 := center + o2 - side * (hw * 0.72) + Vector3(0, -hh * 0.32, 0)
		var s1 := center + o2 - side * (hw * 0.72) + Vector3(0, hh * 0.34, 0)
		var s2 := center + o2 + side * (hw * 0.72) + Vector3(0, hh * 0.34, 0)
		var s3 := center + o2 + side * (hw * 0.72) + Vector3(0, -hh * 0.32, 0)
		_quad(v, n, c, s0, s1, s2, s3, nrm, strip)

func _animate() -> void:
	if _beacon != null:
		var pulse := 1.0 + 0.06 * sin(_time * 3.0)
		_beacon.scale = Vector3(pulse, 1.0, pulse)
	if _beacon_label != null:
		_beacon_label.position.y = 6.6 + 0.25 * sin(_time * 2.2)
