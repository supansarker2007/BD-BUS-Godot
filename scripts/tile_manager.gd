extends Node
## Loads BD BUS OpenStreetMap road tiles from the existing BD-BUS GitHub Pages
## map-data folder. Releases: no threads, clear error state, retry with back-off,
## cached tiles in user://map_cache and a bundled fallback start tile so the
## world is never empty.

signal manifest_ready(manifest: Dictionary)
signal tile_ready(key: String, features: Array)
signal tile_replaced(key: String, features: Array)
signal tile_failed(key: String)

const BASE_URL := "https://supansarker2007.github.io/BD-BUS/map-data/"
const CACHE_DIR := "user://map_cache"
const FALLBACK_DIR := "res://assets/fallback"
const OFFLINE_DIR := "res://data/offline_map"
const MAX_ACTIVE_REQUESTS := 4
const MAX_CACHED_FILES := 160
const MANIFEST_TIMEOUT := 12.0
const TILE_TIMEOUT := 30.0
const TILE_TRIES := 3
const RETRY_DELAY := 10.0

var tile_degrees: float = 0.05
var manifest: Dictionary = {}
var failed_tiles: Dictionary = {}

# Counters for tests and the status line.
var net_downloads := 0
var net_requests := 0
var offline_hits := 0
var manifest_net_requests := 0
var cache_hits := 0
var fallback_uses := 0
var net_failures := 0

var _queue: Array = []
var _requested: Dictionary = {}
var _active := 0
var _manifest_tries := 0
var _fallback_keys: Dictionary = {}
var _retry: Dictionary = {}       # key -> {"t": seconds, "fallback": bool}


func _ready() -> void:
	set_process(false)


func start() -> void:
	_ensure_dirs()
	var bundled_manifest := OFFLINE_DIR + "/manifest.json"
	if FileAccess.file_exists(bundled_manifest):
		var bundled = JSON.parse_string(FileAccess.get_file_as_string(bundled_manifest))
		if bundled is Dictionary and bundled.has("tileDegrees"):
			_apply_manifest(bundled)
			return
	var cache_path := CACHE_DIR + "/manifest.json"
	if FileAccess.file_exists(cache_path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(cache_path))
		if parsed is Dictionary and parsed.has("tileDegrees"):
			_apply_manifest(parsed)
			return
	_request_manifest()


func _ensure_dirs() -> void:
	# globalize_path: "user://..." must become a real path first on Android.
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR + "/buildings"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR + "/landcover"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR + "/poi"))


func _apply_manifest(parsed: Dictionary) -> void:
	manifest = parsed
	var td := float(manifest.get("tileDegrees", 0.05))
	if td > 0.001 and td < 1.0:
		tile_degrees = td
	manifest_ready.emit(manifest)


func _request_manifest() -> void:
	_manifest_tries += 1
	manifest_net_requests += 1
	var req := HTTPRequest.new()
	req.name = "ManifestRequest"
	req.timeout = MANIFEST_TIMEOUT
	req.use_threads = false
	add_child(req)
	req.request_completed.connect(_on_manifest_done.bind(req))
	var err := req.request(BASE_URL + "manifest.json")
	if err != OK:
		req.queue_free()
		_manifest_failed()


func _on_manifest_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, req: HTTPRequest) -> void:
	req.queue_free()
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and body.size() > 0:
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if parsed is Dictionary and parsed.has("tileDegrees"):
			var mf := FileAccess.open(CACHE_DIR + "/manifest.json", FileAccess.WRITE)
			if mf != null:
				mf.store_buffer(body)
				mf.close()
			_apply_manifest(parsed)
			return
	_manifest_failed()


func _manifest_failed() -> void:
	# Try once more quickly, then fall back to the built-in grid so the world
	# can still load tiles (and keeps retrying on tile level).
	if _manifest_tries < 2:
		await get_tree().create_timer(2.0).timeout
		_request_manifest()
		return
	_apply_manifest({"tileDegrees": 0.05, "source": "bundled fallback"})


func request_tile(key: String) -> void:
	if _requested.has(key):
		return
	_requested[key] = true
	failed_tiles.erase(key)
	var cache_path := CACHE_DIR + "/" + key + ".json.gz"
	var bundled_path := OFFLINE_DIR + "/tiles/" + key + ".json.gz"
	if FileAccess.file_exists(bundled_path):
		var bundled_text := _gunzip(FileAccess.get_file_as_bytes(bundled_path))
		if bundled_text != "":
			offline_hits += 1
			_deliver(key, bundled_text, false)
			return
	if FileAccess.file_exists(cache_path):
		var raw := FileAccess.get_file_as_bytes(cache_path)
		var text := _gunzip(raw)
		if text != "":
			cache_hits += 1
			_deliver(key, text, false)
			return
	_queue.append({"key": key, "tries": 0, "replace": false})
	_pump()


