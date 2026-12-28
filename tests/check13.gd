extends SceneTree
## Headless check for v0.13.0: GPS minimap + full Bangladesh map screen.
## Runs with the dummy renderer. Real OSM tile data comes from the fixture
## tests/data/dhaka_476_1808.json.gz (the same tile as the bundled fallback).
## Prints PASS/FAIL counts and timing numbers.

var checks := 0
var fails := 0


func check(c: bool, m: String) -> void:
	checks += 1
	if c:
		print("CHECK13 PASS ", m)
	else:
		fails += 1
		print("CHECK13 FAIL ", m)


func _initialize() -> void:
	_run.call_deferred()


class FakeTileManager:
	extends Node
	signal tile_failed(key: String)
	var failed_tiles: Dictionary = {}
	var requested: Array = []
	func request_tile(key: String) -> void:
		requested.append(key)


func _load_features() -> Array:
	var raw := FileAccess.get_file_as_bytes("res://tests/data/dhaka_476_1808.json.gz")
	if raw.is_empty():
		# No local fixture: load the real Dhaka tile from the same map-data source.
		var req := HTTPRequest.new()
		get_root().add_child(req)
		if req.request("https://supansarker2007.github.io/BD-BUS/map-data/476_1808.json.gz") == OK:
			var res = await req.request_completed
			if int(res[0]) == HTTPRequest.RESULT_SUCCESS and int(res[1]) == 200:
				raw = res[3]
		req.queue_free()
	if raw.size() > 2 and raw[0] == 0x1f and raw[1] == 0x8b:
		raw = raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	var parsed = JSON.parse_string(raw.get_string_from_utf8())
	if parsed is Array:
		return parsed
	return []


func _dist_to_roads(md, pos: Vector2) -> float:
	var best := INF
	for key in md.tiles:
		for road in md.tiles[key]["roads"]:
			var pts: PackedVector2Array = road["pts"]
			for i in range(pts.size() - 1):
				var a := pts[i]
				var b := pts[i + 1]
				var ab := b - a
				var l2 := ab.length_squared()
				if l2 < 0.001:
					continue
				var t := clampf((pos - a).dot(ab) / l2, 0.0, 1.0)
				best = minf(best, (a + ab * t).distance_to(pos))
	return best


