extends SceneTree
## Confirms a real road tile and manifest are served from bundled APK resources without HTTP.

var checks := 0
var fails := 0
var received: Array = []

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok:
		print("CHECK20 PASS ", message)
	else:
		fails += 1
		print("CHECK20 FAIL ", message)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var manager = load("res://scripts/tile_manager.gd").new()
	root.add_child(manager)
	manager.tile_ready.connect(func(key: String, features: Array): received.append({"key": key, "count": features.size()}))
	manager.start()
	await process_frame
	check(manager.manifest.has("tileDegrees") and manager.manifest_net_requests == 0, "manifest loaded from bundled res:// data without any HTTP request")
	check(FileAccess.file_exists("res://data/offline_map/tiles/476_1808.json.gz"), "real Dhaka road tile is bundled in APK resources")
	manager.request_tile("476_1808")
	await process_frame
	check(received.size() == 1 and received[0]["key"] == "476_1808" and int(received[0]["count"]) > 0, "bundled real road tile delivered from local gzip file")
	check(manager.offline_hits == 1 and manager.net_requests == 0 and manager.net_downloads == 0 and manager.net_failures == 0 and manager.manifest_net_requests == 0, "bundled manifest and tile served with zero network requests")
	var settings_script = load("res://scripts/settings.gd")
	var settings = settings_script.new()
	root.add_child(settings)
	settings.values = settings.default_values()
	var rv: Dictionary = settings.render_values()
	check(not bool(settings.get_value("graphics", "show_performance")), "FPS readout defaults off")
	check(int(rv["fps_limit"]) == 60, "default frame cap is 60 FPS")
	check(int(rv["msaa"]) == 0 and float(rv["scale_3d"]) <= 0.65, "Medium preset uses no MSAA and 65% or lower render scale")
	check(int(rv["shadow_atlas"]) <= 1024, "Medium preset uses a compact shadow atlas")
	var mirror_source := FileAccess.get_file_as_string("res://scripts/bus_look.gd")
	check(mirror_source.contains("_mirror_glass_visible_to_driver") and mirror_source.contains("SubViewport.UPDATE_DISABLED"), "mirror viewport is disabled outside visible driver view")
	var main_source := FileAccess.get_file_as_string("res://scripts/main.gd")
	check(main_source.contains("TRAFFIC_STEP := 1.0 / 30.0") and main_source.contains("traffic.update(traffic_delta"), "NPC steering updates at 30 Hz")
	check(main_source.contains("WORLD_STEP := 0.10"), "scenery and building update pumps are throttled to 10 Hz")
	check(main_source.contains("simple_mode > 0.5") and main_source.contains("BD_BOOT first_frame_ms"), "cheap ground shader path and boot timing are present")
	var traffic_source := FileAccess.get_file_as_string("res://scripts/traffic.gd")
	check(traffic_source.contains("_sample_into") and traffic_source.contains("surface_timer"), "NPC path samples are reused and road lookups are throttled")
	var minimap_source := FileAccess.get_file_as_string("res://scripts/minimap.gd")
	check(minimap_source.contains("UPDATE_INTERVAL := 0.10"), "minimap invalidation checks are throttled")
	var env_source := FileAccess.get_file_as_string("res://scripts/main_env.gd")
	check(env_source.contains("shader_type sky"), "sky uses a lightweight gradient shader")
	settings.queue_free()
	manager.queue_free()
	print("CHECK20 SUMMARY checks=%d pass=%d fails=%d" % [checks, checks - fails, fails])
	quit(1 if fails > 0 else 0)
