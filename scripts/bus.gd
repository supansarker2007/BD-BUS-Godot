extends VehicleBody3D
const WHEEL_RADIUS := 0.52
const KMH_PER_MS := 3.6
const WHEEL_CIRC := TAU * WHEEL_RADIUS
const WHEEL_REST := 0.42
const SUSP_STIFF := 24.0
const SUSP_DIFF := 9.8 / (4.0 * SUSP_STIFF)
const MOUNT_Y := WHEEL_REST + WHEEL_RADIUS - SUSP_DIFF
const FRONT_Z := -3.35
const REAR_Z := 3.25
const HALF_TRACK := 1.12
const MAX_BRAKE := 320.0
const HANDBRAKE := 360.0
const IDLE_RPM := 650.0
const MAX_RPM := 2100.0
const SHIFT_UP_RPM := 1860.0
const SHIFT_DOWN_RPM := 1040.0
const KICKDOWN_RPM := 1180.0
const SHIFT_TIME_UP := 0.22
const SHIFT_TIME_DOWN := 0.16
const SHIFT_BLEND_TIME := 0.18
const GEAR_SPREAD := 1.40
const REVERSE_TOP_KMH := 22.0
const GEAR_EFF := 0.88
const AIR_DRAG := 0.16
## Arcade drivetrain multipliers: strong pull on all buses, with a soft launch
## (auto-clutch) and a faster class order: AC coach > company > local/city.
const ENGINE_POWER_SCALE := 3.0
const REVERSE_POWER_SCALE := 0.36
const THROTTLE_UP_RATE := 2.6
const THROTTLE_DOWN_RATE := 5.0
const BRAKE_UP_RATE := 3.6
const BRAKE_DOWN_RATE := 7.0
const BRAKE_SOFT := 0.22
const LAUNCH_CLUTCH_MIN := 0.52
const LAUNCH_CLUTCH_SPEED := 9.0
const STEER_LOW := 0.52
const STEER_HIGH := 0.10
const STEER_RATE := 1.9
const STEER_RATE_HIGH := 0.75
const STEER_RETURN_GAIN := 1.35
const ROLL_K := 0.016
const PITCH_K := 0.010
const MAX_ROLL := 0.075
const MAX_PITCH := 0.055
const LEAN_SMOOTH := 5.0
const GROUND_Y := 0.07
const SurfaceRide := preload("res://scripts/surface_ride.gd")
const VP := preload("res://scripts/vehicle_physics.gd")
var ride_dist := 0.0
var ride_y := 0.0
var ride_pitch := 0.0
var ride_roll := 0.0
var ride_thud := 0.0
var ride_rough := 0.0
var road_info: Dictionary = {}
var fuel_cut := false
var _bump_player: AudioStreamPlayer = null
var _bump_cd := 0.0
var _thud_hits := 0
const BUS_IDS := ["hea", "hanif", "shyamoli", "ena", "sr", "eagle", "akota", "alhamra",
	"shahfateh", "sakura", "deshtravels", "soudia", "greenline", "shohag", "bikash", "brtc"]
