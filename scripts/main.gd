extends Node3D
## BD BUS — native Android game on the real OpenStreetMap road map of Bangladesh.
## Loads road tiles on demand from the BD-BUS map-data folder, builds the 3D
## roads and markings, and drives a real bus with raycast wheel physics.

const START_LAT := 23.818502
const START_LON := 90.414495
const TILE_RADIUS := 1
const STREAM_INTERVAL := 0.35
const GROUND_Y := 0.07

## Time-of-day presets. night: 0 = day, 1 = full night; headlights: 0..1.
const TIME_PRESETS := [
	{
		"name": "Afternoon", "sky_top": Color(0.22, 0.44, 0.78), "sky_horizon": Color(0.94, 0.80, 0.62),
		"sky_curve": 0.11, "sky_energy": 1.0, "sun_angle": 12.0,
		"ground_bottom": Color(0.24, 0.27, 0.19), "ground_horizon": Color(0.94, 0.80, 0.62),
		"sun_rot": Vector3(-27.0, -58.0, 0.0), "sun_color": Color(1.0, 0.86, 0.68), "sun_energy": 1.45,
		"ambient": Color(0.66, 0.67, 0.76), "amb_energy": 0.80,
		"fog_color": Color(0.91, 0.80, 0.66), "fog_density": 0.00030, "fog_sky": 0.28,
		"night": 0.0, "shadow": true, "headlights": 0.0,
	},
	{
		"name": "Golden evening", "sky_top": Color(0.18, 0.28, 0.58), "sky_horizon": Color(1.0, 0.56, 0.28),
		"sky_curve": 0.17, "sky_energy": 1.0, "sun_angle": 16.0,
		"ground_bottom": Color(0.22, 0.20, 0.16), "ground_horizon": Color(1.0, 0.60, 0.32),
		"sun_rot": Vector3(-9.0, -72.0, 0.0), "sun_color": Color(1.0, 0.60, 0.30), "sun_energy": 1.15,
		"ambient": Color(0.62, 0.50, 0.50), "amb_energy": 0.64,
		"fog_color": Color(0.98, 0.66, 0.40), "fog_density": 0.00052, "fog_sky": 0.36,
		"night": 0.45, "shadow": true, "headlights": 0.4,
	},
	{
		"name": "Night", "sky_top": Color(0.015, 0.025, 0.06), "sky_horizon": Color(0.09, 0.11, 0.19),
		"sky_curve": 0.09, "sky_energy": 1.0, "sun_angle": 6.0,
		"ground_bottom": Color(0.03, 0.035, 0.05), "ground_horizon": Color(0.10, 0.12, 0.20),
		"sun_rot": Vector3(-52.0, -40.0, 0.0), "sun_color": Color(0.55, 0.64, 0.90), "sun_energy": 0.28,
		"ambient": Color(0.20, 0.24, 0.36), "amb_energy": 0.50,
		"fog_color": Color(0.06, 0.08, 0.14), "fog_density": 0.00060, "fog_sky": 0.20,
		"night": 1.0, "shadow": false, "headlights": 1.0,
	},
]

var tile_manager: Node
var bus: VehicleBody3D
var cam: Camera3D
var hud: CanvasLayer
var road_index: RefCounted
var traffic: Node3D
var world_detail: Node3D
var scenery: Node3D
var sound: Node
var street_detail: Node3D
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _headlights: Array = []
var _tod_index := 0
var _night := 0.0

var _manifest_ok := false
var _start_key := ""
var _placed := false
var _current_tile := Vector2i(-9999, -9999)
var _loaded: Dictionary = {}
var _loading: Dictionary = {}
var _road_total := 0
var _stream_timer := 0.0
var _hud_timer := 0.0
var _start_road_name := ""
var _safe_pos := Vector3.ZERO
var _safe_heading := 0.0
var _safe_timer := 0.0


