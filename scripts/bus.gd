extends VehicleBody3D
## Real bus physics on Godot's raycast vehicle (VehicleBody3D + 4 VehicleWheel3D).
## Mass, spring/damper suspension, tyre grip per real OSM road surface,
## speed-sensitive steering, service brake, handbrake, D/N/R selector.
## Automatic 6-speed gearbox in D: shifts up and down from speed and throttle,
## gear ratios come from the bus top speed, so the bus reaches its own top
## speed in 6th gear. R is a slow, strong reverse gear.
## Bus types: AC coaches (220+ km/h), good non-AC company buses (180+ km/h)
## and local / city buses (140+ km/h). AC and company buses gain speed faster.
## Forward is -Z. Origin is on the ground under the bus centre.
## One shared controller for all buses: the look and the specs live in
## res://buses/<id>/ (bus.tscn, look.gd, paint.tres, spec.cfg).

const WHEEL_RADIUS := 0.52
const WHEEL_CIRC := TAU * WHEEL_RADIUS
const WHEEL_REST := 0.42
const SUSP_STIFF := 24.0
const SUSP_DIFF := 9.8 / (4.0 * SUSP_STIFF)
const MOUNT_Y := WHEEL_REST + WHEEL_RADIUS - SUSP_DIFF
const FRONT_Z := -3.35
const REAR_Z := 3.25
const HALF_TRACK := 1.12
const MAX_BRAKE := 320.0
const HANDBRAKE := 520.0
const IDLE_RPM := 650.0
const MAX_RPM := 2100.0
const SHIFT_UP_RPM := 1880.0
const SHIFT_DOWN_RPM := 1020.0
const KICKDOWN_RPM := 1120.0
const SHIFT_TIME_UP := 0.38
const SHIFT_TIME_DOWN := 0.30
const GEAR_SPREAD := 1.40
const REVERSE_TOP_KMH := 22.0
const GEAR_EFF := 0.88
# Air drag and rolling resistance coefficients (used for all bus types).
const AIR_DRAG := 0.24
const STEER_LOW := 0.52
const STEER_HIGH := 0.10
const STEER_RATE := 1.9
const STEER_RATE_HIGH := 0.75
const STEER_RETURN_GAIN := 1.35
# Body lean on the model: weight transfer the player can feel.
const ROLL_K := 0.016
const PITCH_K := 0.010
const MAX_ROLL := 0.075
const MAX_PITCH := 0.055
const LEAN_SMOOTH := 5.0
const GROUND_Y := 0.07

## Bus folders: res://buses/<id>/ holds the scene, look, materials and spec.
## The controller below is shared by all buses (physics, gears, horn).
const BUS_IDS := ["hea", "hanif", "shyamoli", "ena", "sr", "eagle", "akota", "alhamra",
	"shahfateh", "sakura", "deshtravels", "soudia", "greenline", "shohag", "bikash", "brtc"]
## Loaded from res://buses/<id>/spec.cfg (name, kind, top speed, seats, fare,
## horn, engine sound).
var BUS_TYPES: Array = []

var road_index: RefCounted = null
var input_throttle := 0.0
var input_steer := 0.0
var handbrake_input := false
## Selector position: "D" (auto 1..6), "N", or "R".
var gear := "D"
var indicator := 0
var horn_on := false

# Bus type and gearbox state (read by the HUD, the sound and the tests).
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
	# Replace the project default linear damp (0.1), or the bus would lose
	# speed on its own and never reach the high top speeds of the coaches.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.9

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# Collider bottom sits 1.175 m above the road so the long front overhang
	# does not hit the surface at the foot of a flyover ramp (see RoadShape).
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


## Reads every bus folder's own spec.cfg and builds the bus list in BUS_IDS order.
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


## Builds (or swaps) the look of one bus folder. The old look is freed.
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


## Switches to a bus folder by id (used by the garage screen).
func set_bus_by_id(id: String) -> bool:
	for i in BUS_TYPES.size():
		if str(BUS_TYPES[i]["id"]) == id:
			set_bus_type(i)
			return true
	return false


