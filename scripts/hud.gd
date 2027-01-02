extends CanvasLayer
signal camera_cycled
signal zoom_requested(step: float)
signal camera_dragged(relative: Vector2)
signal camera_drag_ended
signal gear_cycled
signal indicator_changed(side: int)
signal horn_changed(on: bool)
signal time_cycled
signal door_toggled
signal skip_requested
signal bus_type_cycled
signal garage_requested
signal settings_requested
signal map_requested
var steer_output := 0.0
var throttle_output := 0.0
var handbrake_output := false
var horn_output := false
var _root: Control
var _buttons: Array = []
var _touches: Dictionary = {}
var _status_label: Label
var _attrib_label: Label
var _hint_label: Label
var _dash: Panel
var _speed_label: Label
var _unit_label: Label
var _gear_box: Panel
var _dash_gear_label: Label
var _surface_label: Label
var _arrow_left: Label
var _arrow_right: Label
var _gear_button_label: Label
var _size := 120.0
var _margin := 26.0
var _gap := 14.0
var _indicator := 0
var _dash_time := 0.0
var _last_horn := false
var _time_label: Label
var _time_name := "Afternoon"
var _route_label: Label
var _pax_label: Label
var _msg_label: Label
var _perf_label: Label
var _nav_arrow: Label
var _door_on := false
var _locked := false
var minimap: Control = null
func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_status_label = _make_label(20, Color(1, 1, 1, 0.96), 5)
	_root.add_child(_status_label)
	_perf_label = _make_label(13, Color(0.58, 1.0, 0.72, 0.96), 3)
	_perf_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_perf_label.text = "FPS --  |  -- ms"
	_perf_label.visible = false
	_root.add_child(_perf_label)
	_attrib_label = _make_label(13, Color(1, 1, 1, 0.8), 4)
	_attrib_label.text = "Map data © OpenStreetMap contributors (ODbL)"
	_attrib_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_attrib_label)
	_hint_label = _make_label(13, Color(1, 1, 1, 0.72), 4)
	_hint_label.text = "Drag screen: look · CAM: view · Gear: D/N/R (auto 6) · BUS: type"
	_root.add_child(_hint_label)
	_time_label = _make_label(12, Color(1.0, 0.94, 0.78, 0.88), 3)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_label.text = _time_name
	_root.add_child(_time_label)
	_nav_arrow = _make_label(32, Color(1.0, 0.86, 0.25, 0.96), 5)
	_nav_arrow.text = "▲"
	_nav_arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nav_arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_nav_arrow.visible = false
	_root.add_child(_nav_arrow)
	_route_label = _make_label(19, Color(1.0, 0.93, 0.55, 0.98), 5)
	_route_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_route_label.text = "Route: loading road data ..."
	_root.add_child(_route_label)
	_pax_label = _make_label(15, Color(0.90, 0.95, 1.0, 0.94), 4)
	_pax_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pax_label.text = "PASSENGERS 0  -  MONEY Tk 0"
	_root.add_child(_pax_label)
	_msg_label = _make_label(15, Color(0.70, 1.0, 0.68, 0.96), 4)
	_msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg_label.text = ""
	_root.add_child(_msg_label)
	_build_dashboard()
	_add_button("left", "◀", Color(0.06, 0.22, 0.38, 0.62), 44)
	_add_button("right", "▶", Color(0.06, 0.22, 0.38, 0.62), 44)
	_add_button("brake", "▼", Color(0.42, 0.08, 0.08, 0.64), 42)
	_add_button("accel", "▲", Color(0.06, 0.36, 0.16, 0.68), 42)
	_add_button("handbrake", "HB", Color(0.32, 0.16, 0.06, 0.66), 20)
	_add_button("horn", "HORN", Color(0.32, 0.16, 0.06, 0.66), 18)
	_add_button("gear", "D", Color(0.10, 0.10, 0.14, 0.70), 26)
	_add_button("bus", "BUS", Color(0.20, 0.14, 0.34, 0.70), 18)
	_add_button("ind_left", "L", Color(0.36, 0.24, 0.04, 0.66), 20)
	_add_button("ind_right", "R", Color(0.36, 0.24, 0.04, 0.66), 20)
	_add_button("cam", "CAM", Color(0.16, 0.16, 0.20, 0.66), 20)
	_add_button("zoom_in", "+", Color(0.16, 0.16, 0.20, 0.62), 26)
	_add_button("zoom_out", "−", Color(0.16, 0.16, 0.20, 0.66), 26)
	_add_button("time", "TIME", Color(0.06, 0.20, 0.28, 0.66), 18)
	_add_button("door", "DOOR", Color(0.10, 0.30, 0.36, 0.70), 18)
	_add_button("skip", "SKIP", Color(0.36, 0.14, 0.10, 0.66), 18)
	_add_button("garage", "GARAGE", Color(0.12, 0.26, 0.30, 0.70), 16)
	_add_button("settings", "SET", Color(0.14, 0.20, 0.28, 0.70), 18)
	_add_button("map", "MAP", Color(0.10, 0.24, 0.34, 0.72), 18)
	_gear_button_label = null
	for b in _buttons:
		if b["id"] == "gear":
			_gear_button_label = b["label"]
	get_viewport().size_changed.connect(_layout)
	_layout()
	_status_label.text = "BD BUS · Loading real OSM map ..."
