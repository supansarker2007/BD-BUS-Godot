extends Camera3D
## Chase camera that can be dragged around the bus, zoomed, and switched
## between three views (near chase, far chase, top-down).

var target: Node3D
var orbit_yaw := 0.0
var pitch := 0.2
var distance := 10.5
var _dragging := false
var _idle := 0.0
var _mode := 0
var _first := true

const MIN_DISTANCE := 5.0
const MAX_DISTANCE := 44.0
const MIN_PITCH := 0.04
const MAX_PITCH := 1.35
const MODES := [
	{"distance": 10.5, "pitch": 0.2},
	{"distance": 20.0, "pitch": 0.36},
	{"distance": 34.0, "pitch": 1.12},
]


func _ready() -> void:
	current = true
	fov = 68.0
	near = 0.2
	far = 6000.0


func drag(relative: Vector2) -> void:
	_dragging = true
	_idle = 0.0
	orbit_yaw -= relative.x * 0.006
	pitch = clampf(pitch + relative.y * 0.004, MIN_PITCH, MAX_PITCH)


func drag_ended() -> void:
	_dragging = false
	_idle = 0.0


func zoom(step: float) -> void:
	distance = clampf(distance + step, MIN_DISTANCE, MAX_DISTANCE)


func cycle_view() -> void:
	_mode = (_mode + 1) % MODES.size()
	distance = float(MODES[_mode]["distance"])
	pitch = float(MODES[_mode]["pitch"])
	orbit_yaw = 0.0


func reset_view() -> void:
	_mode = 0
	distance = float(MODES[0]["distance"])
	pitch = float(MODES[0]["pitch"])
	orbit_yaw = 0.0


func snap() -> void:
	_first = true


func _process(delta: float) -> void:
	if target == null:
		return
	_idle += delta
	if not _dragging and _idle > 1.4 and _mode != 2:
		orbit_yaw = lerp_angle(orbit_yaw, 0.0, clampf(delta * 1.8, 0.0, 1.0))
	var yaw: float = target.rotation.y + orbit_yaw
	var horizontal := cos(pitch) * distance
	var desired := target.global_position + Vector3(sin(yaw) * horizontal, sin(pitch) * distance + 1.5, cos(yaw) * horizontal)
	if _first:
		global_position = desired
		_first = false
	else:
		global_position = global_position.lerp(desired, clampf(delta * 10.0, 0.0, 1.0))
	var look := target.global_position + Vector3(0.0, 2.3, 0.0)
	if global_position.distance_to(look) > 0.1:
		look_at(look, Vector3.UP)
