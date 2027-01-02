extends CanvasLayer
## Settings screen: Graphics, Sound and Controls. Original BD BUS UI.
## Changes are saved at once (user://settings.cfg) and applied live by the
## "Settings" autoload. Restore defaults resets everything.

signal closed

const SD := preload("res://scripts/settings.gd")

var _root: Control
var _rows: Array = []
var _sd: Node = null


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
	panel.custom_minimum_size = Vector2(640, 560)
	panel.add_theme_stylebox_override("panel", _card_style())
	_root.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)
	var title := _label("SETTINGS", 26, Color(1.0, 0.84, 0.34))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(620, 440)
	vbox.add_child(scroll)
	var list := VBoxContainer.new()
	list.name = "List"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	# Row definitions: [section, key, label, kind, options]
	_add_section(list, "VISUAL AND GRAPHICS")
	_add_choice(list, "graphics", "quality", "Graphics Quality", SD.QUALITY_NAMES, true)
	_add_choice(list, "graphics", "fps_limit", "FPS Limit", _fps_names(), false)
	_add_choice(list, "graphics", "show_performance", "Performance Overlay (debug)", ["Off", "On"], false)
	_add_choice(list, "graphics", "resolution_scale", "Resolution Scale", SD.SCALE_NAMES, false)
	_add_choice(list, "graphics", "shadow_quality", "Shadow Quality", SD.SHADOW_NAMES, false)
	_add_choice(list, "graphics", "view_distance", "View Distance", SD.VIEW_NAMES, false)
	_add_choice(list, "graphics", "anti_aliasing", "Anti-Aliasing", SD.AA_NAMES, false)
	_add_choice(list, "graphics", "building_detail", "Building Detail", SD.FX_NAMES["building_detail"], false)
	_add_choice(list, "graphics", "trees", "Trees and Bushes", SD.FX_NAMES["trees"], false)
	_add_choice(list, "graphics", "ground_detail", "Ground Detail Texture", SD.FX_NAMES["ground_detail"], false)
	_add_choice(list, "graphics", "reflections", "Bus Reflections", SD.FX_NAMES["reflections"], false)
	_add_choice(list, "graphics", "glow", "Glow and Bloom", SD.FX_NAMES["glow"], false)
	_add_choice(list, "graphics", "light_shafts", "Light Shafts", SD.FX_NAMES["light_shafts"], false)
	_add_choice(list, "graphics", "vignette", "Vignette and Grade", SD.FX_NAMES["vignette"], false)
	_add_choice(list, "graphics", "bus_pbr", "Bus Paint PBR", SD.FX_NAMES["bus_pbr"], false)
	_add_section(list, "SOUND")
	_add_slider(list, "sound", "master", "Master Volume", 0.0, 1.0, true)
	_add_slider(list, "sound", "engine", "Engine Sound", 0.0, 1.0, true)
	_add_slider(list, "sound", "environment", "Environment Sound", 0.0, 1.0, true)
	_add_slider(list, "sound", "traffic", "Traffic Sound", 0.0, 1.0, true)
	_add_slider(list, "sound", "music", "Music Volume", 0.0, 1.0, true)
	_add_section(list, "CONTROLS")
	_add_slider(list, "controls", "steering_sensitivity", "Steering Sensitivity", 0.4, 2.0, false)
	_add_choice(list, "controls", "button_layout", "Button Layout", ["Left / Right", "Swapped"], false)
	_add_choice(list, "controls", "minimap_heading_up", "Minimap View", ["North up", "Heading up"], false)
	_add_choice(list, "controls", "vibration", "Vibration", ["Off", "On"], false)
	_add_slider(list, "controls", "camera_sensitivity", "Camera Sensitivity", 0.3, 2.5, false)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 18)
	vbox.add_child(buttons)
	var bd := _button("RESTORE DEFAULTS", Color(0.36, 0.16, 0.10, 0.95))
	bd.pressed.connect(_on_defaults)
	buttons.add_child(bd)
	var bc := _button("CLOSE", Color(0.10, 0.30, 0.42, 0.95))
	bc.pressed.connect(close)
	buttons.add_child(bc)


func _fps_names() -> Array:
	var out: Array = []
	for f in SD.FPS_CHOICES:
		out.append("%d fps" % int(f))
	return out


func _card_style() -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.075, 0.10, 0.97)
	st.set_corner_radius_all(20)
	st.border_color = Color(0.96, 0.78, 0.24, 0.75)
	st.set_border_width_all(2)
	st.set_content_margin_all(18)
	return st


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, tint: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(200, 44)
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
	var st := StyleBoxFlat.new()
	st.bg_color = tint
	st.set_corner_radius_all(12)
	b.add_theme_stylebox_override("normal", st)
	var sh := st.duplicate()
	sh.bg_color = tint.lightened(0.18)
	b.add_theme_stylebox_override("hover", sh)
	b.add_theme_stylebox_override("pressed", sh)
	return b