func _make_label(font_size: int, color: Color, outline: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	label.add_theme_constant_override("outline_size", outline)
	return label
func set_status(text: String) -> void:
	_status_label.text = text


func set_performance_readout(fps: int, frame_ms: float, stats: Dictionary = {}) -> void:
	if _perf_label != null and _perf_label.visible:
		var text := "FPS %d  |  %.1f ms" % [fps, frame_ms]
		if stats.has("drawn"):
			text += "  |  drawn %d" % int(stats["drawn"])
		if stats.has("nodes"):
			text += "  |  nodes %d" % int(stats["nodes"])
		if stats.has("memory_mb"):
			text += "  |  mem %.0f MB" % float(stats["memory_mb"])
		_perf_label.text = text


func set_performance_visible(enabled: bool) -> void:
	if _perf_label != null:
		_perf_label.visible = enabled
func set_time_name(time_name: String) -> void:
	_time_name = time_name
	if _time_label != null:
		_time_label.text = time_name
func set_locked(locked: bool) -> void:
	_locked = locked
	if minimap != null:
		minimap.visible = not locked
	if locked:
		_touches.clear()
		_refresh_outputs()


func set_door(open: bool) -> void:
	_door_on = open
	for b in _buttons:
		if b["id"] == "door":
			var node: Panel = b["node"]
			node.modulate = Color(0.55, 1.0, 0.62, 1.0) if open else Color(1, 1, 1, 1)
func set_route(nav: String, pax: String, msg: String) -> void:
	if _route_label != null:
		_route_label.text = nav
	if _pax_label != null:
		_pax_label.text = pax
	if _msg_label != null:
		_msg_label.text = msg
func set_nav_arrow(angle: float, on: bool) -> void:
	if _nav_arrow == null:
		return
	_nav_arrow.visible = on
	if on:
		_nav_arrow.rotation = angle
func set_bus_type(text: String) -> void:
	if _hint_label != null:
		_hint_label.text = "Drag screen: look · Gear D/N/R (auto 6) · BUS: %s" % text
func set_gear(text: String) -> void:
	if _gear_button_label != null:
		_gear_button_label.text = text
	if _dash_gear_label != null:
		_dash_gear_label.text = text
func set_indicator(side: int) -> void:
	_indicator = side
	for b in _buttons:
		var id: String = b["id"]
		var on := (id == "ind_left" and side == -1) or (id == "ind_right" and side == 1)
		var node: Panel = b["node"]
		node.modulate = Color(1.0, 0.72, 0.25, 1.0) if on else Color(1, 1, 1, 1)
func set_speed(kmh: float, gear: String, surface: String) -> void:
	if _speed_label != null:
		_speed_label.text = "%d" % int(round(kmh))
	if _dash_gear_label != null:
		_dash_gear_label.text = gear
	if _surface_label != null:
		_surface_label.text = surface
func _build_dashboard() -> void:
	_dash = Panel.new()
	_dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.065, 0.085, 0.82)
	style.set_corner_radius_all(18)
	style.border_color = Color(0.72, 0.78, 0.86, 0.38)
	style.set_border_width_all(2)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 8
	_dash.add_theme_stylebox_override("panel", style)
	_root.add_child(_dash)
	_speed_label = _make_label(52, Color(0.98, 0.96, 0.88, 0.98), 5)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speed_label.text = "0"
	_dash.add_child(_speed_label)
	_unit_label = _make_label(15, Color(0.74, 0.80, 0.88, 0.92), 3)
	_unit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_unit_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_unit_label.text = "km/h"
	_dash.add_child(_unit_label)
	_gear_box = Panel.new()
	_gear_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gs := StyleBoxFlat.new()
	gs.bg_color = Color(0.10, 0.12, 0.15, 0.94)
	gs.set_corner_radius_all(10)
	gs.border_color = Color(0.96, 0.78, 0.24, 0.80)
	gs.set_border_width_all(2)
	_gear_box.add_theme_stylebox_override("panel", gs)
	_dash.add_child(_gear_box)
	_dash_gear_label = _make_label(34, Color(1.0, 0.83, 0.32, 1.0), 3)
	_dash_gear_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dash_gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dash_gear_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dash_gear_label.text = "D"
	_gear_box.add_child(_dash_gear_label)
	_arrow_left = _make_label(22, Color(1.0, 0.74, 0.24, 0.20), 4)
	_arrow_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arrow_left.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_arrow_left.text = "◀"
	_dash.add_child(_arrow_left)
	_arrow_right = _make_label(22, Color(1.0, 0.74, 0.24, 0.20), 4)
	_arrow_right.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arrow_right.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_arrow_right.text = "▶"
	_dash.add_child(_arrow_right)
	_surface_label = _make_label(14, Color(0.72, 0.78, 0.86, 0.86), 3)
	_surface_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_surface_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_surface_label.text = "Asphalt"
	_dash.add_child(_surface_label)
