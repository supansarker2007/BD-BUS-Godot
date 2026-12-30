extends Control
## GPS-style dashboard minimap (GTA 5 mood): small rounded map in the bottom-left
## corner above the HUD buttons. It reuses the real OSM road geometry already
## loaded for the 3D world (scripts/map_data.gd) and draws it into one
## ImageTexture. The texture is redrawn only when the bus moves far enough,
## turns, changes zoom, or new tile data arrives. North-up by default with a
## small N marker; the Settings screen can switch it to heading-up.

const IMG := 192
## Pixels per metre for the 3 zoom levels (near, normal, far).
const ZOOM_PPM := [0.62, 0.30, 0.14]
const ZOOM_NAMES := ["Near", "Normal", "Far"]
const MOVE_REDRAW_M := 4.0
const TURN_REDRAW_RAD := 0.045
const UPDATE_INTERVAL := 0.10
const CORNER_R := 26.0

const COL_BG := Color8(20, 24, 30, 242)
const COL_WATER := Color8(46, 94, 136, 255)
const COL_WATER_LINE := Color8(62, 124, 172, 255)
const COL_ARROW := Color8(255, 206, 66, 255)
const COL_ARROW_EDGE := Color8(18, 18, 22, 255)
const SURFACE_COL := {
	"asphalt": Color8(228, 231, 235, 255),
	"concrete": Color8(208, 208, 198, 255),
	"brick": Color8(208, 158, 114, 255),
	"broken": Color8(166, 156, 140, 255),
	"gravel": Color8(180, 166, 132, 255),
	"dirt": Color8(150, 116, 82, 255),
	"mud": Color8(116, 90, 66, 255),
	"construction": Color8(220, 156, 86, 255),
}

var map_data = null
var zoom_index := 1
var heading_up := false
var redraw_count := 0
var last_redraw_usec := 0
var frames := 0
var total_update_usec := 0
var _update_accum := 0.0
var _cached_heading_up := false

var _img: Image
var _tex: ImageTexture
var _tex_rect: TextureRect
var _north: Label
var _panel: Panel
var _buf: PackedByteArray
var _last_center := Vector2(INF, INF)
var _last_heading := INF
var _last_zoom := -1
var _last_heading_up := false
var _last_version := -1
var _center := Vector2.ZERO
var _heading := 0.0
var _size_on_screen := 160.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	_img = Image.create(IMG, IMG, false, Image.FORMAT_RGBA8)
	_img.fill(COL_BG)
	_tex = ImageTexture.create_from_image(_img)
	_tex_rect = TextureRect.new()
	_tex_rect.texture = _tex
	_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_tex_rect)
	_north = Label.new()
	_north.text = "N"
	_north.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_north.add_theme_font_size_override("font_size", 11)
	_north.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	_north.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_north.add_theme_constant_override("outline_size", 4)
	_north.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_north.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_north.size = Vector2(14, 14)
	_north.pivot_offset = Vector2(7, 7)
	add_child(_north)
	# Thin rounded frame behind the map image (map fills the control).
	_panel = Panel.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.show_behind_parent = true
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0, 0, 0, 0)
	st.set_corner_radius_all(int(CORNER_R))
	st.border_color = Color(0.86, 0.88, 0.92, 0.70)
	st.set_border_width_all(2)
	_panel.add_theme_stylebox_override("panel", st)
	add_child(_panel)
	_buf = PackedByteArray()
	_buf.resize(IMG * IMG * 4)


func set_map_data(md) -> void:
	map_data = md
	_last_version = -1


func set_screen_size(px: float) -> void:
	_size_on_screen = px
	_north.add_theme_font_size_override("font_size", int(clampf(px * 0.075, 9.0, 13.0)))
	_place_north()


func zoom_in() -> void:
	zoom_index = maxi(0, zoom_index - 1)


func zoom_out() -> void:
	zoom_index = mini(ZOOM_PPM.size() - 1, zoom_index + 1)


func cycle_zoom() -> void:
	zoom_index = (zoom_index + 1) % ZOOM_PPM.size()


func zoom_name() -> String:
	return str(ZOOM_NAMES[clampi(zoom_index, 0, ZOOM_NAMES.size() - 1)])


func radius_m() -> float:
	return (IMG * 0.5) / float(ZOOM_PPM[clampi(zoom_index, 0, ZOOM_PPM.size() - 1)])


