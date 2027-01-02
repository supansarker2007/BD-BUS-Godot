extends "res://scripts/main_env.gd"
const START_LAT := 23.818502
const START_LON := 90.414495
const TILE_RADIUS := 1
const STREAM_INTERVAL := 0.35
const EDGE_MARGIN_DEG := 0.001
const EDGE_SNAP_DEG := 0.0001
const RING_DELAY := 1.0
const GROUND_Y := 0.07
const Cities = preload("res://scripts/cities.gd")
const HUMAN_HEIGHT := 1.72
var tile_manager: Node
var cam: Camera3D
var road_index: RefCounted
var sound: Node
var _manifest_ok := false
var _start_key := ""
var _placed := false
var _door_open := false
var _current_tile := Vector2i(-9999, -9999)
var _loaded: Dictionary = {}
var _loading: Dictionary = {}
var _ring_timer := -1.0
var _stream_wait := 0.0
var _dirty_rebuild: Array = []
var _dirty_timer := 0.0
var _stream_pending: Array = []
var _stream_pending_keys: Dictionary = {}
var _road_total := 0
var _stream_timer := 0.0
var _hud_timer := 0.0
var _start_road_name := ""
var _safe_pos := Vector3.ZERO
var _safe_heading := 0.0
var _safe_timer := 0.0
var human_scale: Node3D = null
var garage_ui: CanvasLayer = null
var settings_ui: CanvasLayer = null
var map_data: RefCounted = null
var map_ui: CanvasLayer = null
var _manifest: Dictionary = {}
var _ui_open := false
var _last_wrecks := 0
var _bus_tick := -1
var _start_lat := START_LAT
var _start_lon := START_LON
var _start_target := Vector2.ZERO
var _city_name := "Dhaka"
var _econ = null
var _summary_ui: CanvasLayer = null
var _econ_served_seen := 0
var _econ_money_seen := 0
var _econ_loops_seen := 0
var _econ_tick := 0.0
var _last_econ_msg := ""
var _econ_msg_timer := 0.0
var _fuel_mark := Vector3.ZERO
var _fuel_mark_ok := false
var _stale: Dictionary = {}
var _force_npc := 0
var _npc_fill_timer := 0.0
var _traffic_accum := 0.0
var _world_accum := 0.0
const WORLD_STEP := 0.10
const TRAFFIC_STEP := 1.0 / 30.0
var _perf_timer := 0.0
var _perf_log_timer := 0.0
var _perf_visible := false
var _frame_ms_ema := 16.67
var _boot_start_usec := 0
var _boot_first_tile_printed := false
var _boot_first_frame_printed := false
var _tile_jobs: Array = []
var _tile_job_running := false
const TILE_BUILD_BUDGET_USEC := 6000
func _ready() -> void:
	_boot_start_usec = Time.get_ticks_usec()
	for arg in OS.get_cmdline_user_args():
		var a := str(arg)
		if a.begins_with("--npc="):
			_force_npc = clampi(int(a.trim_prefix("--npc=")), 1, 25)
		elif a == "--perf":
			_perf_visible = true
		elif a.begins_with("--city="):
			var c: Dictionary = Cities.by_name(a.trim_prefix("--city="))
			if not c.is_empty():
				_start_lat = float(c["lat"])
				_start_lon = float(c["lon"])
				_city_name = str(c["name"])
	var st3: Vector3 = Geo.geo_to_world(_start_lat, _start_lon)
	_start_target = Vector2(st3.x, st3.z)
	_build_environment()
	_build_ground()
	atmosphere = preload("res://scripts/atmosphere.gd").new()
	atmosphere.name = "Atmosphere"
	add_child(atmosphere)
	print("BD_BOOT environment_ms=%.1f" % ((Time.get_ticks_usec() - _boot_start_usec) / 1000.0))
	road_index = preload("res://scripts/road_index.gd").new()
	map_data = preload("res://scripts/map_data.gd").new()
	traffic = preload("res://scripts/traffic.gd").new()
	traffic.name = "Traffic"
	traffic.road_index = road_index
	add_child(traffic)
	world_detail = preload("res://scripts/world_detail.gd").new()
	world_detail.name = "WorldDetail"
	world_detail.road_index = road_index
	add_child(world_detail)
	scenery = preload("res://scripts/scenery.gd").new()
	scenery.name = "Scenery"
	scenery.road_index = road_index
	add_child(scenery)
	bus = preload("res://scripts/bus.gd").new()
	bus.name = "Bus"
	add_child(bus)
	bus.road_index = road_index
	bus.place(Geo.geo_to_world(_start_lat, _start_lon), 0.0)
	cam = preload("res://scripts/camera_rig.gd").new()
	cam.name = "CameraRig"
	add_child(cam)
	cam.target = bus
	hud = preload("res://scripts/hud.gd").new()
	hud.name = "HUD"
	add_child(hud)
	hud.camera_cycled.connect(_on_cycle_camera)
	hud.zoom_requested.connect(_on_zoom)
	hud.camera_dragged.connect(func(rel): cam.drag(rel))
	hud.camera_drag_ended.connect(cam.drag_ended)
	hud.gear_cycled.connect(_on_gear_cycled)
	hud.indicator_changed.connect(_on_indicator_changed)
	hud.horn_changed.connect(_on_horn_changed)
	hud.door_toggled.connect(_on_door_toggled)
	hud.skip_requested.connect(_on_skip_requested)
	hud.bus_type_cycled.connect(_on_bus_type_cycled)
	hud.set_bus_type(bus.bus_type_name)
	hud.setup_minimap(map_data)
	hud.map_requested.connect(_on_map_requested)
	_on_gear_cycled()
	garage_ui = preload("res://scripts/garage_ui.gd").new()
	garage_ui.name = "GarageUI"
	add_child(garage_ui)
	garage_ui.bus_picked.connect(_on_bus_picked)
	garage_ui.closed.connect(_on_overlay_closed)
	hud.garage_requested.connect(_on_garage_requested)
	settings_ui = preload("res://scripts/settings_ui.gd").new()
	settings_ui.name = "SettingsUI"
	add_child(settings_ui)
	settings_ui.closed.connect(_on_overlay_closed)
	hud.settings_requested.connect(_on_settings_requested)
	map_ui = preload("res://scripts/map_ui.gd").new()
	map_ui.name = "MapUI"
	add_child(map_ui)
	map_ui.closed.connect(_on_map_closed)
	map_ui.start_here.connect(_on_start_here)
	map_ui.city_started.connect(_on_city_started)
	sound = preload("res://scripts/sound.gd").new()
	sound.name = "Sound"
	add_child(sound)
	sound.setup(bus)
	street_detail = preload("res://scripts/street_detail.gd").new()
	street_detail.name = "StreetDetail"
	street_detail.road_index = road_index
	add_child(street_detail)
	route = preload("res://scripts/route.gd").new()
	route.name = "Route"
	add_child(route)
	route.bus = bus
	route.sound = sound
	_setup_bus_lights()
	hud.time_cycled.connect(_on_time_cycled)
	_apply_time_of_day(0)
	hud.set_time_name(str(TIME_PRESETS[0]["name"]))
	tile_manager = preload("res://scripts/tile_manager.gd").new()
	tile_manager.name = "TileManager"
	add_child(tile_manager)
	tile_manager.manifest_ready.connect(_on_manifest)
	tile_manager.tile_ready.connect(_on_tile_ready)
	tile_manager.tile_replaced.connect(_on_tile_replaced)
	tile_manager.tile_failed.connect(_on_tile_failed)
	tile_manager.start()
	var sd = _sd()
	if sd != null:
		for arg in OS.get_cmdline_user_args():
			if str(arg).begins_with("--preset="):
				sd.set_quality(int(str(arg).trim_prefix("--preset=")))
		sd.changed.connect(_on_settings_changed)
	_on_settings_changed()
	_setup_economy()
	print("BD_BOOT world_build_ms=%.1f" % ((Time.get_ticks_usec() - _boot_start_usec) / 1000.0))
	call_deferred("_boot_log_first_frame")
	if _force_npc > 0:
		traffic.set_max_npc(_force_npc)
