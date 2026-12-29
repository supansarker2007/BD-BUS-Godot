extends Camera3D

var target: Node3D
var orbit_yaw := 0.0
var pitch := 0.18
var distance := 11.0
var head_yaw := 0.0
var head_pitch := 0.0

var _dragging := false
var _idle := 0.0
var _mode := 0
var _first := true

const MIN_DISTANCE := 4.5
const MAX_DISTANCE := 46.0
const MIN_PITCH := 0.04
const MAX_PITCH := 1.28
const DRIVER_MODE := 3
const DRIVER_EYE := Vector3(0.62, 2.55, -3.86)
const DRIVER_PITCH := -0.12
const MODES := [
	{"name": "Chase", "distance": 11.0, "pitch": 0.18, "fov": 68.0},
	{"name": "Far chase", "distance": 21.0, "pitch": 0.34, "fov": 58.0},
	{"name": "Top view", "distance": 36.0, "pitch": 1.22, "fov": 55.0},
	{"name": "Driver", "distance": 0.0, "pitch": 0.0, "fov": 102.0},
]

func _ready() -> void:
	current = true
	# Horizontal FOV (KEEP_WIDTH): the same view on a 16:9 and a 20:9 phone.
	# The old vertical FOV of 68 was about 101-112 degrees wide and made the
	# world feel much faster than the HUD speed.
	keep_aspect = Camera3D.KEEP_WIDTH
	fov = 68.0
	near = 0.12
	far = 6000.0

func _cam_sens() -> float:
	var sd = get_node_or_null("/root/Settings")
	if sd != null:
		return float(sd.get_value("controls", "camera_sensitivity"))
	return 1.0

func drag(relative: Vector2) -> void:
	_dragging = true
	_idle = 0.0
	var sens := _cam_sens()
	if _mode == DRIVER_MODE:
		head_yaw = clampf(head_yaw - relative.x * 0.0045 * sens, -2.3, 2.3)
		head_pitch = clampf(head_pitch - relative.y * 0.0030 * sens, -0.55, 0.45)
	else:
		orbit_yaw -= relative.x * 0.006 * sens
		pitch = clampf(pitch + relative.y * 0.004 * sens, MIN_PITCH, MAX_PITCH)

func drag_ended() -> void:
	_dragging = false
	_idle = 0.0

func zoom(step: float) -> void:
	if _mode == DRIVER_MODE:
		return
	distance = clampf(distance + step, MIN_DISTANCE, MAX_DISTANCE)

func cycle_view() -> void:
	_mode = (_mode + 1) % MODES.size()
	_apply_mode()

func reset_view() -> void:
	_mode = 0
	_apply_mode()

func view_name() -> String:
	return str(MODES[_mode]["name"])

func _apply_mode() -> void:
	orbit_yaw = 0.0
	head_yaw = 0.0
	head_pitch = DRIVER_PITCH if _mode == DRIVER_MODE else 0.0
	var mode: Dictionary = MODES[_mode]
	distance = float(mode["distance"])
	pitch = float(mode["pitch"])
	fov = float(mode["fov"])
	_first = true

func snap() -> void:
	_first = true

func _process(delta: float) -> void:
	if target == null:
		return
	_idle += delta
	if _mode == DRIVER_MODE:
		_process_driver(delta)
		return
	if not _dragging and _idle > 1.4 and _mode != 2:
		orbit_yaw = lerp_angle(orbit_yaw, 0.0, clampf(delta * 1.8, 0.0, 1.0))
	var yaw: float = target.rotation.y + orbit_yaw
	var horizontal := cos(pitch) * distance
	var desired := target.global_position + Vector3(sin(yaw) * horizontal, sin(pitch) * distance + 1.5, cos(yaw) * horizontal)
	var ride_roll := 0.0
	var rp = target.get("ride_y")
	if rp != null:
		desired.y += clampf(float(rp) * 0.22 + float(target.get("ride_roll")) * 0.5, -0.03, 0.03)
		ride_roll = clampf(float(target.get("ride_pitch")) * 0.7 + float(target.get("ride_roll")) * 0.25, -0.026, 0.026)
	if _first:
		global_position = desired
		_first = false
	else:
		global_position = global_position.lerp(desired, clampf(delta * 10.0, 0.0, 1.0))
	var look := target.global_position + Vector3(0.0, 2.4, 0.0)
	if global_position.distance_to(look) > 0.1:
		look_at(look, Vector3.UP)
		if absf(ride_roll) > 0.0001:
			rotate_object_local(Vector3.FORWARD, ride_roll)

func _process_driver(delta: float) -> void:
	if not _dragging and _idle > 2.2:
		head_yaw = lerp_angle(head_yaw, 0.0, clampf(delta * 1.5, 0.0, 1.0))
		head_pitch = lerpf(head_pitch, DRIVER_PITCH, clampf(delta * 1.5, 0.0, 1.0))
	var eye: Vector3 = target.global_transform * DRIVER_EYE
	var ry = target.get("ride_y")
	if ry != null:
		eye.y += clampf(float(ry) * 0.4 + float(target.get("ride_roll")) * 0.3, -0.025, 0.025)
	global_position = eye
	var yaw: float = target.global_rotation.y + head_yaw
	var dir := Vector3(-sin(yaw) * cos(head_pitch), sin(head_pitch), -cos(yaw) * cos(head_pitch))
	look_at(eye + dir, Vector3.UP)
