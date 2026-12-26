extends CanvasLayer
## Touch controls for the bus: steering, pedals, handbrake, gear D/N/R,
## indicators, horn, camera and zoom. Drag empty screen space to look around.

signal camera_cycled
signal zoom_requested(step: float)
signal camera_dragged(relative: Vector2)
signal camera_drag_ended
signal gear_cycled
signal indicator_changed(side: int)
signal horn_changed(on: bool)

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
var _speed_label: Label
var _gear_button_label: Label
var _size := 120.0
var _margin := 26.0
var _gap := 14.0
var _indicator := 0
var _last_horn := false


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_status_label = _make_label(20, Color(1, 1, 1, 0.96), 5)
	_root.add_child(_status_label)

	_attrib_label = _make_label(13, Color(1, 1, 1, 0.8), 4)
	_attrib_label.text = "Map data © OpenStreetMap contributors (ODbL)"
	_attrib_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_attrib_label)

	_hint_label = _make_label(13, Color(1, 1, 1, 0.72), 4)
	_hint_label.text = "Drag screen: look · CAM: view · Gear: D/N/R"
	_root.add_child(_hint_label)

	_speed_label = _make_label(26, Color(1.0, 0.95, 0.72, 0.98), 6)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_label.text = "0 km/h · D · Asphalt"
	_root.add_child(_speed_label)

	_add_button("left", "◀", Color(0.06, 0.22, 0.38, 0.62), 44)
	_add_button("right", "▶", Color(0.06, 0.22, 0.38, 0.62), 44)
	_add_button("brake", "▼", Color(0.42, 0.08, 0.08, 0.64), 42)
	_add_button("accel", "▲", Color(0.06, 0.36, 0.16, 0.68), 42)
	_add_button("handbrake", "HB", Color(0.32, 0.16, 0.06, 0.66), 20)
	_add_button("horn", "HORN", Color(0.32, 0.16, 0.06, 0.66), 18)
	_add_button("gear", "D", Color(0.10, 0.10, 0.14, 0.70), 26)
	_add_button("ind_left", "L", Color(0.36, 0.24, 0.04, 0.66), 20)
	_add_button("ind_right", "R", Color(0.36, 0.24, 0.04, 0.66), 20)
	_add_button("cam", "CAM", Color(0.16, 0.16, 0.20, 0.66), 20)
	_add_button("zoom_in", "+", Color(0.16, 0.16, 0.20, 0.62), 26)
	_add_button("zoom_out", "−", Color(0.16, 0.16, 0.20, 0.62), 26)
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


func set_gear(text: String) -> void:
	if _gear_button_label != null:
		_gear_button_label.text = text


func set_indicator(side: int) -> void:
	_indicator = side
	for b in _buttons:
		var id: String = b["id"]
		var on := (id == "ind_left" and side == -1) or (id == "ind_right" and side == 1)
		var node: Panel = b["node"]
		node.modulate = Color(1.0, 0.72, 0.25, 1.0) if on else Color(1, 1, 1, 1)


func set_speed(kmh: float, gear: String, surface: String) -> void:
	_speed_label.text = "%d km/h · %s · %s" % [int(round(kmh)), gear, surface]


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
		"ind_left": Rect2(m, m + 66.0 + s * 0.50 + g, s * 0.40, s * 0.42),
		"ind_right": Rect2(m + s * 0.40 + g, m + 66.0 + s * 0.50 + g, s * 0.40, s * 0.42),
		"cam": Rect2(vp.x - m - s * 1.15, m, s * 1.15, s * 0.48),
		"zoom_in": Rect2(vp.x - m - s * 0.5, m + s * 0.48 + g, s * 0.5, s * 0.48),
		"zoom_out": Rect2(vp.x - m - s * 0.5, m + s * 0.96 + g * 2.0, s * 0.5, s * 0.48),
	}
	for b in _buttons:
		var r: Rect2 = rects[b["id"]]
		var node: Panel = b["node"]
		node.position = r.position
		node.size = r.size
	_status_label.position = Vector2(m, m)
	_status_label.size = Vector2(vp.x * 0.58, 28)
	_hint_label.position = Vector2(m, m + 28)
	_hint_label.size = Vector2(vp.x * 0.6, 20)
	_speed_label.position = Vector2(vp.x * 0.5 - 210.0, bottom - s * 0.30)
	_speed_label.size = Vector2(420.0, 38)
	_attrib_label.position = Vector2(0, vp.y - 22)
	_attrib_label.size = Vector2(vp.x, 18)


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
			if not (id == "ind_left" or id == "ind_right"):
				node.modulate = Color(1.0, 0.92, 0.55, 1.0) if pressed else Color(1, 1, 1, 1)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var idx: int = event.index
		if event.pressed:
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
					"ind_left":
						indicator_changed.emit(-1)
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					"ind_right":
						indicator_changed.emit(1)
						_touches.erase(idx)
						_set_button_pressed(hit, false)
					_:
						_refresh_outputs()
			elif event.position.x > get_viewport().get_visible_rect().size.x * 0.30:
				start_camera_drag(idx)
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


func start_camera_drag(idx: int) -> void:
	_touches[idx] = "cam_drag"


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