func _setup_economy() -> void:
	_econ = get_node_or_null("/root/Economy")
	_summary_ui = preload("res://scripts/summary_ui.gd").new()
	_summary_ui.name = "SummaryUI"
	add_child(_summary_ui)
func _sd():
	return get_node_or_null("/root/Settings")
func _on_settings_changed() -> void:
	var sd = _sd()
	if sd != null:
		sd.apply(self)
		_perf_visible = bool(sd.get_value("graphics", "show_performance")) or _perf_visible
		if hud != null:
			hud.set_performance_visible(bool(sd.get_value("graphics", "show_performance")) or _perf_visible)
func _on_garage_requested() -> void:
	_ui_open = true
	if hud != null:
		hud.set_locked(true)
	garage_ui.open(bus.BUS_TYPES, bus.bus_id)
func _on_settings_requested() -> void:
	_ui_open = true
	if hud != null:
		hud.set_locked(true)
	settings_ui.open(_sd(), self)
func _on_map_requested() -> void:
	if map_ui == null or map_ui.visible:
		return
	_ui_open = true
	if hud != null:
		hud.set_locked(true)
	map_ui.open(map_data, tile_manager, _manifest, bus.global_position, bus.rotation.y, _placed)
func _on_map_closed() -> void:
	if map_data != null:
		map_data.prune(_loaded.keys())
	if hud != null and hud.minimap != null:
		hud.minimap.invalidate()
	_on_overlay_closed()
func _on_city_started(name: String) -> void:
	_city_name = name
func _city_from_pos(pos: Vector3) -> String:
	var best := ""
	var best_d := 45000.0
	for c in Cities.all():
		var wp: Vector2 = Cities.world_pos(c)
		var d: float = Vector2(wp.x - pos.x, wp.y - pos.z).length()
		if d < best_d:
			best_d = d
			best = str(c["name"])
	return best
func _free_all_tiles() -> void:
	_stream_pending.clear()
	_stream_pending_keys.clear()
	_dirty_rebuild.clear()
	_tile_jobs.clear()
	for key in _loaded.keys():
		var rec: Dictionary = _loaded[key]
		_road_total -= int(rec["roads"])
		road_index.remove_tile(key)
		rec["node"].queue_free()
		traffic.remove_tile(key)
		street_detail.remove_tile(key)
		route.remove_tile(key)
		_stale[key] = true
	_loaded.clear()
	for key in _loading.keys():
		_stale[key] = true
	_loading.clear()
	if map_data != null:
		map_data.prune([])
	if world_detail != null:
		world_detail.on_tiles_changed([])
	if scenery != null:
		scenery.on_tiles_changed([])
	_current_tile = Vector2i(-9999, -9999)
func _on_start_here(pos: Vector3, heading: float) -> void:
	var moved: float = Vector2(pos.x - bus.global_position.x, pos.z - bus.global_position.z).length()
	if moved > 3000.0:
		_free_all_tiles()
		var city_txt := _city_from_pos(pos)
		if city_txt != "":
			_city_name = city_txt
		_start_target = Vector2(pos.x, pos.z)
		var ll: Vector2 = Geo.world_to_lat_lon(pos)
		_start_lat = ll.x
		_start_lon = ll.y
		if route != null:
			route.route_origin = Vector3(pos.x, 0.0, pos.z)
		_fuel_mark_ok = false
	bus.place(pos, heading)
	_safe_pos = pos
	_safe_heading = heading
	_placed = true
	_start_road_name = ""
	if cam != null:
		cam.snap()
	_current_tile = Vector2i(-9999, -9999)
	_update_streaming(true, 0)
	_ring_timer = RING_DELAY
	_refresh_status()