## Touch/click inside the minimap. The two small buttons at the bottom-right
## cycle zoom in and out; any other tap cycles the 3 zoom levels.
func handle_tap(local: Vector2) -> void:
	var s := _size_on_screen
	var btn := s * 0.135
	if local.x >= s - btn * 2.3 - 4.0 and local.y >= s - btn - 4.0:
		if local.x < s - btn - 4.0:
			zoom_out()
		else:
			zoom_in()
	else:
		cycle_zoom()


## Called every frame by the HUD. Almost always just a cheap distance/heading
## check; the texture is redrawn only when needed.
func update(bus_pos: Vector3, heading: float, delta: float = 1.0) -> void:
	# The minimap only needs to reconsider its texture 10 times per second.
	# This avoids per-frame settings lookups and Vector2 allocations while
	# keeping movement and heading changes responsive.
	_update_accum += maxf(delta, 0.0)
	if _update_accum < UPDATE_INTERVAL:
		return
	_update_accum = fmod(_update_accum, UPDATE_INTERVAL)
	var t0 := Time.get_ticks_usec()
	frames += 1
	var sd = get_node_or_null("/root/Settings")
	if sd != null:
		_cached_heading_up = int(sd.get_value("controls", "minimap_heading_up")) == 1
	var cur_x := bus_pos.x
	var cur_z := bus_pos.z
	var version := _data_version()
	var need := false
	if _last_zoom != zoom_index or _last_heading_up != _cached_heading_up or _last_version != version:
		need = true
	else:
		var dx := cur_x - _last_center.x
		var dz := cur_z - _last_center.y
		if dx * dx + dz * dz > MOVE_REDRAW_M * MOVE_REDRAW_M:
			need = true
		elif absf(angle_difference(_last_heading, heading)) > TURN_REDRAW_RAD:
			need = true
	if need:
		heading_up = _cached_heading_up
		_center = Vector2(cur_x, cur_z)
		_heading = heading
		_last_center = _center
		_last_heading = heading
		_last_zoom = zoom_index
		_last_heading_up = _cached_heading_up
		_last_version = version
		redraw()
	total_update_usec += Time.get_ticks_usec() - t0

func _data_version() -> int:
	if map_data == null:
		return 0
	return int(map_data.version)


## Forces a full redraw on the next update (for tests and settings changes).
func invalidate() -> void:
	_last_version = -1
	_last_zoom = -1


func redraw() -> void:
	var t0 := Time.get_ticks_usec()
	_buf.fill(0)
	_draw_background()
	if map_data != null:
		_draw_tiles()
	_draw_arrow()
	_apply_round_corners()
	_img.set_data(IMG, IMG, false, Image.FORMAT_RGBA8, _buf)
	_tex.update(_img)
	_place_north()
	redraw_count += 1
	last_redraw_usec = Time.get_ticks_usec() - t0


func _draw_background() -> void:
	var r := COL_BG.r8
	var g := COL_BG.g8
	var b := COL_BG.b8
	var a := COL_BG.a8
	for i in IMG * IMG:
		var o := i * 4
		_buf[o] = r
		_buf[o + 1] = g
		_buf[o + 2] = b
		_buf[o + 3] = a


func _apply_round_corners() -> void:
	var rad := CORNER_R
	var n := IMG
	for cy in 2:
		for cx in 2:
			var x0 := 0 if cx == 0 else n - int(rad)
			var y0 := 0 if cy == 0 else n - int(rad)
			var ccx := rad if cx == 0 else n - rad
			var ccy := rad if cy == 0 else n - rad
			for y in range(y0, y0 + int(rad)):
				for x in range(x0, x0 + int(rad)):
					var dx := float(x) + 0.5 - ccx
					var dy := float(y) + 0.5 - ccy
					var d := sqrt(dx * dx + dy * dy)
					var o := (y * n + x) * 4
					if d > rad:
						_buf[o + 3] = 0
					elif d > rad - 1.2:
						_buf[o + 3] = int(float(COL_BG.a8) * clampf(rad - d, 0.0, 1.0))


func _draw_tiles() -> void:
	var ppm: float = float(ZOOM_PPM[clampi(zoom_index, 0, ZOOM_PPM.size() - 1)])
	var half := IMG * 0.5
	var radius := half / ppm
	var view := Rect2(_center.x - radius, _center.y - radius, radius * 2.0, radius * 2.0)
	# Water areas first (flat light fill), then water lines, then roads.
	for key in map_data.tiles:
		var rec: Dictionary = map_data.tiles[key]
		var trect: Rect2 = rec["rect"]
		if not trect.intersects(view):
			continue
		for ring in rec["water"]:
			_fill_water(ring, view, ppm, half)
		for wl in rec["water_lines"]:
			_draw_world_line(wl["pts"], view, ppm, half, 2, COL_WATER_LINE)
	for key in map_data.tiles:
		var rec2: Dictionary = map_data.tiles[key]
		var trect2: Rect2 = rec2["rect"]
		if not trect2.intersects(view):
			continue
		for road in rec2["roads"]:
			var rank: int = int(road["rank"])
			if rank == 0:
				continue
			var bb: Rect2 = road["bbox"]
			if not bb.grow(8.0).intersects(view):
				continue
			var col: Color = SURFACE_COL.get(str(road["surface"]), SURFACE_COL["asphalt"])
			var w := 1
			if rank == 3:
				w = 3
			elif rank == 2:
				w = 2
			_draw_world_line(road["pts"], view, ppm, half, w, col)