var BUS_TYPES: Array = []
var road_index: RefCounted = null
var input_throttle := 0.0
var input_steer := 0.0
var handbrake_input := false
var gear := "D"
var indicator := 0
var horn_on := false
var bus_type_index := 0
var bus_type_name := ""
var bus_class := ""
var top_speed_kmh := 228.0
var top_speed_ms := 63.33
var gear_index := 1
var gear_ratios: Array = []
var reverse_ratio := 18.0
var bus_rpm := IDLE_RPM
var shifting := false
var gear_change_count := 0
var engine_torque := 1150.0
var bus_id := ""
var bus_operator := ""
var bus_seats := 40
var bus_fare := 0
var horn_hz: Array = [410.0, 516.0]
var bus_engine_hz := 90.0
var speed_kmh := 0.0
var current_surface := "asphalt"
var wheels: Array = []
var model: Node3D
var road_name := ""
var _steering := 0.0
var _blink := 0.0
var _horn_player: AudioStreamPlayer
var _last_vel := Vector3.ZERO
var _lat_accel := 0.0
var _long_accel := 0.0
var _lean_x := 0.0
var _lean_z := 0.0
var _shift_timer := 0.0
var _shift_to := 1
var _shift_blend := 1.0
var _pedal := 0.0
var _brake_pedal := 0.0
var _mass := 10600.0
var _engine_brake := 0.0
func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	mass = _mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.88, 0.20)
	can_sleep = false
	continuous_cd = true
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.9
	_make_bump_player()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.42, 2.05, 10.4)
	shape.shape = box
	shape.position = Vector3(0.0, 2.20, 0.0)
	add_child(shape)
	var defs := [
		{"x": -HALF_TRACK, "z": FRONT_Z, "steer": true},
		{"x": HALF_TRACK, "z": FRONT_Z, "steer": true},
		{"x": -HALF_TRACK, "z": REAR_Z, "steer": false},
		{"x": HALF_TRACK, "z": REAR_Z, "steer": false},
	]
	for d in defs:
		var w := VehicleWheel3D.new()
		w.position = Vector3(float(d["x"]), MOUNT_Y, float(d["z"]))
		w.use_as_steering = bool(d["steer"])
		w.use_as_traction = not bool(d["steer"])
		w.wheel_radius = WHEEL_RADIUS
		w.wheel_rest_length = WHEEL_REST
		w.suspension_travel = 0.22
		w.suspension_stiffness = SUSP_STIFF
		w.suspension_max_force = 90000.0
		w.damping_compression = 2.0
		w.damping_relaxation = 2.6
		w.wheel_friction_slip = 1.65
		w.wheel_roll_influence = 0.25
		add_child(w)
		wheels.append(w)
	_load_bus_types()
	_horn_player = AudioStreamPlayer.new()
	_horn_player.name = "Horn"
	_horn_player.stream = _make_horn_stream()
	_horn_player.volume_db = -9.0
	add_child(_horn_player)
	set_bus_type(bus_type_index)
func _load_bus_types() -> void:
	BUS_TYPES = []
	for id in BUS_IDS:
		var cfg := ConfigFile.new()
		var path := "res://buses/%s/spec.cfg" % id
		if cfg.load(path) != OK:
			push_warning("BD BUS: cannot load " + path)
			continue
		BUS_TYPES.append({
			"id": id, "name": str(cfg.get_value("bus", "name", id)), "op": str(cfg.get_value("bus", "op", id)),
			"cls": str(cfg.get_value("bus", "cls", "Local bus")), "top_kmh": float(cfg.get_value("bus", "top", 140.0)),
			"torque": float(cfg.get_value("bus", "torque", 470.0)), "mass": float(cfg.get_value("bus", "mass", 10700.0)),
			"seats": int(cfg.get_value("bus", "seats", 40)), "fare": int(cfg.get_value("bus", "fare", 0)),
			"eng": float(cfg.get_value("bus", "eng", 80.0)), "horn_hz": cfg.get_value("bus", "horn_hz", [410.0, 516.0]),
		})
func _set_model(id: String) -> void:
	if model != null:
		if model.get_parent() != null:
			model.get_parent().remove_child(model)
		model.queue_free()
		model = null
	var path := "res://buses/%s/bus.tscn" % id
	if not ResourceLoader.exists(path):
		push_warning("BD BUS: missing bus scene " + path)
		return
	var ps: PackedScene = load(path)
	if ps == null:
		return
	var node: Node3D = ps.instantiate()
	node.name = "Model"
	add_child(node)
	model = node
	node.build(wheels)
func set_bus_by_id(id: String) -> bool:
	for i in BUS_TYPES.size():
		if str(BUS_TYPES[i]["id"]) == id:
			set_bus_type(i)
			return true
	return false