func setup_minimap(map_data) -> void:
	if minimap != null:
		return
	minimap = preload("res://scripts/minimap.gd").new()
	minimap.name = "Minimap"
	minimap.set_map_data(map_data)
	_root.add_child(minimap)
	_layout()


func _process(delta: float) -> void:
	if _arrow_left == null:
		return
	_dash_time += delta
	var blink := fmod(_dash_time, 0.8) < 0.4
	if _indicator == -1:
		_arrow_left.modulate = Color(1.0, 0.78, 0.25, 1.0) if blink else Color(1.0, 0.78, 0.25, 0.32)
	else:
		_arrow_left.modulate = Color(1.0, 0.78, 0.25, 0.16)
	if _indicator == 1:
		_arrow_right.modulate = Color(1.0, 0.78, 0.25, 1.0) if blink else Color(1.0, 0.78, 0.25, 0.32)
	else:
		_arrow_right.modulate = Color(1.0, 0.78, 0.25, 0.16)
func press_indicator(side: int) -> void:
	indicator_changed.emit(side)
func _add_button(id: String, text: String, tint: Color, font_size: int) -> void:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.set_corner_radius_all(220)
	style.border_color = Color(1, 1, 1, 0.35)
	style.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = text
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	panel.add_child(label)
	_root.add_child(panel)
	_buttons.append({"id": id, "node": panel, "label": label})