func _to_px(p: Vector2, view: Rect2, ppm: float, half: float) -> Vector2:
	var rx := (p.x - _center.x) * ppm
	var ry := (p.y - _center.y) * ppm
	if heading_up:
		var c := cos(_heading)
		var s := sin(_heading)
		return Vector2(half + c * rx - s * ry, half + s * rx + c * ry)
	return Vector2(half + rx, half + ry)


func _draw_world_line(pts: PackedVector2Array, view: Rect2, ppm: float, half: float, w: int, col: Color) -> void:
	if pts.size() < 2:
		return
	var prev := _to_px(pts[0], view, ppm, half)
	for i in range(1, pts.size()):
		var cur := _to_px(pts[i], view, ppm, half)
		_clip_and_draw(prev.x, prev.y, cur.x, cur.y, w, col)
		prev = cur


## Draws one screen-space line segment clipped to the image.
func _clip_and_draw(x0: float, y0: float, x1: float, y1: float, w: int, col: Color) -> bool:
	var r := float(IMG)
	if (x0 < 0.0 and x1 < 0.0) or (x0 >= r and x1 >= r) or (y0 < 0.0 and y1 < 0.0) or (y0 >= r and y1 >= r):
		return false
	# Liang-Barsky clip.
	var dx := x1 - x0
	var dy := y1 - y0
	var t0 := 0.0
	var t1 := 1.0
	var p := [-dx, dx, -dy, dy]
	var q := [x0, r - x0, y0, r - y0]
	for i in 4:
		if absf(p[i]) < 0.00001:
			if q[i] < 0.0:
				return false
		else:
			var t: float = q[i] / p[i]
			if p[i] < 0.0:
				if t > t1:
					return false
				if t > t0:
					t0 = t
			else:
				if t < t0:
					return false
				if t < t1:
					t1 = t
	var ax := x0 + dx * t0
	var ay := y0 + dy * t0
	var bx := x0 + dx * t1
	var by := y0 + dy * t1
	_raster_line(int(round(ax)), int(round(ay)), int(round(bx)), int(round(by)), w, col)
	return true


func _raster_line(x0: int, y0: int, x1: int, y1: int, w: int, col: Color) -> void:
	var n := IMG
	var r := col.r8
	var g := col.g8
	var b := col.b8
	var a := col.a8
	var steps := maxi(absi(x1 - x0), absi(y1 - y0))
	if steps == 0:
		_plot(x0, y0, w, r, g, b, a, n)
		return
	var fx := float(x0) + 0.5
	var fy := float(y0) + 0.5
	var ddx := float(x1 - x0) / float(steps)
	var ddy := float(y1 - y0) / float(steps)
	var prev_ix := -9999
	var prev_iy := -9999
	var i := 0
	while i <= steps:
		var ix := int(fx)
		var iy := int(fy)
		if ix != prev_ix or iy != prev_iy:
			_plot(ix, iy, w, r, g, b, a, n)
			prev_ix = ix
			prev_iy = iy
		fx += ddx
		fy += ddy
		i += 1


func _plot(x: int, y: int, w: int, r: int, g: int, b: int, a: int, n: int) -> void:
	if w <= 1:
		if x < 0 or y < 0 or x >= n or y >= n:
			return
		var o := (y * n + x) * 4
		_buf[o] = r
		_buf[o + 1] = g
		_buf[o + 2] = b
		_buf[o + 3] = a
		return
	var off := w / 2
	for yy in range(y - off, y - off + w):
		if yy < 0 or yy >= n:
			continue
		for xx in range(x - off, x - off + w):
			if xx < 0 or xx >= n:
				continue
			var o2 := (yy * n + xx) * 4
			_buf[o2] = r
			_buf[o2 + 1] = g
			_buf[o2 + 2] = b
			_buf[o2 + 3] = a


