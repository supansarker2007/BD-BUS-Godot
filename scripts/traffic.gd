extends Node3D
const Models = preload("res://scripts/traffic_models.gd")
const NpcVehicle = preload("res://scripts/npc_vehicle.gd")
const MAX_NPC := 25
const SPAWN_MIN := 45.0
const SPAWN_MAX := 175.0
const DESPAWN_DIST := 300.0
const SPAWN_INTERVAL := 1.2
const SPAWN_CELL := 64.0
const STOP_DECEL := 3.0
const PLAYER_GAP := 7.0
const VEHICLE_GAP := 6.0
const BUS_HALF_LEN := 5.25
const BUS_HALF_W := 1.25
const WRECK_TIME := 2.6
const COOL_TIME := 2.5
const BEND_ACCEL := 2.4
const BEND_LOOK := 12.0
const BARRIER_MARGIN := 0.30
const SOUND_RANGE := 55.0
const ROAD_KINDS := {
	"motorway": true, "trunk": true, "primary": true, "secondary": true, "tertiary": true,
	"motorway_link": true, "trunk_link": true, "primary_link": true, "secondary_link": true, "tertiary_link": true,
	"unclassified": true, "residential": true, "living_street": true, "road": true,
}
const KIND_WEIGHT := [["car", 36], ["cng", 20], ["rickshaw", 18], ["motorcycle", 14], ["minibus", 7], ["truck", 5]]
const KIND_HEIGHT := {"car": 1.45, "minibus": 2.35, "truck": 2.6, "cng": 1.85, "motorcycle": 1.65, "rickshaw": 2.0}
var road_index: RefCounted = null
var _ways: Array = []
var _way_tile: Dictionary = {}
var _adj: Dictionary = {}
var _cells: Dictionary = {}
var _by_tile: Dictionary = {}
var _vehicles: Array = []
var _pool_free: Dictionary = {}
var _pool_created := 0
var _spawn_timer := 0.4
var _rng := RandomNumberGenerator.new()
var wrecks_total := 0
var spawns_total := 0
var max_npc := 10
var _signals: Array = []
var _signal_tile: Dictionary = {}
var bus_push := Vector3.ZERO
func set_max_npc(n: int) -> void:
	max_npc = clampi(n, 1, MAX_NPC)
var _m_tail: StandardMaterial3D
var _m_light: StandardMaterial3D
func _ready() -> void:
	_rng.seed = 20261227
	_m_tail = StandardMaterial3D.new()
	_m_tail.albedo_color = Color(0.70, 0.07, 0.06)
	_m_tail.emission_enabled = true
	_m_tail.emission = Color(0.9, 0.08, 0.05)
	_m_tail.emission_energy_multiplier = 0.7
	_m_light = StandardMaterial3D.new()
	_m_light.albedo_color = Color(0.98, 0.94, 0.78)
	_m_light.emission_enabled = true
	_m_light.emission = Color(1.0, 0.9, 0.65)
	_m_light.emission_energy_multiplier = 1.0
func _node_key(x: float, z: float) -> String:
	return "%d_%d" % [int(round(x * 5.0)), int(round(z * 5.0))]
func add_tile(key: String, features: Array, context_features: Array = [], profiles_override = null) -> void:
	var bridge_profiles: Dictionary = profiles_override if profiles_override is Dictionary else RoadShape.bridge_profiles(features, context_features)
	if _by_tile.has(key):
		remove_tile(key)
	var ids: Array = []
	for feature_index in features.size():
		_add_feature(key, features, feature_index, bridge_profiles, ids)
	_by_tile[key] = ids


func add_tile_async(key: String, features: Array, context_features: Array, profiles_override, tree: SceneTree, budget_usec: int = 6000) -> void:
	var bridge_profiles: Dictionary = profiles_override if profiles_override is Dictionary else RoadShape.bridge_profiles(features, context_features)
	if _by_tile.has(key):
		remove_tile(key)
	var ids: Array = []
	var slice_start := Time.get_ticks_usec()
	for feature_index in features.size():
		_add_feature(key, features, feature_index, bridge_profiles, ids)
		if Time.get_ticks_usec() - slice_start > budget_usec:
			await tree.process_frame
			slice_start = Time.get_ticks_usec()
	_by_tile[key] = ids


