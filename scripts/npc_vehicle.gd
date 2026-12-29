extends VehicleBody3D
## v0.15.0 NPC vehicle body: a real VehicleBody3D with raycast wheels
## (VehicleWheel3D) using the same shared physics file as the 16 buses
## (scripts/vehicle_physics.gd): mass, engine torque curve, automatic gearbox,
## brakes, steering limits at speed, tyre grip from the real OSM surface and
## weight transfer / body roll on the visual model. The traffic code drives it
## along its lane; it never moves without wheel contact forces.

const VP := preload("res://scripts/vehicle_physics.gd")
const Models := preload("res://scripts/traffic_models.gd")

## Per-kind physics: peak torque (Nm), max rpm, gears, top speed, steering
## limits, suspension rest length, body height.
const CFG := {
	"car": {"torque": 320.0, "rpm": 5200.0, "gears": 5, "top_kmh": 95.0, "steer_low": 0.60, "steer_high": 0.10, "rest": 0.20, "height": 1.45, "stiff": 34.0},
	"minibus": {"torque": 760.0, "rpm": 3200.0, "gears": 5, "top_kmh": 75.0, "steer_low": 0.52, "steer_high": 0.09, "rest": 0.24, "height": 2.35, "stiff": 30.0},
	"truck": {"torque": 1500.0, "rpm": 2400.0, "gears": 6, "top_kmh": 60.0, "steer_low": 0.50, "steer_high": 0.08, "rest": 0.28, "height": 2.60, "stiff": 28.0},
	"cng": {"torque": 85.0, "rpm": 3600.0, "gears": 4, "top_kmh": 45.0, "steer_low": 0.62, "steer_high": 0.14, "rest": 0.14, "height": 1.85, "stiff": 30.0},
	"motorcycle": {"torque": 105.0, "rpm": 7000.0, "gears": 5, "top_kmh": 90.0, "steer_low": 0.56, "steer_high": 0.12, "rest": 0.14, "height": 1.65, "stiff": 32.0},
	"rickshaw": {"torque": 48.0, "rpm": 1800.0, "gears": 3, "top_kmh": 22.0, "steer_low": 0.58, "steer_high": 0.30, "rest": 0.16, "height": 2.00, "stiff": 26.0},
}

var kind := ""
var visual: Node3D = null
var npc_wheels: Array = []
var visual_wheels: Array = []
var wheel_r := 0.30
var top_ms := 20.0
var max_rpm := 5000.0
var peak_torque := 300.0
var gear_ratios: Array = []
var reverse_ratio := 10.0
var gear_index := 1
var rpm := 900.0
var steer_low := 0.55
var steer_high := 0.10
var height := 1.45
var surface := "asphalt"
var wheel_spin := 0.0
var mass_kg := 1000.0
var _last_vel := Vector3.ZERO
var _lat := 0.0
var _long := 0.0
var _brake_now := 0.0
var built := false


func build(kind_name: String) -> void:
	kind = kind_name
	var spec: Dictionary = Models.SPEC[kind]
	var cfg: Dictionary = CFG.get(kind, CFG["car"])
	mass_kg = float(spec["mass"])
	wheel_r = float(spec["wr"])
	height = float(cfg["height"])
	peak_torque = float(cfg["torque"])
	max_rpm = float(cfg["rpm"])
	steer_low = float(cfg["steer_low"])
	steer_high = float(cfg["steer_high"])
	top_ms = float(cfg["top_kmh"]) / 3.6
	gear_ratios = VP.gear_ratios(top_ms, wheel_r, max_rpm, int(cfg["gears"]))
	reverse_ratio = VP.reverse_ratio(18.0, wheel_r, max_rpm)
	var hl: float = float(spec["hl"])
	var hw: float = float(spec["hw"])
	VP.setup_body(self, mass_kg, Vector3(0.0, height * 0.35, 0.0), 4, 1 | 2 | 4, Vector3(hw * 2.0, height, hl * 2.0), Vector3(0.0, height * 0.5, 0.0))
	var rest: float = float(cfg["rest"])
	var mount_y: float = rest + wheel_r - 0.05
	var defs: Array = spec["wheels"]
	for i in defs.size():
		var wd: Array = defs[i]
		var is_front := bool(wd[2])
		var w := VP.add_wheel(self, Vector3(float(wd[0]), mount_y, float(wd[1])), wheel_r, rest, is_front, not is_front, float(cfg["stiff"]), 60000.0)
		w.name = "NpcWheel%d" % i
		npc_wheels.append(w)
	visual = Models.build_vehicle(kind)
	visual.name = "Visual"
	add_child(visual)
	for ch in visual.get_children():
		if str(ch.name).begins_with("Wheel"):
			visual_wheels.append(ch)
	built = true


