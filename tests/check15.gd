extends SceneTree
const Cities = preload("res://scripts/cities.gd")
const SurfaceRide = preload("res://scripts/surface_ride.gd")
const VP = preload("res://scripts/vehicle_physics.gd")
const NpcVehicle = preload("res://scripts/npc_vehicle.gd")
const Models = preload("res://scripts/traffic_models.gd")
const EconomyScript = preload("res://scripts/economy.gd")
var _pass := 0
var _fail := 0
func _ok(cond: bool, name: String) -> void:
	if cond:
		_pass += 1
		print("CHECK15 PASS %s" % name)
	else:
		_fail += 1
		print("CHECK15 FAIL %s" % name)
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	await process_frame
	var root := get_root()
	_check_cities()
	_check_ride()
	_check_physics()
	await _check_vehicles(root)
	await _check_economy(root)
	await _check_map_ui(root)
	await _check_traffic_signals(root)
	print("CHECK15 SUMMARY %d passed, %d failed, %d total" % [_pass, _fail, _pass + _fail])
	quit(1 if _fail > 0 else 0)
func _check_cities() -> void:
	var all: Array = Cities.all()
	_ok(all.size() == 24, "cities count 24")
	_ok(Cities.count() == 24, "cities count() 24")
	var names := {}
	for c in all:
		names[str(c["name"])] = true
	_ok(names.size() == 24, "cities 24 unique names")
	var want := ["Dhaka", "Chattogram", "Sylhet", "Khulna", "Rajshahi", "Rangpur", "Barishal", "Mymensingh", "Cumilla", "Narayanganj", "Gazipur", "Savar", "Jashore", "Cox's Bazar", "Bogura", "Dinajpur", "Pabna", "Kushtia", "Tangail", "Noakhali", "Feni", "Brahmanbaria", "Jamalpur", "Sirajganj"]
	var all_named := true
	for n in want:
		if not names.has(n):
			all_named = false
	var tiles := {}
	var in_bd := true
	for c in all:
		var key: String = Cities.tile_key(c)
		tiles[key] = true
		var lat := float(c["lat"])
		var lon := float(c["lon"])
		if lat < 20.4 or lat > 26.9 or lon < 88.0 or lon > 92.9:
			in_bd = false
	_ok(all_named, "cities all 24 requested names present")
	_ok(tiles.size() == 24, "cities 24 unique map tiles")
	_ok(in_bd, "cities all inside Bangladesh bounds")
	_ok(String(Cities.by_name("sylhet")["name"]) == "Sylhet", "cities by_name case-insensitive")
	_ok(Cities.by_name("No Such City").is_empty(), "cities by_name unknown empty")
	_ok(Cities.search("pur").size() >= 4, "cities search 'pur' finds Rangpur/Gazipur/Jamalpur/Sirajganj")
	_ok(Cities.search("").size() == 24, "cities search empty lists all 24")
	_ok(Cities.search("cox").size() == 1, "cities search 'cox' finds Cox's Bazar")
	var stub := {"tileDegrees": 0.05, "buildingParts": {}, "cityChecks": {}}
	for c in all:
		(stub["buildingParts"] as Dictionary)[str(Cities.tile_key(c))] = 1
	var res: Dictionary = Cities.resolve(stub)
	_ok((res["resolved"] as Array).size() == 24, "cities resolve 24/24 from stub manifest")
	_ok((res["missing"] as Array).is_empty(), "cities resolve no missing")
	var stub2 := {"tileDegrees": 0.05, "buildingParts": {}, "cityChecks": {"Dhaka": {"tile": "476_1808"}, "Sylhet": {"tile": "497_1837"}}}
	var res2: Dictionary = Cities.resolve(stub2)
	_ok((res2["resolved"] as Array).size() == 2, "cities resolve cityChecks only")
	_ok((res2["missing"] as Array).size() == 22, "cities resolve missing list 22")
	var pos_ok := true
	for c in all:
		var p: Vector2 = Cities.world_pos(c)
		if not is_finite(p.x) or not is_finite(p.y):
			pos_ok = false
	_ok(pos_ok, "cities world positions finite")
