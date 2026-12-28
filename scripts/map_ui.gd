extends CanvasLayer
## Full Bangladesh map screen: open from the HUD MAP button or key M.
## It draws real OSM roads and water from the same map-data tiles as the 3D
## world (scripts/map_data.gd + tile_manager), lazily loading the tiles that
## are visible. Each loaded tile is baked once into one small ImageTexture;
## those textures are kept only while the map is open and freed on close.
## Pan and pinch-zoom from the whole country down to street level, tap a
## point, then press START HERE to spawn the bus on the nearest real road.

signal closed
signal start_here(pos: Vector3, heading: float)

const TILE_TEX := 256
const MIN_PPM := 0.00080
const MAX_PPM := 0.70
const TEX_MIN_SCREEN_PX := 26.0
const MAX_TEXTURES := 40
const BUILDS_PER_FRAME := 1
const MAX_PENDING := 20
const REQUEST_PER_TICK := 14
const RETRY_DELAY := 8.0
const TOP_BAR := 62.0
const BOTTOM_BAR := 66.0
const DEFAULT_CITIES := ["Dhaka", "Chattogram", "Sylhet", "Khulna", "Rajshahi", "Rangpur"]


var _root: Control
var _canvas: MapCanvas
var _status: Label
var _coord: Label
var _city_bar: HBoxContainer
var _start_btn: Button
var _zoom_label: Label
var _tile_manager: Node = null
var _map_data = null
var _manifest: Dictionary = {}
var _cities: Array = []           # [{"name": String, "tile": String, "pos": Vector2}]
var _pending: Dictionary = {}     # tile keys requested by the map, not yet delivered
var _failed_keys: Dictionary = {} # visible failed tile keys
var _retry_timer := 0.0
var _start_pending := false
var _start_wait: Dictionary = {}  # keys waited for START HERE
var _bus_world := Vector2.ZERO
var _bus_heading := 0.0
var _has_bus := false
var _touches: Dictionary = {}
var _drag_moved := 0.0
var _pinch_dist := 0.0
var _req_timer := 0.0
var _taps_since := 0


const MapCanvas = preload("res://scripts/map_canvas.gd")

func _ready() -> void:
	layer = 24
	visible = false
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.075, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)
	_canvas = MapCanvas.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_canvas)
	# Top bar: title, coordinates, close.
	var top := Panel.new()
	top.name = "TopBar"
	var tst := StyleBoxFlat.new()
	tst.bg_color = Color(0.055, 0.07, 0.095, 0.96)
	top.add_theme_stylebox_override("panel", tst)
	_root.add_child(top)
	var title := _label("MAP · BANGLADESH · REAL OSM ROADS", 22, Color(1.0, 0.84, 0.34))
	title.position = Vector2(18, 14)
	title.size = Vector2(560, 32)
	top.add_child(title)
	_coord = _label("Tap the map to pick a start point", 14, Color(0.85, 0.90, 0.95, 0.9))
	_coord.position = Vector2(18, 40)
	_coord.size = Vector2(700, 20)
	top.add_child(_coord)
	var close_b := _button("CLOSE", Color(0.36, 0.16, 0.10, 0.95))
	close_b.name = "CloseBtn"
	close_b.size = Vector2(110, 42)
	close_b.pressed.connect(close)
	top.add_child(close_b)
	_zoom_label = _label("", 13, Color(0.80, 0.86, 0.92, 0.9))
	top.add_child(_zoom_label)
	# Right side: zoom buttons + START HERE.
	_start_btn = _button("START HERE", Color(0.08, 0.42, 0.20, 0.96))
	_start_btn.add_theme_font_size_override("font_size", 19)
	_root.add_child(_start_btn)
	_start_btn.pressed.connect(_on_start_pressed)
	var zin := _button("+", Color(0.14, 0.18, 0.24, 0.92))
	zin.add_theme_font_size_override("font_size", 24)
	_root.add_child(zin)
	zin.pressed.connect(_zoom_by.bind(1.6))
	var zout := _button("−", Color(0.14, 0.18, 0.24, 0.92))
	zout.add_theme_font_size_override("font_size", 24)
	_root.add_child(zout)
	zout.pressed.connect(_zoom_by.bind(1.0 / 1.6))
	# Bottom bar: city quick buttons + status line.
	var bottom := Panel.new()
	bottom.name = "BottomBar"
	var bst := StyleBoxFlat.new()
	bst.bg_color = Color(0.055, 0.07, 0.095, 0.96)
	bottom.add_theme_stylebox_override("panel", bst)
	_root.add_child(bottom)
	_city_bar = HBoxContainer.new()
	_city_bar.add_theme_constant_override("separation", 8)
	bottom.add_child(_city_bar)
	_status = _label("", 15, Color(0.90, 0.95, 0.90, 0.95))
	bottom.add_child(_status)
	var hint := _label("Drag: move · Pinch or + −: zoom · Tap: pick point · START HERE: drive from there", 12, Color(0.75, 0.82, 0.90, 0.8))
	bottom.add_child(hint)
	_root.resized.connect(_layout)
	_layout()


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, tint: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(100, 44)
	b.add_theme_font_size_override("font_size", 18)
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


