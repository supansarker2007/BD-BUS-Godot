extends SceneTree
## Mobile performance regression guards: no default MSAA, compact render budget,
## optional FPS overlay defaults off, and mirror/traffic work is gated.

var checks := 0
var fails := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok:
		print("CHECK21 PASS ", message)
	else:
		fails += 1
		print("CHECK21 FAIL ", message)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var settings_script = load("res://scripts/settings.gd")
	var settings = settings_script.new()
	root.add_child(settings)
	settings.values = settings.default_values()
	var rv: Dictionary = settings.render_values()
	check(bool(settings.get_value("graphics", "show_performance")) == false, "FPS and frame-time readout defaults off")
	check(int(rv["msaa"]) == 0, "default Medium preset disables MSAA")
	check(float(rv["scale_3d"]) <= 0.65, "default Medium preset uses mobile render scale")
	check(int(rv["shadow_atlas"]) <= 1024, "default Medium preset uses compact shadow atlas")
	var mirror_source := FileAccess.get_file_as_string("res://scripts/bus_look.gd")
	check(mirror_source.contains("_mirror_glass_visible_to_driver") and mirror_source.contains("SubViewport.UPDATE_DISABLED"), "mirror viewport is disabled outside visible driver view")
	var main_source := FileAccess.get_file_as_string("res://scripts/main.gd")
	check(main_source.contains("TRAFFIC_STEP := 1.0 / 30.0") and main_source.contains("traffic.update(traffic_delta"), "NPC steering updates at 30 Hz rather than render rate")
	var traffic_source := FileAccess.get_file_as_string("res://scripts/traffic.gd")
	check(traffic_source.contains("_sample_into") and traffic_source.contains("surface_timer"), "NPC path samples are reused and road lookups are throttled")
	var minimap_source := FileAccess.get_file_as_string("res://scripts/minimap.gd")
	check(minimap_source.contains("UPDATE_INTERVAL := 0.10"), "minimap invalidation checks are throttled to 10 Hz")
	var env_source := FileAccess.get_file_as_string("res://scripts/main_env.gd")
	check(env_source.contains("shader_type sky") and env_source.contains("ShaderMaterial.new()"), "sky uses a lightweight gradient shader")
	check(main_source.contains("simple_mode > 0.5"), "ground shader has a cheap Low/Medium path")
	settings.queue_free()
	print("CHECK21 SUMMARY checks=%d pass=%d fails=%d" % [checks, checks - fails, fails])
	quit(1 if fails > 0 else 0)