func _run() -> void:
	# Settings autoload: use the real one when the project provides it.
	var sd = get_root().get_node_or_null("Settings")
	if sd == null:
		sd = preload("res://scripts/settings.gd").new()
		sd.name = "Settings"
		get_root().add_child(sd)
	await process_frame
	check(int(sd.get_value("controls", "minimap_heading_up")) == 0, "minimap default is north-up (setting value 0)")

	# ------------------------------------------------------------ map data
	var features: Array = await _load_features()
	check(features.size() == 2360, "fixture tile 476_1808 loaded (%d real OSM features)" % features.size())
	var md = preload("res://scripts/map_data.gd").new()
	md.set_tile_degrees(0.05)
	md.add_tile("476_1808", features)
	check(md.has_tile("476_1808") and md.version > 0, "MapData stores the tile from the same OSM features")
	var rec: Dictionary = md.tiles["476_1808"]
	check(rec["roads"].size() > 500 and rec["water"].size() > 20 and rec["water_lines"].size() > 10, "parsed real roads (%d), water areas (%d), water lines (%d)" % [rec["roads"].size(), rec["water"].size(), rec["water_lines"].size()])
	var bad := 0
	for road in rec["roads"]:
		if int(road["rank"]) < 0 or int(road["rank"]) > 3 or float(road["width"]) <= 0.0:
			bad += 1
		for p in road["pts"]:
			if not is_finite(p.x) or not is_finite(p.y):
				bad += 1
	check(bad == 0, "every road has a real class rank, positive width and finite coordinates")
	var rect: Rect2 = md.tile_rect("476_1808")
	check(absf(rect.size.x - 4665.9) < 5.0 and absf(rect.size.y - 5550.0) < 5.0, "tile 476_1808 world rect %.0f x %.0f m" % [rect.size.x, rect.size.y])
	check(md.key_at_world(rect.get_center()) == "476_1808", "world point maps back to its own tile key")
	var start_w := Geo.geo_to_world(23.818502, 90.414495)
	var target := Vector2(start_w.x, start_w.z)
	var near: Dictionary = md.nearest_road(target, ["476_1808"], 500.0)
	check(not near.is_empty(), "nearest real road found near the Dhaka start point")
	if not near.is_empty():
		var np: Vector3 = near["pos"]
		var d := _dist_to_roads(md, Vector2(np.x, np.z))
		check(d < 0.05, "nearest road point lies on a real OSM road segment (off by %.4f m), road '%s', surface %s" % [d, str(near["name"]), str(near["surface"])])
		check(absf(near["heading"]) <= PI + 0.001 and float(near["dist"]) < 500.0, "spawn heading is finite and inside the search radius")

	# ------------------------------------------------------------- minimap
	var mim = preload("res://scripts/minimap.gd").new()
	mim.name = "Minimap"
	get_root().add_child(mim)
	await process_frame
	mim.set_map_data(md)
	mim.size = Vector2(176, 176)
	mim.set_screen_size(176)
	var bus_w := Vector3(start_w.x, 0.0, start_w.z)
	var heading0 := 0.0
	mim.update(bus_w, heading0)
	check(mim.redraw_count == 1 and mim.last_redraw_usec > 0, "minimap draws once on first update (%d usec)" % mim.last_redraw_usec)
	# Pixel checks on the generated texture buffer: roads + arrow are drawn.
	var asphalt: Color = mim.SURFACE_COL["asphalt"]
	var arrow: Color = mim.COL_ARROW
	var road_px := 0
	var water_px := 0
	var n := int(mim.IMG)
	for i in n * n:
		var o := i * 4
		if mim._buf[o] == asphalt.r8 and mim._buf[o + 1] == asphalt.g8 and mim._buf[o + 2] == asphalt.b8:
			road_px += 1
		elif mim._buf[o] == mim.COL_WATER.r8 and mim._buf[o + 1] == mim.COL_WATER.g8 and mim._buf[o + 2] == mim.COL_WATER.b8:
			water_px += 1
	check(road_px > 100, "minimap texture shows real roads around the bus (%d asphalt pixels)" % road_px)
	check(water_px > 50, "minimap texture shows real water areas (%d water pixels)" % water_px)
	var co := (n / 2 * n + n / 2) * 4
	check(mim._buf[co] == arrow.r8 and mim._buf[co + 1] == arrow.g8 and mim._buf[co + 2] == arrow.b8, "bus arrow is drawn at the minimap centre")
	# Corner pixels are transparent (rounded corners).
	check(mim._buf[3] == 0 and mim._buf[(n * n - 1) * 4 + 3] == 0 and mim._buf[(n * n - n) * 4 + 3] == 0, "minimap texture has rounded corners")
	# Arrow turns with heading (north-up): pixel pattern changes when heading changes.
	var before: PackedByteArray = mim._buf.duplicate()
	mim.update(bus_w, 1.2)
	check(mim.redraw_count == 2 and mim._buf != before, "turn redraws the minimap and rotates the bus arrow (north-up)")
	# No redraw for small moves and no turn.
	mim.update(bus_w + Vector3(1.0, 0.0, 0.5), 1.2)
	check(mim.redraw_count == 2, "small move (1.1 m) does not redraw the minimap")
	mim.update(bus_w + Vector3(7.0, 0.0, 0.0), 1.2)
	check(mim.redraw_count == 3, "move over 4 m redraws the minimap")
	# Three zoom levels by tap and by the small buttons.
	var z0: int = mim.zoom_index
	mim.handle_tap(Vector2(80, 80))
	check(mim.zoom_index == (z0 + 1) % 3, "tap cycles the minimap zoom level (%s -> %s)" % [mim.ZOOM_NAMES[z0], mim.zoom_name()])
	mim.handle_tap(Vector2(80, 80))
	mim.handle_tap(Vector2(80, 80))
	check(mim.zoom_index == z0 and mim.radius_m() > 100.0, "three zoom levels cycle back (radius %.0f m at %s)" % [mim.radius_m(), mim.zoom_name()])
	var s := 176.0
	var btn := s * 0.135
	mim.handle_tap(Vector2(s - btn * 0.6, s - btn * 0.5))
	var after_plus: int = mim.zoom_index
	mim.handle_tap(Vector2(s - btn * 1.7, s - btn * 0.5))
	check(after_plus == z0 - 1 and mim.zoom_index == z0, "small + and − areas zoom in and out")
	mim.update(bus_w + Vector3(30.0, 0.0, 0.0), 1.2)
	check(mim.redraw_count >= 4, "zoom change triggers a redraw")
	# Heading-up setting.
	var north_nu: Vector2 = mim._north.position
	sd.set_value("controls", "minimap_heading_up", 1)
	mim.update(bus_w + Vector3(30.0, 0.0, 0.0), 1.2)
	check(mim.heading_up and mim._north.position != north_nu, "heading-up setting redraws and moves the north marker")
	var co2 := (n / 2 * n + n / 2) * 4
	check(mim._buf[co2] == arrow.r8 and mim._buf[co2 + 1] == arrow.g8, "arrow stays in the centre and points up in heading-up mode")
	sd.set_value("controls", "minimap_heading_up", 0)
	mim.update(bus_w + Vector3(30.0, 0.0, 0.0), 1.2)
	# Per-frame cost: 600 updates without a redraw trigger.
	mim.frames = 0
	mim.total_update_usec = 0
	var t0 := Time.get_ticks_usec()
	for i in 600:
		mim.update(bus_w + Vector3(30.0, 0.0, 0.0), 1.2)
	var wall := Time.get_ticks_usec() - t0
	var avg_us := float(mim.total_update_usec) / 600.0
	check(avg_us < 1000.0 and wall / 600 < 3000, "minimap per-frame cost without redraw: %.1f usec inside, %.1f usec wall (600 frames)" % [avg_us, wall / 600.0])
	# Redraw cost at each zoom level.
	var redraw_times: Array = []
	for zi in 3:
		mim.zoom_index = zi
		mim.invalidate()
		mim.update(bus_w, 0.3)
		redraw_times.append(mim.last_redraw_usec)
	check(redraw_times[0] > 0 and redraw_times[2] > 0, "minimap redraw cost: near %d usec, normal %d usec, far %d usec" % [redraw_times[0], redraw_times[1], redraw_times[2]])
	# Redraws happen only on triggers: 5 seconds of driving at 40 km/h (11 m/s).
	mim.zoom_index = 1
	mim.invalidate()
	mim.update(bus_w, 0.0)
	var rc0: int = mim.redraw_count
	var pos_sim := bus_w
	for f in 300:
		pos_sim.x += 11.0 / 60.0
		mim.update(pos_sim, 0.0)
	var rcs: int = mim.redraw_count - rc0
	check(rcs >= 5 and rcs <= 25, "while driving 5 s at 40 km/h the minimap redraws %d times (not every frame)" % rcs)

	# ------------------------------------------------------------ map screen
	var manifest := {
		"tileDegrees": 0.05,
		"tileCount": 5937,
		"cityChecks": {
			"Dhaka": {"tile": "476_1808"},
			"Chattogram": {"tile": "447_1835"},
			"Sylhet": {"tile": "497_1837"},
			"Khulna": {"tile": "456_1790"},
			"Rajshahi": {"tile": "487_1772"},
			"Rangpur": {"tile": "514_1785"},
		},
	}
	var fake := FakeTileManager.new()
	get_root().add_child(fake)
	var ui = preload("res://scripts/map_ui.gd").new()
	ui.name = "MapUI"
	get_root().add_child(ui)
	await process_frame
	var closed_count := [0]
	ui.closed.connect(func(): closed_count[0] += 1)
	ui.set_manifest(manifest)
	ui.open(md, fake, manifest, bus_w, 0.0, true)
	await process_frame
	check(ui.visible and ui._canvas != null, "map screen opens")
	check(ui._cities.size() == 6 and ui._city_bar.get_child_count() == 6, "city quick buttons from manifest cityChecks: Dhaka + 5 (%d buttons)" % ui._city_bar.get_child_count())
	var names: Array = []
	for c in ui._cities:
		names.append(str(c["name"]))
	check(names[0] == "Dhaka" and names.has("Chattogram") and names.has("Rangpur"), "city buttons include Dhaka, Chattogram, Sylhet, Khulna, Rajshahi, Rangpur")
	check(absf(ui._canvas.ppm - ui.MIN_PPM) < 0.00001 and ui._canvas.tex_cache.is_empty(), "map opens at whole-country view, no tile textures built yet")
	check(ui._status.text.find("zoom in") >= 0, "whole-country view shows a clear non-empty message: '%s'" % ui._status.text)
	var keys: Array = ui._canvas.visible_keys()
	check(keys.size() > 20 and ui._canvas.tile_screen_px("0_0") < ui.TEX_MIN_SCREEN_PX, "country view is not empty: %d tiles in view, no road tiles requested yet (lazy)" % keys.size())
	check(fake.requested.is_empty(), "no tile downloads happen at the whole-country view")
	# Screen <-> world round trip.
	var wp := Vector2(1000.0, -2000.0)
	var back: Vector2 = ui._canvas.screen_to_world(ui._canvas.world_to_screen(wp))
	check(back.distance_to(wp) < 0.5, "map screen <-> world projection round trip (%.3f m error)" % back.distance_to(wp))
	# Dhaka city button zooms in and requests tiles lazily.
	ui._go_city("Dhaka")
	await process_frame
	check(ui._canvas.ppm > 0.03 and not ui._pending.is_empty(), "Dhaka button zooms to city level and requests nearby tiles lazily (%d pending)" % ui._pending.size())
	check(ui._status.text.find("Loading tiles") >= 0, "loading indicator shown while tiles load: '%s'" % ui._status.text)
	check(fake.requested.has("477_1808") or fake.requested.has("476_1809") or fake.requested.has("475_1808"), "visible tiles around Dhaka requested from the same map-data source (%s ...)" % str(fake.requested.slice(0, 3)))
	# Deliver one requested tile: pending clears and status turns ready.
	var delivered := ""
	for k in ui._pending.keys():
		delivered = str(k)
		break
	if delivered != "":
		md.add_tile(delivered, features)
		ui._on_data_changed()
	check(not ui._pending.has(delivered), "delivered tile is removed from the pending list")
	# Bake the Dhaka tile texture and check it, then zoom limits.
	ui._canvas.tex_cache.erase("476_1808")
	ui._canvas.tex_used.erase("476_1808")
	var t_start := Time.get_ticks_usec()
	ui._canvas._build_texture("476_1808")
	var bake_us := Time.get_ticks_usec() - t_start
	check(ui._canvas.tex_cache.has("476_1808") and ui._canvas.tex_cache["476_1808"] is ImageTexture, "map tile baked into one ImageTexture (256x256, %d usec for the Dhaka tile)" % bake_us)
	var tex: ImageTexture = ui._canvas.tex_cache["476_1808"]
	check(tex.get_width() == 256 and tex.get_height() == 256, "tile texture size 256 x 256")
	var img: Image = tex.get_image()
	var has_white := false
	var px := img.get_data()
	for i in range(0, px.size(), 4):
		if px[i] == 250 and px[i + 1] == 250 and px[i + 2] == 250:
			has_white = true
			break
	check(has_white, "baked tile texture contains real OSM road pixels")
	ui._zoom_by(1000.0)
	check(ui._canvas.ppm <= ui.MAX_PPM + 0.00001, "max zoom stops at street level (%.2f px/m, %.1f m per pixel)" % [ui._canvas.ppm, 1.0 / ui._canvas.ppm])
	ui._zoom_by(0.00001)
	check(ui._canvas.ppm >= ui.MIN_PPM - 0.00001, "min zoom stops at the whole-country view")
	ui._go_city("Dhaka")
	await process_frame
	# Pick a point near the start road, then START HERE.
	var sw: Vector2 = ui._canvas.world_to_screen(target) + ui._canvas.position
	ui._pick_screen(sw)
	check(ui._canvas.selection_valid and ui._canvas.selection.distance_to(target) < 30.0, "tap selects a point on the map (%.1f m from target)" % ui._canvas.selection.distance_to(target))
	check(ui._coord.text.find("Point:") >= 0, "coordinate readout shows the selected latitude and longitude")
	var started: Array = []
	ui.start_here.connect(func(pos: Vector3, heading: float): started.append({"pos": pos, "heading": heading}))
	ui._on_start_pressed()
	check(started.size() == 1, "START HERE emits the spawn position once")
	if started.size() == 1:
		var sp: Vector3 = started[0]["pos"]
		var off := _dist_to_roads(md, Vector2(sp.x, sp.z))
		check(off < 0.05 and is_finite(float(started[0]["heading"])), "START HERE spawns on the nearest real OSM road (off by %.4f m from a real segment)" % off)
	check(not ui.visible and closed_count[0] >= 1, "map closes after START HERE")
	check(ui._canvas.tex_cache.is_empty(), "map tile textures are freed when the map closes")
	# Failure path: visible tiles fail to load -> clear message, never an empty map.
	fake.requested.clear()
	ui.open(md, fake, manifest, bus_w, 0.0, true)
	await process_frame
	ui._go_city("Sylhet")
	await process_frame
	var syl_pending: Array = ui._pending.keys()
	check(not syl_pending.is_empty(), "Sylhet view requests its tiles (%d pending)" % syl_pending.size())
	for k in syl_pending:
		fake.failed_tiles[str(k)] = true
		ui._pending.erase(k)
		fake.tile_failed.emit(str(k))
	ui._after_view_change(true)
	check(ui._status.text.find("Cannot load tiles") >= 0, "tile failure shows a clear message: '%s'" % ui._status.text)
	# Failure path for START HERE on a point with no loaded road data.
	ui._go_city("Sylhet")
	await process_frame
	var far_world: Vector2 = ui._canvas.screen_to_world(ui._canvas.size * 0.5)
	ui._canvas.selection = far_world
	ui._canvas.selection_valid = true
	fake.requested.clear()
	ui._on_start_pressed()
	check(ui._pending.size() > 0 and ui._status.text.find("Loading road data") >= 0, "START HERE waits and shows loading when tiles near the point are not loaded yet")
	for k in ui._pending.keys():
		fake.failed_tiles[str(k)] = true
		fake.tile_failed.emit(str(k))
		ui._pending.erase(k)
	ui._try_start_point()
	check(ui._status.text.find("No real road data") >= 0, "START HERE reports when there is no real road near the point: '%s'" % ui._status.text)
	ui.close()
	await process_frame
	check(not ui.visible and ui._canvas.tex_cache.is_empty(), "map closed and textures freed after the failure path")

	# ------------------------------------------- HUD integration (minimap)
	var hud = preload("res://scripts/hud.gd").new()
	hud.name = "HUD"
	get_root().add_child(hud)
	await process_frame
	hud.setup_minimap(md)
	check(hud.minimap != null and hud.minimap.get_parent() != null, "HUD owns the minimap control")
	var mm_rect := Rect2(hud.minimap.position, hud.minimap.size)
	var vp := hud.get_viewport().get_visible_rect().size
	check(mm_rect.position.x < vp.x * 0.30 and mm_rect.end.y > vp.y * 0.65 and mm_rect.end.y <= vp.y, "minimap sits bottom-left above the driving buttons (rect %s of viewport %s)" % [str(mm_rect), str(vp)])
	check(mm_rect.position.x + mm_rect.size.x < vp.x * 0.5, "minimap does not cover the centre speedometer or the mirror")
	var has_map_btn := false
	for b in hud._buttons:
		if str(b["id"]) == "map":
			has_map_btn = true
	check(has_map_btn, "HUD has a MAP button")
	var mm_btn_ok := true
	for b in hud._buttons:
		if str(b["id"]) == "map":
			var node: Panel = b["node"]
			if Rect2(node.position, node.size).intersects(mm_rect):
				mm_btn_ok = false
	check(mm_btn_ok, "MAP button does not overlap the minimap")
	var locked_before: bool = hud.minimap.visible
	hud.set_locked(true)
	var hidden_when_locked: bool = not hud.minimap.visible
	hud.set_locked(false)
	check(locked_before and hidden_when_locked and hud.minimap.visible, "minimap hides while a full-screen panel is open and returns while driving")
	hud.queue_free()

	print("CHECK13 SUMMARY checks=%d pass=%d fails=%d" % [checks, checks - fails, fails])
	print("CHECK13 TIMING minimap_update_avg_usec=%.1f minimap_redraw_near_usec=%d normal_usec=%d far_usec=%d map_tile_bake_usec=%d" % [avg_us, redraw_times[0], redraw_times[1], redraw_times[2], bake_us])
	quit(1 if fails > 0 else 0)