func _layout() -> void:
	if _root == null:
		return
	var vp := _root.size
	if vp.x < 10.0:
		vp = Vector2(1280, 720)
	var top: Panel = _root.get_node_or_null("TopBar")
	var bottom: Panel = _root.get_node_or_null("BottomBar")
	if top != null:
		top.position = Vector2.ZERO
		top.size = Vector2(vp.x, TOP_BAR)
		var cb: Button = top.get_node_or_null("CloseBtn")
		if cb != null:
			cb.position = Vector2(vp.x - 128, 10)
			cb.size = Vector2(110, 42)
		_zoom_label.position = Vector2(vp.x - 320, 22)
		_zoom_label.size = Vector2(180, 20)
		_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if _canvas != null:
		_canvas.position = Vector2(0, TOP_BAR)
		_canvas.size = Vector2(vp.x, maxf(10.0, vp.y - TOP_BAR - BOTTOM_BAR))
	if bottom != null:
		bottom.position = Vector2(0, vp.y - BOTTOM_BAR)
		bottom.size = Vector2(vp.x, BOTTOM_BAR)
		_city_bar.position = Vector2(12, 6)
		_city_bar.size = Vector2(vp.x - 24, 34)
		_status.position = Vector2(14, 42)
		_status.size = Vector2(vp.x * 0.58, 20)
		var hint := bottom.get_child(2) as Label
		if hint != null:
			hint.position = Vector2(vp.x * 0.58, 44)
			hint.size = Vector2(vp.x * 0.42 - 12, 18)
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_start_btn.position = Vector2(vp.x - 224, TOP_BAR + 12)
	_start_btn.size = Vector2(210, 50)
	_layout_zoom_buttons(vp)


func _layout_zoom_buttons(vp: Vector2) -> void:
	var idx := 0
	for ch in _root.get_children():
		if ch is Button and (ch as Button).text == "+":
			(ch as Button).position = Vector2(vp.x - 62, vp.y - BOTTOM_BAR - 118)
			(ch as Button).size = Vector2(48, 48)
		elif ch is Button and (ch as Button).text == "−":
			(ch as Button).position = Vector2(vp.x - 62, vp.y - BOTTOM_BAR - 62)
			(ch as Button).size = Vector2(48, 48)
		idx += 1


func set_manifest(manifest: Dictionary) -> void:
	_manifest = manifest
	_build_cities()


func _build_cities() -> void:
	_cities.clear()
	var checks = _manifest.get("cityChecks", {}) if _manifest is Dictionary else {}
	var names: Array = []
	if checks is Dictionary:
		for n in checks:
			names.append(str(n))
	if names.is_empty():
		names = DEFAULT_CITIES
	var td := 0.05
	if _manifest is Dictionary:
		td = float(_manifest.get("tileDegrees", 0.05))
	for n in names:
		var tile := ""
		if checks is Dictionary and checks.has(n) and checks[n] is Dictionary:
			tile = str(checks[n].get("tile", ""))
		if tile == "":
			continue
		var parts := tile.split("_")
		var iy := int(parts[0])
		var ix := int(parts[1])
		var lat_c := (float(iy) + 0.5) * td
		var lon_c := (float(ix) + 0.5) * td
		var wp := Geo.geo_to_world(lat_c, lon_c)
		var rec := {"name": n, "tile": tile, "pos": Vector2(wp.x, wp.z)}
		_cities.append(rec)
	_canvas.cities = _cities
	for ch in _city_bar.get_children():
		ch.queue_free()
	for c in _cities:
		var b := _button(str(c["name"]), Color(0.12, 0.20, 0.30, 0.95))
		b.add_theme_font_size_override("font_size", 15)
		b.custom_minimum_size = Vector2(108, 32)
		b.pressed.connect(_go_city.bind(str(c["name"])))
		_city_bar.add_child(b)