func _on_overlay_closed() -> void:
	if garage_ui != null and garage_ui.visible:
		return
	if settings_ui != null and settings_ui.visible:
		return
	if map_ui != null and map_ui.visible:
		return
	_ui_open = false
	if hud != null:
		hud.set_locked(false)
func _on_bus_picked(id: String) -> void:
	if bus.set_bus_by_id(id):
		_bus_changed()
	_on_overlay_closed()
func _bus_changed() -> void:
	if hud != null:
		hud.set_bus_type(bus.bus_type_name)
		hud.set_gear(bus.gear_label())
	if route != null and route.has_method("set_bus_type"):
		route.set_bus_type(bus.bus_type_name)
func _on_manifest(manifest: Dictionary) -> void:
	_manifest_ok = true
	_manifest = manifest
	if map_data != null:
		map_data.set_tile_degrees(tile_manager.tile_degrees)
	if map_ui != null:
		map_ui.set_manifest(manifest)
	world_detail.on_manifest(manifest)
	_start_key = Geo.tile_key(_start_lat, _start_lon, tile_manager.tile_degrees)
	_update_streaming(true, 0)
	_ring_timer = RING_DELAY
	_refresh_status()
func _update_streaming(force: bool, radius: int = TILE_RADIUS) -> void:
	if not _manifest_ok:
		return
	var td: float = tile_manager.tile_degrees
	var geo := Geo.world_to_lat_lon(bus.global_position)
	var iy := int(floor(geo.x / td))
	var ix := int(floor(geo.y / td))
	if not force and iy == _current_tile.x and ix == _current_tile.y:
		return
	_current_tile = Vector2i(iy, ix)
	var keys: Array = []
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var ty := iy + dy
			var tx := ix + dx
			if ty * td > Geo.NORTH or (ty + 1) * td < Geo.SOUTH or tx * td > Geo.EAST or (tx + 1) * td < Geo.WEST:
				continue
			keys.append({"iy": ty, "ix": tx, "d": dx * dx + dy * dy})
	keys.sort_custom(func(a, b): return a["d"] < b["d"])
	for k in keys:
		var key := "%d_%d" % [k["iy"], k["ix"]]
		if _loaded.has(key) or _loading.has(key) or tile_manager.failed_tiles.has(key) or _stream_pending_keys.has(key):
			continue
		_stream_pending_keys[key] = true
		_stream_pending.append(key)
	for key in _loaded.keys():
		var rec: Dictionary = _loaded[key]
		if absi(rec["iy"] - iy) > TILE_RADIUS + 1 or absi(rec["ix"] - ix) > TILE_RADIUS + 1:
			_road_total -= int(rec["roads"])
			road_index.remove_tile(key)
			rec["node"].queue_free()
			_loaded.erase(key)
			traffic.remove_tile(key)
			street_detail.remove_tile(key)
			route.remove_tile(key)
			_dirty_rebuild.erase(key)
	if _manifest_ok:
		world_detail.on_tiles_changed(_loaded.keys())
		scenery.on_tiles_changed(_loaded.keys())
	_refresh_status()
func _pump_stream() -> void:
	# Load at most one map tile per frame so the first frame, the splash screen
	# and the HUD come up at once even when the whole map is bundled offline.
	# A short pause after each tile keeps the game responsive between tiles.
	if _stream_pending.is_empty() or _stream_wait > 0.0:
		return
	var key: String = str(_stream_pending.pop_front())
	_stream_pending_keys.erase(key)
	if _loaded.has(key) or _loading.has(key) or tile_manager.failed_tiles.has(key):
		return
	var parts: PackedStringArray = key.split("_")
	if parts.size() != 2:
		return
	var iy := int(parts[0])
	var ix := int(parts[1])
	if absi(iy - _current_tile.x) > TILE_RADIUS + 1 or absi(ix - _current_tile.y) > TILE_RADIUS + 1:
		return
	_loading[key] = {"iy": iy, "ix": ix}
	tile_manager.request_tile(key)
func _on_tile_ready(key: String, features: Array) -> void:
	if not _boot_first_tile_printed:
		_boot_first_tile_printed = true
		print("BD_BOOT first_tile_ms=%.1f tile=%s" % [(Time.get_ticks_usec() - _boot_start_usec) / 1000.0, key])
	if _stale.has(key):
		_stale.erase(key)
		return
	if not _loading.has(key):
		if not _loaded.has(key):
			map_data.add_tile(key, features)
		return
	var info: Dictionary = _loading.get(key, {"iy": 0, "ix": 0})
	_loading.erase(key)
	if _loaded.has(key):
		return
	_build_tile(key, features, info)
	_stream_wait = 0.3
	if key == _start_key and not _placed:
		var start := _find_start_on_roads(features, _start_target)
		if not start.is_empty():
			bus.place(start["pos"], start["heading"])
			_safe_pos = start["pos"]
			_safe_heading = start["heading"]
			_start_road_name = str(start["name"])
			_placed = true
			cam.snap()
			_spawn_human_scale(start["pos"], start["heading"])
	_refresh_status()
func _on_tile_replaced(key: String, features: Array) -> void:
	if not _loaded.has(key) and not _loading.has(key):
		map_data.add_tile(key, features)
		return
	if _loaded.has(key):
		var old: Dictionary = _loaded[key]
		var info := {"iy": old["iy"], "ix": old["ix"]}
		_road_total -= int(old["roads"])
		road_index.remove_tile(key)
		old["node"].queue_free()
		_loaded.erase(key)
		traffic.remove_tile(key)
		street_detail.remove_tile(key)
		route.remove_tile(key)
		_dirty_rebuild.erase(key)
		_build_tile(key, features, info)
	_refresh_status()
func _build_tile(key: String, features: Array, info: Dictionary) -> void:
	map_data.add_tile(key, features)
	street_detail.add_tile(key, features)
	route.add_tile(key, features)
	var edge := _edge_info(key, features)
	_loaded[key] = {
		"node": null, "roads": 0, "segments": 0, "triangles": 0, "bridges": 0,
		"iy": int(info["iy"]), "ix": int(info["ix"]), "features": features,
		"edge": edge["features"], "side_features": edge["side_features"],
		"bridge_sides": edge["bridge_sides"],
	}
	_queue_tile_mesh(key, false)
	world_detail.on_tiles_changed(_loaded.keys())
	scenery.on_tiles_changed(_loaded.keys())


