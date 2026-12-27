extends VehicleBody3D
## Real bus physics on Godot's raycast vehicle (VehicleBody3D + 4 VehicleWheel3D).
## Mass, spring/damper suspension, tyre grip per real OSM road surface,
## speed-sensitive steering, service brake, handbrake, D/N/R gear.
## Forward is -Z. Origin is on the ground under the bus centre.

const WHEEL_RADIUS := 0.52
const WHEEL_REST := 0.42
const SUSP_STIFF := 24.0
const SUSP_DIFF := 9.8 / (4.0 * SUSP_STIFF)
const MOUNT_Y := WHEEL_REST + WHEEL_RADIUS - SUSP_DIFF
const FRONT_Z := -3.35
const REAR_Z := 3.25
const HALF_TRACK := 1.12
const MASS := 10500.0
const MAX_ENGINE_FORCE := 9000.0
const MAX_BRAKE := 320.0
const HANDBRAKE := 520.0
const MAX_SPEED := 26.0
const MAX_REVERSE := 6.5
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

var road_index: RefCounted = null
var input_throttle := 0.0
var input_steer := 0.0
var handbrake_input := false
var gear := "D"
var indicator := 0
var horn_on := false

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


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	mass = MASS
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.88, 0.20)
	can_sleep = false
	continuous_cd = true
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

	var model_script := preload("res://scripts/bus_model.gd")
	model = model_script.new()
	model.name = "Model"
	add_child(model)
	model.build(wheels)

	_horn_player = AudioStreamPlayer.new()
	_horn_player.name = "Horn"
	_horn_player.stream = _make_horn_stream()
	_horn_player.volume_db = -9.0
	add_child(_horn_player)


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
	var speed_ratio := clampf(absf(forward_speed) / MAX_SPEED, 0.0, 1.0)
	var steer_limit := lerpf(STEER_LOW, STEER_HIGH, speed_ratio * speed_ratio)
	var target_steering := -steer_input * steer_limit
	# Smoother at speed: the wheel turns fast when slow and gently when fast.
	var steer_rate := lerpf(STEER_RATE, STEER_RATE_HIGH, speed_ratio * speed_ratio)
	if absf(target_steering) < absf(_steering):
		steer_rate *= STEER_RETURN_GAIN
	_steering = move_toward(_steering, target_steering, steer_rate * delta)
	steering = _steering

	# Gearbox: D = drive, N = neutral, R = reverse.
	var engine := 0.0
	var brake := 0.0
	if gear == "D":
		if pedal_accel > 0.01:
			if forward_speed < -0.4:
				brake = pedal_accel * MAX_BRAKE
			else:
				engine = pedal_accel * MAX_ENGINE_FORCE * clampf((MAX_SPEED - forward_speed) / 3.5, 0.0, 1.0)
		if pedal_brake > 0.01:
			brake = maxf(brake, pedal_brake * MAX_BRAKE)
	elif gear == "R":
		if pedal_accel > 0.01:
			if forward_speed > 0.4:
				brake = pedal_accel * MAX_BRAKE
			else:
				engine = -pedal_accel * MAX_ENGINE_FORCE * 0.7 * clampf((MAX_REVERSE + forward_speed) / 2.0, 0.0, 1.0)
		if pedal_brake > 0.01:
			brake = maxf(brake, pedal_brake * MAX_BRAKE)
	else:
		brake = pedal_brake * MAX_BRAKE
	# Hold the bus when the pedals are released and it is almost stopped.
	if pedal_accel < 0.01 and pedal_brake < 0.01 and absf(forward_speed) < 0.6:
		brake = maxf(brake, 70.0)
	if handbrake_input:
		brake = maxf(brake, HANDBRAKE)

	# Wheels: front steer, rear drive. Grip follows the real road surface.
	var contact_surface := "dirt"
	var any_contact := false
	for i in wheels.size():
		var w: VehicleWheel3D = wheels[i]
		# Godot's raycast vehicle moves forward with a negative engine force.
		w.engine_force = -engine if w.use_as_traction else 0.0
		var wb := brake
		if handbrake_input and i >= 2:
			wb = maxf(wb, HANDBRAKE)
		w.brake = wb
		if w.is_in_contact():
			any_contact = true
			var surf := "dirt"
			if road_index != null:
				surf = road_index.surface_at(w.global_position)
			w.wheel_friction_slip = Geo.surface_grip(surf)
			if i == 0 or (not wheels[0].is_in_contact() and i == 1):
				contact_surface = surf
	current_surface = contact_surface

	# Rolling resistance, air drag and a slight off-road drag.
	if any_contact and absf(forward_speed) > 0.15:
		var roll := Geo.surface_roll(current_surface)
		apply_central_force(-fwd * signf(forward_speed) * roll * MASS * 9.8)
	apply_central_force(-linear_velocity * maxf(absf(forward_speed), 1.0) * 0.4)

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
	# Two-tone bus horn, 0.5 s seamless loop (410 Hz + 516 Hz + 820 Hz).
	var rate := 22050
	var dur := 0.5
	var count := int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / float(rate)
		var s := 0.55 * sin(TAU * 410.0 * t) + 0.45 * sin(TAU * 516.0 * t) + 0.15 * sin(TAU * 820.0 * t)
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