func _add_feature(key: String, features: Array, feature_index: int, bridge_profiles: Dictionary, ids: Array) -> void:
	var f = features[feature_index]
	if not (f is Dictionary):
		return
	var tags = f.get("tags", {})
	if not (tags is Dictionary):
		return
	var highway := str(tags.get("highway", ""))
	if highway == "traffic_signals" or highway == "stop":
		var sg = f.get("geometry", [])
		if sg is Array and sg.size() >= 1 and sg[0] is Dictionary:
			var sp := Geo.geo_to_world(float(sg[0].get("lat", 0.0)), float(sg[0].get("lon", 0.0)))
			_signals.append({"x": sp.x, "z": sp.z, "tile": key})
			_signal_tile[key] = int(_signal_tile.get(key, 0)) + 1
		return
	if not ROAD_KINDS.has(highway):
		return
	if str(tags.get("construction", "")).strip_edges() != "":
		return
	if str(tags.get("motor_vehicle", "")).strip_edges().to_lower() == "no":
		return
	var geometry: Array = f.get("geometry", [])
	if geometry.size() < 2:
		return
	var surface := Geo.classify_surface(tags)
	var half := Geo.road_width(tags) * 0.5
	var oneway_txt := str(tags.get("oneway", "")).strip_edges().to_lower()
	var is_oneway := oneway_txt == "yes" or oneway_txt == "1" or oneway_txt == "true" or str(tags.get("junction", "")).strip_edges().to_lower() == "roundabout"
	var reverse_only := oneway_txt == "-1"
	var pts := PackedVector3Array()
	var is_b := RoadShape.is_bridge(tags)
	if is_b:
		var profile: Dictionary = bridge_profiles.get(feature_index, {})
		if profile.is_empty():
			return
		pts = profile["pts"]
		half = RoadShape.tight_bend_half(pts, half)
	else:
		pts = RoadShape.ground_road(geometry)
	if pts.size() < 2:
		return
	var hs := absi(hash("%s|%d|%d" % [highway, int(pts[0].x * 0.1), int(pts[0].z * 0.1)]))
	for i in pts.size():
		if is_b and (i == 0 or i == pts.size() - 1):
			continue
		pts[i].y += RoadShape.surface_bump(pts[i].x, pts[i].z, hs)
	var g0 = geometry[0]
	var g1 = geometry[geometry.size() - 1]
	if not (g0 is Dictionary) or not (g1 is Dictionary):
		return
	var a := Geo.geo_to_world(float(g0.get("lat", 0.0)), float(g0.get("lon", 0.0)))
	var b := Geo.geo_to_world(float(g1.get("lat", 0.0)), float(g1.get("lon", 0.0)))
	if reverse_only:
		pts.reverse()
		var tx := a
		a = b
		b = tx
		is_oneway = true
	var cum := PackedFloat32Array()
	cum.resize(pts.size())
	cum[0] = 0.0
	for i in range(1, pts.size()):
		cum[i] = cum[i - 1] + Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length()
	var length: float = cum[cum.size() - 1]
	if length < 1.0:
		return
	var id := _ways.size()
	var way := {
		"id": id, "tile": key, "pts": pts, "cum": cum, "length": length, "half": half,
		"surface": surface, "oneway": is_oneway, "bridge": is_b,
		"skey": _node_key(a.x, a.z), "ekey": _node_key(b.x, b.z),
	}
	_ways.append(way)
	ids.append(id)
	var cminx := int(floor(minf(a.x, b.x) / SPAWN_CELL)) - 1
	var cmaxx := int(floor(maxf(a.x, b.x) / SPAWN_CELL)) + 1
	var cminz := int(floor(minf(a.z, b.z) / SPAWN_CELL)) - 1
	var cmaxz := int(floor(maxf(a.z, b.z) / SPAWN_CELL)) + 1
	for cz_i in range(cminz, cmaxz + 1):
		for cx_i in range(cminx, cmaxx + 1):
			var ck := Vector2i(cx_i, cz_i)
			if not _cells.has(ck):
				_cells[ck] = []
			_cells[ck].append(id)
	var ka: String = way["skey"]
	var kb: String = way["ekey"]
	if not _adj.has(ka):
		_adj[ka] = []
	_adj[ka].append([id, 1])
	if not is_oneway:
		if not _adj.has(kb):
			_adj[kb] = []
		_adj[kb].append([id, -1])



func remove_tile(key: String) -> void:
	var keep_sig: Array = []
	for sg in _signals:
		if str(sg["tile"]) != key:
			keep_sig.append(sg)
	_signals = keep_sig
	_signal_tile.erase(key)
	if not _by_tile.has(key):
		return
	var ids: Array = _by_tile[key]
	for v in _vehicles.duplicate():
		if ids.has(int(v["way"])):
			_remove_vehicle(v)
	for id in ids:
		var way: Dictionary = _ways[id]
		if str(way["tile"]) == "":
			continue
		_remove_adj(str(way["skey"]), id)
		_remove_adj(str(way["ekey"]), id)
		var pts: PackedVector3Array = way["pts"]
		var minx := INF
		var maxx := -INF
		var minz := INF
		var maxz := -INF
		for p in pts:
			minx = minf(minx, p.x)
			maxx = maxf(maxx, p.x)
			minz = minf(minz, p.z)
			maxz = maxf(maxz, p.z)
		for cz_i in range(int(floor(minz / SPAWN_CELL)) - 1, int(floor(maxz / SPAWN_CELL)) + 2):
			for cx_i in range(int(floor(minx / SPAWN_CELL)) - 1, int(floor(maxx / SPAWN_CELL)) + 2):
				var ck := Vector2i(cx_i, cz_i)
				if _cells.has(ck):
					var keep: Array = []
					for ce in _cells[ck]:
						if int(ce) != id and str(_ways[int(ce)]["tile"]) != "":
							keep.append(ce)
					if keep.is_empty():
						_cells.erase(ck)
					else:
						_cells[ck] = keep
		way["tile"] = ""
	_by_tile.erase(key)