## Builds tile meshes and indices one after another in the background frame
## budget, so a new tile never freezes the game on one long frame.
func _queue_tile_mesh(key: String, rebuild: bool) -> void:
	for i in _tile_jobs.size():
		if str(_tile_jobs[i]["key"]) == key:
			if rebuild:
				_tile_jobs[i]["rebuild"] = true
			return
	_tile_jobs.append({"key": key, "rebuild": rebuild})
	if not _tile_job_running:
		_run_tile_jobs()


func _run_tile_jobs() -> void:
	_tile_job_running = true
	while not _tile_jobs.is_empty():
		var item: Dictionary = _tile_jobs.pop_front()
		await _build_tile_mesh_async(str(item["key"]))
	_tile_job_running = false


func _build_tile_mesh_async(key: String) -> void:
	var rec: Dictionary = _loaded.get(key, {})
	if rec.is_empty():
		return
	var features: Array = rec["features"]
	var context_features := _context_for(key)
	street_detail.add_tile(key, features)
	var job := TileBuilder.Job.new()
	var built: Dictionary = await job.run_async(features, context_features, get_tree(), TILE_BUILD_BUDGET_USEC)
	if not _loaded.has(key) or not is_instance_valid(self):
		var orphan: Node = built.get("node", null)
		if orphan != null:
			orphan.free()
		return
	rec = _loaded[key]
	var node: Node3D = built["node"]
	node.name = "Tile_" + key
	add_child(node)
	var old_node = rec.get("node", null)
	if old_node != null:
		old_node.queue_free()
	rec["node"] = node
	rec["roads"] = int(built["roads"])
	rec["segments"] = int(built["segments"])
	rec["triangles"] = int(built.get("triangles", 0))
	rec["bridges"] = int(built.get("bridges", 0))
	_loaded[key] = rec
	var profiles: Dictionary = built.get("bridge_profiles", {})
	await road_index.add_tile_async(key, features, context_features, profiles, get_tree(), TILE_BUILD_BUDGET_USEC)
	if not _loaded.has(key):
		return
	await traffic.add_tile_async(key, features, context_features, profiles, get_tree(), TILE_BUILD_BUDGET_USEC)
	_road_total = 0
	for r in _loaded.values():
		_road_total += int(r["roads"])
	_refresh_status()


func _edge_info(key: String, features: Array) -> Dictionary:
	# Only road features near this tile border can join a bridge from a
	# neighbour, so those are the only context features a neighbour needs.
	# A bridge counts as crossing a border only when one of its ends sits on
	# that border (the clipped way continues in the next tile).
	var empty_sides := {"n": [], "s": [], "e": [], "w": []}
	var parts: PackedStringArray = key.split("_")
	if parts.size() != 2:
		return {"features": [], "side_features": empty_sides, "bridge_sides": {"n": false, "s": false, "e": false, "w": false}}
	var td: float = tile_manager.tile_degrees
	var iy := int(parts[0])
	var ix := int(parts[1])
	var lon0 := ix * td
	var lon1 := (ix + 1) * td
	var lat0 := iy * td
	var lat1 := (iy + 1) * td
	var sides := {"n": false, "s": false, "e": false, "w": false}
	var side_features := {"n": [], "s": [], "e": [], "w": []}
	var out: Array = []
	for feature in features:
		if not (feature is Dictionary):
			continue
		var tags = feature.get("tags", {})
		if not (tags is Dictionary):
			continue
		if str(tags.get("highway", "")) == "":
			continue
		var geometry: Array = feature.get("geometry", [])
		if geometry.size() < 2:
			continue
		var sn := false
		var ss := false
		var se := false
		var sw := false
		for g in geometry:
			if not (g is Dictionary):
				continue
			var lat := float(g.get("lat", 0.0))
			var lon := float(g.get("lon", 0.0))
			if lat >= lat1 - EDGE_MARGIN_DEG:
				sn = true
			if lat <= lat0 + EDGE_MARGIN_DEG:
				ss = true
			if lon >= lon1 - EDGE_MARGIN_DEG:
				se = true
			if lon <= lon0 + EDGE_MARGIN_DEG:
				sw = true
		if not (sn or ss or se or sw):
			continue
		out.append(feature)
		if sn:
			side_features["n"].append(feature)
		if ss:
			side_features["s"].append(feature)
		if se:
			side_features["e"].append(feature)
		if sw:
			side_features["w"].append(feature)
		if not RoadShape.is_bridge(tags):
			continue
		for g in [geometry[0], geometry[geometry.size() - 1]]:
			if not (g is Dictionary):
				continue
			var lat2 := float(g.get("lat", 0.0))
			var lon2 := float(g.get("lon", 0.0))
			if absf(lat2 - lat1) <= EDGE_SNAP_DEG:
				sides["n"] = true
			if absf(lat2 - lat0) <= EDGE_SNAP_DEG:
				sides["s"] = true
			if absf(lon2 - lon1) <= EDGE_SNAP_DEG:
				sides["e"] = true
			if absf(lon2 - lon0) <= EDGE_SNAP_DEG:
				sides["w"] = true
	return {"features": out, "side_features": side_features, "bridge_sides": sides}
