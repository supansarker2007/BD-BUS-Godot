extends CanvasLayer
## Garage screen: list of all buses (operator name and specs), tap one to
## drive it. The BUS button on the HUD cycles the same list.
## Specs come from each bus folder: res://buses/<id>/spec.cfg.

signal bus_picked(id: String)
signal closed

var _root: Control
var _list: VBoxContainer
var _title: Label
var _buttons: Array = []


func _ready() -> void:
	layer = 22
	visible = false
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(720, 590)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.075, 0.10, 0.97)
	st.set_corner_radius_all(20)
	st.border_color = Color(0.96, 0.78, 0.24, 0.75)
	st.set_border_width_all(2)
	st.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", st)
	_root.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)
	_title = Label.new()
	_title.text = "GARAGE · PICK YOUR BUS"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 26)
	_title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.34))
	vbox.add_child(_title)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_list)
	var bc := Button.new()
	bc.text = "CLOSE"
	bc.custom_minimum_size = Vector2(200, 44)
	bc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bc.add_theme_font_size_override("font_size", 17)
	var bst := StyleBoxFlat.new()
	bst.bg_color = Color(0.10, 0.30, 0.42, 0.95)
	bst.set_corner_radius_all(12)
	bc.add_theme_stylebox_override("normal", bst)
	var bsh := bst.duplicate()
	bsh.bg_color = Color(0.14, 0.38, 0.52, 0.98)
	bc.add_theme_stylebox_override("hover", bsh)
	bc.add_theme_stylebox_override("pressed", bsh)
	bc.pressed.connect(close)
	vbox.add_child(bc)


func _row_style(current: bool) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.20, 0.16, 0.06, 0.98) if current else Color(0.11, 0.14, 0.19, 0.95)
	st.set_corner_radius_all(12)
	st.border_color = Color(0.96, 0.78, 0.24, 0.90) if current else Color(1, 1, 1, 0.16)
	st.set_border_width_all(2 if current else 1)
	st.set_content_margin_all(8)
	return st


## Fills the list: name, operator, kind, top speed, seats, fare.
func open(bus_types: Array, current_id: String) -> void:
	for b in _buttons:
		b.queue_free()
	_buttons.clear()
	for t in bus_types:
		var id := str(t["id"])
		var b := Button.new()
		b.custom_minimum_size = Vector2(660, 48)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s  (%s)  ·  %s  ·  top %d km/h  ·  %d seats  ·  fare Tk %d%s" % [
			str(t["name"]), str(t.get("op", "")), str(t["cls"]), int(round(float(t["top_kmh"]))),
			int(t["seats"]), int(t["fare"]), "   ✓ DRIVING" if id == current_id else ""]
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
		var st := _row_style(id == current_id)
		b.add_theme_stylebox_override("normal", st)
		var sh := st.duplicate()
		sh.bg_color = Color(0.22, 0.26, 0.34, 0.98)
		b.add_theme_stylebox_override("hover", sh)
		b.add_theme_stylebox_override("pressed", sh)
		b.pressed.connect(_pick.bind(id))
		_list.add_child(b)
		_buttons.append(b)
	visible = true


func _pick(id: String) -> void:
	visible = false
	bus_picked.emit(id)


func close() -> void:
	visible = false
	closed.emit()
