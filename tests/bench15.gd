extends SceneTree
var _main: Node
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	await process_frame
	var ps: PackedScene = load("res://main.tscn")
	_main = ps.instantiate()
	get_root().add_child(_main)
	await process_frame
	var traffic = _main.get("traffic")
	var waited := 0.0
	while waited < 40.0:
		await create_timer(0.5).timeout
		waited += 0.5
		if _main.get("_loaded") != null and (_main.get("_loaded") as Dictionary).size() >= 1:
			break
	var bus = _main.get("bus")
	var bpos: Vector3 = bus.global_position if bus != null else Vector3.ZERO
	await _measure(traffic, bpos, 10)
	await _measure(traffic, bpos, 25)
	_main.queue_free()
	await process_frame
	quit(0)
func _measure(traffic, bpos: Vector3, n: int) -> void:
	traffic.set_max_npc(n)
	var guard := 0
	while traffic._vehicles.size() < n and guard < 40:
		traffic.force_spawn(bpos, n - traffic._vehicles.size())
		await process_frame
		guard += 1
	var active: int = traffic._vehicles.size()
	for i in 180:
		traffic.update(0.0166667, bpos, Vector3.ZERO)
		await physics_frame
	var frames := 120
	var t0 := Time.get_ticks_usec()
	for i in frames:
		traffic.update(0.0166667, bpos, Vector3.ZERO)
		await physics_frame
	var t_phys := Time.get_ticks_usec() - t0
	var t1 := Time.get_ticks_usec()
	for i in frames:
		traffic.update(0.0166667, bpos, Vector3.ZERO)
	var t_logic := Time.get_ticks_usec() - t1
	var finite := true
	var on_road := 0
	var moving := 0
	var avg_speed := 0.0
	for v in traffic._vehicles:
		var node: Node3D = v["node"]
		var p: Vector3 = node.global_position
		if not is_finite(p.x) or not is_finite(p.y) or not is_finite(p.z):
			finite = false
		avg_speed += float(v["speed"])
		if float(v["speed"]) > 0.5:
			moving += 1
		if traffic.road_index != null and traffic.road_index.surface_at(p) != "dirt":
			on_road += 1
	avg_speed /= float(maxi(1, active))
	var logic_per := float(t_logic) / float(frames * maxi(1, active))
	var phys_per := float(t_phys) / float(frames * maxi(1, active))
	print("BENCH15 npc=%d active=%d logic_us_per_npc_frame=%.1f full_frame_us_per_npc=%.1f finite=%s on_road=%d/%d moving=%d avg_speed_ms=%.1f" % [n, active, logic_per, phys_per, str(finite), on_road, active, moving, avg_speed])
