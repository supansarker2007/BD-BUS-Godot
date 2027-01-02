extends Node
## BD BUS settings: graphics, sound, controls. Saved in user://settings.cfg,
## applied live to the running game (shadow distance, shadow atlas, MSAA,
## 3D resolution scale, camera far / view distance, FPS limit, audio buses).
## Autoloaded as "Settings" in project.godot.

signal changed

const PATH := "user://settings.cfg"
const QUALITY_NAMES := ["Low", "Medium", "High", "Ultra"]
const FPS_CHOICES := [30, 45, 60, 90, 120]
const SCALE_CHOICES := [0.50, 0.65, 0.75, 0.85, 1.0]
const SCALE_NAMES := ["50 %", "65 %", "75 %", "85 %", "100 %"]
const SHADOW_NAMES := ["Off", "Low", "Medium", "High"]
const VIEW_NAMES := ["Near", "Medium", "Far", "Extreme"]
const AA_NAMES := ["Off", "2x MSAA", "4x MSAA"]
## Render cost per quality preset. Low is for weak phones, Ultra for 8 Gen 3.
const PRESETS := [
	{"scale": 0, "shadow": 1, "view": 0, "aa": 0},   # Low
	{"scale": 1, "shadow": 1, "view": 1, "aa": 0},   # Medium
	{"scale": 3, "shadow": 2, "view": 2, "aa": 0},   # High
	{"scale": 4, "shadow": 3, "view": 3, "aa": 2},   # Ultra
]
const SHADOW_DIST := [0.0, 60.0, 120.0, 200.0]
const SHADOW_ATLAS := [512, 1024, 2048, 4096]
const VIEW_FAR := [800.0, 1700.0, 3500.0, 6000.0]
const MSAA_VALUES := [0, 1, 2]
const TRAFFIC_COUNTS := [4, 8, 12, 16]
## Ultra: more shadow distance and clearer air (lower fog) than High.
const ULTRA_SHADOW_MUL := 1.30
const ULTRA_FOG_MUL := 0.72

## v0.14.0 graphics pass: effect level per quality preset (Low, Medium, High,
## Ultra). Medium is the default: it keeps a 6 Gen 3 phone at 45 fps.
const PRESET_FX := [
	{"building_detail": 1, "trees": 0, "ground_detail": 0, "reflections": 0, "glow": 0, "light_shafts": 0, "vignette": 0, "bus_pbr": 0},
	{"building_detail": 2, "trees": 1, "ground_detail": 1, "reflections": 1, "glow": 1, "light_shafts": 0, "vignette": 1, "bus_pbr": 1},
	{"building_detail": 2, "trees": 2, "ground_detail": 1, "reflections": 1, "glow": 1, "light_shafts": 1, "vignette": 1, "bus_pbr": 1},
	{"building_detail": 2, "trees": 2, "ground_detail": 1, "reflections": 1, "glow": 1, "light_shafts": 1, "vignette": 1, "bus_pbr": 1},
]
const FX_KEYS := ["building_detail", "trees", "ground_detail", "reflections", "glow", "light_shafts", "vignette", "bus_pbr"]
const FX_NAMES := {
	"building_detail": ["Simple", "Medium", "High"],
	"trees": ["Off", "Few", "Many"],
	"ground_detail": ["Off", "On"],
	"reflections": ["Off", "On"],
	"glow": ["Off", "On"],
	"light_shafts": ["Off", "On"],
	"vignette": ["Off", "On"],
	"bus_pbr": ["Off", "On"],
}

const SECTIONS := {
	"graphics": {"quality": 1, "fps_limit": 2, "resolution_scale": 1, "shadow_quality": 1, "view_distance": 1, "anti_aliasing": 0, "show_performance": false, "building_detail": 2, "trees": 1, "ground_detail": 1, "reflections": 1, "glow": 1, "light_shafts": 0, "vignette": 1, "bus_pbr": 1},
	"sound": {"master": 0.85, "engine": 0.90, "environment": 0.80, "traffic": 0.80, "music": 0.50},
	"controls": {"steering_sensitivity": 1.0, "button_layout": 0, "vibration": true, "camera_sensitivity": 1.0, "minimap_heading_up": 0, "minimap_range_m": 600.0},
}

