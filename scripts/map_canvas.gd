extends Control
## Map canvas of the full Bangladesh map screen (drawing code of
## scripts/map_ui.gd): real OSM roads and water from scripts/map_data.gd, one
## baked 256x256 ImageTexture per loaded tile, freed when the map closes.

## At most one tile texture is baked per frame (lazy, no hitch).
const BUILDS_PER_FRAME := 1

const ROAD_COL := {
	"asphalt": Color8(250, 250, 250, 255),
	"concrete": Color8(238, 236, 226, 255),
	"brick": Color8(226, 186, 150, 255),
	"broken": Color8(198, 188, 172, 255),
	"gravel": Color8(214, 198, 166, 255),
	"dirt": Color8(204, 178, 138, 255),
	"mud": Color8(170, 140, 105, 255),
	"construction": Color8(236, 170, 110, 255),
}

var map_data = null
var tile_manager: Node = null
var center := Vector2.ZERO
var ppm := 0.01
var bus_world := Vector2.ZERO
var bus_heading := 0.0
var has_bus := false
var selection_valid := false
var selection := Vector2.ZERO
var cities: Array = []
var pending: Dictionary = {}
var failed: Dictionary = {}
var tex_cache: Dictionary = {}
var tex_used: Dictionary = {}
var _builds := 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func world_to_screen(p: Vector2) -> Vector2:
	return (p - center) * ppm + size * 0.5

func screen_to_world(s: Vector2) -> Vector2:
	return (s - size * 0.5) / ppm + center

func visible_world_rect() -> Rect2:
	var half := size * 0.5 / ppm
	return Rect2(center.x - half.x, center.y - half.y, half.x * 2.0, half.y * 2.0)

func tile_world_size(key: String) -> float:
	if map_data == null:
		return 5000.0
	return map_data.tile_rect(key).size.x

func clear_textures() -> void:
	tex_cache.clear()
	tex_used.clear()

func visible_keys() -> Array:
	var out: Array = []
	if map_data == null:
		return out
	var vr := visible_world_rect()
	var k0: String = map_data.key_at_world(Vector2(vr.position.x, vr.position.y + vr.size.y))
	var k1: String = map_data.key_at_world(Vector2(vr.position.x + vr.size.x, vr.position.y))
	var a := k0.split("_")
	var b := k1.split("_")
	var iy0 := mini(int(a[0]), int(b[0]))
	var iy1 := maxi(int(a[0]), int(b[0]))
	var ix0 := mini(int(a[1]), int(b[1]))
	var ix1 := maxi(int(a[1]), int(b[1]))
	for iy in range(iy0, iy1 + 1):
		for ix in range(ix0, ix1 + 1):
			out.append("%d_%d" % [iy, ix])
	return out

func tile_screen_px(key: String) -> float:
	return tile_world_size(key) * ppm

func _process(_delta: float) -> void:
	if not visible or map_data == null:
		return
	queue_redraw()

