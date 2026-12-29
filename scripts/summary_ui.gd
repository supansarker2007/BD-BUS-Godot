extends CanvasLayer
## v0.15.0: day summary screen and the small economy line on the HUD.
## Shown at the end of each route day (route loop): fares, fuel, repair, profit.

signal closed

var _panel: PanelContainer
var _title: Label
var _lines: Label
var _hud_line: Label


func _ready() -> void:
	layer = 23
	visible = false
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(520, 340)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.075, 0.10, 0.97)
	st.set_corner_radius_all(20)
	st.border_color = Color(0.96, 0.78, 0.24, 0.75)
	st.set_border_width_all(2)
	st.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", st)
	add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	_title = _label("DAY SUMMARY", 26, Color(1.0, 0.84, 0.34))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_title)
	_lines = _label("", 19, Color(0.95, 0.95, 0.92))
	vb.add_child(_lines)
	var b := Button.new()
	b.text = "CONTINUE"
	b.custom_minimum_size = Vector2(220, 46)
	b.add_theme_font_size_override("font_size", 18)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(close)
	vb.add_child(b)
	_panel = panel
	# Small always-on economy line (top-left under the status line area).
	_hud_line = _label("", 15, Color(1.0, 0.92, 0.60, 0.95))
	_hud_line.position = Vector2(18, 64)
	_hud_line.size = Vector2(640, 22)
	add_child(_hud_line)


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Small HUD line: money, fuel, day.
func set_line(text: String) -> void:
	if _hud_line != null:
		_hud_line.text = text


func show_summary(summary: Dictionary, lines: Array) -> void:
	_title.text = "DAY %d SUMMARY" % int(summary.get("day", 0))
	_lines.text = "\n".join(PackedStringArray(lines))
	visible = true


func close() -> void:
	visible = false
	closed.emit()
