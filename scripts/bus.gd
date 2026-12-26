extends Node3D
## Placeholder bus. Simple arcade driving for this milestone.
## Forward is -Z. Origin is on the ground under the bus centre.

var input_throttle := 0.0
var input_steer := 0.0
var speed := 0.0

const MAX_SPEED := 26.0
const MAX_REVERSE := 7.0
const ACCEL := 5.0
const BRAKE := 11.0
const ROLLING := 2.0
const STEER_RATE := 0.95


func _ready() -> void:
	_build_placeholder()


func place(pos: Vector3, heading: float) -> void:
	global_position = Vector3(pos.x, 0.0, pos.z)
	rotation.y = heading
	speed = 0.0


func _physics_process(delta: float) -> void:
	var throttle := clampf(input_throttle, -1.0, 1.0)
	if throttle > 0.05:
		speed = move_toward(speed, MAX_SPEED, ACCEL * throttle * delta)
	elif throttle < -0.05:
		if speed > 0.5:
			speed = move_toward(speed, 0.0, BRAKE * -throttle * delta)
		else:
			speed = move_toward(speed, -MAX_REVERSE, ACCEL * 0.7 * -throttle * delta)
	else:
		speed = move_toward(speed, 0.0, ROLLING * delta)

	var steer := clampf(input_steer, -1.0, 1.0)
	if absf(steer) > 0.01 and absf(speed) > 0.25:
		var grip := clampf(absf(speed) / 9.0, 0.0, 1.0)
		var high_speed_damp := 0.55 + 0.45 * clampf(1.0 - absf(speed) / MAX_SPEED, 0.0, 1.0)
		rotation.y -= steer * STEER_RATE * grip * high_speed_damp * delta * signf(speed)

	var forward := -global_transform.basis.z
	global_position += forward * speed * delta
	global_position.y = 0.0


func _build_placeholder() -> void:
	_add_box(Vector3(2.5, 1.5, 11.0), Vector3(0, 1.75, 0), Color(0.05, 0.42, 0.22))          # lower body
	_add_box(Vector3(2.46, 1.1, 10.9), Vector3(0, 2.9, 0), Color(0.06, 0.48, 0.25))           # upper body
	_add_box(Vector3(2.52, 0.9, 9.0), Vector3(0, 2.75, -0.1), Color(0.05, 0.09, 0.13), 0.2, 0.25)  # side glass band
	_add_box(Vector3(2.3, 1.0, 0.12), Vector3(0, 2.75, -5.48), Color(0.05, 0.09, 0.13), 0.2, 0.2)   # windshield
	_add_box(Vector3(2.3, 0.85, 0.12), Vector3(0, 2.8, 5.48), Color(0.05, 0.09, 0.13), 0.2, 0.2)     # rear window
	_add_box(Vector3(2.52, 0.26, 11.02), Vector3(0, 1.62, 0), Color(0.95, 0.78, 0.12))         # yellow stripe
	_add_box(Vector3(2.4, 0.22, 10.6), Vector3(0, 3.55, 0), Color(0.82, 0.84, 0.84))          # roof
	_add_box(Vector3(1.7, 0.3, 2.6), Vector3(0, 3.8, 1.5), Color(0.75, 0.77, 0.78))           # roof AC unit
	_add_box(Vector3(2.54, 0.3, 0.3), Vector3(0, 0.72, -5.35), Color(0.12, 0.12, 0.13))       # front bumper
	_add_box(Vector3(2.54, 0.3, 0.3), Vector3(0, 0.72, 5.35), Color(0.12, 0.12, 0.13))        # rear bumper
	_add_box(Vector3(0.42, 0.22, 0.1), Vector3(-0.85, 1.25, -5.52), Color(1.0, 0.95, 0.7))    # headlight L
	_add_box(Vector3(0.42, 0.22, 0.1), Vector3(0.85, 1.25, -5.52), Color(1.0, 0.95, 0.7))     # headlight R
	_add_box(Vector3(0.35, 0.4, 0.1), Vector3(-0.95, 1.3, 5.52), Color(0.85, 0.1, 0.08))      # tail light L
	_add_box(Vector3(0.35, 0.4, 0.1), Vector3(0.95, 1.3, 5.52), Color(0.85, 0.1, 0.08))       # tail light R
	for z in [-3.6, 3.2]:
		for x in [-1.2, 1.2]:
			_add_wheel(Vector3(x, 0.55, z))


func _add_box(size: Vector3, pos: Vector3, color: Color, metallic := 0.0, rough := 0.65) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = rough
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


func _add_wheel(pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.55
	cyl.bottom_radius = 0.55
	cyl.height = 0.38
	cyl.radial_segments = 14
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.06, 0.06, 0.07)
	mat.roughness = 0.95
	mi.mesh = cyl
	mi.material_override = mat
	mi.position = pos
	mi.rotation.z = PI * 0.5
	add_child(mi)
