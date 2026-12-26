extends Node
## Loads BD BUS OpenStreetMap road tiles on demand from the existing
## BD-BUS GitHub Pages map-data folder. Downloaded tiles are kept in
## user://map_cache so later launches work without internet.

signal manifest_ready(manifest: Dictionary)
signal tile_ready(key: String, features: Array)
signal tile_failed(key: String)

const BASE_URL := "https://supansarker2007.github.io/BD-BUS/map-data/"
const CACHE_DIR := "user://map_cache"
const FALLBACK_DIR := "res://assets/fallback"
const MAX_ACTIVE_REQUESTS := 3
const MAX_CACHED_FILES := 160

var tile_degrees: float = 0.05
var manifest: Dictionary = {}
var failed_tiles: Dictionary = {}

var _queue: Array = []
var _requested: Dictionary = {}
var _active: int = 0


func start() -> void:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	# Use the cached manifest first so buildings and tiles work offline too.
	var cache_path := CACHE_DIR + "/manifest.json"
	if FileAccess.file_exists(cache_path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(cache_path))
		if parsed is Dictionary and parsed.has("tileDegrees"):
			manifest = parsed
			var td0 := float(manifest["tileDegrees"])
			if td0 > 0.001 and td0 < 1.0:
				tile_degrees = td0
			manifest_ready.emit(manifest)
			return
	_request_manifest()


func _request_manifest() -> void:
	var req := HTTPRequest.new()
	req.timeout = 20.0
	add_child(req)
	req.request_completed.connect(_on_manifest_done.bind(req))
	var err := req.request(BASE_URL + "manifest.json")
	if err != OK:
		req.queue_free()
		_use_fallback_manifest()


func _on_manifest_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, req: HTTPRequest) -> void:
	req.queue_free()
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if parsed is Dictionary:
			manifest = parsed
			var mf := FileAccess.open(CACHE_DIR + "/manifest.json", FileAccess.WRITE)
			if mf != null:
				mf.store_buffer(body)
				mf.close()
			if manifest.has("tileDegrees"):
				var td := float(manifest["tileDegrees"])
				if td > 0.001 and td < 1.0:
					tile_degrees = td
			manifest_ready.emit(manifest)
			return
	_use_fallback_manifest()


func _use_fallback_manifest() -> void:
	manifest = {"tileDegrees": 0.05, "source": "bundled fallback"}
	tile_degrees = 0.05
	manifest_ready.emit(manifest)


func request_tile(key: String) -> void:
	if _requested.has(key):
		return
	_requested[key] = true
	failed_tiles.erase(key)
	var cache_path := CACHE_DIR + "/" + key + ".json.gz"
	if FileAccess.file_exists(cache_path):
		var raw := FileAccess.get_file_as_bytes(cache_path)
		var text := _gunzip(raw)
		if text != "":
			_deliver(key, text)
			return
	_queue.append(key)
	_pump()


func _pump() -> void:
	while _active < MAX_ACTIVE_REQUESTS and not _queue.is_empty():
		var key: String = _queue.pop_front()
		_active += 1
		var req := HTTPRequest.new()
		req.timeout = 25.0
		add_child(req)
		req.request_completed.connect(_on_tile_done.bind(key, req))
		var err := req.request(BASE_URL + key + ".json.gz")
		if err != OK:
			_active -= 1
			req.queue_free()
			_tile_failed(key)


func _on_tile_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, key: String, req: HTTPRequest) -> void:
	req.queue_free()
	_active = maxi(0, _active - 1)
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and body.size() > 0:
		var text := _gunzip(body)
		if text != "":
			_save_cache(key, body)
			_deliver(key, text)
			_pump()
			return
	_tile_failed(key)
	_pump()


func _tile_failed(key: String) -> void:
	# Offline first launch: try the small bundled fallback tile, if any.
	var fallback_path := FALLBACK_DIR + "/" + key + ".json.gz"
	if FileAccess.file_exists(fallback_path):
		var raw := FileAccess.get_file_as_bytes(fallback_path)
		var text := _gunzip(raw)
		if text != "":
			_deliver(key, text)
			return
	_requested.erase(key)
	failed_tiles[key] = true
	tile_failed.emit(key)


func _deliver(key: String, text: String) -> void:
	var parsed = JSON.parse_string(text)
	_requested.erase(key)
	if parsed is Array:
		tile_ready.emit(key, parsed)
	else:
		failed_tiles[key] = true
		tile_failed.emit(key)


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