## Selects a bus type: mass, torque, top speed and all 6 gear ratios follow.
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
	# Overall ratio in 6th gear puts the engine at MAX_RPM at top speed.
	var top_ratio := (MAX_RPM * TAU / 60.0) / (top_speed_ms / WHEEL_RADIUS)
	gear_ratios = []
	for i in 6:
		# gear 1 is the lowest (largest ratio), gear 6 is the top gear.
		gear_ratios.append(top_ratio * pow(GEAR_SPREAD, float(5 - i)))
	# Reverse: slow top speed, large ratio (strong pull at low speed).
	reverse_ratio = (MAX_RPM * TAU / 60.0) / ((REVERSE_TOP_KMH / 3.6) / WHEEL_RADIUS)
	gear_index = 1
	shifting = false
	_shift_timer = 0.0
	bus_rpm = IDLE_RPM


func cycle_bus_type() -> void:
	set_bus_type(bus_type_index + 1)


func current_ratio() -> float:
	if gear == "R":
		return reverse_ratio
	if gear == "D":
		return float(gear_ratios[clampi(gear_index, 1, 6) - 1])
	return 0.0


## Text for the HUD gear box: "D1".."D6", "N", "R".
func gear_label() -> String:
	if gear == "D":
		return "D%d" % gear_index
	return gear


## Engine torque factor from rpm: pulls well in the middle, falls at redline.
func _torque_factor(rpm: float) -> float:
	if rpm <= 1400.0:
		return lerpf(0.60, 1.0, clampf((rpm - IDLE_RPM) / (1400.0 - IDLE_RPM), 0.0, 1.0))
	if rpm <= 1850.0:
		return 1.0
	return lerpf(1.0, 0.78, clampf((rpm - 1850.0) / (MAX_RPM - 1850.0), 0.0, 1.0))


## Teleports the bus to a world position (y is ground height) and heading.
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
	if model != null:
		model.rotation.x = 0.0
		model.rotation.z = 0.0
	gear = "D"
	gear_index = 1
	shifting = false
	_shift_timer = 0.0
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
	gear_change_count += 1


