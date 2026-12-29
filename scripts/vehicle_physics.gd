extends RefCounted
## v0.15.0 shared vehicle physics for all 16 buses and every NPC type.
## One set of formulas and build helpers: mass, torque curve, gearbox ratios,
## brakes, handbrake, speed-limited steering, tyre grip from the real surface,
## weight transfer and body roll. The bus (scripts/bus.gd) and the NPC
## vehicle bodies (scripts/npc_vehicle.gd) both use this file.

const GEARS := 6
const GEAR_SPREAD := 1.40
const REVERSE_TOP_KMH := 22.0
const GEAR_EFF := 0.88
const MAX_BRAKE := 320.0
const HANDBRAKE := 520.0
const STEER_LOW := 0.52
const STEER_HIGH := 0.10
const STEER_REF_SPEED := 26.0
const ROLL_K := 0.016
const PITCH_K := 0.010
const MAX_ROLL := 0.075
const MAX_PITCH := 0.055
const RIDE_ROLL_K := 0.60
const RIDE_PITCH_K := 0.50
const BODY_KINDS := ["bus", "car", "minibus", "truck", "cng", "motorcycle", "rickshaw"]


## Engine torque curve: 0.60 at idle, 1.0 in the mid band, 0.78 at redline.
static func torque_factor(rpm: float, idle: float, max_rpm: float) -> float:
	var peak_lo := idle + (max_rpm - idle) * 0.50
	var peak_hi := idle + (max_rpm - idle) * 0.80
	if rpm <= peak_lo:
		return lerpf(0.60, 1.0, clampf((rpm - idle) / maxf(1.0, peak_lo - idle), 0.0, 1.0))
	if rpm <= peak_hi:
		return 1.0
	return lerpf(1.0, 0.78, clampf((rpm - peak_hi) / maxf(1.0, max_rpm - peak_hi), 0.0, 1.0))


## Gear ratios for an automatic gearbox: top gear puts the engine at max_rpm
## at top speed; gear 1 is the lowest (largest ratio).
static func gear_ratios(top_speed_ms: float, wheel_r: float, max_rpm: float, gears: int = GEARS, spread: float = GEAR_SPREAD) -> Array:
	var top_ratio := (max_rpm * TAU / 60.0) / maxf(0.2, top_speed_ms / maxf(0.05, wheel_r))
	var out: Array = []
	for i in gears:
		out.append(top_ratio * pow(spread, float(gears - 1 - i)))
	return out


static func reverse_ratio(top_kmh: float, wheel_r: float, max_rpm: float) -> float:
	return (max_rpm * TAU / 60.0) / maxf(0.2, (top_kmh / 3.6) / maxf(0.05, wheel_r))


## Steering angle limit: small at high speed, large at low speed.
static func steer_limit(speed: float, low: float = STEER_LOW, high: float = STEER_HIGH, ref_speed: float = STEER_REF_SPEED) -> float:
	var r := clampf(absf(speed) / ref_speed, 0.0, 1.0)
	return lerpf(low, high, r * r)


## Tyre grip for VehicleWheel3D.wheel_friction_slip from the OSM surface.
static func wheel_grip(surface: String) -> float:
	return Geo.surface_grip(surface) * 6.0


## Drive force at the wheels from engine torque, gear ratio and wheel radius.
static func drive_force(throttle: float, peak_torque: float, rpm: float, ratio: float, wheel_r: float, idle: float, max_rpm: float) -> float:
	if throttle <= 0.01 or rpm >= max_rpm:
		return 0.0
	return throttle * peak_torque * torque_factor(rpm, idle, max_rpm) * ratio * GEAR_EFF / maxf(0.05, wheel_r)


## Weight transfer into body pitch and roll (radians). lateral and long are
## accelerations in the vehicle frame (m/s^2).
static func weight_transfer(lat_accel: float, long_accel: float) -> Vector2:
	var roll := clampf(lat_accel * ROLL_K, -MAX_ROLL, MAX_ROLL)
	var pitch := clampf(-long_accel * PITCH_K, -MAX_PITCH, MAX_PITCH)
	return Vector2(pitch, roll)


## Combined body angles from cornering / braking plus road bumps, clamped.
static func body_angles(lat_accel: float, long_accel: float, ride_pitch: float, ride_roll: float) -> Vector2:
	var w := weight_transfer(lat_accel, long_accel)
	var pitch := clampf(w.x + ride_pitch * RIDE_PITCH_K, -MAX_PITCH - 0.03, MAX_PITCH + 0.03)
	var roll := clampf(w.y + ride_roll * RIDE_ROLL_K, -MAX_ROLL - 0.025, MAX_ROLL + 0.025)
	return Vector2(pitch, roll)


## Adds a box collision shape to a VehicleBody3D (mass, centre of mass, layers).
static func setup_body(body: VehicleBody3D, mass: float, com: Vector3, layer: int, mask: int, box_size: Vector3, box_center: Vector3) -> CollisionShape3D:
	body.mass = mass
	body.collision_layer = layer
	body.collision_mask = mask
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = com
	body.can_sleep = false
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp = 0.9
	var cs := CollisionShape3D.new()
	cs.name = "BodyShape"
	var bx := BoxShape3D.new()
	bx.size = box_size
	cs.shape = bx
	cs.position = box_center
	body.add_child(cs)
	return cs


## Adds one raycast wheel (VehicleWheel3D) to a VehicleBody3D.
static func add_wheel(body: VehicleBody3D, pos: Vector3, radius: float, rest: float, steer: bool, traction: bool, stiffness: float = 24.0, max_force: float = 90000.0) -> VehicleWheel3D:
	var w := VehicleWheel3D.new()
	w.position = pos
	w.use_as_steering = steer
	w.use_as_traction = traction
	w.wheel_radius = radius
	w.wheel_rest_length = rest
	w.suspension_travel = maxf(0.10, rest * 0.5)
	w.suspension_stiffness = stiffness
	w.suspension_max_force = max_force
	w.damping_compression = 2.0
	w.damping_relaxation = 2.6
	w.wheel_friction_slip = 1.65
	w.wheel_roll_influence = 0.25
	body.add_child(w)
	return w


static func supports_kind(kind: String) -> bool:
	return BODY_KINDS.has(kind)