func _fill_water(ring: PackedVector2Array, view: Rect2, ppm: float, half: float) -> void:
	var pts := PackedVector2Array()
	var miny := float(IMG)
	var maxy := 0.0
	var minx := float(IMG)
	var maxx := 0.0
	for p in ring:
		var s := _to_px(p, view, ppm, half)
		pts.append(s)
		miny = minf(miny, s.y)
		maxy = maxf(maxy, s.y)
		minx = minf(minx, s.x)
		maxx = maxf(maxx, s.x)
	if maxx < 0.0 or minx >= IMG or maxy < 0.0 or miny >= IMG or pts.size() < 4:
		return
	var y0 := clampi(int(floor(miny)), 0, IMG - 1)
	var y1 := clampi(int(ceil(maxy)), 0, IMG - 1)
	var r := COL_WATER.r8
	var g := COL_WATER.g8
	var b := COL_WATER.b8
	var a := COL_WATER.a8
	var xs: Array = []
	for y in range(y0, y1 + 1):
		var sy := float(y) + 0.5
		xs.clear()
		var count := pts.size()
		var j := count - 1
		for i in count:
			var pi := pts[i]
			var pj := pts[j]
			if (pi.y > sy) != (pj.y > sy):
				var t := (sy - pi.y) / (pj.y - pi.y)
				xs.append(pi.x + (pj.x - pi.x) * t)
			j = i
		if xs.is_empty():
			continue
		xs.sort()
		var k := 0
		while k + 1 < xs.size():
			var xa := clampi(int(round(xs[k])), 0, IMG - 1)
			var xb := clampi(int(round(xs[k + 1])), 0, IMG - 1)
			for x in range(xa, xb + 1):
				var o := (y * IMG + x) * 4
				_buf[o] = r
				_buf[o + 1] = g
				_buf[o + 2] = b
				_buf[o + 3] = a
			k += 2


func _draw_arrow() -> void:
	var dir := Vector2(0.0, -1.0)
	if not heading_up:
		dir = Vector2(-sin(_heading), -cos(_heading))
	dir = dir.normalized()
	var perp := Vector2(-dir.y, dir.x)
	var c := Vector2(IMG * 0.5, IMG * 0.5)
	var scale := float(IMG) / 192.0
	var tip := c + dir * 11.0 * scale
	var left := c - dir * 7.0 * scale + perp * 7.0 * scale
	var right := c - dir * 7.0 * scale - perp * 7.0 * scale
	var back := c - dir * 3.0 * scale
	# Dark edge first (slightly larger triangle), then bright fill.
	_fill_tri(tip + dir * 1.5, left - perp * 1.5 - dir * 0.5, right + perp * 1.5 - dir * 0.5, COL_ARROW_EDGE)
	_fill_tri(tip, left, right, COL_ARROW)
	_fill_tri(tip, back + perp * 0.0, back, COL_ARROW)


func _fill_tri(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	var minx := clampi(int(floor(minf(a.x, minf(b.x, c.x)))), 0, IMG - 1)
	var maxx := clampi(int(ceil(maxf(a.x, maxf(b.x, c.x)))), 0, IMG - 1)
	var miny := clampi(int(floor(minf(a.y, minf(b.y, c.y)))), 0, IMG - 1)
	var maxy := clampi(int(ceil(maxf(a.y, maxf(b.y, c.y)))), 0, IMG - 1)
	var d := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
	if absf(d) < 0.0001:
		return
	var r := col.r8
	var g := col.g8
	var bl := col.b8
	var al := col.a8
	for y in range(miny, maxy + 1):
		for x in range(minx, maxx + 1):
			var px := float(x) + 0.5
			var py := float(y) + 0.5
			var w1 := ((b.y - c.y) * (px - c.x) + (c.x - b.x) * (py - c.y)) / d
			var w2 := ((c.y - a.y) * (px - c.x) + (a.x - c.x) * (py - c.y)) / d
			var w3 := 1.0 - w1 - w2
			if w1 >= 0.0 and w2 >= 0.0 and w3 >= 0.0:
				var o := (y * IMG + x) * 4
				_buf[o] = r
				_buf[o + 1] = g
				_buf[o + 2] = bl
				_buf[o + 3] = al


func _place_north() -> void:
	if _north == null:
		return
	var s := _size_on_screen
	var rad := s * 0.5 - maxf(11.0, s * 0.085)
	var dir := Vector2(0.0, -1.0)
	if heading_up:
		dir = Vector2(sin(_heading), -cos(_heading))
	var p := Vector2(s * 0.5, s * 0.5) + dir * rad
	_north.position = p - Vector2(7, 7)