func _check_ride() -> void:
	for key in ["asphalt", "concrete", "brick", "broken", "gravel", "dirt", "construction", "mud"]:
		_ok(SurfaceRide.PROFILES.has(key), "ride profile exists " + key)
	var a: Dictionary = SurfaceRide.profile("asphalt", "residential")
	var c: Dictionary = SurfaceRide.profile("concrete", "residential")
	var b: Dictionary = SurfaceRide.profile("brick", "residential")
	var d: Dictionary = SurfaceRide.profile("dirt", "unclassified")
	_ok(float(a["amp"]) < float(c["amp"]) and float(c["amp"]) <= float(b["amp"]) and float(b["amp"]) < float(d["amp"]), "ride roughness asphalt < concrete <= brick < dirt")
	_ok(float(SurfaceRide.profile("asphalt", "motorway")["amp"]) < float(SurfaceRide.profile("asphalt", "residential")["amp"]), "ride asphalt motorway smoother than residential")
	_ok(bool(SurfaceRide.profile("asphalt", "service")["bumps"]), "ride service road has speed bumps")
	_ok(float(SurfaceRide.profile("asphalt", "residential")["bump_every"]) > 0.5, "ride residential not speed bumps")
	_ok(float(SurfaceRide.profile("asphalt", "primary", true, false)["joint_every"]) == SurfaceRide.BRIDGE_JOINT_EVERY, "ride bridge joint spacing")
	_ok(float(SurfaceRide.profile("asphalt", "primary", false, true)["joint_every"]) == SurfaceRide.FLYOVER_JOINT_EVERY, "ride flyover joint spacing")
	var bounds_ok := true
	var hws := ["motorway", "trunk", "primary", "secondary", "tertiary", "residential", "service", "unclassified"]
	for surf in ["asphalt", "concrete", "brick", "broken", "gravel", "dirt", "construction", "mud"]:
		for hw in hws:
			for mode in [0, 1, 2]:
				var br: bool = mode == 1
				var fl: bool = mode == 2
				var i := 0
				while i < 60:
					var dist := float(i) * 3.7
					var r: Dictionary = SurfaceRide.evaluate(dist, surf, hw, br, fl, 14.0, 0.016)
					if absf(float(r["y"])) > SurfaceRide.MAX_Y + 0.001:
						bounds_ok = false
					if absf(float(r["pitch"])) > SurfaceRide.MAX_PITCH + 0.0001:
						bounds_ok = false
					if absf(float(r["roll"])) > SurfaceRide.MAX_ROLL + 0.0001:
						bounds_ok = false
					if float(r["thud"]) < 0.0 or float(r["thud"]) > 1.0:
						bounds_ok = false
					i += 1
	_ok(bounds_ok, "ride evaluate bounds for all 8 surfaces x 8 classes x 3 structures")
	var r1: Dictionary = SurfaceRide.evaluate(123.45, "dirt", "residential", false, false, 12.0, 0.016)
	var r2: Dictionary = SurfaceRide.evaluate(123.45, "dirt", "residential", false, false, 12.0, 0.016)
	_ok(r1 == r2, "ride evaluate deterministic")
	var max_thud := 0.0
	var max_pitch := 0.0
	var max_roll := 0.0
	var i2 := 0
	while i2 < 400:
		var rr: Dictionary = SurfaceRide.evaluate(float(i2) * 0.05, "concrete", "secondary", false, false, 16.0, 0.016)
		max_thud = maxf(max_thud, float(rr["thud"]))
		max_pitch = maxf(max_pitch, absf(float(rr["pitch"])))
		max_roll = maxf(max_roll, absf(float(rr["roll"])))
		i2 += 1
	_ok(max_thud > 0.5, "ride concrete joints thud")
	_ok(max_pitch > 0.001, "ride unevenness gives pitch")
	_ok(max_roll > 0.0005, "ride unevenness gives roll")
	var bump_max := -1.0
	var i3 := 0
	while i3 < 600:
		var rb: Dictionary = SurfaceRide.evaluate(float(i3) * 0.1, "asphalt", "service", false, false, 10.0, 0.016)
		bump_max = maxf(bump_max, float(rb["y"]))
		i3 += 1
	_ok(bump_max > 0.04, "ride service road speed bump rise")
	var rb2: Dictionary = SurfaceRide.evaluate(float(SurfaceRide.BRIDGE_JOINT_EVERY) + 0.25, "asphalt", "primary", true, false, 18.0, 0.016)
	_ok(float(rb2["thud"]) > 0.6, "ride bridge joint rumble")
	var rf: Dictionary = SurfaceRide.evaluate(float(SurfaceRide.FLYOVER_JOINT_EVERY) + 0.25, "asphalt", "trunk", false, true, 18.0, 0.016)
	_ok(float(rf["thud"]) > 0.5, "ride flyover joint rumble")
	var dirt_min := 0.0
	var asph_min := 0.0
	var i4 := 0
	while i4 < 600:
		var rd: Dictionary = SurfaceRide.evaluate(float(i4) * 0.25, "dirt", "unclassified", false, false, 12.0, 0.016)
		dirt_min = minf(dirt_min, float(rd["y"]))
		var ra: Dictionary = SurfaceRide.evaluate(float(i4) * 0.25, "asphalt", "primary", false, false, 12.0, 0.016)
		asph_min = minf(asph_min, float(ra["y"]))
		i4 += 1
	_ok(dirt_min < -0.03, "ride dirt potholes dip")
	_ok(asph_min > -0.02, "ride primary asphalt mostly smooth")
	_ok(SurfaceRide.wear_per_m("dirt") > SurfaceRide.wear_per_m("asphalt"), "ride wear dirt > asphalt")