func set_bus_type(index: int) -> void:
	if BUS_TYPES.is_empty():
		_load_bus_types()
	if BUS_TYPES.is_empty():
		return
	bus_type_index = posmod(index, BUS_TYPES.size())
	var t: Dictionary = BUS_TYPES[bus_type_index]
	bus_id = str(t["id"])
	bus_type_name = str(t["name"])
	bus_operator = str(t.get("op", bus_type_name))
	bus_class = str(t["cls"])
	bus_seats = int(t.get("seats", 40))
	bus_fare = int(t.get("fare", 0))
	bus_engine_hz = float(t.get("eng", 80.0))
	var hz = t.get("horn_hz", [410.0, 516.0])
	if hz is Array and hz.size() >= 2:
		horn_hz = [float(hz[0]), float(hz[1])]
	if _horn_player != null:
		var was_playing := _horn_player.playing
		_horn_player.stream = _make_horn_stream()
		if was_playing:
			_horn_player.play()
	_set_model(bus_id)
	top_speed_kmh = float(t["top_kmh"])
	top_speed_ms = top_speed_kmh / 3.6
	engine_torque = float(t["torque"])
	_mass = float(t["mass"])
	if is_inside_tree():
		mass = _mass
	gear_ratios = VP.gear_ratios(top_speed_ms, WHEEL_RADIUS, MAX_RPM)
	reverse_ratio = VP.reverse_ratio(REVERSE_TOP_KMH, WHEEL_RADIUS, MAX_RPM)
	gear_index = 1
	shifting = false
	_shift_timer = 0.0
	_shift_blend = 1.0
	bus_rpm = IDLE_RPM
func cycle_bus_type() -> void:
	set_bus_type(bus_type_index + 1)
func current_ratio() -> float:
	if gear == "R":
		return reverse_ratio
	if gear == "D":
		return float(gear_ratios[clampi(gear_index, 1, 6) - 1])
	return 0.0
func gear_label() -> String:
	if gear == "D":
		return "D%d" % gear_index
	return gear
func _torque_factor(rpm: float) -> float:
	# Clear power band: soft off idle, strong mid range, falls off near redline.
	if rpm <= 1350.0:
		return lerpf(0.55, 1.0, clampf((rpm - IDLE_RPM) / (1350.0 - IDLE_RPM), 0.0, 1.0))
	if rpm <= 1780.0:
		return 1.0
	return lerpf(1.0, 0.82, clampf((rpm - 1780.0) / (MAX_RPM - 1780.0), 0.0, 1.0))
func _launch_clutch(speed: float) -> float:
	# Auto-clutch: never stalls, slips at low speed so the bus starts heavy,
	# then locks up for full pull.
	return clampf(LAUNCH_CLUTCH_MIN + (1.0 - LAUNCH_CLUTCH_MIN) * clampf(absf(speed) / LAUNCH_CLUTCH_SPEED, 0.0, 1.0), LAUNCH_CLUTCH_MIN, 1.0)
func apply_push(v: Vector3) -> void:
	linear_velocity = Vector3(linear_velocity.x + v.x, linear_velocity.y, linear_velocity.z + v.z)
func place(pos: Vector3, heading: float) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, heading), Vector3(pos.x, GROUND_Y + 0.55, pos.z))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_steering = 0.0
	steering = 0.0
	_last_vel = Vector3.ZERO
	_lat_accel = 0.0
	_long_accel = 0.0
	_lean_x = 0.0
	_lean_z = 0.0
	_ride_reset()
	if model != null:
		model.position.y = 0.0
		model.rotation.x = 0.0
		model.rotation.z = 0.0
	gear = "D"
	gear_index = 1
	shifting = false
	_shift_timer = 0.0
	_shift_blend = 1.0
	_pedal = 0.0
	_brake_pedal = 0.0
	bus_rpm = IDLE_RPM
	indicator = 0
	horn_on = false
	if _horn_player != null:
		_horn_player.stop()
func cycle_gear() -> void:
	match gear:
		"D":
			gear = "N"
		"N":
			gear = "R"
		_:
			gear = "D"
	gear_index = 1
	shifting = false
	_shift_timer = 0.0
	_shift_blend = 1.0
	_pedal = 0.0
	_brake_pedal = 0.0
	_engine_brake = 0.0
	gear_change_count += 1
func toggle_indicator(side: int) -> void:
	if indicator == side:
		indicator = 0
	else:
		indicator = side
func set_horn(on: bool) -> void:
	horn_on = on
	if _horn_player == null:
		return
	if on and not _horn_player.playing:
		_horn_player.play()
	elif not on and _horn_player.playing:
		_horn_player.stop()
func is_flipped() -> bool:
	return global_transform.basis.y.y < 0.2
func _begin_shift(to_gear: int) -> void:
	_shift_to = to_gear
	shifting = true
	_shift_timer = SHIFT_TIME_UP if to_gear > gear_index else SHIFT_TIME_DOWN
	_shift_blend = 0.0
	gear_change_count += 1