func _context_for(key: String) -> Array:
	var rec: Dictionary = _loaded.get(key, {})
	if rec.is_empty():
		return []
	var context_features: Array = []
	var iy := int(rec["iy"])
	var ix := int(rec["ix"])
	var mine: Dictionary = rec["bridge_sides"]
	for other_key in _loaded.keys():
		if other_key == key:
			continue
		var other: Dictionary = _loaded[other_key]
		var oy := int(other["iy"])
		var ox := int(other["ix"])
		if absi(oy - iy) > 1 or absi(ox - ix) > 1:
			continue
		var theirs: Dictionary = other["bridge_sides"]
		var their_parts: Dictionary = other["side_features"]
		if ox < ix and (bool(mine["w"]) or bool(theirs["e"])):
			context_features.append_array(their_parts["e"])
		if ox > ix and (bool(mine["e"]) or bool(theirs["w"])):
			context_features.append_array(their_parts["w"])
		if oy < iy and (bool(mine["s"]) or bool(theirs["n"])):
			context_features.append_array(their_parts["n"])
		if oy > iy and (bool(mine["n"]) or bool(theirs["s"])):
			context_features.append_array(their_parts["s"])
	return context_features
func _build_tile_mesh(key: String) -> void:
	_queue_tile_mesh(key, true)


func _rebuild_bridge_neighbours(new_key: String) -> void:
	# A loaded tile only needs a rebuild when a bridge runs across the border
	# it shares with the new tile. Without that the border is unchanged.
	var rec: Dictionary = _loaded.get(new_key, {})
	if rec.is_empty():
		return
	var iy := int(rec["iy"])
	var ix := int(rec["ix"])
	var mine: Dictionary = rec["bridge_sides"]
	for other_key in _loaded.keys():
		if other_key == new_key:
			continue
		var other: Dictionary = _loaded[other_key]
		var oy := int(other["iy"])
		var ox := int(other["ix"])
		if absi(oy - iy) > 1 or absi(ox - ix) > 1:
			continue
		var o_sides: Dictionary = other["bridge_sides"]
		var crosses := false
		if oy == iy and ox == ix - 1:
			crosses = bool(o_sides["e"]) or bool(mine["w"])
		elif oy == iy and ox == ix + 1:
			crosses = bool(o_sides["w"]) or bool(mine["e"])
		elif ox == ix and oy == iy - 1:
			crosses = bool(o_sides["n"]) or bool(mine["s"])
		elif ox == ix and oy == iy + 1:
			crosses = bool(o_sides["s"]) or bool(mine["n"])
		else:
			crosses = bool(o_sides["n"]) or bool(o_sides["s"]) or bool(o_sides["e"]) or bool(o_sides["w"]) or bool(mine["n"]) or bool(mine["s"]) or bool(mine["e"]) or bool(mine["w"])
		if not crosses:
			continue
		if not _dirty_rebuild.has(other_key):
			_dirty_rebuild.append(other_key)
		_dirty_timer = 0.7
func _spawn_human_scale(pos: Vector3, heading: float) -> void:
	if human_scale != null:
		return
	var fwd := Vector3(-sin(heading), 0.0, -cos(heading))
	var right := Vector3(fwd.z, 0.0, -fwd.x)
	var p := pos + fwd * 3.0 + right * 4.2
	p.y = RoadShape.ground_y(p.x, p.z)
	var fig := Node3D.new()
	fig.name = "HumanScale"
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.80, 0.62, 0.48)
	skin.roughness = 0.9
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.16, 0.36, 0.60)
	cloth.roughness = 0.9
	var leg_h := 0.82
	var body_h := 0.56
	var head_r := 0.112
	for sx in [-0.09, 0.09]:
		var leg := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.075
		lm.bottom_radius = 0.065
		lm.height = leg_h
		leg.mesh = lm
		leg.material_override = cloth
		leg.position = Vector3(float(sx), leg_h * 0.5, 0.0)
		fig.add_child(leg)
	var torso := MeshInstance3D.new()
	var tm := CapsuleMesh.new()
	tm.radius = 0.165
	tm.height = body_h + 0.18
	torso.mesh = tm
	torso.material_override = cloth
	torso.position = Vector3(0.0, leg_h + body_h * 0.5, 0.0)
	fig.add_child(torso)
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = head_r
	hm.height = head_r * 2.0
	head.mesh = hm
	head.material_override = skin
	head.position = Vector3(0.0, HUMAN_HEIGHT - head_r, 0.0)
	fig.add_child(head)
	fig.position = p
	fig.rotation.y = heading + 0.6
	add_child(fig)
	human_scale = fig
func _on_tile_failed(_key: String) -> void:
	_loading.erase(_key)
	_refresh_status()
func _refresh_status() -> void:
	if not _manifest_ok:
		hud.set_status("BD BUS · Loading map ... check internet connection")
		return
	if _loaded.is_empty():
		if not _loading.is_empty() or not _stream_pending.is_empty():
			hud.set_status("BD BUS · Loading map ...")
		else:
			hud.set_status("BD BUS · Map error: cannot load tiles. Check internet. Retrying ...")
		return
	var text := "BD BUS · " + _city_name
	if _placed and _start_road_name != "":
		text += " · " + _start_road_name
	text += " · %d roads · %d tiles" % [_road_total, _loaded.size()]
	if not _loading.is_empty():
		text += " · loading %d" % _loading.size()
	hud.set_status(text)