func _remove_adj(node_key: String, way_id: int) -> void:
	if not _adj.has(node_key):
		return
	var keep: Array = []
	for item in _adj[node_key]:
		if int(item[0]) != way_id:
			keep.append(item)
	_adj[node_key] = keep
func _sample(way: Dictionary, dir: int, s: float, lateral: float) -> Dictionary:
	var out: Dictionary = {}
	_sample_into(way, dir, s, lateral, out)
	return out


func _sample_into(way: Dictionary, dir: int, s: float, lateral: float, out: Dictionary) -> void:
	var pts: PackedVector3Array = way["pts"]
	var cum: PackedFloat32Array = way["cum"]
	var total: float = float(way["length"])
	var n := pts.size()
	s = clampf(s, 0.0, total)
	var lo := 0
	var hi := n - 2
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if cum[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	var seg_len: float = cum[lo + 1] - cum[lo]
	var t := 0.0 if seg_len < 0.0001 else clampf((s - cum[lo]) / seg_len, 0.0, 1.0)
	var a := pts[lo]
	var b := pts[lo + 1]
	var px := a.x + (b.x - a.x) * t
	var py := a.y + (b.y - a.y) * t
	var pz := a.z + (b.z - a.z) * t
	var inv := 1.0 / maxf(seg_len, 0.0001)
	var dx := (b.x - a.x) * inv
	var dz := (b.z - a.z) * inv
	var dy := (b.y - a.y) * inv
	if dir < 0:
		dx = -dx
		dz = -dz
		dy = -dy
	var lx := dz
	var lz := -dx
	out["x"] = px + lx * lateral
	out["y"] = py
	out["z"] = pz + lz * lateral
	out["dx"] = dx
	out["dz"] = dz
	out["pitch"] = atan2(dy, 1.0)

func _end_key(way: Dictionary, dir: int) -> String:
	return str(way["ekey"]) if dir > 0 else str(way["skey"])
func _travel_dir(way: Dictionary, dir: int) -> Vector2:
	var pts: PackedVector3Array = way["pts"]
	var n := pts.size()
	var a := pts[0]
	var b := pts[1]
	if dir < 0:
		a = pts[n - 1]
		b = pts[n - 2]
	var d := Vector2(b.x - a.x, b.z - a.z)
	if d.length() < 0.0001:
		return Vector2(0.0, -1.0)
	return d.normalized()
func _lane_offset(way: Dictionary, kind: String) -> float:
	var hw: float = float(Models.SPEC[kind]["hw"])
	var half: float = float(way["half"])
	var room := maxf(0.0, half - hw - BARRIER_MARGIN)
	if bool(way["oneway"]):
		return minf(half * 0.30, room)
	return minf(half * 0.5, room)
func _room(way: Dictionary, kind: String) -> float:
	var hw: float = float(Models.SPEC[kind]["hw"])
	return maxf(0.0, float(way["half"]) - hw - BARRIER_MARGIN)
func _on_screen(v: Dictionary) -> bool:
	var c3: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if c3 == null:
		return false
	return c3.is_position_in_frustum(Vector3(float(v["x"]), float(v["y"]) + 1.2, float(v["z"])))
func update(delta: float, player_pos: Vector3, player_vel: Vector3) -> void:
	var dt := minf(delta, 0.1)
	bus_push = Vector3.ZERO
	for v in _vehicles:
		if float(v.get("cool", 0.0)) > 0.0:
			v["cool"] = float(v["cool"]) - dt
		_check_bus_hit(v, player_pos, player_vel)
	for v in _vehicles:
		_move_vehicle(v, dt, player_pos)
	for v in _vehicles:
		var nn: VehicleBody3D = v["node"]
		var lp: Vector3 = nn.global_position
		var lv2: Vector3 = nn.linear_velocity
		if not (is_finite(lp.x) and is_finite(lp.y) and is_finite(lp.z) and is_finite(lv2.x) and is_finite(lv2.y) and is_finite(lv2.z)):
			nn.place_body(Vector3(float(v["x"]), float(v["y"]), float(v["z"])), float(v["yaw"]))
	# Iterate backwards so removals do not require a copied Array.
	for i in range(_vehicles.size() - 1, -1, -1):
		var v: Dictionary = _vehicles[i]
		var dx: float = float(v["x"]) - player_pos.x
		var dz: float = float(v["z"]) - player_pos.z
		if dx * dx + dz * dz > DESPAWN_DIST * DESPAWN_DIST and not _on_screen(v):
			_remove_vehicle(v)
	_spawn_timer -= dt
	if _spawn_timer <= 0.0:
		_spawn_timer = SPAWN_INTERVAL * clampf(10.0 / float(maxi(10, max_npc)), 0.35, 1.0)
		if _vehicles.size() < max_npc:
			_spawn_one(player_pos, false)
func vehicle_count() -> int:
	return _vehicles.size()
func way_count() -> int:
	return _ways.size()
func pool_created() -> int:
	return _pool_created
func force_spawn(player_pos: Vector3, count: int) -> int:
	var made := 0
	var tries := 0
	while made < count and tries < count * 8 and _vehicles.size() < MAX_NPC:
		tries += 1
		var before := _vehicles.size()
		_spawn_one(player_pos, true)
		if _vehicles.size() > before:
			made += 1
	return made
func _pick_kind() -> String:
	var total := 0
	for kw in KIND_WEIGHT:
		total += int(kw[1])
	var roll := _rng.randi_range(0, total - 1)
	for kw in KIND_WEIGHT:
		roll -= int(kw[1])
		if roll < 0:
			return str(kw[0])
	return "car"
func _spawn_one(player_pos: Vector3, relaxed: bool = false) -> void:
	if _cells.is_empty():
		return
	var pcx := int(floor(player_pos.x / SPAWN_CELL))
	var pcz := int(floor(player_pos.z / SPAWN_CELL))
	var reach := int(ceil(SPAWN_MAX / SPAWN_CELL)) + 1
	for attempt in 60:
		var ck := Vector2i(pcx + _rng.randi_range(-reach, reach), pcz + _rng.randi_range(-reach, reach))
		if not _cells.has(ck):
			continue
		var ids: Array = _cells[ck]
		if ids.is_empty():
			continue
		for pick_i in 3:
			var wid: int = int(ids[_rng.randi_range(0, ids.size() - 1)])
			var way: Dictionary = _ways[wid]
			if str(way["tile"]) == "":
				continue
			var wlen: float = float(way["length"])
			if wlen < 8.0:
				continue
			var kind := _pick_kind()
			var dir := 1
			if not bool(way["oneway"]) and _rng.randf() < 0.5:
				dir = -1
			var s := _rng.randf_range(2.0, maxf(2.5, wlen - 4.0))
			var lane := _lane_offset(way, kind)
			var pos := _sample(way, dir, s, lane)
			var dx: float = float(pos["x"]) - player_pos.x
			var dz: float = float(pos["z"]) - player_pos.z
			var dist := sqrt(dx * dx + dz * dz)
			if not relaxed and (dist < SPAWN_MIN or dist > SPAWN_MAX):
				continue
			if relaxed and dist < 10.0:
				continue
			var free := true
			for v in _vehicles:
				var vx: float = float(v["x"]) - float(pos["x"])
				var vz: float = float(v["z"]) - float(pos["z"])
				if vx * vx + vz * vz < 14.0 * 14.0:
					free = false
					break
			if not free:
				continue
			var rec := _acquire_node(kind)
			if rec.is_empty():
				return
			var v := {
				"kind": kind, "node": rec["node"], "wheels": rec["wheels"], "body": rec["body"], "sound": rec["sound"],
				"way": wid, "dir": dir, "s": s, "speed": 4.0, "lane": lane, "avoid": 0.0,
				"x": float(pos["x"]), "y": float(pos["y"]), "z": float(pos["z"]),
				"yaw": atan2(-float(pos["dx"]), -float(pos["dz"])), "roll": 0.0,
				"surface": str(way["surface"]), "wreck": 0.0, "push_x": 0.0, "push_z": 0.0, "spin": 0.0,
				"wl": 0.0, "near": 999.0, "surface_timer": 0.0,
			"sample_track": {}, "sample_look": {}, "sample_now": {},
			}
			_vehicles.append(v)
			spawns_total += 1
			_place_vehicle(v, 0.0, true)
			return
func debug_spawn(kind: String, way_id: int, dir: int, s: float) -> Dictionary:
	var way: Dictionary = _ways[way_id]
	var rec := _acquire_node(kind)
	var lane := _lane_offset(way, kind)
	var pos := _sample(way, dir, s, lane)
	var v := {
		"kind": kind, "node": rec["node"], "wheels": rec["wheels"], "body": rec["body"], "sound": rec["sound"],
		"way": way_id, "dir": dir, "s": s, "speed": 5.0, "lane": lane, "avoid": 0.0,
		"x": float(pos["x"]), "y": float(pos["y"]), "z": float(pos["z"]),
		"yaw": atan2(-float(pos["dx"]), -float(pos["dz"])), "roll": 0.0,
		"surface": str(way["surface"]), "wreck": 0.0, "push_x": 0.0, "push_z": 0.0, "spin": 0.0,
		"wl": 0.0, "near": 999.0, "surface_timer": 0.0,
		"sample_track": {}, "sample_look": {}, "sample_now": {},
	}
	_vehicles.append(v)
	_place_vehicle(v, 0.0, true)
	return v
func _acquire_node(kind: String) -> Dictionary:
	if not _pool_free.has(kind):
		_pool_free[kind] = []
	var free: Array = _pool_free[kind]
	if free.is_empty():
		var veh: VehicleBody3D = NpcVehicle.new()
		veh.name = "Npc_" + kind
		add_child(veh)
		veh.build(kind)
		_pool_created += 1
		var snd := AudioStreamPlayer3D.new()
		snd.name = "Sound"
		snd.stream = Models.engine_stream(kind)
		snd.unit_size = 6.0
		snd.max_distance = SOUND_RANGE
		snd.volume_db = -7.0
		snd.autoplay = false
		veh.add_child(snd)
		var visual_root: Node3D = veh.visual
		var paint_body: MeshInstance3D = visual_root.get_node_or_null("Body") if visual_root != null else null
		free.append({"node": veh, "wheels": veh.visual_wheels, "body": paint_body, "sound": snd, "paint": paint_body})
	var rec: Dictionary = free.pop_back()
	var veh2: VehicleBody3D = rec["node"]
	veh2.visible = true
	veh2.freeze = false
	var body2: MeshInstance3D = rec["paint"]
	if body2 != null:
		body2.material_override = Models.paint_for(kind, _rng)
	return rec
func _release_node(v: Dictionary) -> void:
	var kind: String = str(v["kind"])
	var snd: AudioStreamPlayer3D = v["sound"]
	if snd != null:
		snd.stop()
	var node: VehicleBody3D = v["node"]
	node.visible = false
	node.freeze = true
	node.linear_velocity = Vector3.ZERO
	node.angular_velocity = Vector3.ZERO
	if not _pool_free.has(kind):
		_pool_free[kind] = []
	_pool_free[kind].append({"node": node, "wheels": v["wheels"], "body": v["body"], "sound": snd, "paint": v["body"]})
func _place_vehicle(v: Dictionary, delta: float, snap: bool) -> void:
	var way: Dictionary = _ways[int(v["way"])]
	var kind: String = str(v["kind"])
	var room := _room(way, kind)
	var lateral := clampf(float(v["lane"]) + float(v["avoid"]), -room, room)
	var p := _sample(way, int(v["dir"]), float(v["s"]), lateral)
	var px: float = float(p["x"])
	var py: float = float(p["y"])
	var pz: float = float(p["z"])
	v["x"] = px
	v["y"] = py
	v["z"] = pz
	var target_yaw := atan2(-float(p["dx"]), -float(p["dz"]))
	var node: VehicleBody3D = v["node"]
	if snap or float(v["wreck"]) > 0.0:
		v["yaw"] = target_yaw
		v["pyaw"] = target_yaw
		v["roll"] = 0.0
		node.place_body(Vector3(px, py, pz), target_yaw)
	_update_vehicle_visual(v, delta, snap)
func _update_vehicle_visual(v: Dictionary, delta: float, snap: bool) -> void:
	var node: Node3D = v["node"]
	var yaw := node.global_rotation.y
	v["yaw"] = yaw
	var spec: Dictionary = Models.SPEC[str(v["kind"])]
	var wr: float = float(spec["wr"])
	var ws: Array = spec["wheels"]
	var spin_step := float(v["speed"]) * delta / maxf(wr, 0.05)
	v["wl"] = fmod(float(v["wl"]) - spin_step, TAU)
	var steer_angle := 0.0
	if not snap:
		var dy := angle_difference(float(v.get("pyaw", yaw)), yaw)
		steer_angle = clampf(-dy / maxf(delta, 0.001) * 0.55, -0.5, 0.5)
	v["pyaw"] = yaw
	var wheels: Array = v["wheels"]
	for i in wheels.size():
		var pivot: Node3D = wheels[i]
		pivot.rotation = Vector3(float(v["wl"]), steer_angle if bool(ws[i][2]) else 0.0, 0.0)
	var snd: AudioStreamPlayer3D = v["sound"]
	if snd != null:
		var base_speed: float = float(spec["speed"])
		var near := float(v.get("near", 1.0)) < SOUND_RANGE
		if near and float(v["speed"]) > 0.3:
			snd.pitch_scale = clampf(0.75 + float(v["speed"]) / maxf(base_speed, 1.0) * 0.55, 0.6, 2.2)
			if not snd.playing:
				snd.play()
		elif snd.playing:
			snd.stop()
func _move_vehicle(v: Dictionary, delta: float, player_pos: Vector3) -> void:
	var way: Dictionary = _ways[int(v["way"])]
	if str(way["tile"]) == "":
		return
	if float(v["wreck"]) > 0.0:
		_update_wreck(v, delta)
		return
	var dir: int = int(v["dir"])
	var kind: String = str(v["kind"])
	var spec: Dictionary = Models.SPEC[kind]
	var node: VehicleBody3D = v["node"]
	if not node.built:
		return
	var x: float = node.global_position.x
	var z: float = node.global_position.z
	var s: float = float(v["s"])
	var wlen: float = float(way["length"])
	var track: Dictionary = v["sample_track"]
	_sample_into(way, dir, s, 0.0, track)
	var dx: float = float(track["dx"])
	var dz: float = float(track["dz"])
	var fwd2: Vector2 = node.forward_2d()
	var speed_fwd: float = node.forward_speed()
	var speed: float = absf(speed_fwd)
	v["x"] = x
	v["y"] = node.global_position.y
	v["z"] = z
	v["speed"] = speed
	var ndx: float = player_pos.x - x
	var ndz: float = player_pos.z - z
	v["near"] = sqrt(ndx * ndx + ndz * ndz)
	var surf: String = str(v.get("surface", way["surface"]))
	v["surface_timer"] = float(v.get("surface_timer", 0.0)) - delta
	if road_index != null and float(v["surface_timer"]) <= 0.0:
		var ri: Dictionary = road_index.info_at(Vector3(x, 0.0, z))
		if bool(ri.get("on", false)):
			surf = str(ri["surface"])
		v["surface_timer"] = 0.5
	v["surface"] = surf
	var grip := Geo.surface_grip(surf)
	var base: float = float(spec["speed"]) * clampf(0.55 + 0.35 * grip, 0.55, 1.15)
	var target := base
	var s_ahead := minf(s + BEND_LOOK, wlen)
	if s_ahead > s + 1.5:
		var ah: Dictionary = v["sample_look"]
		_sample_into(way, dir, s_ahead, 0.0, ah)
		var bdot := dx * float(ah["dx"]) + dz * float(ah["dz"])
		var ang := acos(clampf(bdot, -1.0, 1.0))
		if ang > 0.012:
			var radius := (s_ahead - s) / ang
			var vb := sqrt(BEND_ACCEL * maxf(0.6, radius))
			target = minf(target, maxf(2.6, vb))
			if radius < 30.0:
				target = minf(target, maxf(2.6, vb * 0.85))
	if wlen - s < 16.0:
		var turn_dot := _best_turn_dot(_end_key(way, dir), int(v["way"]), dir, dx, dz)
		if turn_dot < 0.75:
			target = minf(target, base * maxf(0.35, 0.4 + 0.6 * turn_dot))
	var gap := 999.0
	var obstacle_side := 0.0
	var left_x := dz
	var left_z := -dx
	var relx := player_pos.x - x
	var relz := player_pos.z - z
	var ahead := relx * dx + relz * dz
	var side := relx * left_x + relz * left_z
	if ahead > 0.5 and ahead < 32.0 and absf(side) < 2.6:
		gap = ahead - PLAYER_GAP
		obstacle_side = signf(side)
	for o in _vehicles:
		if o == v:
			continue
		var ox: float = float(o["x"]) - x
		var oz: float = float(o["z"]) - z
		var oahead := ox * dx + oz * dz
		var oside := ox * left_x + oz * left_z
		if oahead > 0.5 and oahead < 28.0 and absf(oside) < 2.3:
			var g := oahead - VEHICLE_GAP
			if g < gap:
				gap = g
				obstacle_side = signf(oside)
	if gap < 40.0:
		var gap_ok := maxf(0.0, gap - 0.8)
		target = minf(target, sqrt(2.0 * STOP_DECEL * gap_ok))
	var half_w: float = absf(float(v["lane"])) + _room(way, kind) + 1.5
	for sg in _signals:
		if str(sg["tile"]) != str(way["tile"]):
			continue
		var sx: float = float(sg["x"]) - x
		var sz: float = float(sg["z"]) - z
		var sahead := sx * dx + sz * dz
		var sside := absf(sx * left_x + sz * left_z)
		if sahead > -1.0 and sahead < 22.0 and sside < half_w + 2.5:
			var stop_gap := sahead - 2.0
			if stop_gap > 0.0:
				target = minf(target, sqrt(2.0 * STOP_DECEL * stop_gap))
			else:
				target = 0.0
	var max_av := maxf(0.0, _room(way, kind) * 2.0)
	var avoid_target := 0.0
	if gap < 20.0 and obstacle_side != 0.0 and max_av > 0.4:
		avoid_target = -obstacle_side * minf(1.6, max_av)
		if gap < 12.0 and gap > -1.0:
			target = maxf(target, 1.8)
	v["avoid"] = move_toward(float(v["avoid"]), avoid_target, 1.4 * delta)
	var look := clampf(4.5 + speed * 0.55, 4.5, 13.0)
	var s_look := minf(s + look, wlen)
	var room := _room(way, kind)
	var lat_want := clampf(float(v["lane"]) + float(v["avoid"]), -room, room)
	var tp: Dictionary = v["sample_look"]
	_sample_into(way, dir, s_look, lat_want, tp)
	var tx: float = float(tp["x"]) - x
	var tz: float = float(tp["z"]) - z
	var tlen := sqrt(tx * tx + tz * tz)
	var steer_cmd := 0.0
	if tlen > 0.1:
		var tdir := Vector2(tx / tlen, tz / tlen)
		var cross := fwd2.x * tdir.y - fwd2.y * tdir.x
		var tdot := clampf(fwd2.x * tdir.x + fwd2.y * tdir.y, -1.0, 1.0)
		steer_cmd = clampf(-atan2(cross, tdot) * 1.6, -1.0, 1.0)
	var nowp: Dictionary = v["sample_now"]
	_sample_into(way, dir, s, lat_want, nowp)
	var off_x := x - float(nowp["x"])
	var off_z := z - float(nowp["z"])
	var off_len := sqrt(off_x * off_x + off_z * off_z)
	if off_len > 1.2:
		var lateral_err := off_x * left_x + off_z * left_z
		steer_cmd = clampf(steer_cmd + clampf(-lateral_err * 0.35, -0.8, 0.8), -1.0, 1.0)
	if off_len > 6.0 or node.global_transform.basis.y.y < 0.35:
		node.place_body(Vector3(float(nowp["x"]), float(nowp["y"]), float(nowp["z"])), atan2(-dx, -dz))
		v["avoid"] = 0.0
		v["speed"] = 0.0
		return
	var throttle := 1.0 if speed < target else 0.0
	if speed < target - 0.4:
		throttle = clampf((target - speed) / 1.5, 0.25, 1.0)
	var brake := 0.0
	if speed > target + 0.25:
		brake = clampf((speed - target) / 2.5, 0.0, 1.0)
	if target < 0.2 and speed < 0.6:
		throttle = 0.0
		brake = 1.0
	node.drive(delta, steer_cmd, throttle, brake, surf, target < 0.2 and speed < 0.6)
	v["s"] = s + maxf(0.0, speed_fwd) * delta
	if float(v["s"]) >= wlen:
		_advance_way(v, way, dir)
		var w2: Dictionary = _ways[int(v["way"])]
		var p2 := _sample(w2, int(v["dir"]), 0.2, float(v["lane"]))
		node.place_body(Vector3(float(p2["x"]), float(p2["y"]), float(p2["z"])), atan2(-float(p2["dx"]), -float(p2["dz"])))
		v["s"] = 0.2
		v["pyaw"] = atan2(-float(p2["dx"]), -float(p2["dz"]))
	_update_vehicle_visual(v, delta, false)
func _check_bus_hit(v: Dictionary, player_pos: Vector3, player_vel: Vector3) -> void:
	if float(v["wreck"]) > 0.0 or float(v.get("cool", 0.0)) > 0.0:
		return
	var kind: String = str(v["kind"])
	var half_l: float = float(Models.SPEC[kind]["hl"])
	var half_w: float = float(Models.SPEC[kind]["hw"])
	var yaw: float = float(v["yaw"])
	var fx := -sin(yaw)
	var fz := -cos(yaw)
	var rx := cos(yaw)
	var rz := -sin(yaw)
	var px: float = player_pos.x - float(v["x"])
	var pz: float = player_pos.z - float(v["z"])
	var along := px * fx + pz * fz
	var side := px * rx + pz * rz
	if absf(along) > BUS_HALF_LEN + half_l + 0.35 or absf(side) > BUS_HALF_W + half_w + 0.25:
		return
	var npc_speed: float = float(v["speed"])
	var bus_speed := Vector2(player_vel.x, player_vel.z).length()
	if bus_speed < 1.2 and npc_speed < 1.2:
		return
	_start_wreck(v, player_pos, player_vel)
func _start_wreck(v: Dictionary, player_pos: Vector3, player_vel: Vector3) -> void:
	var dx: float = float(v["x"]) - player_pos.x
	var dz: float = float(v["z"]) - player_pos.z
	var d := sqrt(dx * dx + dz * dz)
	if d < 0.05:
		dx = player_vel.x
		dz = player_vel.z
		d = sqrt(dx * dx + dz * dz)
	if d < 0.05:
		dx = 1.0
		dz = 0.0
		d = 1.0
	dx /= d
	dz /= d
	var bs := Vector2(player_vel.x, player_vel.z).length()
	var push := minf(2.0 + bs * 0.55, 6.0)
	var px := dx * push
	var pz := dz * push
	if bs > 0.05:
		px += (player_vel.x / bs) * bs * 0.35
		pz += (player_vel.z / bs) * bs * 0.35
	var pm := sqrt(px * px + pz * pz)
	if pm > 7.5:
		px = px / pm * 7.5
		pz = pz / pm * 7.5
	var bmag := clampf(0.9 + float(v["speed"]) * 0.35 + bs * 0.25, 0.8, 3.2)
	bus_push += Vector3(-dx * bmag, 0.0, -dz * bmag)
	v["cool"] = COOL_TIME
	v["push_x"] = px
	v["push_z"] = pz
	v["spin"] = 0.55 if _rng.randf() < 0.5 else -0.55
	var wnode: VehicleBody3D = v["node"]
	wnode.freeze = true
	wnode.linear_velocity = Vector3.ZERO
	wnode.angular_velocity = Vector3.ZERO
	v["wreck"] = WRECK_TIME
	v["speed"] = 0.0
	v["avoid"] = 0.0
	wrecks_total += 1
func _update_wreck(v: Dictionary, delta: float) -> void:
	v["wreck"] = float(v["wreck"]) - delta
	var px: float = float(v["push_x"])
	var pz: float = float(v["push_z"])
	var spin: float = float(v["spin"])
	var decay := exp(-2.2 * delta)
	v["push_x"] = px * decay
	v["push_z"] = pz * decay
	v["spin"] = spin * decay
	var x: float = float(v["x"]) + px * delta
	var z: float = float(v["z"]) + pz * delta
	var yaw: float = float(v["yaw"]) + spin * delta
	v["x"] = x
	v["z"] = z
	v["yaw"] = yaw
	v["speed"] = 0.0
	var node: Node3D = v["node"]
	node.position = Vector3(x, float(v["y"]), z)
	node.rotation = Vector3(0.0, yaw, 0.0)
	var snd: AudioStreamPlayer3D = v["sound"]
	if snd != null and snd.playing:
		snd.stop()
	if float(v["wreck"]) <= 0.0:
		_finish_wreck(v)
func _finish_wreck(v: Dictionary) -> void:
	v["wreck"] = 0.0
	v["push_x"] = 0.0
	v["push_z"] = 0.0
	v["spin"] = 0.0
	var w: Dictionary = _ways[int(v["way"])]
	var node: VehicleBody3D = v["node"]
	if str(w["tile"]) == "" or not node.built:
		return
	var kind: String = str(v["kind"])
	v["lane"] = _lane_offset(w, kind)
	v["avoid"] = 0.0
	var sp := _sample(w, int(v["dir"]), clampf(float(v["s"]), 0.2, float(w["length"]) - 0.2), float(v["lane"]))
	var nyaw := atan2(-float(sp["dx"]), -float(sp["dz"]))
	v["x"] = float(sp["x"])
	v["y"] = float(sp["y"])
	v["z"] = float(sp["z"])
	v["yaw"] = nyaw
	v["pyaw"] = nyaw
	v["speed"] = 0.0
	node.place_body(Vector3(float(sp["x"]), float(sp["y"]), float(sp["z"])), nyaw)
func _best_turn_dot(node_key: String, cur_way: int, cur_dir: int, cur_dx: float, cur_dz: float) -> float:
	var best := 1.0
	var list: Array = _adj.get(node_key, [])
	var found := false
	for item in list:
		var wid: int = int(item[0])
		if wid == cur_way:
			continue
		var w2: Dictionary = _ways[wid]
		if str(w2["tile"]) == "":
			continue
		var t := _travel_dir(w2, int(item[1]))
		var dot := t.x * cur_dx + t.y * cur_dz
		if not found or dot > best:
			best = dot
			found = true
	return best
func _advance_way(v: Dictionary, way: Dictionary, dir: int) -> void:
	var kind: String = str(v["kind"])
	var key := _end_key(way, dir)
	var cur := _travel_dir(way, dir)
	var cur_dx := cur.x
	var cur_dz := cur.y
	var options: Array = []
	for item in _adj.get(key, []):
		var wid: int = int(item[0])
		var d := int(item[1])
		if wid == int(v["way"]):
			continue
		var w2: Dictionary = _ways[wid]
		if str(w2["tile"]) == "":
			continue
		var t := _travel_dir(w2, d)
		var dot := t.x * cur_dx + t.y * cur_dz
		if dot > -0.25:
			options.append([wid, d, dot])
	if options.is_empty():
		v["s"] = 0.0
		v["dir"] = -dir
		v["lane"] = _lane_offset(way, kind)
		v["avoid"] = 0.0
		v["speed"] = minf(float(v["speed"]), 2.0)
		return
	options.sort_custom(func(a, b): return a[2] > b[2])
	var pick: Array = options[0]
	if options.size() > 1 and float(options[1][2]) > 0.2 and _rng.randf() < 0.35:
		pick = options[1]
	var next_wid: int = int(pick[0])
	var next_dir: int = int(pick[1])
	var ne: Dictionary = _ways[next_wid]
	v["way"] = next_wid
	v["dir"] = next_dir
	v["s"] = 0.0
	v["lane"] = _lane_offset(ne, kind)
	v["avoid"] = 0.0
	v["surface"] = str(ne["surface"])
func _remove_vehicle(v: Dictionary) -> void:
	_release_node(v)
	_vehicles.erase(v)