## Hard arcade speed limiter. Applied in the physics integration step so gravity
## on downhill slopes cannot push the bus beyond its configured forward cap.
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var fwd := Vector3(-state.transform.basis.z.x, 0.0, -state.transform.basis.z.z)
	if fwd.length_squared() < 0.0001:
		return
	fwd = fwd.normalized()
	var forward_speed := state.linear_velocity.dot(fwd)
	if forward_speed > top_speed_ms:
		state.linear_velocity -= fwd * (forward_speed - top_speed_ms)
func _physics_process(delta: float) -> void:
	if wheels.is_empty():
		return
	var basis := global_transform.basis
	var fwd := Vector3(-basis.z.x, 0.0, -basis.z.z)
	if fwd.length() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var forward_speed := linear_velocity.dot(fwd)
	speed_kmh = absf(forward_speed) * KMH_PER_MS
	var raw_accel := clampf(input_throttle, 0.0, 1.0)
	var raw_brake := clampf(-input_throttle, 0.0, 1.0)
	var thr_rate := THROTTLE_UP_RATE if raw_accel > _pedal else THROTTLE_DOWN_RATE
	_pedal = move_toward(_pedal, raw_accel, thr_rate * delta)
	var brk_rate := BRAKE_UP_RATE if raw_brake > _brake_pedal else BRAKE_DOWN_RATE
	_brake_pedal = move_toward(_brake_pedal, raw_brake, brk_rate * delta)
	# Soft first part, strong end for the brake pedal.
	var pedal_accel := _pedal
	var pedal_brake := BRAKE_SOFT * _brake_pedal + (1.0 - BRAKE_SOFT) * _brake_pedal * _brake_pedal * _brake_pedal
	var steer_input := clampf(input_steer, -1.0, 1.0)
	var speed_ratio := clampf(absf(forward_speed) / 26.0, 0.0, 1.0)
	var steer_limit := lerpf(STEER_LOW, STEER_HIGH, speed_ratio * speed_ratio)
	var target_steering := -steer_input * steer_limit
	var steer_rate := lerpf(STEER_RATE, STEER_RATE_HIGH, speed_ratio * speed_ratio)
	if absf(target_steering) < absf(_steering):
		steer_rate *= STEER_RETURN_GAIN
	_steering = move_toward(_steering, target_steering, steer_rate * delta)
	steering = _steering
	var ratio := current_ratio()
	_shift_blend = minf(1.0, _shift_blend + delta / SHIFT_BLEND_TIME)
	if gear == "D":
		if shifting:
			_shift_timer -= delta
			if _shift_timer <= 0.0:
				shifting = false
				gear_index = clampi(_shift_to, 1, 6)
				ratio = current_ratio()
		else:
			var wheel_rad := forward_speed / WHEEL_RADIUS
			var rpm_now := absf(wheel_rad) * ratio * 60.0 / TAU
			if forward_speed < 0.3 and gear_index > 1:
				gear_index = 1
				ratio = current_ratio()
				rpm_now = 0.0
			elif rpm_now > SHIFT_UP_RPM and gear_index < 6 and pedal_accel > 0.12:
				_begin_shift(gear_index + 1)
			elif gear_index > 1 and (rpm_now < SHIFT_DOWN_RPM or (pedal_accel > 0.8 and rpm_now < KICKDOWN_RPM)):
				_begin_shift(gear_index - 1)
	var engine := 0.0
	var brake := 0.0
	var rpm_for_torque := bus_rpm
	var blend := clampf(_shift_blend, 0.0, 1.0)
	if gear == "D":
		if shifting:
			_engine_brake = lerpf(_engine_brake, 0.0, clampf(delta * 8.0, 0.0, 1.0))
		elif pedal_accel > 0.01:
			if forward_speed < -0.4:
				brake = pedal_accel * MAX_BRAKE * 0.6
			else:
				var ratio_now := current_ratio()
				var rpm_wheel := absf(forward_speed / WHEEL_RADIUS) * ratio_now * 60.0 / TAU
				var rpm_live := maxf(IDLE_RPM + 200.0 * pedal_accel, rpm_wheel)
				if rpm_live < MAX_RPM:
					engine = pedal_accel * engine_torque * _torque_factor(rpm_live) * ratio_now * GEAR_EFF / WHEEL_RADIUS * ENGINE_POWER_SCALE * _launch_clutch(forward_speed) * blend
		if pedal_brake > 0.01:
			brake = maxf(brake, pedal_brake * MAX_BRAKE)
	elif gear == "R":
		if pedal_accel > 0.01:
			if forward_speed > 0.4:
				brake = pedal_accel * MAX_BRAKE * 0.6
			else:
				var rpm_live := maxf(IDLE_RPM + 200.0 * pedal_accel, absf(forward_speed / WHEEL_RADIUS) * reverse_ratio * 60.0 / TAU)
				if rpm_live < MAX_RPM:
					engine = -pedal_accel * engine_torque * _torque_factor(rpm_live) * reverse_ratio * GEAR_EFF / WHEEL_RADIUS * ENGINE_POWER_SCALE * REVERSE_POWER_SCALE * _launch_clutch(forward_speed) * blend
		if pedal_brake > 0.01:
			brake = maxf(brake, pedal_brake * MAX_BRAKE)
	else:
		brake = pedal_brake * MAX_BRAKE
	if fuel_cut:
		engine = 0.0
	if (gear == "D" and not shifting) or gear == "R":
		var eb_target := 0.0
		if pedal_accel < 0.01 and absf(forward_speed) > 0.5:
			eb_target = engine_torque * 0.12 * current_ratio() * GEAR_EFF / WHEEL_RADIUS
		_engine_brake = lerpf(_engine_brake, eb_target, clampf(delta * 6.0, 0.0, 1.0))
		if _engine_brake > 1.0:
			brake = maxf(brake, _engine_brake * 0.040)
	if pedal_accel < 0.01 and pedal_brake < 0.01 and absf(forward_speed) < 0.6:
		brake = maxf(brake, 70.0)
	if handbrake_input:
		brake = maxf(brake, HANDBRAKE)
	var contact_surface := "dirt"
	var any_contact := false
	var total_wheels := 0
	for w in wheels:
		if w.use_as_traction:
			total_wheels += 1
	for i in wheels.size():
		var w: VehicleWheel3D = wheels[i]
		w.engine_force = (-engine / float(maxi(1, total_wheels))) if w.use_as_traction else 0.0
		var wb := brake
		if handbrake_input and i >= 2:
			wb = maxf(wb, HANDBRAKE)
		w.brake = wb
		if w.is_in_contact():
			any_contact = true
			var surf := "dirt"
			if road_index != null:
				surf = road_index.surface_at(w.global_position)
			w.wheel_friction_slip = Geo.surface_grip(surf) * 6.0
			if i == 0 or (not wheels[0].is_in_contact() and i == 1):
				contact_surface = surf
	current_surface = contact_surface
	var rpm_target := IDLE_RPM + 200.0 * pedal_accel
	if gear == "D" and not shifting and any_contact:
		rpm_target = maxf(rpm_target, absf(forward_speed / WHEEL_RADIUS) * current_ratio() * 60.0 / TAU + 60.0 * pedal_accel)
	elif gear == "R" and any_contact:
		rpm_target = maxf(rpm_target, absf(forward_speed / WHEEL_RADIUS) * reverse_ratio * 60.0 / TAU + 60.0 * pedal_accel)
	elif gear == "N":
		rpm_target = IDLE_RPM + 1500.0 * pedal_accel
	if shifting:
		rpm_target = lerpf(rpm_target, IDLE_RPM + 500.0 * pedal_accel, 0.5)
	bus_rpm = clampf(lerpf(bus_rpm, clampf(rpm_target, IDLE_RPM, MAX_RPM), clampf(delta * 7.0, 0.0, 1.0)), IDLE_RPM, MAX_RPM + 40.0)
	if any_contact and absf(forward_speed) > 0.15:
		var roll := Geo.surface_roll(current_surface)
		apply_central_force(-fwd * signf(forward_speed) * roll * _mass * 9.8)
	apply_central_force(-linear_velocity * maxf(absf(forward_speed), 1.0) * AIR_DRAG)
	var acc := (linear_velocity - _last_vel) / maxf(delta, 0.001)
	_last_vel = linear_velocity
	var lv: Vector3 = global_transform.basis.inverse() * Vector3(acc.x, 0.0, acc.z)
	var local_x := lv.x
	var local_z := lv.z
	var k := clampf(LEAN_SMOOTH * delta, 0.0, 1.0)
	_lat_accel = lerpf(_lat_accel, clampf(local_x, -7.5, 7.5), k)
	_long_accel = lerpf(_long_accel, clampf(local_z, -7.5, 7.5), k)
	_lean_z = lerpf(_lean_z, clampf(_lat_accel * ROLL_K, -MAX_ROLL, MAX_ROLL), k)
	_lean_x = lerpf(_lean_x, clampf(-_long_accel * PITCH_K, -MAX_PITCH, MAX_PITCH), k)
	_apply_ride(delta, forward_speed)
	if model != null:
		model.position.y = ride_y
		model.rotation.x = _lean_x + ride_pitch * VP.RIDE_PITCH_K
		model.rotation.z = _lean_z + ride_roll * VP.RIDE_ROLL_K
	_blink += delta
	model.set_indicator(indicator, fmod(_blink, 0.8) < 0.4)