var values: Dictionary = {}
var applied: Dictionary = {}
var _buses_ready := false


func _ready() -> void:
	load_settings()
	_ensure_buses()
	apply_audio()


static func default_values() -> Dictionary:
	var out := {}
	for sec in SECTIONS:
		out[sec] = {}
		for k in SECTIONS[sec]:
			out[sec][k] = SECTIONS[sec][k]
	return out


func load_settings() -> void:
	values = default_values()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for sec in SECTIONS:
			for k in SECTIONS[sec]:
				var v = cfg.get_value(sec, k, values[sec][k])
				if typeof(v) == typeof(SECTIONS[sec][k]) or (SECTIONS[sec][k] is float and (v is float or v is int)):
					values[sec][k] = v
	_sanitize()


func save_settings() -> Error:
	_sanitize()
	var cfg := ConfigFile.new()
	for sec in values:
		for k in values[sec]:
			cfg.set_value(sec, k, values[sec][k])
	return cfg.save(PATH)


func reset_defaults() -> void:
	values = default_values()
	save_settings()
	changed.emit()


func get_value(section: String, key: String):
	return values.get(section, {}).get(key, SECTIONS.get(section, {}).get(key))


func set_value(section: String, key: String, v):
	if not values.has(section) or not values[section].has(key):
		return
	values[section][key] = v
	_sanitize()
	changed.emit()


## Picks a quality preset: it sets the 4 cost values of that preset.
func set_quality(index: int) -> void:
	var q := clampi(index, 0, PRESETS.size() - 1)
	values["graphics"]["quality"] = q
	var p: Dictionary = PRESETS[q]
	values["graphics"]["resolution_scale"] = int(p["scale"])
	values["graphics"]["shadow_quality"] = int(p["shadow"])
	values["graphics"]["view_distance"] = int(p["view"])
	values["graphics"]["anti_aliasing"] = int(p["aa"])
	var fx: Dictionary = PRESET_FX[q]
	for k in FX_KEYS:
		values["graphics"][k] = int(fx[k])
	changed.emit()


func _sanitize() -> void:
	var g: Dictionary = values["graphics"]
	g["quality"] = clampi(int(g["quality"]), 0, QUALITY_NAMES.size() - 1)
	g["fps_limit"] = clampi(int(g["fps_limit"]), 0, FPS_CHOICES.size() - 1)
	g["resolution_scale"] = clampi(int(g["resolution_scale"]), 0, SCALE_CHOICES.size() - 1)
	g["shadow_quality"] = clampi(int(g["shadow_quality"]), 0, SHADOW_NAMES.size() - 1)
	g["view_distance"] = clampi(int(g["view_distance"]), 0, VIEW_NAMES.size() - 1)
	g["anti_aliasing"] = clampi(int(g["anti_aliasing"]), 0, AA_NAMES.size() - 1)
	g["show_performance"] = bool(g.get("show_performance", false))
	for k in FX_KEYS:
		g[k] = clampi(int(g[k]), 0, (FX_NAMES[k] as Array).size() - 1)
	for k in ["master", "engine", "environment", "traffic", "music"]:
		values["sound"][k] = clampf(float(values["sound"][k]), 0.0, 1.0)
	var c: Dictionary = values["controls"]
	c["steering_sensitivity"] = clampf(float(c["steering_sensitivity"]), 0.4, 2.0)
	c["button_layout"] = clampi(int(c["button_layout"]), 0, 1)
	c["vibration"] = bool(c["vibration"])
	c["camera_sensitivity"] = clampf(float(c["camera_sensitivity"]), 0.3, 2.5)
	c["minimap_heading_up"] = clampi(int(c["minimap_heading_up"]), 0, 1)
	c["minimap_range_m"] = clampf(float(c.get("minimap_range_m", 600.0)), 300.0, 1500.0)


