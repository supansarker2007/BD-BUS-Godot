extends CanvasLayer
## On-screen touch controls for driving and camera.
## One finger per control; dragging on empty screen space orbits the camera.

signal camera_cycled
signal zoom_requested(step: float)
signal camera_dragged(relative: Vector2)
signal camera_drag_ended

var steer_output := 0.0
var throttle_output := 0.0

var _root: Control
var _buttons: Array = []
var _touches: Dictionary = {}
var _status_label: Label
var _attrib_label: Label
var _hint_label: Label
var _size := 120.0
var _margin := 26.0
var _gap := 14.0


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_status_label = Label.new()
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.add_theme_font_size_override("font_size", 22)
	_status_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
	_status_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	_status_label.add_theme_constant_override("outline_size", 6)
	_root.add_child(_status_label)

	_attrib_label = Label.new()
	_attrib_label.text = "Map data © OpenStreetMap contributors (ODbL)"
	_attrib_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_attrib_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_attrib_label.add_theme_font_size_override("font_size", 14)
	_attrib_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	_attrib_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_attrib_label.add_theme_constant_override("outline_size", 4)
	_root.add_child(_attrib_label)

	_hint_label = Label.new()
	_hint_label.text = "Drag screen: look around · CAM: change view"
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.add_theme_font_size_override("font_size", 14)
	_hint_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	_hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_hint_label.add_theme_constant_override("outline_size", 4)
	_root.add_child(_hint_label)

	_add_button("left", "◀", Color(0.06, 0.22, 0.38, 0.62), 46)
	_add_button("right", "▶", Color(0.06, 0.22, 0.38, 0.62), 46)
	_add_button("brake", "▼", Color(0.42, 0.08, 0.08, 0.62), 44)
	_add_button("accel", "▲", Color(0.06, 0.36, 0.16, 0.66), 44)
	_add_button("cam", "CAM", Color(0.16, 0.16, 0.20, 0.66), 22)
	_add_button("zoom_in", "+", Color(0.16, 0.16, 0.20, 0.62), 30)
	_add_button("zoom_out", "−", Color(0.16, 0.16, 0.20, 0.62), 30)

	get_viewport().size_changed.connect(_layout)
	_layout()
	_status_label.text = "BD BUS · Loading real OSM map ..."


func set_status(text: String) -> void:
	_status_label.text = text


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
	_buttons.append({"id": id, "node": panel})


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	_size = clampf(minf(vp.x, vp.y) * 0.23, 84.0, 176.0)
	_margin = clampf(minf(vp.x, vp.y) * 0.035, 16.0, 34.0)
	_gap = _size * 0.10
	var s := _size
	var m := _margin
	var g := _gap
	var rects := {
		"left": Rect2(m, vp.y - m - s, s, s),
		"right": Rect2(m + s + g, vp.y - m - s, s, s),
		"brake": Rect2(vp.x - m - 2.0 * s - g, vp.y - m - s, s, s),
		"accel": Rect2(vp.x - m - s, vp.y - m - s, s, s),
		"cam": Rect2(vp.x - m - s * 1.25, m, s * 1.25, s * 0.55),
		"zoom_in": Rect2(vp.x - m - s * 0.5, m + s * 0.55 + g * 1.5, s * 0.5, s * 0.5),
		"zoom_out": Rect2(vp.x - m - s * 0.5, m + s * 1.05 + g * 2.6, s * 0.5, s * 0.5),
	}
	for b in _buttons:
		var r: Rect2 = rects[b["id"]]
		var node: Panel = b["node"]
		node.position = r.position
		node.size = r.size
	_status_label.position = Vector2(m, m)
	_status_label.size = Vector2(vp.x * 0.62, 34)
	_hint_label.position = Vector2(m, m + 34)
	_hint_label.size = Vector2(vp.x * 0.62, 24)
	_attrib_label.position = Vector2(0, vp.y - 24)
	_attrib_label.size = Vector2(vp.x, 20)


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
			node.modulate = Color(1.0, 0.92, 0.55, 1.0) if pressed else Color(1, 1, 1, 1)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var idx: int = event.index
		if event.pressed:
			var hit := _button_at(event.position)
			if hit != "":
				_touches[idx] = hit
				_set_button_pressed(hit, true)
				if hit == "cam":
					camera_cycled.emit()
					_touches.erase(idx)
					_set_button_pressed(hit, false)
				elif hit == "zoom_in":
					zoom_requested.emit(-4.0)
					_touches.erase(idx)
					_set_button_pressed(hit, false)
				elif hit == "zoom_out":
					zoom_requested.emit(4.0)
					_touches.erase(idx)
					_set_button_pressed(hit, false)
				elif hit == "left" or hit == "right" or hit == "accel" or hit == "brake":
					_refresh_outputs()
			elif event.position.x > get_viewport().get_visible_rect().size.x * 0.25:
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
	steer_output = (1.0 if right else 0.0) - (1.0 if left else 0.0)
	throttle_output = (1.0 if accel else 0.0) - (1.0 if brake else 0.0)