## Opens the full map. bus_pos/bus_heading mark where the bus is now.
func open(map_data, tile_manager: Node, manifest: Dictionary, bus_pos: Vector3, bus_heading: float, has_bus: bool = true) -> void:
	_map_data = map_data
	_tile_manager = tile_manager
	_manifest = manifest
	_canvas.map_data = map_data
	_canvas.tile_manager = tile_manager
	_has_bus = has_bus
	_bus_world = Vector2(bus_pos.x, bus_pos.z)
	_bus_heading = bus_heading
	_canvas.has_bus = has_bus
	_canvas.bus_world = _bus_world
	_canvas.bus_heading = bus_heading
	_pending.clear()
	_failed_keys.clear()
	_start_pending = false
	_start_wait.clear()
	_canvas.pending = _pending
	_canvas.failed = _failed_keys
	_canvas.selection_valid = false
	_canvas.tex_cache.clear()
	_canvas.tex_used.clear()
	_build_cities()
	# Start at the whole-country view, centred on Bangladesh.
	_canvas.center = _country_center()
	_canvas.ppm = MIN_PPM
	if map_data != null:
		map_data.changed.connect(_on_data_changed)
	if tile_manager != null:
		if not tile_manager.tile_failed.is_connected(_on_tile_failed):
			tile_manager.tile_failed.connect(_on_tile_failed)
	visible = true
	_layout()
	_after_view_change(true)


func close() -> void:
	if not visible:
		return
	visible = false
	if _map_data != null and _map_data.changed.is_connected(_on_data_changed):
		_map_data.changed.disconnect(_on_data_changed)
	# Free the tile textures and the pending requests of this screen.
	_canvas.clear_textures()
	_pending.clear()
	_failed_keys.clear()
	_start_pending = false
	_start_wait.clear()
	closed.emit()


func _country_center() -> Vector2:
	var p := Geo.geo_to_world((Geo.SOUTH + Geo.NORTH) * 0.5, (Geo.WEST + Geo.EAST) * 0.5)
	return Vector2(p.x, p.z)


func _go_city(name: String) -> void:
	for c in _cities:
		if str(c["name"]) == name:
			var key := str(c["tile"])
			var r: Rect2 = _map_data.tile_rect(key) if _map_data != null else Rect2()
			_canvas.center = r.get_center()
			# City zoom: about one tile (0.05 deg) fills two thirds of the height.
			_canvas.ppm = clampf(_canvas.size.y * 0.6 / maxf(1.0, r.size.y), MIN_PPM, MAX_PPM)
			_after_view_change(true)
			return


func _zoom_by(factor: float) -> void:
	_zoom_at(factor, _canvas.size * 0.5)


func _zoom_at(factor: float, screen_point: Vector2) -> void:
	var before := _canvas.screen_to_world(screen_point)
	var ppm_new := clampf(_canvas.ppm * factor, MIN_PPM, MAX_PPM)
	_canvas.ppm = ppm_new
	var after := _canvas.screen_to_world(screen_point)
	_canvas.center += before - after
	_clamp_center()
	_after_view_change(true)


func _clamp_center() -> void:
	var nw := Geo.geo_to_world(Geo.NORTH, Geo.WEST)
	var se := Geo.geo_to_world(Geo.SOUTH, Geo.EAST)
	_canvas.center.x = clampf(_canvas.center.x, nw.x, se.x)
	_canvas.center.y = clampf(_canvas.center.y, nw.z, se.z)


func _after_view_change(force: bool) -> void:
	if not visible:
		return
	_canvas.queue_redraw()
	_zoom_label.text = _zoom_text()
	_update_requests(force)
	_update_status()


func _zoom_text() -> String:
	var p: float = _canvas.ppm
	if p < 0.004:
		return "View: whole country"
	if p < 0.03:
		return "View: district"
	if p < 0.12:
		return "View: city"
	return "View: street"


func _process(delta: float) -> void:
	if not visible:
		return
	_req_timer += delta
	if _req_timer >= 0.25:
		_req_timer = 0.0
		_update_requests(false)
	# Retry failed tiles quietly after a delay so the map never stays dead.
	if not _failed_keys.is_empty():
		_retry_timer -= delta
		if _retry_timer <= 0.0:
			_retry_timer = RETRY_DELAY
			_retry_failed()
	_update_status()