func _make_bump_player() -> void:
	if _bump_player != null:
		return
	var rate := 11025
	var count := int(rate * 0.14)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for i in count:
		var t := float(i) / float(rate)
		var env := exp(-t * 38.0)
		var v := int(clampf((rng.randf_range(-1.0, 1.0) * 0.5 + sin(TAU * 70.0 * t) * 0.6) * env * 0.8, -1.0, 1.0) * 32767.0)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = rate
	st.stereo = false
	st.data = data
	_bump_player = AudioStreamPlayer.new()
	_bump_player.name = "Bump"
	_bump_player.stream = st
	_bump_player.volume_db = -8.0
	add_child(_bump_player)
func _ride_reset() -> void:
	ride_dist = 0.0
	ride_y = 0.0
	ride_pitch = 0.0
	ride_roll = 0.0
	ride_thud = 0.0
	road_info = {}
func _apply_ride(delta: float, forward_speed: float) -> void:
	ride_dist += absf(forward_speed) * delta
	if ride_dist > 1000000.0:
		ride_dist = fmod(ride_dist, 1000.0)
	road_info = {}
	if road_index != null and road_index.has_method("info_at"):
		road_info = road_index.info_at(Vector3(global_position.x, global_position.y, global_position.z))
	var r_surf := current_surface
	var r_hw := str(road_info.get("highway", "residential"))
	var r_fly := bool(road_info.get("flyover", false))
	var r_bridge := bool(road_info.get("bridge", false)) and not r_fly
	var rp: Dictionary = SurfaceRide.evaluate(ride_dist, r_surf, r_hw, r_bridge, r_fly, forward_speed, delta)
	var kk := clampf(delta * 12.0, 0.0, 1.0)
	ride_y = lerpf(ride_y, float(rp["y"]), kk)
	ride_pitch = lerpf(ride_pitch, float(rp["pitch"]), kk)
	ride_roll = lerpf(ride_roll, float(rp["roll"]), kk)
	ride_thud = float(rp["thud"])
	ride_rough = float(rp["rough"])
	_bump_cd -= delta
	if ride_thud > 0.22 and _bump_cd <= 0.0 and absf(forward_speed) > 0.8 and _bump_player != null:
		_bump_cd = 0.16
		_thud_hits += 1
		_bump_player.volume_db = lerpf(-22.0, -5.0, clampf(ride_thud, 0.0, 1.0))
		_bump_player.pitch_scale = 0.85 + 0.3 * fmod(absf(ride_dist) * 7.31, 1.0)
		_bump_player.play()
func engine_load() -> float:
	return clampf(absf(input_throttle) * 0.65 + (bus_rpm / MAX_RPM) * 0.35, 0.0, 1.0)
func _make_horn_stream() -> AudioStreamWAV:
	var rate := 22050
	var dur := 0.5
	var count := int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var f1 := float(horn_hz[0])
	var f2 := float(horn_hz[1])
	for i in count:
		var t := float(i) / float(rate)
		var s := 0.55 * sin(TAU * f1 * t) + 0.45 * sin(TAU * f2 * t) + 0.15 * sin(TAU * f1 * 2.0 * t)
		s = signf(s) * pow(absf(s), 0.6)
		var v := int(clampf(s * 0.45, -1.0, 1.0) * 32767.0)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = rate
	st.stereo = false
	st.data = data
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_begin = 0
	st.loop_end = count
	return st