func _find_start_on_roads(features: Array, target: Vector2) -> Dictionary:
	var best_score := INF
	var best := {}
	var fallback_score := INF
	var fallback := {}
	# Build a node-junction set once; straight candidate segments should be
	# at least 30 m from any endpoint/intersection and prefer roads >=60 m.
	var junction_points: Array = []
	for feature in features:
		if not (feature is Dictionary):
			continue
		var ftags = feature.get("tags", {})
		var geom: Array = feature.get("geometry", [])
		if not (ftags is Dictionary) or geom.size() < 2:
			continue
		for endpoint_index in [0, geom.size() - 1]:
			var ep = geom[endpoint_index]
			if ep is Dictionary:
				junction_points.append(Geo.geo_to_world(float(ep.get("lat", 0.0)), float(ep.get("lon", 0.0))))
	for f in features:
		if not (f is Dictionary):
			continue
		var tags = f.get("tags", {})
		if not (tags is Dictionary):
			continue
		var highway := str(tags.get("highway", ""))
		if not TileBuilder.DRIVABLE.has(highway):
			continue
		if RoadShape.is_bridge(tags) or str(tags.get("construction", "")).strip_edges() != "":
			continue
		var name_l := str(tags.get("name", "")).to_lower()
		if str(tags.get("junction", "")).to_lower() == "roundabout" or highway == "mini_roundabout" or name_l.contains("roundabout"):
			continue
		var geometry: Array = f.get("geometry", [])
		if geometry.size() < 2:
			continue
		var width := Geo.road_width(tags)
		var way_length := 0.0
		for gi in range(geometry.size() - 1):
			var ga = geometry[gi]
			var gb = geometry[gi + 1]
			if ga is Dictionary and gb is Dictionary:
				var wa := Geo.geo_to_world(float(ga.get("lat", 0.0)), float(ga.get("lon", 0.0)))
				var wb := Geo.geo_to_world(float(gb.get("lat", 0.0)), float(gb.get("lon", 0.0)))
				way_length += Vector2(wb.x - wa.x, wb.z - wa.z).length()
		for i in range(geometry.size() - 1):
			var ga = geometry[i]
			var gb = geometry[i + 1]
			if not (ga is Dictionary) or not (gb is Dictionary):
				continue
			var a := Geo.geo_to_world(float(ga.get("lat", 0.0)), float(ga.get("lon", 0.0)))
			var b := Geo.geo_to_world(float(gb.get("lat", 0.0)), float(gb.get("lon", 0.0)))
			var ab := Vector2(b.x - a.x, b.z - a.z)
			var length_sq := ab.length_squared()
			if length_sq < 0.01:
				continue
			var t := clampf(Vector2(target.x - a.x, target.y - a.z).dot(ab) / length_sq, 0.0, 1.0)
			var p := Vector2(a.x + ab.x * t, a.z + ab.y * t)
			var dist := p.distance_to(Vector2(target.x, target.y))
			var junction_clear := true
			var wp := Vector3(p.x, 0.0, p.y)
			for jp in junction_points:
				if Vector2(wp.x - jp.x, wp.z - jp.z).length() < 30.0:
					junction_clear = false
					break
			var score := dist - width * 2.0
			if score < fallback_score:
				fallback_score = score
				var fallback_dir := ab.normalized()
				fallback = {"pos": Vector3(p.x, 0.0, p.y), "heading": atan2(-fallback_dir.x, -fallback_dir.y), "name": str(tags.get("name", highway)), "width": width}
			if sqrt(length_sq) >= 60.0 and junction_clear and score < best_score:
				best_score = score
				var dir := ab.normalized()
				best = {"pos": Vector3(p.x, 0.0, p.y), "heading": atan2(-dir.x, -dir.y), "name": str(tags.get("name", highway)), "width": width}
	return best if not best.is_empty() else fallback