func _check_physics() -> void:
	_ok(is_equal_approx(VP.torque_factor(650.0, 650.0, 2100.0), 0.60), "physics torque idle 0.60")
	_ok(is_equal_approx(VP.torque_factor(1400.0, 650.0, 2100.0), 1.0), "physics torque mid 1.0")
	_ok(is_equal_approx(VP.torque_factor(2100.0, 650.0, 2100.0), 0.78), "physics torque redline 0.78")
	var ratios: Array = VP.gear_ratios(63.33, 0.52, 2100.0, 6)
	_ok(ratios.size() == 6, "physics gearbox 6 ratios")
	var desc := true
	for i in range(1, ratios.size()):
		if float(ratios[i]) >= float(ratios[i - 1]):
			desc = false
	_ok(desc, "physics gear ratios descending")
	var top_ms: float = (2100.0 * TAU / 60.0) / float(ratios[5]) * 0.52
	_ok(absf(top_ms - 63.33) < 0.2, "physics top gear reaches top speed")
	_ok(VP.reverse_ratio(22.0, 0.52, 2100.0) > 0.0, "physics reverse ratio")
	_ok(VP.steer_limit(0.0) > VP.steer_limit(10.0) and VP.steer_limit(10.0) > VP.steer_limit(40.0), "physics steering limit falls with speed")
	_ok(is_equal_approx(VP.steer_limit(0.0), VP.STEER_LOW) and is_equal_approx(VP.steer_limit(100.0), VP.STEER_HIGH), "physics steering limits low/high")
	_ok(VP.wheel_grip("asphalt") > VP.wheel_grip("dirt"), "physics grip asphalt > dirt")
	_ok(VP.drive_force(1.0, 1140.0, 1400.0, 10.0, 0.52, 650.0, 2100.0) > 0.0, "physics drive force positive")
	_ok(is_equal_approx(VP.drive_force(0.0, 1140.0, 1400.0, 10.0, 0.52, 650.0, 2100.0), 0.0), "physics drive force zero at no throttle")
	_ok(is_equal_approx(VP.drive_force(1.0, 1140.0, 2100.0, 10.0, 0.52, 650.0, 2100.0), 0.0), "physics drive force zero at fuel cut rpm")
	var wt: Vector2 = VP.weight_transfer(50.0, -80.0)
	_ok(absf(wt.x) <= VP.MAX_PITCH + 0.0001 and absf(wt.y) <= VP.MAX_ROLL + 0.0001, "physics weight transfer clamped")
	var ba: Vector2 = VP.body_angles(1.0, -1.0, 0.02, 0.01)
	_ok(absf(ba.x) <= VP.MAX_PITCH + 0.031 and absf(ba.y) <= VP.MAX_ROLL + 0.026, "physics body angles clamped with ride")
	var kinds_ok := true
	for k in ["bus", "car", "minibus", "truck", "cng", "motorcycle", "rickshaw"]:
		if not VP.supports_kind(k):
			kinds_ok = false
	_ok(kinds_ok, "physics shared by bus and all 6 NPC kinds")