func _pump() -> void:
	while _active < MAX_ACTIVE_REQUESTS and not _queue.is_empty():
		var item: Dictionary = _queue.pop_front()
		var key := str(item["key"])
		_active += 1
		var req := HTTPRequest.new()
		req.name = "TileRequest_" + key
		req.timeout = TILE_TIMEOUT
		req.use_threads = false
		add_child(req)
		req.request_completed.connect(_on_tile_done.bind(key, req, item))
		net_requests += 1
		var err := req.request(BASE_URL + key + ".json.gz")
		if err != OK:
			_active -= 1
			req.queue_free()
			_net_tile_failed(item)


func _on_tile_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, key: String, req: HTTPRequest, item: Dictionary) -> void:
	req.queue_free()
	_active = maxi(0, _active - 1)
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and body.size() > 0:
		var text := _gunzip(body)
		if text != "":
			net_downloads += 1
			_save_cache(key, body)
			_deliver(key, text, bool(item.get("replace", false)))
			_pump()
			return
	_net_tile_failed(item)
	_pump()


func _net_tile_failed(item: Dictionary) -> void:
	net_failures += 1
	var key := str(item["key"])
	var replace := bool(item.get("replace", false))
	if replace:
		# Real tile retry behind an already shown fallback tile.
		_requested.erase(key)
		_retry[key] = {"t": RETRY_DELAY * 3.0, "fallback": true}
		set_process(true)
		return
	item["tries"] = int(item["tries"]) + 1
	if int(item["tries"]) < TILE_TRIES:
		_queue.append(item)
		return
	_requested.erase(key)
	# All network tries failed: use the bundled fallback tile if there is one,
	# and keep retrying the network tile quietly in the background.
	if _use_fallback(key):
		return
	failed_tiles[key] = true
	_retry[key] = {"t": RETRY_DELAY, "fallback": false}
	set_process(true)
	tile_failed.emit(key)


func _use_fallback(key: String) -> bool:
	var path := FALLBACK_DIR + "/" + key + ".json.gz"
	if not FileAccess.file_exists(path):
		return false
	var text := _gunzip(FileAccess.get_file_as_bytes(path))
	if text == "":
		return false
	var parsed = JSON.parse_string(text)
	if not (parsed is Array):
		return false
	fallback_uses += 1
	_fallback_keys[key] = true
	_retry[key] = {"t": RETRY_DELAY * 2.0, "fallback": true}
	set_process(true)
	tile_ready.emit(key, parsed)
	return true


func _deliver(key: String, text: String, replace: bool) -> void:
	var parsed = JSON.parse_string(text)
	_requested.erase(key)
	if parsed is Array:
		if replace:
			_fallback_keys.erase(key)
			tile_replaced.emit(key, parsed)
		else:
			tile_ready.emit(key, parsed)
	else:
		if replace:
			_retry[key] = {"t": RETRY_DELAY * 3.0, "fallback": true}
			set_process(true)
			return
		_requested.erase(key)
		failed_tiles[key] = true
		_retry[key] = {"t": RETRY_DELAY, "fallback": false}
		set_process(true)
		tile_failed.emit(key)


func _process(delta: float) -> void:
	if _retry.is_empty():
		set_process(false)
		return
	for key in _retry.keys():
		var rec: Dictionary = _retry[key]
		rec["t"] = float(rec["t"]) - delta
		if float(rec["t"]) > 0.0:
			continue
		_retry.erase(key)
		if _retry.is_empty():
			set_process(false)
		if bool(rec.get("fallback", false)):
			# Quietly ask the network again; a real tile replaces the fallback.
			if not _requested.has(key):
				_requested[key] = true
				_queue.append({"key": key, "tries": 0, "replace": true})
				_pump()
		else:
			failed_tiles.erase(key)
			# The scene asks for this tile again on its next streaming tick.


func _gunzip(raw: PackedByteArray) -> String:
	if raw.size() < 2:
		return ""
	var out := raw
	if raw[0] == 0x1f and raw[1] == 0x8b:
		out = raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		if out.is_empty():
			return ""
	return out.get_string_from_utf8()


func _save_cache(key: String, raw: PackedByteArray) -> void:
	var path := CACHE_DIR + "/" + key + ".json.gz"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_buffer(raw)
	f.close()
	_prune_cache()


func _prune_cache() -> void:
	var dir := DirAccess.open(CACHE_DIR)
	if dir == null:
		return
	var files: Array = []
	for name in dir.get_files():
		if name.ends_with(".json.gz"):
			files.append(name)
	if files.size() <= MAX_CACHED_FILES:
		return
	files.sort_custom(func(a, b): return FileAccess.get_modified_time(CACHE_DIR + "/" + a) < FileAccess.get_modified_time(CACHE_DIR + "/" + b))
	var remove_count := files.size() - MAX_CACHED_FILES
	for i in remove_count:
		dir.remove(files[i])