func _physics_process(delta: float) -> void:
	if wheels.is_empty():
		return
	var basis := global_transform.basis
	var fwd := Vector3(-basis.z.x, 0.0, -basis.z.z)
	if fwd.length() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var forward_speed := linear_velocity.dot(fwd)
	speed_kmh = absf(forward_speed) * 3.6

	var pedal_accel := clampf(input_throttle, 0.0, 1.0)
	var pedal_brake := clampf(-input_throttle, 0.0, 1.0)
	var steer_input := clampf(input_steer, -1.0, 1.0)

	# Steering angle gets smaller at high speed (like a real bus).
	var speed_ratio := clampf(absf(forward_speed) / 26.0, 0.0, 1.0)
	var steer_limit := lerpf(STEER_LOW, STEER_HIGH, speed_ratio * speed_ratio)
	var target_steering := -steer_input * steer_limit
	# Smoother at speed: the wheel turns fast when slow and gently when fast.
	var steer_rate := lerpf(STEER_RATE, STEER_RATE_HIGH, speed_ratio * speed_ratio)
	if absf(target_steering) < absf(_steering):
		steer_rate *= STEER_RETURN_GAIN
	_steering = move_toward(_steering, target_steering, steer_rate * delta)
	steering = _steering

	# ---- Automatic gearbox (D) ----------------------------------------
	var ratio := current_ratio()
	if gear == "D":
		if shifting:
			_shift_timer -= delta
			if _shift_timer <= 0.0:
				shifting = false
				gear_index = clampi(_shift_to, 1, 6)
				ratio = current_ratio()
		else:
			# Engine rpm in the current gear from the road speed.
			var wheel_rad := forward_speed / WHEEL_RADIUS
			var rpm_now := absf(wheel_rad) * ratio * 60.0 / TAU
			if forward_speed < 0.3 and gear_index > 1:
				# Almost stopped: drop to first gear for the next pull away.
				gear_index = 1
				ratio = current_ratio()
				rpm_now = 0.0
			elif rpm_now > SHIFT_UP_RPM and gear_index < 6 and pedal_accel > 0.12:
				_begin_shift(gear_index + 1)
			elif gear_index > 1 and (rpm_now < SHIFT_DOWN_RPM or (pedal_accel > 0.8 and rpm_now < KICKDOWN_RPM)):
				_begin_shift(gear_index - 1)

	# ---- Engine torque and force --------------------------------------
	var engine := 0.0
	var brake := 0.0
	var rpm_for_torque := bus_rpm
	if gear == "D":
		if shifting:
			# Clutch open during the shift: no drive, slight engine braking.
			_engine_brake = lerpf(_engine_brake, 0.0, clampf(delta * 8.0, 0.0, 1.0))
		elif pedal_accel > 0.01:
			if forward_speed < -0.4:
				brake = pedal_accel * MAX_BRAKE
			else:
				# Rev limiter: fuel cut at MAX_RPM, so top speed is reached in 6th.
				var rpm_live := maxf(IDLE_RPM + 200.0 * pedal_accel, absf(forward_speed / WHEEL_RADIUS) * current_ratio() * 60.0 / TAU)
				if rpm_live < MAX_RPM:
					engine = pedal_accel * engine_torque * _torque_factor(rpm_live) * current_ratio() * GEAR_EFF / WHEEL_RADIUS
		if pedal_brake > 0.01:
			brake = maxf(brake, pedal_brake * MAX_BRAKE)
	elif gear == "R":
		if pedal_accel > 0.01:
			if forward_speed > 0.4:
				brake = pedal_accel * MAX_BRAKE
			else:
				var rpm_live := maxf(IDLE_RPM + 200.0 * pedal_accel, absf(forward_speed / WHEEL_RADIUS) * reverse_ratio * 60.0 / TAU)
				if rpm_live < MAX_RPM:
					engine = -pedal_accel * engine_torque * _torque_factor(rpm_live) * reverse_ratio * GEAR_EFF / WHEEL_RADIUS
		if pedal_brake > 0.01:
			brake = maxf(brake, pedal_brake * MAX_BRAKE)
	else:
		brake = pedal_brake * MAX_BRAKE

	# Engine braking when the throttle is released and the bus is moving.
	if (gear == "D" and not shifting) or gear == "R":
		var eb_target := 0.0
		if pedal_accel < 0.01 and absf(forward_speed) > 0.5:
			eb_target = engine_torque * 0.11 * current_ratio() * GEAR_EFF / WHEEL_RADIUS
		_engine_brake = lerpf(_engine_brake, eb_target, clampf(delta * 6.0, 0.0, 1.0))
		if _engine_brake > 1.0:
			brake = maxf(brake, _engine_brake * 0.035)

	# Hold the bus when the pedals are released and it is almost stopped.
	if pedal_accel < 0.01 and pedal_brake < 0.01 and absf(forward_speed) < 0.6:
		brake = maxf(brake, 70.0)
	if handbrake_input:
		brake = maxf(brake, HANDBRAKE)

	# Wheels: front steer, rear drive. Grip follows the real road surface.
	var contact_surface := "dirt"
	var any_contact := false
	var total_wheels := 0
	for w in wheels:
		if w.use_as_traction:
			total_wheels += 1
	for i in wheels.size():
		var w: VehicleWheel3D = wheels[i]
		# Godot's raycast vehicle moves forward with a negative engine force.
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

	# Engine rpm for the sound and the HUD: follows road speed in the gear,
	# rises with the throttle while launching, and moves toward idle in N.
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

	# Rolling resistance and air drag.
	if any_contact and absf(forward_speed) > 0.15:
		var roll := Geo.surface_roll(current_surface)
		apply_central_force(-fwd * signf(forward_speed) * roll * _mass * 9.8)
	apply_central_force(-linear_velocity * maxf(absf(forward_speed), 1.0) * AIR_DRAG)

	# Weight transfer: lateral and forward acceleration in the bus frame make
	# the body lean in turns and dive under braking (on the model, so the
	# wheels stay on the road and the physics stays stable).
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
	if model != null:
		model.rotation.x = _lean_x
		model.rotation.z = _lean_z

	# Indicator blink.
	_blink += delta
	model.set_indicator(indicator, fmod(_blink, 0.8) < 0.4)


func _make_horn_stream() -> AudioStreamWAV:
	# Two-tone bus horn from the bus folder's horn_hz, 0.5 s seamless loop.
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