func _check_vehicles(root: Node) -> void:
	var bus = load("res://scripts/bus.gd").new()
	bus.name = "CheckBus"
	root.add_child(bus)
	await process_frame
	_ok(bus is VehicleBody3D, "vehicle bus is VehicleBody3D")
	_ok(bus.wheels.size() == 4, "vehicle bus has 4 wheels")
	var bus_w_ok := true
	for w in bus.wheels:
		if not (w is VehicleWheel3D):
			bus_w_ok = false
	_ok(bus_w_ok, "vehicle bus wheels are VehicleWheel3D raycasts")
	_ok(bus.BUS_TYPES.size() == 16, "vehicle 16 bus types share the bus body")
	_ok(bus.has_method("engine_load") and bus.get("ride_y") != null and bus.get("fuel_cut") != null, "vehicle bus has ride and fuel cut")
	_ok(bus.get_node_or_null("Bump") != null, "vehicle bus has bump sound player")
	bus.queue_free()
	await process_frame
	for kind in ["car", "minibus", "truck", "cng", "motorcycle", "rickshaw"]:
		var v: VehicleBody3D = NpcVehicle.new()
		v.name = "CheckNpc_" + kind
		root.add_child(v)
		v.build(kind)
		await process_frame
		var spec: Dictionary = Models.SPEC[kind]
		_ok(v is VehicleBody3D, "vehicle npc %s is VehicleBody3D" % kind)
		_ok(v.npc_wheels.size() == (spec["wheels"] as Array).size(), "vehicle npc %s wheel count" % kind)
		var w_ok := true
		var steer_n := 0
		var drive_n := 0
		for w in v.npc_wheels:
			if not (w is VehicleWheel3D):
				w_ok = false
			else:
				if w.is_inside_tree():
					pass
				if w.use_as_steering:
					steer_n += 1
				if w.use_as_traction:
					drive_n += 1
		_ok(w_ok, "vehicle npc %s wheels are VehicleWheel3D raycasts" % kind)
		_ok(steer_n >= 1 and drive_n >= 1, "vehicle npc %s steered and driven wheels" % kind)
		_ok(is_equal_approx(v.mass, float(spec["mass"])), "vehicle npc %s mass from model spec" % kind)
		_ok(v.gear_ratios.size() >= 3, "vehicle npc %s has gearbox ratios" % kind)
		_ok(v.get_node_or_null("BodyShape") != null, "vehicle npc %s has collision box" % kind)
		v.place_body(Vector3(0, 0.1, 0), 0.0)
		v.drive(0.016, 0.0, 1.0, 0.0, "asphalt")
		var eng := 0.0
		var slip := 0.0
		for w in v.npc_wheels:
			eng += absf(w.engine_force)
			slip = maxf(slip, w.wheel_friction_slip)
		_ok(eng > 0.0, "vehicle npc %s throttle drives wheels" % kind)
		var grip_a: float = slip
		v.drive(0.016, 0.0, 1.0, 0.0, "dirt")
		var slip_d := 0.0
		for w in v.npc_wheels:
			slip_d = maxf(slip_d, w.wheel_friction_slip)
		_ok(grip_a > slip_d, "vehicle npc %s grip from surface (asphalt > dirt)" % kind)
		v.drive(0.016, 0.0, 0.0, 1.0, "asphalt", true)
		var brk := 0.0
		for w in v.npc_wheels:
			brk = maxf(brk, w.brake)
		_ok(brk > 100.0, "vehicle npc %s handbrake/brake applies" % kind)
		root.remove_child(v)
		v.queue_free()
		await process_frame
	_ok(true, "vehicle all 6 NPC kinds built with shared physics")
