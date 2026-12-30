extends Node3D
## Sky, sun, fog, time-of-day presets and bus headlights for BD BUS.
## Base script of main.gd (the game root extends this file).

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

var bus: VehicleBody3D
var hud: CanvasLayer
var traffic: Node3D
var world_detail: Node3D
var scenery: Node3D
var street_detail: Node3D
var route: Node3D
var _env: Environment
var _sky_mat: ShaderMaterial
var _sun: DirectionalLight3D
var _headlights: Array = []
var _tod_index := 0
var _night := 0.0
var _tod_shadow_ok := true
var _fog_base := 0.00030
var atmosphere: CanvasLayer = null
var _ground_mat: ShaderMaterial = null
var _gfx_preset := 0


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
		_sky_mat.set_shader_parameter("top_color", p["sky_top"])
		_sky_mat.set_shader_parameter("horizon_color", p["sky_horizon"])
		_sky_mat.set_shader_parameter("bottom_color", p["ground_bottom"])
		_sky_mat.set_shader_parameter("horizon_curve", float(p["sky_curve"]))
	if _env != null:
		_env.ambient_light_color = p["ambient"]
		_env.ambient_light_energy = float(p["amb_energy"])
		_env.fog_light_color = p["fog_color"]
		_fog_base = float(p["fog_density"])
		_env.fog_density = _fog_base * float(_env.get_meta("fog_mul", 1.0))
		_env.fog_sky_affect = float(p["fog_sky"])
		RenderingServer.set_default_clear_color(p["fog_color"])
	if _sun != null:
		_sun.rotation_degrees = p["sun_rot"]
		_sun.light_color = p["sun_color"]
		_sun.light_energy = float(p["sun_energy"])
		_tod_shadow_ok = bool(p["shadow"])
		_sun.shadow_enabled = _tod_shadow_ok and bool(_env.get_meta("shadow_ok", true))
	# Tell the world parts how dark it is: lit windows, lamp glow, tail lights.
	if world_detail != null:
		world_detail.set_night(_night)
	if scenery != null:
		scenery.set_night(_night)
	if street_detail != null:
		street_detail.set_night(_night)
	if route != null:
		route.set_night(_night)
	if traffic != null:
		traffic._m_tail.emission_energy_multiplier = lerpf(0.7, 2.8, _night)
		traffic._m_light.emission_energy_multiplier = lerpf(1.0, 2.2, _night)
	var hl := float(p["headlights"])
	for l in _headlights:
		l.light_energy = 7.5 * hl
		l.visible = hl > 0.01
	if bus != null and bus.model != null and bus.model._mat.has("headlight"):
		bus.model._mat["headlight"].emission_energy_multiplier = 1.4 + 2.6 * hl
	if atmosphere != null:
		atmosphere.set_night(_night)
	if street_detail != null and street_detail.has_method("set_night"):
		street_detail.set_night(_night)


## Fog density multiplier from the graphics settings (view distance).
func _apply_fog(mul: float) -> void:
	if _env != null:
		_env.fog_density = _fog_base * clampf(mul, 0.4, 2.0)


## Quality settings hook: shadows, glow, colour grade, fog and every v0.14.0
## graphics effect switch (building LOD, trees, ground detail, reflections,
## light shafts, vignette).
func _on_quality_changed(rv: Dictionary) -> void:
	if _env != null:
		_env.set_meta("shadow_ok", bool(rv.get("shadow_on", true)))
	if _sun != null:
		_sun.shadow_enabled = _tod_shadow_ok and bool(rv.get("shadow_on", true))
	var q := int(rv.get("quality", 1))
	_gfx_preset = q
	var glow := int(rv.get("glow", 0))
	if _env != null:
		# Engine glow (HDR bloom). On GL Compatibility this setting is stored
		# and applied where the renderer supports it; the lamp halo and sun
		# flare meshes below are the guaranteed cheap fallback.
		_env.glow_enabled = glow > 0
		_env.glow_intensity = 0.55 if glow > 0 else 0.0
		_env.glow_bloom = 0.12
		_env.glow_hdr_threshold = 1.15
		_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
		_env.adjustment_enabled = int(rv.get("vignette", 0)) > 0
		_env.adjustment_brightness = 1.02
		_env.adjustment_contrast = 1.08
		_env.adjustment_saturation = 1.12
		_env.tonemap_exposure = 1.05
	if atmosphere != null:
		atmosphere.apply_gfx(rv, _night)
	if _ground_mat != null:
		_ground_mat.set_shader_parameter("detail_on", 1.0 if int(rv.get("ground_detail", 0)) > 0 else 0.0)
		_ground_mat.set_shader_parameter("simple_mode", 1.0 if q <= 1 else 0.0)
	if world_detail != null and world_detail.has_method("set_gfx_preset"):
		world_detail.set_gfx_preset(q)
	if scenery != null and scenery.has_method("set_gfx_preset"):
		scenery.set_gfx_preset(q)
	if street_detail != null and street_detail.has_method("set_gfx_preset"):
		street_detail.set_gfx_preset(q)
	if bus != null and bus.model != null and bus.model.has_method("apply_gfx"):
		bus.model.apply_gfx(rv)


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
	# Mobile sky: a single smooth vertical gradient, without the procedural
	# sky's per-pixel sun/atmosphere calculations. The directional light still
	# illuminates the world and supplies the visible sun lighting.
	_sky_mat = ShaderMaterial.new()
	var sky_shader := Shader.new()
	sky_shader.code = "shader_type sky;\nuniform vec3 top_color : source_color = vec3(0.22, 0.44, 0.78);\nuniform vec3 horizon_color : source_color = vec3(0.94, 0.80, 0.62);\nuniform vec3 bottom_color : source_color = vec3(0.24, 0.27, 0.19);\nuniform float horizon_curve = 0.11;\nvoid sky() {\n\tfloat h = clamp(EYEDIR.y, -1.0, 1.0);\n\tfloat upper = smoothstep(-0.10, 0.95, h);\n\tvec3 c = mix(horizon_color, top_color, pow(upper, 1.0 + horizon_curve));\n\tif (h < 0.0) { c = mix(horizon_color, bottom_color, smoothstep(0.0, 0.75, -h)); }\n\tCOLOR = c;\n}\n"
	_sky_mat.shader = sky_shader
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
	# Soft shadow edge and an even light angle (real shadow direction comes
	# from the time-of-day sun rotation).
	_sun.shadow_blur = 1.6
	add_child(_sun)