func _ready() -> void:
	_build_environment()
	_build_ground()

	road_index = preload("res://scripts/road_index.gd").new()

	traffic = preload("res://scripts/traffic.gd").new()
	traffic.name = "Traffic"
	traffic.road_index = road_index
	add_child(traffic)

	world_detail = preload("res://scripts/world_detail.gd").new()
	world_detail.name = "WorldDetail"
	add_child(world_detail)

	scenery = preload("res://scripts/scenery.gd").new()
	scenery.name = "Scenery"
	add_child(scenery)

	bus = preload("res://scripts/bus.gd").new()
	bus.name = "Bus"
	add_child(bus)
	bus.road_index = road_index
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
	hud.gear_cycled.connect(_on_gear_cycled)
	hud.indicator_changed.connect(_on_indicator_changed)
	hud.horn_changed.connect(_on_horn_changed)
	_on_gear_cycled()

	# Procedural sound: engine, tyres, air brake, gear change, impact, city bed.
	sound = preload("res://scripts/sound.gd").new()
	sound.name = "Sound"
	add_child(sound)
	sound.setup(bus)

	# Roadside detail near the bus only: street lamps and signboards.
	street_detail = preload("res://scripts/street_detail.gd").new()
	street_detail.name = "StreetDetail"
	add_child(street_detail)
	_setup_bus_lights()
	hud.time_cycled.connect(_on_time_cycled)
	_apply_time_of_day(0)
	hud.set_time_name(str(TIME_PRESETS[0]["name"]))

	tile_manager = preload("res://scripts/tile_manager.gd").new()
	tile_manager.name = "TileManager"
	add_child(tile_manager)
	tile_manager.manifest_ready.connect(_on_manifest)
	tile_manager.tile_ready.connect(_on_tile_ready)
	tile_manager.tile_failed.connect(_on_tile_failed)
	tile_manager.start()


func _on_manifest(manifest: Dictionary) -> void:
	_manifest_ok = true
	world_detail.on_manifest(manifest)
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
			road_index.remove_tile(key)
			rec["node"].queue_free()
			_loaded.erase(key)
			traffic.remove_tile(key)
			street_detail.remove_tile(key)
	if _manifest_ok:
		world_detail.on_tiles_changed(_loaded.keys())
		scenery.on_tiles_changed(_loaded.keys())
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
	road_index.add_tile(key, features)
	traffic.add_tile(key, features)
	street_detail.add_tile(key, features)
	_loaded[key] = {"node": node, "roads": int(built["roads"]), "segments": int(built["segments"]), "iy": info["iy"], "ix": info["ix"]}
	_road_total += int(built["roads"])
	world_detail.on_tiles_changed(_loaded.keys())
	scenery.on_tiles_changed(_loaded.keys())
	if key == _start_key and not _placed:
		var start := _find_start_on_roads(features)
		if not start.is_empty():
			bus.place(start["pos"], start["heading"])
			_safe_pos = start["pos"]
			_safe_heading = start["heading"]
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
	bus.handbrake_input = hud.handbrake_output or Input.is_key_pressed(KEY_SPACE)
	bus.set_horn(hud.horn_output or Input.is_key_pressed(KEY_H))

	# Keep a safe spot to put the bus back on its wheels if it rolls over.
	_safe_timer += delta
	if _safe_timer > 1.0 and _placed:
		_safe_timer = 0.0
		if not bus.is_flipped() and bus.global_position.y > GROUND_Y - 1.0 and bus.global_position.y < GROUND_Y + 3.0:
			_safe_pos = bus.global_position
			_safe_heading = bus.rotation.y
		if bus.is_flipped() or bus.global_position.y < GROUND_Y - 8.0:
			bus.place(_safe_pos, _safe_heading)
			cam.snap()

	_hud_timer += delta
	if _hud_timer >= 0.12:
		_hud_timer = 0.0
		hud.set_speed(bus.speed_kmh, bus.gear, Geo.surface_name(bus.current_surface))

	_stream_timer += delta
	if _stream_timer >= STREAM_INTERVAL:
		_stream_timer = 0.0
		_update_streaming(false)

	# Living world around the bus: NPC traffic, buildings and scenery.
	var bus_pos: Vector3 = bus.global_position
	traffic.update(delta, bus_pos, bus.linear_velocity)
	scenery.update(bus_pos, _night)
	street_detail.update(delta, bus_pos, _night)
	if _manifest_ok:
		var geo_now := Geo.world_to_lat_lon(bus_pos)
		var key_now := Geo.tile_key(geo_now.x, geo_now.y, tile_manager.tile_degrees)
		world_detail.update(delta, bus_pos, key_now)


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


func _on_cycle_camera() -> void:
	cam.cycle_view()


func _on_reset_camera() -> void:
	cam.reset_view()


func _on_zoom(step: float) -> void:
	cam.zoom(step)


func _on_gear_cycled() -> void:
	if bus != null:
		bus.cycle_gear()
		hud.set_gear(bus.gear)


func _on_indicator_changed(side: int) -> void:
	if bus == null:
		return
	bus.toggle_indicator(side)
	hud.set_indicator(bus.indicator)


func _on_horn_changed(on: bool) -> void:
	if bus != null:
		bus.set_horn(on)