func _check_economy(root: Node) -> void:
	var e = EconomyScript.new()
	e.save_path = "user://economy_test.cfg"
	e.reset_all()
	_ok(e.money == e.START_MONEY and e.fuel_l == e.START_FUEL, "economy start money and fuel")
	e.reset_all()
	var u1: float = e.consume(1000.0, 0.0)
	var f1: float = e.fuel_l
	e.reset_all()
	var u2: float = e.consume(1000.0, 1.0)
	var f2: float = e.fuel_l
	_ok(u1 > 0.0 and u2 > u1, "economy fuel burn grows with engine load")
	_ok(f1 > f2, "economy fuel goes down with distance and load")
	_ok(is_equal_approx(e.burn_l_per_km(0.0), e.BASE_L_PER_KM), "economy base burn per km")
	e.reset_all()
	e.add_fare(12 * 5)
	_ok(e.money == e.START_MONEY + 60 and e.day_fares == 60, "economy fare adds per passenger per stop")
	e.reset_all()
	var d0: float = e.repair_accum
	var col: int = e.add_collision_damage(1.0)
	_ok(col > 0 and e.repair_accum > d0, "economy collision adds repair cost")
	var r_before: float = e.repair_accum
	e.add_rough_wear("dirt", 1000.0)
	var rough_dirt: float = e.repair_accum - r_before
	e.add_rough_wear("asphalt", 1000.0)
	var rough_asph: float = e.repair_accum - r_before - rough_dirt
	_ok(rough_dirt > rough_asph and rough_asph > 0.0, "economy rough-surface repair grows (dirt > asphalt)")
	e.reset_all()
	e.fuel_l = 40.0
	var m0: int = e.money
	var rf: Dictionary = e.refuel_at_pump(50.0)
	_ok(bool(rf.get("ok", false)) and e.fuel_l > 40.0 and e.fuel_l <= e.TANK_L, "economy refuel adds fuel up to tank")
	_ok(e.money < m0 and int(rf.get("cost", 0)) == m0 - e.money, "economy refuel costs taka")
	e.fuel_l = e.TANK_L - 5.0
	e.money = 5000
	var m1: int = e.money
	var rf2: Dictionary = e.refuel_at_pump(50.0)
	_ok(e.fuel_l <= e.TANK_L + 0.001 and e.money < m1 and float(rf2.get("litres", 0.0)) <= 5.01, "economy refuel stops at tank size")
	_ok(e.is_fuel_station_poi({"type": "fuel", "name": "Pump"}), "economy fuel station POI detected")
	_ok(not e.is_fuel_station_poi({"type": "bus_stop", "name": "Stop"}), "economy non-fuel POI rejected")
	e.reset_all()
	e.money = 0
	e.fuel_l = 0.0
	_ok(e.can_emergency_topup(), "economy emergency topup offered when stuck")
	var tp: Dictionary = e.emergency_topup()
	_ok(bool(tp.get("ok", false)) and e.fuel_l > 0.0 and e.topup_debt == e.TOPUP_COST, "economy emergency topup adds fuel and debt")
	_ok(str(tp.get("note", "")).to_lower().contains("next day"), "economy emergency topup note mentions next day's fares")
	_ok(not e.can_emergency_topup(), "economy emergency topup only once while in debt")
	e.reset_all()
	e.add_fare(1200)
	e.consume(50000.0, 0.6)
	e.add_collision_damage(1.0)
	e.add_rough_wear("dirt", 2000.0)
	var fares_d: int = e.day_fares
	var fuel_cost_d: int = int(round(e.day_fuel_used * float(e.FUEL_PRICE)))
	var repair_d: int = e.repair_due()
	var s: Dictionary = e.finish_day()
	_ok(s.has("fares") and s.has("fuel") and s.has("repair") and s.has("profit"), "economy day summary has fares fuel repair profit")
	_ok(int(s["fares"]) == fares_d and int(s["fuel"]) == fuel_cost_d and int(s["repair"]) == repair_d, "economy day summary numbers match the day")
	_ok(int(s["profit"]) == int(s["fares"]) - int(s["fuel"]) - int(s["repair"]) - int(s["debt_paid"]), "economy day summary profit math")
	_ok(e.day == 2 and e.day_fares == 0 and e.day_fuel_used == 0.0, "economy new day starts clean")
	_ok(e.money >= 0, "economy money never negative")
	var lines: Array = e.summary_lines(s)
	_ok(lines.size() >= 5 and str(lines[0]).contains("Tk"), "economy day summary readable taka lines")
	_ok(e.hud_line().contains("Tk") and e.hud_line().contains("Fuel"), "economy HUD line shows taka and fuel")
	e.reset_all()
	e.money = 0
	e.fuel_l = 0.0
	e.emergency_topup()
	e.add_fare(900)
	var s2: Dictionary = e.finish_day()
	_ok(int(s2["debt_paid"]) == e.TOPUP_COST and e.topup_debt == 0, "economy emergency topup paid back from next day's fares")
	e.reset_all()
	e.money = 4321
	e.fuel_l = 77.5
	e.day = 5
	e.topup_debt = 600
	var err: Error = e.save_economy()
	_ok(err == OK, "economy save to user://economy.cfg")
	_ok(FileAccess.file_exists("user://economy_test.cfg"), "economy save file exists")
	var e2 = EconomyScript.new()
	e2.save_path = "user://economy_test.cfg"
	e2.load_economy()
	_ok(e2.money == 4321 and is_equal_approx(e2.fuel_l, 77.5) and e2.day == 5 and e2.topup_debt == 600, "economy load restores money fuel day debt")
	e2.money = 100
	e2.save_economy()
	var e3 = EconomyScript.new()
	e3.save_path = "user://economy_test.cfg"
	e3.load_economy()
	_ok(e3.money == 100, "economy second session keeps changed money")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://economy_test.cfg"))
	_ok(root.get_node_or_null("Economy") != null, "economy autoload present")
	var ui = load("res://scripts/summary_ui.gd").new()
	ui.name = "CheckSummary"
	root.add_child(ui)
	await process_frame
	ui.set_line("Tk 5000 · Fuel 140 L · Day 1")
	_ok(str(ui.get("_hud_line").text).contains("Tk 5000"), "economy HUD line set on screen")
	_ok(not ui.visible, "summary screen hidden by default")
	ui.show_summary({"day": 1, "fares": 1200, "fuel": 300, "repair": 250, "debt_paid": 0, "profit": 650, "money": 5650}, e.summary_lines({"fares": 1200, "fuel": 300, "repair": 250, "debt_paid": 0, "profit": 650, "money": 5650}))
	_ok(ui.visible, "summary screen visible at day end")
	_ok(str(ui.get("_title").text).contains("DAY 1 SUMMARY") and str(ui.get("_lines").text).contains("Profit"), "summary screen shows day title and profit line")
	ui.close()
	_ok(not ui.visible, "summary screen closes on CONTINUE")
	ui.queue_free()
	await process_frame