## Put the body at a world position and yaw, standing still.
func place_body(pos: Vector3, yaw: float) -> void:
	freeze = false
	global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, pos.y + 0.04, pos.z))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_last_vel = Vector3.ZERO
	_lat = 0.0
	_long = 0.0
	gear_index = 1
	rpm = 900.0
	steering = 0.0
	for w in npc_wheels:
		var ww: VehicleWheel3D = w
		ww.engine_force = 0.0
		ww.brake = 0.0


## Forward speed in m/s (body forward is -Z).
func forward_speed() -> float:
	return linear_velocity.dot(-global_transform.basis.z)


func forward_2d() -> Vector2:
	var f: Vector3 = -global_transform.basis.z
	return Vector2(f.x, f.z).normalized()


## One physics-drive step: steer_cmd -1..1 (left/right), throttle 0..1,
## brake 0..1, surf = real OSM surface class under the wheels.
func drive(delta: float, steer_cmd: float, throttle: float, brake: float, surf: String, handbrake: bool = false) -> void:
	surface = surf
	var fw := forward_speed()
	var speed := absf(fw)
	# Automatic gearbox from road speed (same ratios as the bus gearbox).
	var ratio: float = float(gear_ratios[clampi(gear_index, 1, gear_ratios.size()) - 1])
	var rpm_now := speed / maxf(0.05, wheel_r) * ratio * 60.0 / TAU
	if rpm_now > max_rpm * 0.86 and gear_index < gear_ratios.size():
		gear_index += 1
		ratio = float(gear_ratios[gear_index - 1])
	elif gear_index > 1 and rpm_now < max_rpm * 0.42:
		gear_index -= 1
		ratio = float(gear_ratios[gear_index - 1])
	rpm = clampf(lerpf(rpm, maxf(900.0, rpm_now), clampf(delta * 8.0, 0.0, 1.0)), 700.0, max_rpm + 40.0)
	# Speed-limited steering.
	var lim := VP.steer_limit(speed, steer_low, steer_high, 22.0)
	steering = move_toward(steering, -clampf(steer_cmd, -1.0, 1.0) * lim, 3.0 * delta)
	# Engine force from the torque curve, split over the driven wheels.
	var drive_n := 0
	for w in npc_wheels:
		if (w as VehicleWheel3D).use_as_traction:
			drive_n += 1
	drive_n = maxi(1, drive_n)
	var force := 0.0
	if throttle > 0.01 and fw > -0.5 and fw < top_ms:
		var rpm_live := maxf(900.0 + 250.0 * throttle, rpm_now)
		force = VP.drive_force(throttle, peak_torque, rpm_live, ratio, wheel_r, 900.0, max_rpm)
	var brake_force := clampf(brake, 0.0, 1.0) * 4200.0
	if throttle < 0.02 and speed > 0.4 and fw > 0.0:
		# Engine braking and rolling drag when coasting.
		brake_force = maxf(brake_force, (40.0 + mass_kg * 0.35) * clampf(speed, 0.0, 4.0) / 4.0)
	if handbrake:
		brake_force = maxf(brake_force, 6000.0)
	_brake_now = brake_force
	var grip := VP.wheel_grip(surf)
	for w in npc_wheels:
		var ww: VehicleWheel3D = w
		ww.wheel_friction_slip = grip
		ww.engine_force = (-force / float(drive_n)) if ww.use_as_traction else 0.0
		ww.brake = brake_force
	# Weight transfer and body roll on the visual model.
	var acc := (linear_velocity - _last_vel) / maxf(delta, 0.001)
	_last_vel = linear_velocity
	var lv: Vector3 = global_transform.basis.inverse() * Vector3(acc.x, 0.0, acc.z)
	var k := clampf(6.0 * delta, 0.0, 1.0)
	_lat = lerpf(_lat, clampf(lv.x, -7.5, 7.5), k)
	_long = lerpf(_long, clampf(lv.z, -7.5, 7.5), k)
	var ang := VP.body_angles(_lat, _long, 0.0, 0.0)
	if visual != null:
		visual.rotation.x = ang.x
		visual.rotation.z = ang.y
	# Visual wheel spin.
	wheel_spin = fmod(wheel_spin - fw * delta / maxf(0.05, wheel_r), TAU)
	for vw in visual_wheels:
		var node: Node3D = vw
		node.rotation.x = wheel_spin


func brake_now() -> float:
	return _brake_now
