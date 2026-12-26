extends Node3D
## BD BUS — native Android milestone 1.
## Real OpenStreetMap roads of Bangladesh, loaded per tile from BD-BUS map-data.

const START_LAT := 23.818502
const START_LON := 90.414495
const TILE_RADIUS := 1
const STREAM_INTERVAL := 0.35

var tile_manager: Node
var bus: Node3D
var cam: Camera3D
var hud: CanvasLayer

var _manifest_ok := false
var _start_key := ""
var _placed := false
var _current_tile := Vector2i(-9999, -9999)
var _loaded: Dictionary = {}
var _loading: Dictionary = {}
var _road_total := 0
var _stream_timer := 0.0
var _start_road_name := ""


func _ready() -> void:
	_build_environment()
	_build_ground()

	bus = preload("res://scripts/bus.gd").new()
	bus.name = "Bus"
	add_child(bus)
	bus.place(Geo.geo_to_world(START_LAT, START_LON), 0.0)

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

	tile_manager = preload("res://scripts/tile_manager.gd").new()
	tile_manager.name = "TileManager"
	add_child(tile_manager)
	tile_manager.manifest_ready.connect(_on_manifest)
	tile_manager.tile_ready.connect(_on_tile_ready)
	tile_manager.tile_failed.connect(_on_tile_failed)
	tile_manager.start()


func _on_manifest(_manifest: Dictionary) -> void:
	_manifest_ok = true
	_start_key = Geo.tile_key(START_LAT, START_LON, tile_manager.tile_degrees)
	_update_streaming(true)


func _update_streaming(force: bool) -> void:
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
	for dy in range(-TILE_RADIUS, TILE_RADIUS + 1):
		for dx in range(-TILE_RADIUS, TILE_RADIUS + 1):
			var ty := iy + dy
			var tx := ix + dx
			if ty * td > Geo.NORTH or (ty + 1) * td < Geo.SOUTH or tx * td > Geo.EAST or (tx + 1) * td < Geo.WEST:
				continue
			keys.append({"iy": ty, "ix": tx, "d": dx * dx + dy * dy})
	keys.sort_custom(func(a, b): return a["d"] < b["d"])
	for k in keys:
		var key := "%d_%d" % [k["iy"], k["ix"]]
		if _loaded.has(key) or _loading.has(key) or tile_manager.failed_tiles.has(key):
			continue
		_loading[key] = {"iy": k["iy"], "ix": k["ix"]}
		tile_manager.request_tile(key)
	# Unload tiles that are far behind.
	for key in _loaded.keys():
		var rec: Dictionary = _loaded[key]
		if absi(rec["iy"] - iy) > TILE_RADIUS + 1 or absi(rec["ix"] - ix) > TILE_RADIUS + 1:
			_road_total -= int(rec["roads"])
			rec["node"].queue_free()
			_loaded.erase(key)
	_refresh_status()


func _on_tile_ready(key: String, features: Array) -> void:
	var info: Dictionary = _loading.get(key, {"iy": 0, "ix": 0})
	_loading.erase(key)
	if _loaded.has(key):
		return
	var built: Dictionary = TileBuilder.build(features)
	var node: Node3D = built["node"]
	node.name = "Tile_" + key
	add_child(node)
	_loaded[key] = {"node": node, "roads": int(built["roads"]), "segments": int(built["segments"]), "iy": info["iy"], "ix": info["ix"]}
	_road_total += int(built["roads"])
	if key == _start_key and not _placed:
		var start := _find_start_on_roads(features)
		if not start.is_empty():
			bus.place(start["pos"], start["heading"])
			_start_road_name = str(start["name"])
			_placed = true
			cam.snap()
	_refresh_status()


func _on_tile_failed(_key: String) -> void:
	_loading.erase(_key)
	_refresh_status()


func _refresh_status() -> void:
	if not _manifest_ok:
		return
	if _loaded.is_empty() and _loading.is_empty():
		hud.set_status("BD BUS · No map data yet. First launch needs internet.")
		return
	var text := "BD BUS · Dhaka"
	if _placed and _start_road_name != "":
		text += " · " + _start_road_name
	if _loaded.is_empty():
		text += " · Loading road tiles ..."
	else:
		text += " · %d roads · %d tiles" % [_road_total, _loaded.size()]
		if not _loading.is_empty():
			text += " · loading %d" % _loading.size()
	hud.set_status(text)


## Finds the nearest drivable, real OSM road segment to the start point.
func _find_start_on_roads(features: Array) -> Dictionary:
	var target := Geo.geo_to_world(START_LAT, START_LON)
	var best_score := INF
	var best := {}
	for f in features:
		if not (f is Dictionary):
			continue
		var tags = f.get("tags", {})
		if not (tags is Dictionary):
			continue
		var highway := str(tags.get("highway", ""))
		if not TileBuilder.DRIVABLE.has(highway):
			continue
		if str(tags.get("construction", "")).strip_edges() != "":
			continue
		var geometry: Array = f.get("geometry", [])
		if geometry.size() < 2:
			continue
		var width := Geo.road_width(tags)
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
			var t := clampf(Vector2(target.x - a.x, target.z - a.z).dot(ab) / length_sq, 0.0, 1.0)
			var p := Vector2(a.x + ab.x * t, a.z + ab.y * t)
			var dist := p.distance_to(Vector2(target.x, target.z))
			var score := dist - width * 2.0
			if score < best_score:
				best_score = score
				var dir := ab.normalized()
				best = {
					"pos": Vector3(p.x, 0.0, p.y),
					"heading": atan2(-dir.x, -dir.y),
					"name": str(tags.get("name", highway)),
					"width": width,
				}
	return best


func _process(delta: float) -> void:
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
	bus.input_throttle = clampf(throttle, -1.0, 1.0)
	bus.input_steer = clampf(steer, -1.0, 1.0)
	_stream_timer += delta
	if _stream_timer >= STREAM_INTERVAL:
		_stream_timer = 0.0
		_update_streaming(false)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_C:
				_on_cycle_camera()
			KEY_R:
				_on_reset_camera()


func _on_cycle_camera() -> void:
	cam.cycle_view()


func _on_reset_camera() -> void:
	cam.reset_view()


func _on_zoom(step: float) -> void:
	cam.zoom(step)


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.20, 0.42, 0.80)
	sky_mat.sky_horizon_color = Color(0.74, 0.83, 0.91)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color(0.20, 0.27, 0.16)
	sky_mat.ground_horizon_color = Color(0.74, 0.83, 0.91)
	sky_mat.sun_angle_max = 14.0
	sky_mat.sun_curve = 0.08
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.70, 0.80)
	env.ambient_light_energy = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.81, 0.90)
	env.fog_density = 0.00022
	env.fog_sky_affect = 0.25
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, -32.0, 0.0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 180.0
	add_child(sun)


func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(70000.0, 70000.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.27, 0.34, 0.20)
	mat.roughness = 1.0
	mat.metallic = 0.0
	plane.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = plane
	mi.position = Vector3(0.0, -0.03, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