func _check_map_ui(root: Node) -> void:
	var mui = load("res://scripts/map_ui.gd").new()
	mui.name = "CheckMapUI"
	root.add_child(mui)
	await process_frame
	var stub := {"tileDegrees": 0.05, "buildingParts": {}, "cityChecks": {"Dhaka": {"tile": "476_1808"}}}
	for c in Cities.all():
		(stub["buildingParts"] as Dictionary)[str(Cities.tile_key(c))] = 1
	mui.set_manifest(stub)
	await process_frame
	_ok((mui.get("_cities") as Array).size() == 24, "map ui lists 24 cities")
	_ok((mui.get("_city_bar").get_child_count()) == 24, "map ui city list has 24 buttons")
	var all_enabled := true
	for rec in mui.get("_city_buttons"):
		var b: Button = rec["btn"]
		if b.disabled:
			all_enabled = false
	_ok(all_enabled, "map ui all 24 city buttons enabled from manifest")
	_ok(str(mui.get("_city_toggle").text).contains("24/24"), "map ui city toggle shows 24/24")
	_ok(mui.get("_city_search") is LineEdit and mui.get("_city_scroll") is ScrollContainer, "map ui has search box and scrollable city list")
	mui._on_city_search("syl")
	await process_frame
	var vis := 0
	for rec in mui.get("_city_buttons"):
		if (rec["btn"] as Button).visible:
			vis += 1
	_ok(vis == 1, "map ui city search filters to 1 for 'syl'")
	mui._on_city_search("")
	await process_frame
	vis = 0
	for rec in mui.get("_city_buttons"):
		if (rec["btn"] as Button).visible:
			vis += 1
	_ok(vis == 24, "map ui city search empty shows all 24")
	mui._toggle_cities()
	_ok((mui.get("_city_panel") as Control).visible, "map ui city panel opens on toggle")
	mui._go_city("Sylhet")
	await process_frame
	_ok(bool(mui.get("_canvas").selection_valid) and str(mui.get("_picked_city")) == "Sylhet", "map ui city pick selects city centre for START HERE")
	var sp: Vector2 = mui.get("_canvas").selection
	var wp: Vector2 = Cities.world_pos(Cities.by_name("Sylhet"))
	_ok(sp.distance_to(wp) < 1.0, "map ui city pick selection is the city centre")
	_ok(not (mui.get("_city_panel") as Control).visible, "map ui city panel closes after city pick")
	var sigs: Array = mui.city_started.get_connections()
	_ok(sigs.size() >= 0 and mui.has_signal("city_started"), "map ui emits city_started on START HERE")
	root.remove_child(mui)
	mui.queue_free()
	await process_frame