func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	_size = clampf(minf(vp.x, vp.y) * 0.215, 76.0, 158.0)
	_margin = clampf(minf(vp.x, vp.y) * 0.035, 14.0, 32.0)
	_gap = _size * 0.10
	var s := _size
	var m := _margin
	var g := _gap
	var bottom := vp.y - m - s
	var small := s * 0.70
	var rects := {
		"left": Rect2(m, bottom, s, s),
		"right": Rect2(m + s + g, bottom, s, s),
		"brake": Rect2(vp.x - m - 2.0 * s - g, bottom, s, s),
		"accel": Rect2(vp.x - m - s, bottom, s, s),
		"handbrake": Rect2(vp.x - m - small, bottom - small - g, small, small),
		"horn": Rect2(vp.x - m - 2.0 * small - g, bottom - small - g, small, small),
		"gear": Rect2(m, m + 66.0, s * 0.86, s * 0.50),
		"bus": Rect2(m + s * 0.86 + g, m + 66.0, s * 0.86, s * 0.50),
		"ind_left": Rect2(m, m + 66.0 + s * 0.50 + g, s * 0.40, s * 0.42),
		"ind_right": Rect2(m + s * 0.40 + g, m + 66.0 + s * 0.50 + g, s * 0.40, s * 0.42),
		"cam": Rect2(vp.x - m - s * 1.15, m, s * 1.15, s * 0.48),
		"zoom_in": Rect2(vp.x - m - s * 0.5, m + s * 0.48 + g, s * 0.5, s * 0.48),
		"zoom_out": Rect2(vp.x - m - s * 0.5, m + s * 0.96 + g * 2.0, s * 0.5, s * 0.48),
		"time": Rect2(vp.x - m - s * 2.35, m, s * 1.15, s * 0.48),
		"skip": Rect2(vp.x - m - s * 3.55, m, s * 1.15, s * 0.48),
		"door": Rect2(vp.x - m - 3.0 * small - 2.0 * g, bottom - small - g, small, small),
		"garage": Rect2(vp.x - m - s * 4.80, m, s * 1.18, s * 0.48),
		"settings": Rect2(vp.x - m - s * 6.05, m, s * 1.18, s * 0.48),
		"map": Rect2(vp.x - m - s * 7.30, m, s * 1.18, s * 0.48),
	}
	# Button layout: 0 = normal, 1 = steering buttons swapped (left-handed).
	var sd = get_node_or_null("/root/Settings")
	if sd != null and int(sd.get_value("controls", "button_layout")) == 1:
		var tmp: Rect2 = rects["left"]
		rects["left"] = rects["right"]
		rects["right"] = tmp
	for b in _buttons:
		var r: Rect2 = rects[b["id"]]
		var node: Panel = b["node"]
		node.position = r.position
		node.size = r.size
	_status_label.position = Vector2(m, m)
	_status_label.size = Vector2(vp.x * 0.58, 28)
	_perf_label.position = Vector2(vp.x - m - 190.0, m + 2.0)
	_perf_label.size = Vector2(190.0, 22.0)
	_hint_label.position = Vector2(m, m + 28)
	_hint_label.size = Vector2(vp.x * 0.6, 20)
	_time_label.position = Vector2(vp.x - m - s * 2.35, m + s * 0.48 + 3.0)
	_time_label.size = Vector2(s * 1.15, 18.0)
	_nav_arrow.position = Vector2(vp.x * 0.5 - vp.x * 0.25 - 40.0, m - 2.0)
	_nav_arrow.size = Vector2(40.0, 40.0)
	_nav_arrow.pivot_offset = Vector2(20.0, 20.0)
	_route_label.position = Vector2(vp.x * 0.5 - vp.x * 0.25, m - 4.0)
	_route_label.size = Vector2(vp.x * 0.50, 26.0)
	_pax_label.position = Vector2(vp.x * 0.5 - vp.x * 0.25, m + 22.0)
	_pax_label.size = Vector2(vp.x * 0.50, 22.0)
	_msg_label.position = Vector2(vp.x * 0.5 - vp.x * 0.25, m + 44.0)
	_msg_label.size = Vector2(vp.x * 0.50, 22.0)
	var dw := clampf(s * 2.35, 200.0, 420.0)
	var dh := clampf(s * 0.72, 84.0, 150.0)
	_dash.position = Vector2(vp.x * 0.5 - dw * 0.5, bottom + s - dh)
	_dash.size = Vector2(dw, dh)
	_dash.pivot_offset = Vector2(dw * 0.5, dh * 0.5)
	_speed_label.position = Vector2(dw * 0.04, dh * 0.02)
	_speed_label.size = Vector2(dw * 0.42, dh * 0.62)
	_speed_label.add_theme_font_size_override("font_size", int(clampf(dh * 0.50, 28.0, 58.0)))
	_unit_label.position = Vector2(dw * 0.04, dh * 0.60)
	_unit_label.size = Vector2(dw * 0.42, dh * 0.32)
	_unit_label.add_theme_font_size_override("font_size", int(clampf(dh * 0.14, 10.0, 17.0)))
	_gear_box.position = Vector2(dw * 0.505, dh * 0.13)
	_gear_box.size = Vector2(dw * 0.175, dh * 0.48)
	_dash_gear_label.add_theme_font_size_override("font_size", int(clampf(dh * 0.36, 20.0, 40.0)))
	_arrow_left.position = Vector2(dw * 0.70, dh * 0.08)
	_arrow_left.size = Vector2(dw * 0.11, dh * 0.34)
	_arrow_right.position = Vector2(dw * 0.83, dh * 0.08)
	_arrow_right.size = Vector2(dw * 0.11, dh * 0.34)
	_arrow_left.add_theme_font_size_override("font_size", int(clampf(dh * 0.19, 14.0, 26.0)))
	_arrow_right.add_theme_font_size_override("font_size", int(clampf(dh * 0.19, 14.0, 26.0)))
	_surface_label.position = Vector2(dw * 0.50, dh * 0.64)
	_surface_label.size = Vector2(dw * 0.46, dh * 0.28)
	_surface_label.add_theme_font_size_override("font_size", int(clampf(dh * 0.145, 10.0, 16.0)))
	_attrib_label.position = Vector2(0, vp.y - 22)
	_attrib_label.size = Vector2(vp.x, 18)
	if minimap != null:
		var mm := clampf(minf(vp.x, vp.y) * 0.24, 118.0, 176.0)
		minimap.position = Vector2(m, bottom - g - mm)
		minimap.size = Vector2(mm, mm)
		minimap.set_screen_size(mm)
		minimap.visible = not _locked