func _add_section(list: VBoxContainer, text: String) -> void:
	var l := _label(text, 15, Color(0.70, 0.82, 0.95))
	l.custom_minimum_size = Vector2(560, 26)
	list.add_child(l)


func _row(list: VBoxContainer, text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(580, 40)
	var l := _label(text, 17, Color(0.95, 0.95, 0.92))
	l.custom_minimum_size = Vector2(250, 36)
	h.add_child(l)
	list.add_child(h)
	return h


func _add_choice(list: VBoxContainer, section: String, key: String, text: String, options: Array, is_quality: bool) -> void:
	var h := _row(list, text)
	var b := Button.new()
	b.custom_minimum_size = Vector2(260, 36)
	b.add_theme_font_size_override("font_size", 16)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.12, 0.16, 0.22, 0.95)
	st.set_corner_radius_all(10)
	st.border_color = Color(1, 1, 1, 0.18)
	st.set_border_width_all(1)
	b.add_theme_stylebox_override("normal", st)
	var sh := st.duplicate()
	sh.bg_color = Color(0.16, 0.22, 0.30, 0.98)
	b.add_theme_stylebox_override("hover", sh)
	b.add_theme_stylebox_override("pressed", sh)
	h.add_child(b)
	var rec := {"section": section, "key": key, "options": options, "button": b, "kind": "quality" if is_quality else "choice"}
	_rows.append(rec)
	b.pressed.connect(_cycle.bind(rec))
	refresh_rows()


func _add_slider(list: VBoxContainer, section: String, key: String, text: String, lo: float, hi: float, percent: bool) -> void:
	var h := _row(list, text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.custom_minimum_size = Vector2(250, 32)
	h.add_child(s)
	var val := _label("", 16, Color(1.0, 0.86, 0.40))
	val.custom_minimum_size = Vector2(70, 32)
	h.add_child(val)
	var rec := {"section": section, "key": key, "slider": s, "value": val, "kind": "slider", "percent": percent}
	_rows.append(rec)
	s.value_changed.connect(_slide.bind(rec))
	refresh_rows()


func _cycle(rec: Dictionary) -> void:
	if _sd == null:
		return
	var cur = _sd.get_value(rec["section"], rec["key"])
	if rec["kind"] == "quality":
		_sd.set_quality((int(cur) + 1) % SD.QUALITY_NAMES.size())
	elif typeof(cur) == TYPE_BOOL:
		_sd.set_value(rec["section"], rec["key"], not bool(cur))
	else:
		_sd.set_value(rec["section"], rec["key"], (int(cur) + 1) % (rec["options"] as Array).size())
	_after_change()


func _slide(v: float, rec: Dictionary) -> void:
	if _sd == null:
		return
	_sd.set_value(rec["section"], rec["key"], snappedf(v, 0.05))
	_after_change(false)


func _after_change(refresh: bool = true) -> void:
	if _sd != null:
		_sd.save_settings()
	refresh_rows()
	_sd.apply(_sd.get_meta("game", null))


func _on_defaults() -> void:
	if _sd == null:
		return
	_sd.reset_defaults()
	_sd.save_settings()
	refresh_rows()
	_sd.apply(_sd.get_meta("game", null))


func refresh_rows() -> void:
	if _sd == null:
		return
	for rec in _rows:
		if rec["kind"] == "slider":
			var v: float = float(_sd.get_value(rec["section"], rec["key"]))
			var s: HSlider = rec["slider"]
			s.set_value_no_signal(v)
			rec["value"].text = ("%d %%" % int(round(v * 100.0))) if bool(rec["percent"]) else ("%.2f" % v)
		else:
			var cur = _sd.get_value(rec["section"], rec["key"])
			var text := ""
			if typeof(cur) == TYPE_BOOL:
				text = str((rec["options"] as Array)[1 if bool(cur) else 0])
			elif rec["kind"] == "quality":
				text = str(SD.QUALITY_NAMES[clampi(int(cur), 0, SD.QUALITY_NAMES.size() - 1)])
			elif rec["section"] == "controls" and rec["key"] == "vibration":
				text = "On" if bool(cur) else "Off"
			else:
				text = str(rec["options"][clampi(int(cur), 0, (rec["options"] as Array).size() - 1)])
			rec["button"].text = text


func open(sd: Node, game) -> void:
	_sd = sd
	_sd.set_meta("game", game)
	visible = true
	refresh_rows()


func close() -> void:
	visible = false
	closed.emit()