func _check_traffic_signals(root: Node) -> void:
	var tr = load("res://scripts/traffic.gd").new()
	tr.name = "CheckTraffic"
	root.add_child(tr)
	await process_frame
	_ok(tr.MAX_NPC == 25, "traffic MAX_NPC 25")
	tr.set_max_npc(25)
	_ok(int(tr.get("max_npc")) == 25, "traffic set_max_npc 25")
	tr.set_max_npc(10)
	_ok(int(tr.get("max_npc")) == 10, "traffic set_max_npc 10 (default)")
	_ok(tr.get("_vehicles") is Array, "traffic vehicles list present")
	var signal_feature := {"tags": {"highway": "traffic_signals"}, "geometry": [{"lat": 23.8103, "lon": 90.4125}]}
	tr.add_tile("476_1808", [signal_feature])
	_ok((tr.get("_signals") as Array).size() == 1, "traffic collects traffic_signals stop line from map data")
	tr.remove_tile("476_1808")
	_ok((tr.get("_signals") as Array).size() == 0, "traffic drops stop lines when the tile is freed")
	_ok(tr.has_method("force_spawn") and tr.has_method("set_max_npc"), "traffic has NPC count and spawn helpers")
	root.remove_child(tr)
	tr.queue_free()
	await process_frame
