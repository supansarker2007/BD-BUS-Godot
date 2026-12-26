extends Node3D
## NPC traffic on the real OSM road graph.
## Cars, buses, rickshaws, CNG auto-rickshaws and motorcycles drive on the
## real road geometry of the loaded tiles, keep left (Bangladesh), follow
## one-way roads, keep stopping distance from the player bus and each other,
## and spawn/despawn in a radius around the player. Vehicles are kinematic
## (no physics bodies of their own) to keep the game light on phones, but each
## one carries a box collider so the player bus hits it with its physics.

const MAX_NPC := 10
const SPAWN_MIN := 45.0
const SPAWN_MAX := 175.0
const DESPAWN_DIST := 270.0
const SPAWN_INTERVAL := 1.3
const ROAD_Y := 0.10
const SPAWN_CELL := 64.0
const STOP_DECEL := 3.0
const PLAYER_GAP := 7.0
const VEHICLE_GAP := 6.0
# Player bus box (scripts/bus.gd) and NPC impact handling.
const BUS_HALF_LEN := 5.25
const BUS_HALF_W := 1.25
const WRECK_TIME := 2.6
const KIND_HALF_LEN := {"car": 2.25, "bus": 4.95, "cng": 1.35, "rickshaw": 1.45, "motorcycle": 0.95}
const KIND_HALF_W := {"car": 1.0, "bus": 1.3, "cng": 0.8, "rickshaw": 0.78, "motorcycle": 0.5}

const ROAD_KINDS := {
	"motorway": true, "trunk": true, "primary": true, "secondary": true, "tertiary": true,
	"motorway_link": true, "trunk_link": true, "primary_link": true, "secondary_link": true, "tertiary_link": true,
	"unclassified": true, "residential": true, "living_street": true, "road": true,
}

const KIND_SPEED := {"car": 10.5, "bus": 8.8, "cng": 6.0, "rickshaw": 3.6, "motorcycle": 11.5}
const KIND_WEIGHT := [["car", 40], ["cng", 18], ["rickshaw", 17], ["motorcycle", 13], ["bus", 12]]

var road_index: RefCounted = null

var _edges: Array = []
var _adj: Dictionary = {}
var _tile_edges: Dictionary = {}
var _cells: Dictionary = {}
var _vehicles: Array = []
var _templates: Dictionary = {}
var _palettes: Dictionary = {}
var _spawn_timer := 0.5
var _rng := RandomNumberGenerator.new()
var wrecks_total := 0

var _m_glass: StandardMaterial3D
var _m_tyre: StandardMaterial3D
var _m_dark: StandardMaterial3D
var _m_light: StandardMaterial3D
var _m_tail: StandardMaterial3D
var _m_chrome: StandardMaterial3D
var _m_cream: StandardMaterial3D
var _m_seat: StandardMaterial3D


func _ready() -> void:
	_rng.seed = 20261226
	_make_shared_materials()


func _make_shared_materials() -> void:
	_m_glass = _mat(Color(0.07, 0.11, 0.15), 0.3, 0.2)
	_m_tyre = _mat(Color(0.04, 0.04, 0.045), 0.0, 0.95)
	_m_dark = _mat(Color(0.10, 0.10, 0.11), 0.1, 0.7)
	_m_light = _mat(Color(0.98, 0.94, 0.78), 0.1, 0.3)
	_m_light.emission_enabled = true
	_m_light.emission = Color(1.0, 0.9, 0.65)
	_m_light.emission_energy_multiplier = 1.0
	_m_tail = _mat(Color(0.70, 0.07, 0.06), 0.1, 0.4)
	_m_tail.emission_enabled = true
	_m_tail.emission = Color(0.9, 0.08, 0.05)
	_m_tail.emission_energy_multiplier = 0.7
	_m_chrome = _mat(Color(0.70, 0.72, 0.75), 0.7, 0.3)
	_m_cream = _mat(Color(0.88, 0.87, 0.82), 0.05, 0.6)
	_m_seat = _mat(Color(0.22, 0.22, 0.24), 0.0, 0.9)