func _process(delta: float) -> void:
	_frame_ms_ema = lerpf(_frame_ms_ema, delta * 1000.0, 0.08)
	if _manifest_ok:
		_pump_stream()
	if _stream_wait > 0.0:
		_stream_wait -= delta
	if _ring_timer > 0.0:
		_ring_timer -= delta
		if _ring_timer <= 0.0:
			_ring_timer = -1.0
			_update_streaming(true)
	if not _dirty_rebuild.is_empty():
		_dirty_timer -= delta
		if _dirty_timer <= 0.0 and _stream_pending.is_empty() and _loading.is_empty() and not _tile_job_running:
			var dirty_key: String = str(_dirty_rebuild.pop_front())
			if _loaded.has(dirty_key):
				_build_tile_mesh(dirty_key)
			_dirty_timer = 0.25
	var throttle: float = hud.throttle_output
	var steer: float = hud.steer_output
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		throttle += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		throttle -= 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		steer -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		steer += 1.0
	var sd = _sd()
	var steer_sens := 1.0
	if sd != null:
		steer_sens = float(sd.get_value("controls", "steering_sensitivity"))
	if _ui_open:
		throttle = 0.0
		steer = 0.0
	bus.input_throttle = clampf(throttle, -1.0, 1.0)
	bus.input_steer = clampf(steer * steer_sens, -1.0, 1.0)
	bus.handbrake_input = (hud.handbrake_output or Input.is_key_pressed(KEY_SPACE)) and not _ui_open
	bus.set_horn(hud.horn_output or Input.is_key_pressed(KEY_H))
	_safe_timer += delta
	if _safe_timer > 1.0 and _placed:
		_safe_timer = 0.0
		if not bus.is_flipped() and bus.global_position.y > GROUND_Y - 1.0 and bus.global_position.y < GROUND_Y + 3.0:
			_safe_pos = bus.global_position
			_safe_heading = bus.rotation.y
		if bus.is_flipped() or bus.global_position.y < GROUND_Y - 8.0:
			bus.place(_safe_pos, _safe_heading)
			cam.snap()
	var bus_pos: Vector3 = bus.global_position
	# NPC steering and road queries do not need render-rate updates.
	_traffic_accum += delta
	if _traffic_accum >= TRAFFIC_STEP:
		var traffic_delta := minf(_traffic_accum, 0.10)
		_traffic_accum = fmod(_traffic_accum, TRAFFIC_STEP)
		traffic.update(traffic_delta, bus_pos, bus.linear_velocity)
		if traffic.bus_push.length_squared() > 0.0001:
			bus.apply_push(traffic.bus_push)
	_world_accum += delta
	if _world_accum >= WORLD_STEP:
		var world_delta := minf(_world_accum, 0.30)
		_world_accum = fmod(_world_accum, WORLD_STEP)
		scenery.update(bus_pos, _night)
		street_detail.update(world_delta, bus_pos, _night)
		if _manifest_ok:
			var geo_now := Geo.world_to_lat_lon(bus_pos)
			var key_now := Geo.tile_key(geo_now.x, geo_now.y, tile_manager.tile_degrees)
			world_detail.update(world_delta, bus_pos, key_now)
		if atmosphere != null:
			atmosphere.update_camera(cam, -_sun.global_transform.basis.z, _night)
	route.update(delta, bus_pos, bus.speed_kmh, _night)
	if hud != null and hud.minimap != null:
		hud.minimap.update(bus_pos, bus.rotation.y, delta)
	if traffic.wrecks_total != _last_wrecks:
		if _econ != null and _placed:
			_econ.add_collision_damage(1.0)
		if sd != null and bool(sd.get_value("controls", "vibration")):
			Input.vibrate_handheld(55)
	_last_wrecks = traffic.wrecks_total
	if int(Time.get_ticks_msec() / 500) != _bus_tick:
		_bus_tick = int(Time.get_ticks_msec() / 500)
		if AudioServer.get_bus_index("Traffic") >= 0:
			for ch in traffic.get_children():
				var sp = ch.get_node_or_null("Sound")
				if sp != null and sp.bus != "Traffic":
					sp.bus = "Traffic"
	_update_economy(delta, bus_pos)
	if _force_npc > 0 and _manifest_ok:
		_npc_fill_timer -= delta
		if _npc_fill_timer <= 0.0:
			_npc_fill_timer = 0.4
			var want: int = _force_npc - int(traffic._vehicles.size())
			if want > 0 and not _loaded.is_empty():
				traffic.force_spawn(bus_pos, want)
				hud.set_status("%s · NPC %d" % [hud.get_node_or_null("Status").text if hud.get_node_or_null("Status") != null else "", int(traffic._vehicles.size())])
	var fwd: Vector3 = -cam.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() > 0.001:
		hud.set_nav_arrow(route.nav_angle(bus_pos, fwd.normalized()), not route.stops.is_empty())
	_perf_timer += delta
	if _perf_timer >= 0.25:
		_perf_timer = 0.0
		var measured_fps := int(round(1000.0 / maxf(_frame_ms_ema, 1.0)))
		if _perf_visible:
			var drawn := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
			var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
			var mem_mb := float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0
			var stats := {"drawn": drawn, "nodes": nodes, "memory_mb": mem_mb}
			hud.set_performance_readout(measured_fps, _frame_ms_ema, stats)
			_perf_log_timer += 0.25
			if _perf_log_timer >= 2.0:
				_perf_log_timer = 0.0
				print("BD_PERF fps=%d frame_ms=%.1f drawn_objects=%d active_nodes=%d memory_mb=%.1f draw_calls=%d" % [measured_fps, _frame_ms_ema, drawn, nodes, mem_mb, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	_hud_timer += delta
	if _hud_timer >= 0.12:
		_hud_timer = 0.0
		hud.set_speed(bus.speed_kmh, bus.gear_label(), Geo.surface_name(bus.current_surface))
		hud.set_route(route.nav_text(bus_pos), route.pax_text(), route.msg_text())
	_stream_timer += delta
	if _stream_timer >= STREAM_INTERVAL:
		_stream_timer = 0.0
		_update_streaming(false)
func _boot_log_first_frame() -> void:
	await RenderingServer.frame_post_draw
	if not _boot_first_frame_printed:
		_boot_first_frame_printed = true
		print("BD_BOOT first_frame_ms=%.1f" % ((Time.get_ticks_usec() - _boot_start_usec) / 1000.0))


func _near_fuel_station(pos: Vector3) -> bool:
	var stations = route.get("_fuel_stations") if route != null else null
	if stations == null or not (stations is Array):
		return false
	for st in stations:
		if not (st is Dictionary):
			continue
		var sp: Vector3 = st.get("pos", Vector3.ZERO)
		if Vector2(sp.x - pos.x, sp.z - pos.z).length() < 30.0:
			return true
	return false
func _update_economy(delta: float, bus_pos: Vector3) -> void:
	var e = _econ
	if e == null or route == null or not _placed:
		_fuel_mark_ok = false
		return
	var served: int = int(route.served_total)
	if served > _econ_served_seen:
		var paid: int = maxi(0, int(route.money) - _econ_money_seen)
		_econ_money_seen = int(route.money)
		_econ_served_seen = served
		if paid > 0:
			e.add_fare(paid)
	if _fuel_mark_ok:
		var d: float = Vector2(bus_pos.x - _fuel_mark.x, bus_pos.z - _fuel_mark.z).length()
		if d > 0.01 and d < 50.0:
			e.consume(d, bus.engine_load())
			e.add_rough_wear(bus.current_surface, d)
	_fuel_mark = bus_pos
	_fuel_mark_ok = true
	bus.fuel_cut = not e.has_fuel()
	if bus.fuel_cut and e.can_emergency_topup():
		var r: Dictionary = e.emergency_topup()
		if bool(r.get("ok", false)):
			_last_econ_msg = str(r.get("note", ""))
			_econ_msg_timer = 8.0
	if float(e.fuel_l) < float(e.TANK_L) * 0.72 and int(e.money) >= int(e.FUEL_PRICE):
		if _near_fuel_station(bus_pos):
			var rf: Dictionary = e.refuel_at_pump()
			if bool(rf.get("ok", false)):
				_last_econ_msg = str(rf.get("note", ""))
				_econ_msg_timer = 5.0
	if int(route.route_loops) > _econ_loops_seen:
		_econ_loops_seen = int(route.route_loops)
		var sm: Dictionary = e.finish_day()
		if _summary_ui != null:
			_summary_ui.show_summary(sm, e.summary_lines(sm))
	_econ_tick += delta
	_econ_msg_timer = maxf(0.0, _econ_msg_timer - delta)
	if _econ_tick >= 0.5:
		_econ_tick = 0.0
		if _summary_ui != null:
			var line: String = str(e.hud_line())
			if bus.fuel_cut:
				line += "  ·  OUT OF FUEL"
			if _econ_msg_timer > 0.0 and _last_econ_msg != "":
				line += "  ·  " + _last_econ_msg
			_summary_ui.set_line(line)
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_C:
				_on_cycle_camera()
			KEY_R:
				_on_reset_camera()
			KEY_G:
				_on_gear_cycled()
			KEY_Q:
				_on_indicator_changed(-1)
			KEY_E:
				_on_indicator_changed(1)
			KEY_T:
				_on_time_cycled()
			KEY_B:
				_on_door_toggled()
			KEY_K:
				_on_skip_requested()
			KEY_M:
				if map_ui != null and map_ui.visible:
					map_ui.close()
				else:
					_on_map_requested()
			KEY_ESCAPE:
				if map_ui != null and map_ui.visible:
					map_ui.close()
				elif garage_ui != null and garage_ui.visible:
					garage_ui.close()
				elif settings_ui != null and settings_ui.visible:
					settings_ui.close()
			KEY_J:
				_on_bus_type_cycled()
			KEY_F:
				_on_garage_requested()
			KEY_P:
				_on_settings_requested()
func _on_cycle_camera() -> void:
	cam.cycle_view()
func _on_reset_camera() -> void:
	cam.reset_view()
func _on_zoom(step: float) -> void:
	cam.zoom(step)
func _on_gear_cycled() -> void:
	if bus != null:
		bus.cycle_gear()
		hud.set_gear(bus.gear_label())
func _on_bus_type_cycled() -> void:
	if bus == null:
		return
	bus.cycle_bus_type()
	_bus_changed()
func _on_indicator_changed(side: int) -> void:
	if bus == null:
		return
	bus.toggle_indicator(side)
	hud.set_indicator(bus.indicator)
func _on_horn_changed(on: bool) -> void:
	if bus != null:
		bus.set_horn(on)
func _on_door_toggled() -> void:
	_door_open = not _door_open
	if route != null:
		route.door_open = _door_open
	if hud != null:
		hud.set_door(_door_open)
	if sound != null and sound.has_method("play_door_chime"):
		sound.play_door_chime()
func _on_skip_requested() -> void:
	if route != null:
		route.skip_stop()
func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(70000.0, 70000.0)
	var sh := Shader.new()
	sh.code = (
		"shader_type spatial;\nuniform float detail_on = 0.0;\n"
		+ "uniform float simple_mode = 1.0;\n"
		+ "uniform vec3 field_a : source_color = vec3(0.22, 0.34, 0.16);\n"
		+ "uniform vec3 field_b : source_color = vec3(0.36, 0.44, 0.20);\n"
		+ "uniform vec3 field_c : source_color = vec3(0.46, 0.42, 0.22);\n"
		+ "uniform vec3 city_col : source_color = vec3(0.40, 0.38, 0.34);\n"
		+ "uniform vec3 water_col : source_color = vec3(0.13, 0.36, 0.56);\n"
		+ "varying vec3 wpos;\n"
		+ "float hash21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }\n"
		+ "float vnoise(vec2 p) {\n\tvec2 i = floor(p);\n\tvec2 f = fract(p);\n"
		+ "\tf = f * f * (3.0 - 2.0 * f);\n"
		+ "\treturn mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);\n"
		+ "}\nvoid vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }\n"
		+ "void fragment() {\n\tvec2 p = wpos.xz;\n\tif (simple_mode > 0.5) {\n"
		+ "\t\tfloat region = fract(p.x * 0.00073 + p.y * 0.00041);\n"
		+ "\t\tvec3 simple_c = mix(field_a, field_b, smoothstep(0.18, 0.82, region));\n"
		+ "\t\tALBEDO = simple_c;\n\t\tROUGHNESS = 1.0;\n\t\tMETALLIC = 0.0;\n"
		+ "\t\tSPECULAR = 0.0;\n\t\treturn;\n\t}\n"
		+ "\tfloat n1 = vnoise(p * 0.004);\n"
		+ "\tfloat n2 = vnoise(p * 0.013 + 7.0);\n"
		+ "\tfloat n3 = vnoise(p * 0.21 + 3.0);\n"
		+ "\tvec3 c = mix(field_a, field_b, smoothstep(0.33, 0.67, n1));\n"
		+ "\tc = mix(c, field_c, smoothstep(0.55, 0.82, n2) * 0.55);\n"
		+ "\tfloat strips = smoothstep(0.42, 0.50, abs(fract((p.x * 0.9 + p.y * 0.35) * 0.011 + n1 * 0.8) - 0.5));\n"
		+ "\tc = mix(c, c * 0.86, strips * 0.55);\n"
		+ "\tfloat city = smoothstep(0.60, 0.80, vnoise(p * 0.0022 + 19.0));\n"
		+ "\tc = mix(c, city_col * (0.88 + 0.24 * n3), city * 0.88);\n"
		+ "\tfloat w = smoothstep(0.80, 0.88, vnoise(p * 0.0035 + 41.0));\n"
		+ "\tc = mix(c, water_col, w * 0.80);\n\tif (detail_on > 0.5) {\n"
		+ "\t\tfloat d1 = vnoise(p * 2.3);\n"
		+ "\t\tfloat d2 = vnoise(p * 7.0 + 1.3);\n"
		+ "\t\tfloat near_fade = clamp(1.0 - length(wpos - CAMERA_POSITION_WORLD) * 0.016, 0.0, 1.0);\n"
		+ "\t\tc *= 0.88 + 0.24 * (d1 * 0.55 + d2 * 0.45) * near_fade;\n\t}\n"
		+ "\tALBEDO = c;\n\tROUGHNESS = mix(0.95, 0.22, w);\n\tMETALLIC = 0.0;\n"
		+ "\tSPECULAR = mix(0.15, 0.55, w);\n}\n"
	)
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = sh
	_ground_mat.set_shader_parameter("detail_on", 0.0)
	_ground_mat.set_shader_parameter("simple_mode", 1.0)
	plane.material = _ground_mat
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = plane
	mi.position = Vector3(0.0, -0.03, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var plane_shape := WorldBoundaryShape3D.new()
	plane_shape.plane = Plane(Vector3.UP, 0.0)
	cs.shape = plane_shape
	body.position = Vector3(0.0, 0.0, 0.0)
	body.add_child(cs)
	add_child(body)