func _button_at(pos: Vector2) -> String:
	for b in _buttons:
		var node: Panel = b["node"]
		var rect := Rect2(node.position, node.size)
		if rect.has_point(pos):
			return b["id"]
	return ""
func _set_button_pressed(id: String, pressed: bool) -> void:
	for b in _buttons:
		if b["id"] == id:
			var node: Panel = b["node"]
			if id == "door":
				node.modulate = Color(1.0, 0.92, 0.55, 1.0) if pressed else (Color(0.55, 1.0, 0.62, 1.0) if _door_on else Color(1, 1, 1, 1))
			elif not (id == "ind_left" or id == "ind_right"):
				node.modulate = Color(1.0, 0.92, 0.55, 1.0) if pressed else Color(1, 1, 1, 1)
func _input(event: InputEvent) -> void:
	if _locked:
		return
	if event is InputEventScreenTouch:
		var idx: int = event.index
		if event.pressed:
			if minimap != null and Rect2(minimap.position, minimap.size).has_point(event.position):
				_touches[idx] = "minimap"
				minimap.handle_tap(event.position - minimap.position)
				return
			var hit := _button_at(event.position)
			if hit != "":
				_touches[idx] = hit
				_set_button_pressed(hit, true)
				match hit:
					"cam":
						camera_cycled.emit()
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					"zoom_in":
						zoom_requested.emit(-4.0)
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					"zoom_out":
						zoom_requested.emit(4.0)
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					"gear":
						gear_cycled.emit()
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					"bus":
						bus_type_cycled.emit()
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					"ind_left":
						indicator_changed.emit(-1)
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					"ind_right":
						indicator_changed.emit(1)
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					"time":
						time_cycled.emit()
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					"door":
						door_toggled.emit()
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					"skip":
						skip_requested.emit()
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					"garage":
						garage_requested.emit()
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					"settings":
						settings_requested.emit()
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					"map":
						map_requested.emit()
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					_:
						_refresh_outputs()
			elif event.position.x > get_viewport().get_visible_rect().size.x * 0.30:
				_touches[idx] = "cam_drag"
		else:
			if _touches.has(idx):
				var owner_id: String = _touches[idx]
				_touches.erase(idx)
				if owner_id == "cam_drag":
					camera_drag_ended.emit()
				else:
					_set_button_pressed(owner_id, false)
					_refresh_outputs()
	elif event is InputEventScreenDrag:
		var idx: int = event.index
		if _touches.has(idx) and _touches[idx] == "cam_drag":
			camera_dragged.emit(event.relative)
func _refresh_outputs() -> void:
	var left := false
	var right := false
	var accel := false
	var brake := false
	var handbrake := false
	var horn := false
	for idx in _touches:
		match _touches[idx]:
			"left":
				left = true
			"right":
				right = true
			"accel":
				accel = true
			"brake":
				brake = true
			"handbrake":
				handbrake = true
			"horn":
				horn = true
	steer_output = (1.0 if right else 0.0) - (1.0 if left else 0.0)
	throttle_output = (1.0 if accel else 0.0) - (1.0 if brake else 0.0)
	handbrake_output = handbrake
	horn_output = horn
	if horn != _last_horn:
		_last_horn = horn
		horn_changed.emit(horn)