func _update_requests(force: bool) -> void:
	if _map_data == null or _tile_manager == null:
		return
	var keys: Array = _canvas.visible_keys()
	_failed_keys.clear()
	# Drop pending keys that arrived or failed.
	for k in _pending.keys():
		if _map_data.has_tile(str(k)) or (_tile_manager != null and _tile_manager.failed_tiles.has(str(k))):
			_pending.erase(k)
	# Clear selection waiting state if its tiles are done.
	if _start_pending:
		return
	var tile_px: float = _canvas.tile_screen_px("0_0")
	if tile_px < TEX_MIN_SCREEN_PX:
		return
	var vr: Rect2 = _canvas.visible_world_rect()
	var cands: Array = []
	for k in keys:
		var key := str(k)
		if _map_data.has_tile(key) or _pending.has(key):
			continue
		if _tile_manager.failed_tiles.has(key):
			_failed_keys[key] = true
			continue
		var rect: Rect2 = _map_data.tile_rect(key)
		# Skip tiles outside Bangladesh's map bounds.
		if int(key.split("_")[0]) * _map_data.tile_degrees > Geo.NORTH or int(key.split("_")[1]) * _map_data.tile_degrees > Geo.EAST:
			continue
		if not rect.intersects(vr):
			continue
		cands.append({"key": key, "d": rect.get_center().distance_squared_to(_canvas.center)})
	cands.sort_custom(func(a, b): return a["d"] < b["d"])
	var sent := 0
	for c in cands:
		if sent >= REQUEST_PER_TICK or _pending.size() >= MAX_PENDING:
			break
		var key2 := str(c["key"])
		_pending[key2] = true
		_tile_manager.request_tile(key2)
		sent += 1
	if force:
		_canvas.queue_redraw()


func _retry_failed() -> void:
	if _tile_manager == null or _map_data == null:
		return
	for k in _failed_keys.keys():
		var key := str(k)
		if _tile_manager.failed_tiles.has(key):
			_tile_manager.failed_tiles.erase(key)
		if _map_data.has_tile(key) or _pending.has(key):
			continue
		_pending[key] = true
		_tile_manager.request_tile(key)
	_failed_keys.clear()
	_canvas.queue_redraw()


func _on_data_changed() -> void:
	if not visible:
		return
	for k in _pending.keys():
		if _map_data != null and _map_data.has_tile(str(k)):
			_pending.erase(k)
	# Free textures of tiles that are no longer loaded.
	for k in _canvas.tex_cache.keys():
		if _map_data == null or not _map_data.has_tile(str(k)):
			_canvas.tex_cache.erase(k)
	if _canvas.tex_cache.size() > MAX_TEXTURES:
		_canvas.tex_used.clear()
		for k in _canvas.visible_keys():
			_canvas.tex_used[str(k)] = true
		for k in _canvas.tex_cache.keys():
			if _canvas.tex_cache.size() <= MAX_TEXTURES:
				break
			if not _canvas.tex_used.has(str(k)):
				_canvas.tex_cache.erase(k)
	if _start_pending:
		_try_start_point()
	_canvas.queue_redraw()
	_update_status()


func _on_tile_failed(key: String) -> void:
	if not visible:
		return
	_pending.erase(key)
	if _start_pending:
		_try_start_point()
	_update_status()


func _update_status() -> void:
	if _canvas == null or _status == null:
		return
	var loading := _pending.size()
	if not _failed_keys.is_empty() and loading == 0:
		_status.text = "Cannot load tiles for this area. Check internet. Retrying ..."
		_status.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45, 1.0))
		return
	if loading > 0:
		_status.text = "Loading tiles ... %d" % loading
		_status.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45, 1.0))
		return
	var tile_px: float = _canvas.tile_screen_px("0_0")
	if tile_px < TEX_MIN_SCREEN_PX:
		_status.text = "Whole country view · zoom in or tap a city to load real OSM roads (%d tiles in map data)" % int(_manifest.get("tileCount", 0) if _manifest is Dictionary else 0)
		_status.add_theme_color_override("font_color", Color(0.82, 0.88, 0.94, 0.95))
		return
	_status.text = "Ready · %d tiles loaded · tap a point for START HERE" % _map_data.tiles.size()
	_status.add_theme_color_override("font_color", Color(0.72, 0.95, 0.72, 0.95))


func _request_around(world: Vector2) -> Dictionary:
	var wanted := {}
	if _map_data == null or _tile_manager == null:
		return wanted
	var td: float = _map_data.tile_degrees
	var base: PackedStringArray = str(_map_data.key_at_world(world)).split("_")
	var iy := int(base[0])
	var ix := int(base[1])
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var key := "%d_%d" % [iy + dy, ix + dx]
			if _map_data.has_tile(key):
				continue
			wanted[key] = true
			if _pending.has(key):
				continue
			if _tile_manager.failed_tiles.has(key):
				_tile_manager.failed_tiles.erase(key)
			_pending[key] = true
			_tile_manager.request_tile(key)
	return wanted