## Render values the current settings ask for (what apply() will set).
func render_values() -> Dictionary:
	var g: Dictionary = values["graphics"]
	var q := int(g["quality"])
	var sh := int(g["shadow_quality"])
	var vd := int(g["view_distance"])
	var sc := int(g["resolution_scale"])
	var aa := int(g["anti_aliasing"])
	var shadow_on := sh > 0
	var shadow_dist := float(SHADOW_DIST[sh])
	if q == 3:
		shadow_dist *= ULTRA_SHADOW_MUL
	var fog_mul := 1.0
	if q == 2:
		fog_mul = 0.86
	elif q == 3:
		fog_mul = ULTRA_FOG_MUL
	return {
		"fps_limit": int(FPS_CHOICES[int(g["fps_limit"])]),
		"show_performance": bool(g["show_performance"]),
		"msaa": int(MSAA_VALUES[aa]),
		"scale_3d": float(SCALE_CHOICES[sc]),
		"shadow_on": shadow_on,
		"shadow_atlas": int(SHADOW_ATLAS[sh]) if shadow_on else 0,
		"shadow_dist": shadow_dist,
		"cam_far": float(VIEW_FAR[vd]),
		"fog_mul": fog_mul,
		"quality": q,
		"building_detail": int(g["building_detail"]),
		"trees": int(g["trees"]),
		"ground_detail": int(g["ground_detail"]),
		"reflections": int(g["reflections"]),
		"glow": int(g["glow"]),
		"light_shafts": int(g["light_shafts"]),
		"vignette": int(g["vignette"]),
		"bus_pbr": int(g["bus_pbr"]),
	}


## Applies settings to the running game (root Node3D with _sun, cam, _env).
func apply(game) -> Dictionary:
	var rv := render_values()
	Engine.max_fps = int(rv["fps_limit"])
	if is_inside_tree():
		var vp := get_viewport()
		if vp != null:
			vp.msaa_3d = int(rv["msaa"]) as Viewport.MSAA
			vp.scaling_3d_scale = float(rv["scale_3d"])
	if game != null:
		var sun = game.get("_sun")
		if sun != null:
			var tod_ok := true
			var tk = game.get("_tod_shadow_ok")
			if tk != null:
				tod_ok = bool(tk)
			sun.shadow_enabled = bool(rv["shadow_on"]) and tod_ok
			sun.directional_shadow_max_distance = maxf(20.0, float(rv["shadow_dist"]))
			if float(rv["shadow_dist"]) <= 70.0:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			else:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		if bool(rv["shadow_on"]):
			RenderingServer.directional_shadow_atlas_set_size(int(rv["shadow_atlas"]), true)
		var cam = game.get("cam")
		if cam != null:
			cam.far = float(rv["cam_far"])
		var traffic = game.get("traffic")
		if traffic != null and traffic.has_method("set_max_npc"):
			traffic.set_max_npc(int(TRAFFIC_COUNTS[clampi(int(rv["quality"]), 0, TRAFFIC_COUNTS.size() - 1)]))
		var env = game.get("_env")
		if env != null:
			env.set_meta("fog_mul", float(rv["fog_mul"]))
		if game.has_method("_apply_fog"):
			game._apply_fog(float(rv["fog_mul"]))
		if game.has_method("_on_quality_changed"):
			game._on_quality_changed(rv)
	applied = rv
	apply_audio()
	return rv


# ------------------------------------------------------------------ audio

func _ensure_buses() -> void:
	if _buses_ready:
		return
	_buses_ready = true
	for bus_name in ["Engine", "Environment", "Traffic", "Music"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func apply_audio() -> void:
	_ensure_buses()
	var s: Dictionary = values["sound"]
	AudioServer.set_bus_volume_db(0, _db(float(s["master"])))
	AudioServer.set_bus_mute(0, float(s["master"]) <= 0.001)
	for pair in [["Engine", "engine"], ["Environment", "environment"], ["Traffic", "traffic"], ["Music", "music"]]:
		var idx := AudioServer.get_bus_index(str(pair[0]))
		if idx >= 0:
			var v := float(s[pair[1]])
			AudioServer.set_bus_volume_db(idx, _db(v))
			AudioServer.set_bus_mute(idx, v <= 0.001)


static func _db(linear: float) -> float:
	if linear <= 0.001:
		return -80.0
	return linear_to_db(linear)