func _draw() -> void:
	var land := Color(0.13, 0.155, 0.14, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), land)
	if map_data == null:
		return
	var vr := visible_world_rect()
	var keys := visible_keys()
	var tpk := tile_screen_px("0_0")
	_builds = 0
	# Loaded tiles: baked texture when ready and big enough, else a soft
	# highlight so the driver sees which area is ready.
	for key in keys:
		var rect: Rect2 = map_data.tile_rect(str(key))
		if not rect.grow(400.0).intersects(vr):
			continue
		var p0 := world_to_screen(rect.position)
		var p1 := world_to_screen(rect.position + rect.size)
		var sr := Rect2(p0, p1 - p0)
		if map_data.has_tile(str(key)):
			if tex_cache.has(str(key)):
				tex_used[str(key)] = true
				draw_texture_rect(tex_cache[str(key)], sr, false)
			else:
				# Loaded in memory but texture not built yet (or too small).
				draw_rect(sr, Color(0.55, 0.78, 0.62, 0.20))
				if tpk >= 26.0 and _builds < BUILDS_PER_FRAME:
					_build_texture(str(key))
					_builds += 1
		elif pending.has(str(key)):
			draw_rect(sr.grow(-1.0), Color(0.95, 0.78, 0.30, 0.10))
			draw_rect(sr.grow(-1.0), Color(0.95, 0.78, 0.30, 0.45), false, 1.0)
		elif failed.has(str(key)):
			draw_rect(sr.grow(-1.0), Color(0.90, 0.32, 0.26, 0.10))
			draw_rect(sr.grow(-1.0), Color(0.90, 0.32, 0.26, 0.50), false, 1.5)
	# Country name at the overview zoom.
	if ppm < 0.006:
		var font := ThemeDB.fallback_font
		var txt := "BANGLADESH"
		var fs := 44
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, size * 0.5 + Vector2(-w * 0.5, 0.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.30))
	# City markers from the map-data manifest (Dhaka and the extra cities).
	var font2 := ThemeDB.fallback_font
	for c in cities:
		var p := world_to_screen(c["pos"])
		if p.x < -40.0 or p.y < -40.0 or p.x > size.x + 40.0 or p.y > size.y + 40.0:
			continue
		draw_circle(p, 5.0, Color(0.10, 0.12, 0.16, 0.9))
		draw_circle(p, 3.5, Color(1.0, 0.86, 0.36, 1.0))
		draw_string(font2, p + Vector2(9.0, 5.0), str(c["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.95))
	# Bus position marker.
	if has_bus:
		var bp := world_to_screen(bus_world)
		if bp.x > -20.0 and bp.y > -20.0 and bp.x < size.x + 20.0 and bp.y < size.y + 20.0:
			var dir := Vector2(-sin(bus_heading), -cos(bus_heading))
			var perp := Vector2(-dir.y, dir.x)
			var tip := bp + dir * 12.0
			var l := bp - dir * 7.0 + perp * 7.0
			var r := bp - dir * 7.0 - perp * 7.0
			draw_colored_polygon(PackedVector2Array([tip, l, r]), Color(0.10, 0.62, 0.95, 1.0))
			draw_polyline(PackedVector2Array([tip, l, r, tip]), Color(1, 1, 1, 0.95), 2.0)
	# Selected point pin.
	if selection_valid:
		var sp := world_to_screen(selection)
		draw_circle(sp, 9.0, Color(0.95, 0.25, 0.22, 0.95))
		draw_circle(sp, 4.0, Color(1, 1, 1, 1.0))

func _build_texture(key: String) -> void:
	if tex_cache.has(key) or not map_data.has_tile(key):
		return
	var rec: Dictionary = map_data.tiles[key]
	var rect: Rect2 = rec["rect"]
	var n := 256
	var buf := PackedByteArray()
	buf.resize(n * n * 4)
	# Land background.
	var lr := 226
	var lg := 222
	var lb := 208
	for i in n * n:
		var o := i * 4
		buf[o] = lr
		buf[o + 1] = lg
		buf[o + 2] = lb
		buf[o + 3] = 255
	var sx := float(n) / rect.size.x
	var sz := float(n) / rect.size.y
	# Water polygons (flat light fill).
	for ring in rec["water"]:
		_fill_poly(buf, ring, rect, sx, sz, n, 168, 208, 236)
	# Water lines.
	for wl in rec["water_lines"]:
		_pl(buf, wl["pts"], rect, sx, sz, n, _pw(float(wl["width"]) * sx), 120, 170, 216)
	# Real roads, coloured by their OSM surface.
	for road in rec["roads"]:
		var rank: int = int(road["rank"])
		if rank == 0:
			continue
		var col: Color = ROAD_COL.get(str(road["surface"]), ROAD_COL["asphalt"])
		var w := 1
		if rank == 3:
			w = 3
		elif rank == 2:
			w = 2
		_pl(buf, road["pts"], rect, sx, sz, n, w, col.r8, col.g8, col.b8)
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, buf)
	tex_cache[key] = ImageTexture.create_from_image(img)
	tex_used[key] = true

static func _pw(w: float) -> int:
	return clampi(int(round(w)), 1, 6)

static func _fill_poly(buf: PackedByteArray, ring: PackedVector2Array, rect: Rect2, sx: float, sz: float, n: int, r: int, g: int, b: int) -> void:
	var pts := PackedVector2Array()
	for p in ring:
		pts.append(Vector2((p.x - rect.position.x) * sx, (p.y - rect.position.y) * sz))
	if pts.size() < 4:
		return
	var miny := n
	var maxy := 0
	for p in pts:
		miny = mini(miny, int(floor(p.y)))
		maxy = maxi(maxy, int(ceil(p.y)))
	miny = clampi(miny, 0, n - 1)
	maxy = clampi(maxy, 0, n - 1)
	var xs: Array = []
	for y in range(miny, maxy + 1):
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
			var xa := clampi(int(round(xs[k])), 0, n - 1)
			var xb := clampi(int(round(xs[k + 1])), 0, n - 1)
			for x in range(xa, xb + 1):
				var o := (y * n + x) * 4
				buf[o] = r
				buf[o + 1] = g
				buf[o + 2] = b
				buf[o + 3] = 255
			k += 2

static func _pl(buf: PackedByteArray, pts: PackedVector2Array, rect: Rect2, sx: float, sz: float, n: int, w: int, r: int, g: int, b: int) -> void:
	if pts.size() < 2:
		return
	var prev := Vector2((pts[0].x - rect.position.x) * sx, (pts[0].y - rect.position.y) * sz)
	for i in range(1, pts.size()):
		var cur := Vector2((pts[i].x - rect.position.x) * sx, (pts[i].y - rect.position.y) * sz)
		_line(buf, prev.x, prev.y, cur.x, cur.y, w, n, r, g, b)
		prev = cur

static func _line(buf: PackedByteArray, x0: float, y0: float, x1: float, y1: float, w: int, n: int, r: int, g: int, b: int) -> void:
	var rf := float(n)
	if (x0 < 0.0 and x1 < 0.0) or (x0 >= rf and x1 >= rf) or (y0 < 0.0 and y1 < 0.0) or (y0 >= rf and y1 >= rf):
		return
	var dx := x1 - x0
	var dy := y1 - y0
	var t0 := 0.0
	var t1 := 1.0
	var p := [-dx, dx, -dy, dy]
	var q := [x0, rf - x0, y0, rf - y0]
	for i in 4:
		if absf(p[i]) < 0.00001:
			if q[i] < 0.0:
				return
		else:
			var t: float = q[i] / p[i]
			if p[i] < 0.0:
				if t > t1:
					return
				if t > t0:
					t0 = t
			else:
				if t < t0:
					return
				if t < t1:
					t1 = t
	var ax := x0 + dx * t0
	var ay := y0 + dy * t0
	var bx := x0 + dx * t1
	var by := y0 + dy * t1
	var ix0 := int(round(ax))
	var iy0 := int(round(ay))
	var ix1 := int(round(bx))
	var iy1 := int(round(by))
	var steps := maxi(absi(ix1 - ix0), absi(iy1 - iy0))
	var off := w / 2
	if steps == 0:
		_put(buf, ix0, iy0, w, off, n, r, g, b)
		return
	var fx := float(ix0) + 0.5
	var fy := float(iy0) + 0.5
	var ddx := float(ix1 - ix0) / float(steps)
	var ddy := float(iy1 - iy0) / float(steps)
	var prev_ix := -9999
	var prev_iy := -9999
	var s := 0
	while s <= steps:
		var ix := int(fx)
		var iy := int(fy)
		if ix != prev_ix or iy != prev_iy:
			_put(buf, ix, iy, w, off, n, r, g, b)
			prev_ix = ix
			prev_iy = iy
		fx += ddx
		fy += ddy
		s += 1

static func _put(buf: PackedByteArray, x: int, y: int, w: int, off: int, n: int, r: int, g: int, b: int) -> void:
	for yy in range(y - off, y - off + w):
		if yy < 0 or yy >= n:
			continue
		for xx in range(x - off, x - off + w):
			if xx < 0 or xx >= n:
				continue
			var o := (yy * n + xx) * 4
			buf[o] = r
			buf[o + 1] = g
			buf[o + 2] = b
			buf[o + 3] = 255