func _on_start_pressed() -> void:
	if _map_data == null:
		return
	if not _canvas.selection_valid:
		_status.text = "Tap the map first to pick a start point."
		_status.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45, 1.0))
		return
	_start_pending = true
	_start_wait = _request_around(_canvas.selection)
	_try_start_point()


func _try_start_point() -> void:
	if _map_data == null:
		return
	var target: Vector2 = _canvas.selection
	# Nearby real roads in the area around the chosen point first.
	var base: PackedStringArray = str(_map_data.key_at_world(target)).split("_")
	var near: Array = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			near.append("%d_%d" % [int(base[0]) + dy, int(base[1]) + dx])
	var best: Dictionary = _map_data.nearest_road(target, near, 2000.0)
	if best.is_empty():
		best = _map_data.nearest_road_loaded(target)
	if not best.is_empty():
		_start_pending = false
		_start_wait.clear()
		var pos: Vector3 = best["pos"]
		var heading: float = best["heading"]
		_status.text = "Starting on real road: %s" % str(best["name"])
		_canvas.queue_redraw()
		start_here.emit(pos, heading)
		close()
		return
	# No road yet: still loading the tiles around the point?
	var still_loading := false
	for k in _start_wait.keys():
		var kk := str(k)
		if _map_data.has_tile(kk):
			continue
		if _tile_manager != null and _tile_manager.failed_tiles.has(kk):
			continue
		still_loading = true
		break
	if still_loading:
		_status.text = "Loading road data near this point ..."
		_status.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45, 1.0))
		return
	_start_pending = false
	_start_wait.clear()
	_status.text = "No real road data near this point. Pick another point."
	_status.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45, 1.0))


# ------------------------------------------------------------- touch and mouse

func _in_map_area(p: Vector2) -> bool:
	var vp := _root.size
	if p.y <= TOP_BAR or p.y >= vp.y - BOTTOM_BAR or p.x <= 0.0 or p.x >= vp.x:
		return false
	if _start_btn != null and _start_btn.get_global_rect().grow(6.0).has_point(p):
		return false
	for ch in _root.get_children():
		if ch is Button and ch != _start_btn and (ch as Button).get_global_rect().grow(6.0).has_point(p):
			return false
	return true


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var idx: int = event.index
		if event.pressed:
			if not _in_map_area(event.position):
				return
			_touches[idx] = {"start": event.position, "last": event.position, "moved": 0.0}
			if _touches.size() == 1:
				_drag_moved = 0.0
			elif _touches.size() == 2:
				var pts: Array = []
				for k in _touches:
					pts.append(_touches[k]["last"])
				_pinch_dist = (pts[0] as Vector2).distance_to(pts[1])
		else:
			if _touches.has(idx):
				var rec: Dictionary = _touches[idx]
				_touches.erase(idx)
				_pinch_dist = 0.0
				if _touches.is_empty() and float(rec["moved"]) < 12.0 and _in_map_area(event.position):
					_pick_screen(event.position)
	elif event is InputEventScreenDrag:
		var idx2: int = event.index
		if not _touches.has(idx2):
			return
		var rec2: Dictionary = _touches[idx2]
		rec2["moved"] = float(rec2["moved"]) + event.relative.length()
		rec2["last"] = event.position
		if _touches.size() >= 2:
			var pts2: Array = []
			for k in _touches:
				pts2.append(_touches[k]["last"])
			var d: float = (pts2[0] as Vector2).distance_to(pts2[1])
			if _pinch_dist > 1.0 and d > 1.0:
				_zoom_at(d / _pinch_dist, event.position - _canvas.position)
			_pinch_dist = d
		else:
			_canvas.center -= event.relative / _canvas.ppm
			_clamp_center()
			_after_view_change(true)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and _in_map_area(event.position):
			_zoom_at(1.25, event.position - _canvas.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and _in_map_area(event.position):
			_zoom_at(0.8, event.position - _canvas.position)


func _pick_screen(p: Vector2) -> void:
	var w: Vector2 = _canvas.screen_to_world(p - _canvas.position)
	_canvas.selection = w
	_canvas.selection_valid = true
	var ll := Geo.world_to_lat_lon(Vector3(w.x, 0.0, w.y))
	_coord.text = "Point: %.5f, %.5f  ·  tap START HERE to drive from the nearest real road" % [ll.x, ll.y]
	_canvas.queue_redraw()
	if _start_pending:
		_start_wait = _request_around(w)
		_try_start_point()