## Cycles warm afternoon -> golden evening -> night.
func _on_time_cycled() -> void:
	_apply_time_of_day((_tod_index + 1) % TIME_PRESETS.size())
	if hud != null:
		hud.set_time_name(str(TIME_PRESETS[_tod_index]["name"]))


func _apply_time_of_day(index: int) -> void:
	_tod_index = clampi(index, 0, TIME_PRESETS.size() - 1)
	var p: Dictionary = TIME_PRESETS[_tod_index]
	_night = float(p["night"])
	if _sky_mat != null:
		_sky_mat.sky_top_color = p["sky_top"]
		_sky_mat.sky_horizon_color = p["sky_horizon"]
		_sky_mat.sky_curve = float(p["sky_curve"])
		_sky_mat.sky_energy_multiplier = float(p["sky_energy"])
		_sky_mat.ground_bottom_color = p["ground_bottom"]
		_sky_mat.ground_horizon_color = p["ground_horizon"]
		_sky_mat.sun_angle_max = float(p["sun_angle"])
		_sky_mat.sun_curve = 0.08
	if _env != null:
		_env.ambient_light_color = p["ambient"]
		_env.ambient_light_energy = float(p["amb_energy"])
		_env.fog_light_color = p["fog_color"]
		_env.fog_density = float(p["fog_density"])
		_env.fog_sky_affect = float(p["fog_sky"])
		RenderingServer.set_default_clear_color(p["fog_color"])
	if _sun != null:
		_sun.rotation_degrees = p["sun_rot"]
		_sun.light_color = p["sun_color"]
		_sun.light_energy = float(p["sun_energy"])
		_sun.shadow_enabled = bool(p["shadow"])
	# Tell the world parts how dark it is: lit windows, lamp glow, tail lights.
	if world_detail != null:
		world_detail.set_night(_night)
	if scenery != null:
		scenery.set_night(_night)
	if street_detail != null:
		street_detail.set_night(_night)
	if traffic != null:
		traffic._m_tail.emission_energy_multiplier = lerpf(0.7, 2.8, _night)
		traffic._m_light.emission_energy_multiplier = lerpf(1.0, 2.2, _night)
	var hl := float(p["headlights"])
	for l in _headlights:
		l.light_energy = 7.5 * hl
		l.visible = hl > 0.01
	if bus != null and bus.model != null and bus.model._mat.has("headlight"):
		bus.model._mat["headlight"].emission_energy_multiplier = 1.4 + 2.6 * hl


## Two spot lights on the bus front for night driving (no shadows: cheap).
func _setup_bus_lights() -> void:
	for x in [-0.86, 0.86]:
		var l := SpotLight3D.new()
		l.name = "Headlight"
		l.position = Vector3(float(x), 1.26, -5.64)
		l.rotation_degrees = Vector3(-7.0, 0.0, 0.0)
		l.spot_range = 52.0
		l.spot_angle = 30.0
		l.spot_attenuation = 1.1
		l.spot_angle_attenuation = 0.8
		l.light_color = Color(1.0, 0.94, 0.80)
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.visible = false
		bus.add_child(l)
		_headlights.append(l)


func _build_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_mat = ProceduralSkyMaterial.new()
	# Gradient sky with a sun disc and a wide horizon haze (values set per preset).
	_sky_mat.sky_top_color = Color(0.22, 0.44, 0.78)
	_sky_mat.sky_horizon_color = Color(0.94, 0.80, 0.62)
	_sky_mat.sky_curve = 0.11
	_sky_mat.ground_bottom_color = Color(0.24, 0.27, 0.19)
	_sky_mat.ground_horizon_color = Color(0.94, 0.80, 0.62)
	_sky_mat.sun_angle_max = 12.0
	_sky_mat.sun_curve = 0.08
	sky.sky_material = _sky_mat
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.66, 0.67, 0.76)
	_env.ambient_light_energy = 0.80
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.91, 0.80, 0.66)
	_env.fog_density = 0.00030
	_env.fog_sky_affect = 0.28
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.rotation_degrees = Vector3(-27.0, -58.0, 0.0)
	_sun.light_energy = 1.45
	_sun.light_color = Color(1.0, 0.86, 0.68)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 190.0
	_sun.shadow_bias = 0.04
	add_child(_sun)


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

	# Physics floor for the bus wheels (just above the road mesh base).
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var plane_shape := WorldBoundaryShape3D.new()
	plane_shape.plane = Plane(Vector3.UP, 0.0)
	cs.shape = plane_shape
	body.position = Vector3(0.0, GROUND_Y, 0.0)
	body.add_child(cs)
	add_child(body)
