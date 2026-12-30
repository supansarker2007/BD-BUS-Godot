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
	manager.queue_free()
	print("CHECK20 SUMMARY checks=%d pass=%d fails=%d" % [checks, checks - fails, fails])
	quit(1 if fails > 0 else 0)