func _mat(color: Color, metallic: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = rough
	return m


# --------------------------------------------------------------- road graph

func _node_key(x: float, z: float) -> String:
	return "%d_%d" % [int(round(x * 5.0)), int(round(z * 5.0))]


func add_tile(key: String, features: Array) -> void:
	if _tile_edges.has(key):
		remove_tile(key)
	var ids: Array = []
	for f in features:
		if not (f is Dictionary):
			continue
		var tags = f.get("tags", {})
		if not (tags is Dictionary):
			continue
		var highway := str(tags.get("highway", ""))
		if not ROAD_KINDS.has(highway):
			continue
		if str(tags.get("construction", "")).strip_edges() != "":
			continue
		if str(tags.get("motor_vehicle", "")).strip_edges().to_lower() == "no":
			continue
		var geometry: Array = f.get("geometry", [])
		if geometry.size() < 2:
			continue
		var surface := Geo.classify_surface(tags)
		var half := Geo.road_width(tags) * 0.5
		var oneway_txt := str(tags.get("oneway", "")).strip_edges().to_lower()
		var is_oneway := oneway_txt == "yes" or oneway_txt == "1" or oneway_txt == "true" or str(tags.get("junction", "")).strip_edges().to_lower() == "roundabout"
		var reverse_only := oneway_txt == "-1"
		var prev := Vector3.INF
		for g in geometry:
			if not (g is Dictionary):
				prev = Vector3.INF
				continue
			var p := Geo.geo_to_world(float(g.get("lat", 0.0)), float(g.get("lon", 0.0)))
			if prev != Vector3.INF:
				var dx := p.x - prev.x
				var dz := p.z - prev.z
				var length := sqrt(dx * dx + dz * dz)
				if length >= 1.0:
					_register_edge(key, prev.x, prev.z, p.x, p.z, length, half, is_oneway, reverse_only, surface, ids)
			prev = p
	_tile_edges[key] = ids


func _register_edge(tile: String, ax: float, az: float, bx: float, bz: float, length: float, half: float, oneway: bool, reverse_only: bool, surface: String, ids: Array) -> void:
	if reverse_only:
		var tx := ax
		ax = bx
		bx = tx
		var tz := az
		az = bz
		bz = tz
	var e := {
		"ax": ax, "az": az, "bx": bx, "bz": bz, "len": length,
		"dx": (bx - ax) / length, "dz": (bz - az) / length,
		"half": half, "oneway": oneway, "surface": surface, "tile": tile,
	}
	var id := _edges.size()
	_edges.append(e)
	ids.append(id)
	# Spatial grid cells touched by this edge (for fast nearby spawning).
	var cminx := int(floor(minf(ax, bx) / SPAWN_CELL))
	var cmaxx := int(floor(maxf(ax, bx) / SPAWN_CELL))
	var cminz := int(floor(minf(az, bz) / SPAWN_CELL))
	var cmaxz := int(floor(maxf(az, bz) / SPAWN_CELL))
	for cz_i in range(cminz, cmaxz + 1):
		for cx_i in range(cminx, cmaxx + 1):
			var ck := Vector2i(cx_i, cz_i)
			if not _cells.has(ck):
				_cells[ck] = []
			_cells[ck].append(id)
	var ka := _node_key(ax, az)
	var kb := _node_key(bx, bz)
	if not _adj.has(ka):
		_adj[ka] = []
	if not _adj.has(kb):
		_adj[kb] = []
	_adj[ka].append([id, 1])
	if not oneway:
		_adj[kb].append([id, -1])


func remove_tile(key: String) -> void:
	if not _tile_edges.has(key):
		return
	var ids: Array = _tile_edges[key]
	for v in _vehicles.duplicate():
		var e = _edges[int(v["edge"])]
		if str(e["tile"]) == key:
			_remove_vehicle(v)
	for id in ids:
		var e = _edges[id]
		if str(e["tile"]) == "":
			continue
		_remove_adj(_node_key(float(e["ax"]), float(e["az"])), id)
		_remove_adj(_node_key(float(e["bx"]), float(e["bz"])), id)
		var ax: float = float(e["ax"])
		var az: float = float(e["az"])
		var bx: float = float(e["bx"])
		var bz: float = float(e["bz"])
		for cz_i in range(int(floor(minf(az, bz) / SPAWN_CELL)), int(floor(maxf(az, bz) / SPAWN_CELL)) + 1):
			for cx_i in range(int(floor(minf(ax, bx) / SPAWN_CELL)), int(floor(maxf(ax, bx) / SPAWN_CELL)) + 1):
				var ck := Vector2i(cx_i, cz_i)
				if _cells.has(ck):
					var keep: Array = []
					for ce in _cells[ck]:
						if int(ce) != id and str(_edges[int(ce)]["tile"]) != "":
							keep.append(ce)
					if keep.is_empty():
						_cells.erase(ck)
					else:
						_cells[ck] = keep
		e["tile"] = ""
	_tile_edges.erase(key)


func _remove_adj(node_key: String, edge_id: int) -> void:
	if not _adj.has(node_key):
		return
	var list: Array = _adj[node_key]
	var keep: Array = []
	for item in list:
		if int(item[0]) != edge_id:
			keep.append(item)
	_adj[node_key] = keep


# ------------------------------------------------------------------- vehicles

func update(delta: float, player_pos: Vector3, player_vel: Vector3) -> void:
	var dt := minf(delta, 0.1)
	for v in _vehicles:
		_check_bus_hit(v, player_pos, player_vel)
	for v in _vehicles:
		_move_vehicle(v, dt, player_pos)
	for v in _vehicles.duplicate():
		if v.has("dead"):
			_remove_vehicle(v)
			continue
		var dx: float = float(v["x"]) - player_pos.x
		var dz: float = float(v["z"]) - player_pos.z
		if dx * dx + dz * dz > DESPAWN_DIST * DESPAWN_DIST:
			_remove_vehicle(v)
	_spawn_timer -= dt
	if _spawn_timer <= 0.0:
		_spawn_timer = SPAWN_INTERVAL
		if _vehicles.size() < MAX_NPC:
			_spawn_one(player_pos)


func vehicle_count() -> int:
	return _vehicles.size()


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


func _spawn_one(player_pos: Vector3) -> void:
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
			var eid: int = int(ids[_rng.randi_range(0, ids.size() - 1)])
			var e = _edges[eid]
			if str(e["tile"]) == "":
				continue
			var elen: float = float(e["len"])
			if elen < 5.0:
				continue
			var mx: float = (float(e["ax"]) + float(e["bx"])) * 0.5 - player_pos.x
			var mz: float = (float(e["az"]) + float(e["bz"])) * 0.5 - player_pos.z
			var md := sqrt(mx * mx + mz * mz)
			if md < SPAWN_MIN - elen or md > SPAWN_MAX + elen:
				continue
			var dir := 1
			if not bool(e["oneway"]) and _rng.randf() < 0.5:
				dir = -1
			var t := _rng.randf_range(1.5, maxf(2.0, elen - 1.5))
			var lane := _lane_offset(e)
			var pos := _lane_point(e, dir, t, lane)
			var dx := pos.x - player_pos.x
			var dz := pos.y - player_pos.z
			var dist := sqrt(dx * dx + dz * dz)
			if dist < SPAWN_MIN or dist > SPAWN_MAX:
				continue
			var free := true
			for v in _vehicles:
				var vx: float = float(v["x"]) - pos.x
				var vz: float = float(v["z"]) - pos.y
				if vx * vx + vz * vz < 15.0 * 15.0:
					free = false
					break
			if not free:
				continue
			var kind := _pick_kind()
			var node := _spawn_vehicle_node(kind)
			if node == null:
				return
			add_child(node)
			var v := {
				"kind": kind, "node": node, "edge": eid, "dir": dir, "t": t,
				"speed": 0.0, "lane": lane, "avoid": 0.0, "x": pos.x, "z": pos.y,
				"yaw": 0.0, "surface": str(e["surface"]), "wreck": 0.0,
				"push_x": 0.0, "push_z": 0.0, "spin": 0.0,
			}
			_vehicles.append(v)
			_place_vehicle(v, e, dir, t, 0.0, true)
			return


func _lane_offset(e: Dictionary) -> float:
	var half: float = float(e["half"])
	if bool(e["oneway"]):
		return minf(half * 0.28, 2.4)
	return minf(half * 0.45, 3.2)


## Point on the travel lane. Returns Vector2(x, z).
func _lane_point(e: Dictionary, dir: int, t: float, lateral: float) -> Vector2:
	var elen: float = float(e["len"])
	var ax: float = float(e["ax"])
	var az: float = float(e["az"])
	var bx: float = float(e["bx"])
	var bz: float = float(e["bz"])
	var tt := clampf(t / elen, 0.0, 1.0)
	var cx: float
	var cz: float
	if dir > 0:
		cx = ax + (bx - ax) * tt
		cz = az + (bz - az) * tt
	else:
		cx = bx + (ax - bx) * tt
		cz = bz + (az - bz) * tt
	var dx: float = float(e["dx"]) * float(dir)
	var dz: float = float(e["dz"]) * float(dir)
	# Left side of travel direction (drive on the left, like Bangladesh).
	return Vector2(cx + dz * lateral, cz - dx * lateral)


func _place_vehicle(v: Dictionary, e: Dictionary, dir: int, _t: float, delta: float, snap: bool) -> void:
	var lateral: float = float(v["lane"]) + float(v["avoid"])
	var p := _lane_point(e, dir, float(v["t"]), lateral)
	v["x"] = p.x
	v["z"] = p.y
	var dx: float = float(e["dx"]) * float(dir)
	var dz: float = float(e["dz"]) * float(dir)
	var target_yaw := atan2(-dx, -dz)
	if snap:
		v["yaw"] = target_yaw
	else:
		v["yaw"] = lerp_angle(float(v["yaw"]), target_yaw, clampf(delta * 7.0, 0.0, 1.0))
	var node: Node3D = v["node"]
	node.position = Vector3(p.x, ROAD_Y, p.y)
	node.rotation.y = float(v["yaw"])


func _move_vehicle(v: Dictionary, delta: float, player_pos: Vector3) -> void:
	var e = _edges[int(v["edge"])]
	if str(e["tile"]) == "":
		return
	if float(v["wreck"]) > 0.0:
		_update_wreck(v, delta)
		return
	var dir: int = int(v["dir"])
	var x: float = float(v["x"])
	var z: float = float(v["z"])
	var dx: float = float(e["dx"]) * float(dir)
	var dz: float = float(e["dz"]) * float(dir)
	var kind: String = str(v["kind"])
	var elen: float = float(e["len"])
	var t: float = float(v["t"])

	# Real road surface under this vehicle (same OSM surface tags as the bus).
	var surf: String = str(e["surface"])
	if road_index != null:
		surf = road_index.surface_at(Vector3(x, 0.0, z))
	v["surface"] = surf
	var grip := Geo.surface_grip(surf)
	var base: float = float(KIND_SPEED.get(kind, 9.0))
	var target := base * clampf(0.55 + 0.35 * grip, 0.55, 1.15)

	# Slow down for a sharp turn at the end of this edge.
	if elen - t < 16.0:
		var node_key := _node_key(float(e["bx"]), float(e["bz"])) if dir > 0 else _node_key(float(e["ax"]), float(e["az"]))
		var turn_dot := _best_turn_dot(node_key, int(v["edge"]), dir, dx, dz)
		if turn_dot < 0.75:
			target = minf(target, base * maxf(0.35, 0.4 + 0.6 * turn_dot))

	# Stopping distance from the player bus and other vehicles ahead.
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

	# Simple avoidance: if something stands right ahead, edge sideways and creep.
	var half: float = float(e["half"])
	var max_av := maxf(0.0, half - 1.3 - float(v["lane"]))
	var avoid_target := 0.0
	if gap < 15.0 and obstacle_side != 0.0 and max_av > 0.4:
		avoid_target = -obstacle_side * minf(1.15, max_av)
		if gap < 10.0 and gap > 2.0:
			target = maxf(target, 2.0)
	v["avoid"] = move_toward(float(v["avoid"]), avoid_target, 1.4 * delta)

	var speed: float = float(v["speed"])
	if target > speed:
		speed = move_toward(speed, target, 1.9 * delta)
	else:
		speed = move_toward(speed, target, 4.5 * delta)
	v["speed"] = speed
	v["t"] = t + speed * delta

	if float(v["t"]) >= elen:
		_advance_edge(v, e, dir)
		if v.has("dead"):
			return

	_place_vehicle(v, _edges[int(v["edge"])], int(v["dir"]), float(v["t"]), delta, false)


# ------------------------------------------------------- bus collision / wreck

## Checks the player bus box against this NPC box. On a real impact the NPC
## stops and enters a short wreck / pull-over state (pushed away, then removed).
func _check_bus_hit(v: Dictionary, player_pos: Vector3, player_vel: Vector3) -> void:
	if float(v["wreck"]) > 0.0 or v.has("dead"):
		return
	var kind: String = str(v["kind"])
	var half_l: float = float(KIND_HALF_LEN.get(kind, 2.0))
	var half_w: float = float(KIND_HALF_W.get(kind, 1.0))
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
	v["push_x"] = px
	v["push_z"] = pz
	v["spin"] = 0.55 if _rng.randf() < 0.5 else -0.55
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
	node.position = Vector3(x, ROAD_Y, z)
	node.rotation.y = yaw
	if float(v["wreck"]) <= 0.0:
		v["dead"] = true


func _best_turn_dot(node_key: String, cur_edge: int, cur_dir: int, cur_dx: float, cur_dz: float) -> float:
	var best := 1.0
	var list: Array = _adj.get(node_key, [])
	var found := false
	for item in list:
		var eid: int = int(item[0])
		if eid == cur_edge:
			continue
		var e2 = _edges[eid]
		if str(e2["tile"]) == "":
			continue
		var d := int(item[1])
		var dot := float(e2["dx"]) * float(d) * cur_dx + float(e2["dz"]) * float(d) * cur_dz
		if not found or dot > best:
			best = dot
			found = true
	return best


func _advance_edge(v: Dictionary, e: Dictionary, dir: int) -> void:
	var node_key := _node_key(float(e["bx"]), float(e["bz"])) if dir > 0 else _node_key(float(e["ax"]), float(e["az"]))
	var cur_dx: float = float(e["dx"]) * float(dir)
	var cur_dz: float = float(e["dz"]) * float(dir)
	var options: Array = []
	for item in _adj.get(node_key, []):
		var eid: int = int(item[0])
		var d := int(item[1])
		if eid == int(v["edge"]):
			continue
		var e2 = _edges[eid]
		if str(e2["tile"]) == "":
			continue
		var ndx: float = float(e2["dx"]) * float(d)
		var ndz: float = float(e2["dz"]) * float(d)
		var dot := ndx * cur_dx + ndz * cur_dz
		if dot > -0.25:
			options.append([eid, d, dot])
	if options.is_empty():
		if bool(e["oneway"]):
			# One-way dead end: never drive against the one-way rule; remove it.
			v["dead"] = true
			return
		# Dead end: turn around on the same edge.
		v["t"] = 0.0
		v["dir"] = -dir
		v["lane"] = _lane_offset(e)
		v["avoid"] = 0.0
		v["speed"] = minf(float(v["speed"]), 2.0)
		return
	options.sort_custom(func(a, b): return a[2] > b[2])
	var pick: Array = options[0]
	if options.size() > 1 and float(options[1][2]) > 0.2 and _rng.randf() < 0.35:
		pick = options[1]
	var next_eid: int = int(pick[0])
	var next_dir: int = int(pick[1])
	var ne = _edges[next_eid]
	v["edge"] = next_eid
	v["dir"] = next_dir
	v["t"] = 0.0
	v["lane"] = _lane_offset(ne)
	v["avoid"] = 0.0
	v["surface"] = str(ne["surface"])


func _remove_vehicle(v: Dictionary) -> void:
	var node: Node3D = v["node"]
	if is_instance_valid(node):
		node.queue_free()
	_vehicles.erase(v)


# ------------------------------------------------------------------ 3D models

func _spawn_vehicle_node(kind: String) -> Node3D:
	if not _templates.has(kind):
		_templates[kind] = _build_template(kind)
	var tpl = _templates[kind]
	if tpl == null:
		return null
	var node: Node3D = tpl.duplicate()
	var paint: MeshInstance3D = node.get_node_or_null("Paint")
	if paint != null and _palettes.has(kind):
		var mats: Array = _palettes[kind]
		paint.material_override = mats[_rng.randi_range(0, mats.size() - 1)]
	return node


func _palette(list: Array) -> Array:
	var out: Array = []
	for c in list:
		out.append(_mat(c, 0.25, 0.45))
	return out


func _part(parent: Node3D, size: Vector3, pos: Vector3, mat: StandardMaterial3D, name := "", rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	if rot != Vector3.ZERO:
		mi.rotation_degrees = rot
	if name != "":
		mi.name = name
	parent.add_child(mi)
	return mi


func _wheel(parent: Node3D, pos: Vector3, radius: float, width: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = width
	cm.radial_segments = 12
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _m_tyre
	mi.position = pos
	mi.rotation_degrees = Vector3(0, 0, 90)
	parent.add_child(mi)


## Solid box collider for the bus physics (layer 1, no mask: the bus hits it).
func _collider(parent: Node3D, width: float, height: float, length: float) -> void:
	var body := AnimatableBody3D.new()
	body.name = "HitBody"
	body.collision_layer = 1
	body.collision_mask = 0
	body.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(width, height, length)
	cs.shape = bs
	cs.position = Vector3(0.0, height * 0.5, 0.0)
	body.add_child(cs)
	parent.add_child(body)


func _build_template(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Tpl"
	match kind:
		"bus":
			_build_bus(root)
		"cng":
			_build_cng(root)
		"rickshaw":
			_build_rickshaw(root)
		"motorcycle":
			_build_motorcycle(root)
		_:
			_build_car(root)
	return root


func _build_car(root: Node3D) -> void:
	_palettes["car"] = _palette([
		Color(0.90, 0.90, 0.88), Color(0.68, 0.70, 0.72), Color(0.12, 0.12, 0.14),
		Color(0.62, 0.12, 0.10), Color(0.15, 0.30, 0.55), Color(0.18, 0.42, 0.25),
		Color(0.80, 0.68, 0.30), Color(0.36, 0.40, 0.45), Color(0.55, 0.30, 0.20),
	])
	if not _palettes.has("_car_paint"):
		_palettes["_car_paint"] = _mat(Color(0.8, 0.8, 0.8), 0.25, 0.45)
	_part(root, Vector3(1.72, 0.55, 4.1), Vector3(0, 0.63, 0), _palettes["_car_paint"], "Paint")
	_part(root, Vector3(1.76, 0.20, 4.14), Vector3(0, 0.36, 0), _m_dark)
	_part(root, Vector3(1.56, 0.50, 2.05), Vector3(0, 1.08, 0.12), _m_glass)
	_part(root, Vector3(1.50, 0.07, 1.72), Vector3(0, 1.34, 0.15), _palettes["_car_paint"])
	for z in [-1.30, 1.35]:
		for x in [-0.80, 0.80]:
			_wheel(root, Vector3(x, 0.34, z), 0.32, 0.22)
	for x in [-0.56, 0.56]:
		_part(root, Vector3(0.36, 0.16, 0.08), Vector3(x, 0.68, -2.06), _m_light)
		_part(root, Vector3(0.36, 0.14, 0.08), Vector3(x, 0.72, 2.06), _m_tail)
	_part(root, Vector3(0.40, 0.14, 0.06), Vector3(0, 0.50, -2.08), _m_cream)
	_collider(root, 1.8, 1.45, 4.2)


func _build_bus(root: Node3D) -> void:
	_palettes["bus"] = _palette([
		Color(0.03, 0.40, 0.20), Color(0.10, 0.30, 0.55), Color(0.55, 0.12, 0.10), Color(0.16, 0.44, 0.34),
	])
	if not _palettes.has("_bus_paint"):
		_palettes["_bus_paint"] = _mat(Color(0.03, 0.40, 0.20), 0.2, 0.5)
	_part(root, Vector3(2.36, 1.45, 9.4), Vector3(0, 1.05, 0), _palettes["_bus_paint"], "Paint")
	_part(root, Vector3(2.36, 1.20, 9.0), Vector3(0, 2.35, 0), _m_glass)
	_part(root, Vector3(2.40, 0.22, 9.5), Vector3(0, 3.04, 0), _m_cream)
	_part(root, Vector3(2.39, 0.14, 9.5), Vector3(0, 1.62, 0), _m_cream)
	for z in [-4.72, 4.72]:
		_part(root, Vector3(2.38, 1.25, 0.2), Vector3(0, 2.35, z), _palettes["_bus_paint"])
	for z in [-4.40, -3.20, -2.00, -0.80, 0.40, 1.60, 2.80, 4.00]:
		for x in [-1.19, 1.19]:
			_part(root, Vector3(0.06, 1.22, 0.18), Vector3(x, 2.35, z), _palettes["_bus_paint"])
	_part(root, Vector3(2.1, 1.2, 0.06), Vector3(0, 2.30, -4.70), _m_glass)
	for z in [-3.4, 3.2]:
		for x in [-1.02, 1.02]:
			_wheel(root, Vector3(x, 0.48, z), 0.48, 0.28)
	for x in [-0.78, 0.78]:
		_part(root, Vector3(0.40, 0.20, 0.08), Vector3(x, 0.95, -4.74), _m_light)
		_part(root, Vector3(0.36, 0.22, 0.08), Vector3(x, 1.05, 4.74), _m_tail)
	_part(root, Vector3(2.36, 0.26, 0.2), Vector3(0, 0.52, -4.70), _m_dark)
	_collider(root, 2.45, 3.1, 9.6)


func _build_cng(root: Node3D) -> void:
	_palettes["cng"] = _palette([
		Color(0.05, 0.42, 0.20), Color(0.06, 0.36, 0.18), Color(0.10, 0.30, 0.52), Color(0.08, 0.46, 0.32),
	])
	if not _palettes.has("_cng_paint"):
		_palettes["_cng_paint"] = _mat(Color(0.05, 0.42, 0.20), 0.2, 0.5)
	var paint: StandardMaterial3D = _palettes["_cng_paint"]
	_part(root, Vector3(1.34, 0.52, 2.30), Vector3(0, 0.62, 0), paint, "Paint")
	_part(root, Vector3(1.38, 0.12, 2.20), Vector3(0, 1.86, 0.02), paint)
	_part(root, Vector3(1.30, 0.06, 2.0), Vector3(0, 1.30, -1.10), paint)
	_part(root, Vector3(1.18, 0.72, 0.06), Vector3(0, 1.42, -1.06), _m_glass)
	for z in [-1.02, -0.10, 0.95]:
		for x in [-0.64, 0.64]:
			_part(root, Vector3(0.06, 0.82, 0.07), Vector3(x, 1.42, z), paint)
	_part(root, Vector3(0.08, 0.80, 0.07), Vector3(0, 1.42, 0.98), paint)
	_part(root, Vector3(1.36, 0.08, 2.34), Vector3(0, 0.88, 0), _m_dark)
	_wheel(root, Vector3(0, 0.30, -0.95), 0.30, 0.14)
	for x in [-0.62, 0.62]:
		_wheel(root, Vector3(x, 0.32, 0.82), 0.32, 0.16)
	_part(root, Vector3(0.26, 0.14, 0.08), Vector3(0, 0.78, -1.17), _m_light)
	_part(root, Vector3(0.20, 0.12, 0.08), Vector3(0, 0.78, 1.17), _m_tail)
	_part(root, Vector3(0.50, 0.30, 0.06), Vector3(0, 1.05, -1.17), _m_cream)
	_collider(root, 1.4, 1.95, 2.4)


func _build_rickshaw(root: Node3D) -> void:
	_palettes["rickshaw"] = _palette([
		Color(0.72, 0.10, 0.10), Color(0.10, 0.34, 0.62), Color(0.08, 0.48, 0.24), Color(0.55, 0.20, 0.55),
		Color(0.85, 0.55, 0.10),
	])
	if not _palettes.has("_rick_paint"):
		_palettes["_rick_paint"] = _mat(Color(0.72, 0.10, 0.10), 0.1, 0.5)
	var paint: StandardMaterial3D = _palettes["_rick_paint"]
	_part(root, Vector3(0.95, 0.10, 0.90), Vector3(0, 0.92, 0.38), _m_seat)
	_part(root, Vector3(0.95, 0.12, 1.05), Vector3(0, 1.00, 0.38), paint, "Paint")
	_part(root, Vector3(0.98, 0.72, 0.10), Vector3(0, 1.42, 0.82), _m_seat)
	_part(root, Vector3(1.06, 0.10, 1.15), Vector3(0, 1.98, 0.38), paint)
	_part(root, Vector3(1.02, 0.62, 0.08), Vector3(0, 1.62, 0.86), paint)
	_part(root, Vector3(0.34, 0.34, 0.05), Vector3(0, 1.55, -0.16), _m_seat)
	_part(root, Vector3(0.36, 0.08, 0.40), Vector3(0, 1.10, -0.62), _m_seat)
	_part(root, Vector3(0.12, 0.55, 0.12), Vector3(0, 0.78, -0.95), _m_dark)
	_part(root, Vector3(0.62, 0.06, 0.06), Vector3(0, 1.12, -1.06), _m_chrome)
	_part(root, Vector3(0.34, 0.36, 0.10), Vector3(0, 1.30, -0.30), _m_seat)
	_part(root, Vector3(0.24, 0.24, 0.24), Vector3(0, 1.68, -0.30), _m_dark)
	_wheel(root, Vector3(0, 0.58, -1.16), 0.58, 0.07)
	for x in [-0.60, 0.60]:
		_wheel(root, Vector3(x, 0.58, 0.55), 0.58, 0.07)
	_part(root, Vector3(0.22, 0.12, 0.08), Vector3(0, 0.92, -1.42), _m_light)
	_collider(root, 1.4, 2.05, 2.6)


func _build_motorcycle(root: Node3D) -> void:
	_palettes["motorcycle"] = _palette([
		Color(0.62, 0.10, 0.10), Color(0.10, 0.10, 0.12), Color(0.14, 0.30, 0.55),
		Color(0.55, 0.58, 0.62), Color(0.20, 0.45, 0.25),
	])
	if not _palettes.has("_moto_paint"):
		_palettes["_moto_paint"] = _mat(Color(0.62, 0.10, 0.10), 0.25, 0.4)
	var paint: StandardMaterial3D = _palettes["_moto_paint"]
	_part(root, Vector3(0.24, 0.32, 1.30), Vector3(0, 0.64, 0), paint, "Paint")
	_part(root, Vector3(0.30, 0.12, 0.72), Vector3(0, 0.88, 0.22), _m_seat)
	_part(root, Vector3(0.30, 0.22, 0.40), Vector3(0, 0.86, -0.28), paint)
	_part(root, Vector3(0.66, 0.06, 0.06), Vector3(0, 1.08, -0.58), _m_dark)
	_part(root, Vector3(0.10, 0.34, 0.10), Vector3(0, 0.90, -0.58), _m_dark)
	_part(root, Vector3(0.18, 0.16, 0.08), Vector3(0, 0.98, -0.72), _m_light)
	_part(root, Vector3(0.18, 0.12, 0.08), Vector3(0, 0.80, 0.78), _m_tail)
	# Rider.
	_part(root, Vector3(0.38, 0.52, 0.28), Vector3(0, 1.22, 0.12), _m_seat)
	_part(root, Vector3(0.24, 0.24, 0.24), Vector3(0, 1.66, 0.08), _m_dark)
	_wheel(root, Vector3(0, 0.30, -0.66), 0.30, 0.10)
	_wheel(root, Vector3(0, 0.30, 0.66), 0.30, 0.12)
	_collider(root, 0.9, 1.65, 1.9)
