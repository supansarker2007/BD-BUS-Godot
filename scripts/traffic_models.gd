extends RefCounted
## NPC vehicle models, shared meshes and engine sounds for scripts/traffic.gd.
## Every vehicle kind is built once as a light ArrayMesh with vertex colours
## (painted body + fixed trim) so one vehicle costs only a few draw calls.
## Wheels are separate pivots (spin with speed, front wheels steer), so each
## vehicle has real wheels and a body that leans in bends.
## Kinds: private car, minibus, truck, CNG auto-rickshaw, motorcycle, rickshaw.

const KINDS := ["car", "minibus", "truck", "cng", "motorcycle", "rickshaw"]

## kind: half_len, half_w, wheel radius, wheel list [x, z, steer], paint palette,
## base speed (m/s), mass (kg), tyre grip, engine sound base Hz.
const SPEC := {
	"car": {"hl": 2.15, "hw": 0.90, "speed": 11.0, "mass": 1350.0, "grip": 1.0, "hz": 110.0,
		"wheels": [[-0.78, -1.35, true], [0.78, -1.35, true], [-0.78, 1.35, false], [0.78, 1.35, false]], "wr": 0.32, "ww": 0.22,
		"paints": [Color(0.92, 0.92, 0.90), Color(0.70, 0.72, 0.75), Color(0.14, 0.14, 0.16), Color(0.62, 0.10, 0.08), Color(0.12, 0.28, 0.56), Color(0.70, 0.72, 0.30)]},
	"minibus": {"hl": 3.10, "hw": 1.03, "speed": 9.0, "mass": 2900.0, "grip": 0.95, "hz": 66.0,
		"wheels": [[-0.88, -1.95, true], [0.88, -1.95, true], [-0.88, 1.95, false], [0.88, 1.95, false]], "wr": 0.38, "ww": 0.28,
		"paints": [Color(0.90, 0.90, 0.86), Color(0.08, 0.38, 0.22), Color(0.12, 0.30, 0.56), Color(0.72, 0.16, 0.12)]},
	"truck": {"hl": 4.25, "hw": 1.23, "speed": 7.5, "mass": 8200.0, "grip": 0.9, "hz": 46.0,
		"wheels": [[-1.00, -3.10, true], [1.00, -3.10, true], [-0.95, 1.55, false], [0.95, 1.55, false], [-0.95, 2.65, false], [0.95, 2.65, false]], "wr": 0.50, "ww": 0.32,
		"paints": [Color(0.10, 0.34, 0.62), Color(0.08, 0.46, 0.24), Color(0.74, 0.20, 0.10), Color(0.85, 0.66, 0.12)]},
	"cng": {"hl": 1.35, "hw": 0.68, "speed": 6.5, "mass": 420.0, "grip": 0.85, "hz": 32.0,
		"wheels": [[0.0, -0.95, true], [-0.56, 0.85, false], [0.56, 0.85, false]], "wr": 0.26, "ww": 0.14,
		"paints": [Color(0.05, 0.42, 0.20), Color(0.06, 0.36, 0.18), Color(0.10, 0.30, 0.52), Color(0.08, 0.46, 0.32)]},
	"motorcycle": {"hl": 1.00, "hw": 0.38, "speed": 12.0, "mass": 160.0, "grip": 0.95, "hz": 165.0,
		"wheels": [[0.0, -0.68, true], [0.0, 0.68, false]], "wr": 0.30, "ww": 0.10,
		"paints": [Color(0.62, 0.10, 0.10), Color(0.12, 0.12, 0.14), Color(0.12, 0.28, 0.56), Color(0.55, 0.58, 0.62)]},
	"rickshaw": {"hl": 1.40, "hw": 0.65, "speed": 3.8, "mass": 115.0, "grip": 0.8, "hz": 24.0,
		"wheels": [[0.0, -1.12, true], [-0.58, 0.50, false], [0.58, 0.50, false]], "wr": 0.55, "ww": 0.06,
		"paints": [Color(0.72, 0.10, 0.10), Color(0.10, 0.34, 0.62), Color(0.08, 0.48, 0.24), Color(0.55, 0.20, 0.55), Color(0.85, 0.55, 0.10)]},
}

const C_TYRE := Color(0.045, 0.045, 0.05)
const C_HUB := Color(0.62, 0.63, 0.66)
const C_GLASS := Color(0.07, 0.11, 0.15)
const C_DARK := Color(0.10, 0.10, 0.11)
const C_GREY := Color(0.42, 0.44, 0.47)
const C_CHROME := Color(0.74, 0.76, 0.79)
const C_LIGHT := Color(0.98, 0.94, 0.78)
const C_TAIL := Color(0.80, 0.08, 0.06)
const C_SEAT := Color(0.16, 0.17, 0.20)
const C_SKIN := Color(0.68, 0.50, 0.36)
const C_CLOTH := Color(0.20, 0.30, 0.52)
const C_PAINT := Color(1.0, 1.0, 1.0)

static var _cache: Dictionary = {}
static var _mat_body: StandardMaterial3D
static var _mat_trim: StandardMaterial3D
static var _mat_tyre: StandardMaterial3D
static var _mat_hub: StandardMaterial3D
static var _tint_mats: Dictionary = {}
static var _wheel_meshes: Dictionary = {}
static var _streams: Dictionary = {}


static func _ensure_shared() -> void:
	if _mat_body != null:
		return
	_mat_body = StandardMaterial3D.new()
	_mat_body.vertex_color_use_as_albedo = true
	_mat_body.roughness = 0.45
	_mat_body.metallic = 0.25
	_mat_trim = StandardMaterial3D.new()
	_mat_trim.vertex_color_use_as_albedo = true
	_mat_trim.roughness = 0.55
	_mat_trim.metallic = 0.15
	_mat_tyre = StandardMaterial3D.new()
	_mat_tyre.albedo_color = C_TYRE
	_mat_tyre.roughness = 0.95
	_mat_hub = StandardMaterial3D.new()
	_mat_hub.albedo_color = C_HUB
	_mat_hub.roughness = 0.35
	_mat_hub.metallic = 0.6


static func _tint(color: Color) -> StandardMaterial3D:
	var key := "%d_%d_%d" % [int(color.r * 100.0), int(color.g * 100.0), int(color.b * 100.0)]
	if not _tint_mats.has(key):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_color = color
		m.roughness = 0.42
		m.metallic = 0.28
		_tint_mats[key] = m
	return _tint_mats[key]


# ------------------------------------------------------------ mesh building

class Builder:
	var pv := PackedVector3Array()
	var pn := PackedVector3Array()
	var pc := PackedColorArray()
	var tv := PackedVector3Array()
	var tn := PackedVector3Array()
	var tc := PackedColorArray()

	## Axis-aligned box. paint = true keeps the vertex colour white so the
	## vehicle tint paints it.
	func box(center: Vector3, size: Vector3, col: Color, paint: bool, rot_x: float = 0.0) -> void:
		var v := pv if paint else tv
		var n := pn if paint else tn
		var c := pc if paint else tc
		var ccol := Color(1, 1, 1) if paint else col
		var sx := size.x * 0.5
		var sy := size.y * 0.5
		var sz := size.z * 0.5
		var rx := rot_x
		var cs := cos(rx)
		var sn := sin(rx)
		var faces := [
			[Vector3(-sx, -sy, sz), Vector3(-sx, sy, sz), Vector3(sx, sy, sz), Vector3(sx, -sy, sz), Vector3(0, 0, 1)],
			[Vector3(sx, -sy, -sz), Vector3(sx, sy, -sz), Vector3(-sx, sy, -sz), Vector3(-sx, -sy, -sz), Vector3(0, 0, -1)],
			[Vector3(sx, -sy, sz), Vector3(sx, sy, sz), Vector3(sx, sy, -sz), Vector3(sx, -sy, -sz), Vector3(1, 0, 0)],
			[Vector3(-sx, -sy, -sz), Vector3(-sx, sy, -sz), Vector3(-sx, sy, sz), Vector3(-sx, -sy, sz), Vector3(-1, 0, 0)],
			[Vector3(-sx, sy, sz), Vector3(-sx, sy, -sz), Vector3(sx, sy, -sz), Vector3(sx, sy, sz), Vector3(0, 1, 0)],
		]
		for f in faces:
			var pts := [f[0], f[1], f[2], f[3]]
			var nr: Vector3 = f[4]
			var rp := []
			for p in pts:
				var q: Vector3 = p
				var qy := q.y * cs - q.z * sn
				var qz := q.y * sn + q.z * cs
				rp.append(center + Vector3(q.x, qy, qz))
			var rn := Vector3(nr.x, nr.y * cs - nr.z * sn, nr.y * sn + nr.z * cs)
			for idx in [0, 1, 2, 0, 2, 3]:
				v.append(rp[idx])
				n.append(rn)
				c.append(ccol)

	func mesh(main: bool) -> ArrayMesh:
		var v := pv if main else tv
		if v.is_empty():
			return null
		var n := pn if main else tn
		var c := pc if main else tc
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_COLOR] = c
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return am


static func _build_geom(kind: String) -> Dictionary:
	var b := Builder.new()
	match kind:
		"minibus":
			_build_minibus(b)
		"truck":
			_build_truck(b)
		"cng":
			_build_cng(b)
		"motorcycle":
			_build_motorcycle(b)
		"rickshaw":
			_build_rickshaw(b)
		_:
			_build_car(b)
	return {"paint": b.mesh(true), "trim": b.mesh(false)}


static func _build_car(b: Builder) -> void:
	# Body shell.
	b.box(Vector3(0, 0.64, 0), Vector3(1.74, 0.52, 4.30), C_PAINT, true)
	b.box(Vector3(0, 0.36, 0), Vector3(1.78, 0.18, 4.34), C_DARK, false)
	b.box(Vector3(0, 0.95, -1.48), Vector3(1.64, 0.14, 1.15), C_PAINT, true)
	b.box(Vector3(0, 0.96, 1.62), Vector3(1.64, 0.12, 0.90), C_PAINT, true)
	# Cabin: glass band and roof.
	b.box(Vector3(0, 1.19, 0.20), Vector3(1.50, 0.46, 2.05), C_GLASS, false)
	b.box(Vector3(0, 1.45, 0.22), Vector3(1.46, 0.08, 1.72), C_PAINT, true)
	for x in [-0.74, 0.74]:
		b.box(Vector3(x, 1.19, 0.18), Vector3(0.07, 0.48, 0.10), C_PAINT, true)
	# Front: bumper, grille, headlights, plate.
	b.box(Vector3(0, 0.42, -2.14), Vector3(1.80, 0.22, 0.16), C_GREY, false)
	b.box(Vector3(0, 0.72, -2.16), Vector3(0.86, 0.15, 0.05), C_DARK, false)
	for x in [-0.58, 0.58]:
		b.box(Vector3(x, 0.80, -2.16), Vector3(0.34, 0.14, 0.06), C_LIGHT, false)
	b.box(Vector3(0, 0.60, -2.20), Vector3(0.42, 0.12, 0.04), C_LIGHT, false)
	# Rear: bumper, tail lights, plate.
	b.box(Vector3(0, 0.44, 2.14), Vector3(1.80, 0.22, 0.16), C_GREY, false)
	for x in [-0.60, 0.60]:
		b.box(Vector3(x, 0.84, 2.16), Vector3(0.32, 0.12, 0.06), C_TAIL, false)
	b.box(Vector3(0, 0.62, 2.20), Vector3(0.42, 0.12, 0.04), C_LIGHT, false)
	# Mirrors.
	for x in [-0.93, 0.93]:
		b.box(Vector3(x, 1.06, -0.86), Vector3(0.14, 0.10, 0.07), C_DARK, false)


static func _build_minibus(b: Builder) -> void:
	# Van body (Hiace style): lower panel, window band, roof.
	b.box(Vector3(0, 1.02, 0), Vector3(1.98, 1.36, 6.15), C_PAINT, true)
	b.box(Vector3(0, 0.34, 0), Vector3(2.02, 0.20, 6.20), C_DARK, false)
	b.box(Vector3(0, 1.82, 0.62), Vector3(1.90, 0.62, 4.55), C_GLASS, false)
	b.box(Vector3(0, 1.80, -2.62), Vector3(1.84, 0.64, 0.08), C_GLASS, false)
	b.box(Vector3(0, 2.34, 0), Vector3(2.00, 0.16, 6.18), C_PAINT, true)
	for z in [-2.20, -1.10, 0.0, 1.10, 2.20]:
		b.box(Vector3(0, 1.82, z), Vector3(1.94, 0.64, 0.14), C_PAINT, true)
	# Front: bumper, grille, headlights, mirrors, plate.
	b.box(Vector3(0, 0.52, -3.10), Vector3(2.02, 0.26, 0.18), C_GREY, false)
	b.box(Vector3(0, 1.02, -3.10), Vector3(1.30, 0.22, 0.06), C_DARK, false)
	for x in [-0.74, 0.74]:
		b.box(Vector3(x, 0.92, -3.11), Vector3(0.40, 0.20, 0.07), C_LIGHT, false)
		b.box(Vector3(x * 1.34, 1.72, -2.86), Vector3(0.16, 0.26, 0.08), C_DARK, false)
	b.box(Vector3(0, 0.62, -3.14), Vector3(0.44, 0.13, 0.04), C_LIGHT, false)
	# Rear: window, tail lights, bumper, plate.
	b.box(Vector3(0, 1.82, 3.09), Vector3(1.70, 0.58, 0.06), C_GLASS, false)
	for x in [-0.78, 0.78]:
		b.box(Vector3(x, 1.05, 3.10), Vector3(0.24, 0.42, 0.07), C_TAIL, false)
	b.box(Vector3(0, 0.52, 3.10), Vector3(2.02, 0.24, 0.16), C_GREY, false)
	b.box(Vector3(0, 0.78, 3.14), Vector3(0.44, 0.13, 0.04), C_LIGHT, false)
	# Roof AC unit and side stripe.
	b.box(Vector3(0, 2.46, 1.2), Vector3(1.3, 0.12, 1.9), C_GREY, false)
	b.box(Vector3(0, 1.30, 0), Vector3(2.0, 0.10, 6.16), C_DARK, false)


static func _build_truck(b: Builder) -> void:
	# Chassis rails and cab.
	b.box(Vector3(0, 0.76, 0.15), Vector3(2.0, 0.30, 8.2), C_DARK, false)
	b.box(Vector3(0, 1.66, -3.05), Vector3(2.30, 1.78, 2.20), C_PAINT, true)
	b.box(Vector3(0, 2.02, -4.16), Vector3(2.14, 0.62, 0.07), C_GLASS, false)
	for x in [-1.16, 1.16]:
		b.box(Vector3(x, 2.02, -3.35), Vector3(0.05, 0.54, 0.95), C_GLASS, false)
		b.box(Vector3(x * 1.24, 2.20, -4.02), Vector3(0.16, 0.34, 0.08), C_DARK, false)
	b.box(Vector3(0, 2.62, -3.05), Vector3(2.34, 0.12, 2.22), C_GREY, false)
	b.box(Vector3(0, 0.66, -4.24), Vector3(2.40, 0.30, 0.22), C_GREY, false)
	b.box(Vector3(0, 1.28, -4.17), Vector3(1.40, 0.34, 0.06), C_DARK, false)
	for x in [-0.82, 0.82]:
		b.box(Vector3(x, 0.98, -4.18), Vector3(0.42, 0.22, 0.07), C_LIGHT, false)
	# Cargo bed with boards.
	b.box(Vector3(0, 1.06, 1.15), Vector3(2.42, 0.16, 5.65), C_GREY, false)
	for x in [-1.18, 1.18]:
		b.box(Vector3(x, 1.60, 1.15), Vector3(0.10, 1.00, 5.65), C_PAINT, true)
	b.box(Vector3(0, 1.60, -1.66), Vector3(2.42, 1.00, 0.10), C_PAINT, true)
	b.box(Vector3(0, 1.55, 3.96), Vector3(2.42, 0.92, 0.10), C_PAINT, true)
	b.box(Vector3(0, 2.12, 1.15), Vector3(2.34, 0.06, 5.55), C_DARK, false)
	# Rear lights and plate.
	for x in [-0.95, 0.95]:
		b.box(Vector3(x, 0.86, 4.02), Vector3(0.30, 0.18, 0.07), C_TAIL, false)
	b.box(Vector3(0, 0.72, 4.20), Vector3(0.46, 0.14, 0.04), C_LIGHT, false)


static func _build_cng(b: Builder) -> void:
	# CNG auto-rickshaw: front cowl, floor, rear cage, canopy roof.
	b.box(Vector3(0, 0.46, 0.05), Vector3(1.18, 0.10, 2.30), C_DARK, false)
	b.box(Vector3(0, 0.88, -1.00), Vector3(0.98, 0.72, 0.52), C_PAINT, true)
	b.box(Vector3(0, 0.74, -1.26), Vector3(0.62, 0.26, 0.08), C_DARK, false)
	b.box(Vector3(0, 0.92, -1.28), Vector3(0.20, 0.20, 0.08), C_LIGHT, false)
	b.box(Vector3(0, 1.20, -0.84), Vector3(0.72, 0.05, 0.06), C_DARK, false)
	b.box(Vector3(0, 0.92, 0.62), Vector3(1.30, 0.74, 1.42), C_PAINT, true)
	b.box(Vector3(0, 1.86, 0.02), Vector3(1.34, 0.08, 2.42), C_PAINT, true)
	b.box(Vector3(0, 1.46, -1.08), Vector3(1.06, 0.56, 0.05), C_GLASS, false)
	for x in [-0.64, 0.64]:
		b.box(Vector3(x, 1.46, -1.06), Vector3(0.06, 0.60, 0.07), C_DARK, false)
		b.box(Vector3(x, 1.46, 1.06), Vector3(0.06, 0.74, 0.07), C_DARK, false)
		b.box(Vector3(x, 1.45, -0.06), Vector3(0.06, 0.74, 0.07), C_DARK, false)
		b.box(Vector3(x * 1.02, 0.72, 0.62), Vector3(0.05, 0.46, 1.40), C_PAINT, true)
	for x in [-0.30, 0.30]:
		b.box(Vector3(x, 0.98, 1.02), Vector3(0.52, 0.12, 0.46), C_SEAT, false)
		b.box(Vector3(x, 1.26, 1.28), Vector3(0.52, 0.48, 0.08), C_SEAT, false)
	b.box(Vector3(0, 1.06, -0.40), Vector3(0.46, 0.10, 0.38), C_SEAT, false)
	b.box(Vector3(0, 1.32, -0.22), Vector3(0.46, 0.42, 0.08), C_SEAT, false)
	b.box(Vector3(0, 0.80, 1.36), Vector3(0.24, 0.14, 0.06), C_TAIL, false)
	b.box(Vector3(0, 0.66, 1.36), Vector3(0.40, 0.12, 0.04), C_LIGHT, false)


static func _build_motorcycle(b: Builder) -> void:
	b.box(Vector3(0, 0.72, -0.08), Vector3(0.26, 0.30, 0.78), C_PAINT, true)
	b.box(Vector3(0, 0.48, 0.06), Vector3(0.34, 0.34, 0.46), C_DARK, false)
	b.box(Vector3(0, 0.88, 0.38), Vector3(0.30, 0.11, 0.72), C_SEAT, false)
	b.box(Vector3(0, 0.84, 0.74), Vector3(0.24, 0.16, 0.42), C_PAINT, true)
	for x in [-0.09, 0.09]:
		b.box(Vector3(x, 0.72, -0.62), Vector3(0.06, 0.72, 0.06), C_DARK, false, -0.32)
	b.box(Vector3(0, 1.03, -0.52), Vector3(0.68, 0.05, 0.05), C_DARK, false)
	b.box(Vector3(0, 0.96, -0.70), Vector3(0.18, 0.16, 0.10), C_LIGHT, false)
	b.box(Vector3(0, 0.84, 0.96), Vector3(0.16, 0.10, 0.06), C_TAIL, false)
	b.box(Vector3(0.20, 0.42, 0.34), Vector3(0.07, 0.07, 0.82), C_CHROME, false)
	# Rider.
	b.box(Vector3(0, 1.28, 0.18), Vector3(0.38, 0.52, 0.26), C_CLOTH, false)
	b.box(Vector3(0, 1.70, 0.10), Vector3(0.24, 0.26, 0.24), C_DARK, false)
	for x in [-0.20, 0.20]:
		b.box(Vector3(x, 0.74, -0.06), Vector3(0.14, 0.44, 0.16), C_SEAT, false)
		b.box(Vector3(x * 1.5, 1.20, -0.26), Vector3(0.10, 0.10, 0.52), C_CLOTH, false)


static func _build_rickshaw(b: Builder) -> void:
	# Frame, footboard, seat, canopy and driver.
	b.box(Vector3(0, 0.42, -0.30), Vector3(0.86, 0.06, 0.72), C_DARK, false)
	b.box(Vector3(0, 0.52, 0.50), Vector3(1.06, 0.08, 1.20), C_DARK, false)
	b.box(Vector3(0, 0.84, 0.38), Vector3(0.96, 0.12, 0.92), C_PAINT, true)
	b.box(Vector3(0, 1.26, 0.80), Vector3(0.98, 0.72, 0.08), C_SEAT, false)
	b.box(Vector3(0, 1.96, 0.32), Vector3(1.06, 0.08, 1.24), C_PAINT, true)
	b.box(Vector3(0, 1.62, 0.88), Vector3(1.02, 0.64, 0.06), C_PAINT, true)
	for x in [-0.51, 0.51]:
		b.box(Vector3(x, 1.62, 0.36), Vector3(0.04, 0.62, 0.95), C_DARK, false)
		b.box(Vector3(x, 1.28, -0.80), Vector3(0.05, 1.30, 0.05), C_DARK, false)
		b.box(Vector3(x, 1.28, -0.30), Vector3(0.05, 0.05, 1.05), C_DARK, false)
	# Driver seat, handlebar, fork, headlamp.
	b.box(Vector3(0, 1.02, -0.58), Vector3(0.44, 0.09, 0.42), C_SEAT, false)
	b.box(Vector3(0, 1.24, -0.38), Vector3(0.44, 0.40, 0.08), C_SEAT, false)
	b.box(Vector3(0, 0.86, -1.08), Vector3(0.07, 0.95, 0.07), C_DARK, false)
	b.box(Vector3(0, 1.26, -0.92), Vector3(0.64, 0.05, 0.05), C_DARK, false)
	b.box(Vector3(0, 0.92, -1.36), Vector3(0.18, 0.18, 0.10), C_LIGHT, false)
	# Driver figure.
	b.box(Vector3(0, 1.38, -0.58), Vector3(0.36, 0.50, 0.24), C_CLOTH, false)
	b.box(Vector3(0, 1.78, -0.60), Vector3(0.23, 0.24, 0.23), C_SKIN, false)
	for x in [-0.20, 0.20]:
		b.box(Vector3(x, 0.68, -0.78), Vector3(0.12, 0.42, 0.14), C_SEAT, false)
		b.box(Vector3(x * 1.6, 1.26, -0.84), Vector3(0.09, 0.09, 0.40), C_CLOTH, false)
	# Rear lamps.
	for x in [-0.40, 0.40]:
		b.box(Vector3(x, 1.00, 0.88), Vector3(0.14, 0.12, 0.05), C_TAIL, false)


# ---------------------------------------------------------------- templates

static func _wheel_mesh(radius: float, width: float) -> ArrayMesh:
	var key := "%.2f_%.2f" % [radius, width]
	if _wheel_meshes.has(key):
		return _wheel_meshes[key]
	var b := Builder.new()
	# Tyre as a 12-sided cylinder lying along X, built from quads.
	var seg := 12
	var hx := width * 0.5
	for i in seg:
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		var y0 := cos(a0) * radius
		var z0 := sin(a0) * radius
		var y1 := cos(a1) * radius
		var z1 := sin(a1) * radius
		var n0 := Vector3(0, cos(a0), sin(a0))
		var n1 := Vector3(0, cos(a1), sin(a1))
		# tread quad (two triangles) across the tyre width
		var quad := [[Vector3(-hx, y0, z0), n0], [Vector3(-hx, y1, z1), n1], [Vector3(hx, y1, z1), n1], [Vector3(hx, y0, z0), n0]]
		for idx in [0, 1, 2, 0, 2, 3]:
			b.tv.append(quad[idx][0])
			b.tn.append(quad[idx][1])
			b.tc.append(C_TYRE)
		# side wall (two discs as fans)
		for sx in [-1.0, 1.0]:
			var xn := Vector3(sx, 0, 0)
			var p0 := Vector3(hx * sx, 0, 0)
			var pa := Vector3(hx * sx, y0, z0)
			var pb := Vector3(hx * sx, y1, z1)
			var order := [p0, pa, pb] if sx > 0.0 else [p0, pb, pa]
			for p in order:
				b.tv.append(p)
				b.tn.append(xn)
				b.tc.append(C_TYRE)
	var am := b.mesh(false)
	_wheel_meshes[key] = am
	return am


## Builds one vehicle node of the given kind. Returns the Node3D root; wheels
## are children named "Wheel0".."WheelN" (pivots) and the painted body mesh is
## "Body", trim mesh is "Trim".
static func build_vehicle(kind: String) -> Node3D:
	_ensure_shared()
	if not _cache.has(kind):
		_cache[kind] = _build_geom(kind)
	var geom: Dictionary = _cache[kind]
	var spec: Dictionary = SPEC[kind]
	var root := Node3D.new()
	root.name = "Npc_" + kind
	if geom["paint"] != null:
		var body := MeshInstance3D.new()
		body.name = "Body"
		body.mesh = geom["paint"]
		body.material_override = _mat_body
		root.add_child(body)
	if geom["trim"] != null:
		var trim := MeshInstance3D.new()
		trim.name = "Trim"
		trim.mesh = geom["trim"]
		trim.material_override = _mat_trim
		root.add_child(trim)
	var wr: float = float(spec["wr"])
	var ww: float = float(spec["ww"])
	var wm := _wheel_mesh(wr, ww)
	var ws: Array = spec["wheels"]
	for i in ws.size():
		var wd: Array = ws[i]
		var pivot := Node3D.new()
		pivot.name = "Wheel%d" % i
		pivot.position = Vector3(float(wd[0]), wr, float(wd[1]))
		var tyre := MeshInstance3D.new()
		tyre.mesh = wm
		tyre.material_override = _mat_tyre
		pivot.add_child(tyre)
		var hub := MeshInstance3D.new()
		var hc := CylinderMesh.new()
		hc.top_radius = wr * 0.52
		hc.bottom_radius = wr * 0.52
		hc.height = ww + 0.03
		hc.radial_segments = 10
		hc.rings = 1
		hub.mesh = hc
		hub.material_override = _mat_hub
		hub.rotation_degrees = Vector3(0, 0, 90)
		pivot.add_child(hub)
		root.add_child(pivot)
	return root


## Random paint colour for this kind, applied as the body material tint.
static func paint_for(kind: String, rng: RandomNumberGenerator) -> StandardMaterial3D:
	var list: Array = SPEC[kind]["paints"]
	return _tint(list[rng.randi_range(0, list.size() - 1)])


## Engine loop for a vehicle kind (own sound per type).
static func engine_stream(kind: String) -> AudioStreamWAV:
	if _streams.has(kind):
		return _streams[kind]
	var spec: Dictionary = SPEC[kind]
	var hz: float = float(spec["hz"])
	var rate := 8000
	# Loop length holds a whole number of cycles of the base frequency.
	var cycles := maxf(1.0, round(hz * 0.25))
	var dur := cycles / hz
	var count := int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var lp := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var ph := TAU * hz * t
		var s := 0.0
		if kind == "rickshaw":
			# Light wheel/bell whirr, no engine.
			s = 0.35 * sin(TAU * 880.0 * t) + 0.25 * sin(TAU * 1320.0 * t + 0.4) + 0.2 * sin(TAU * 1760.0 * t + 1.1)
			s *= 0.55 + 0.45 * sin(TAU * 6.0 * t)
		elif kind == "motorcycle":
			s = 0.55 * sin(ph) + 0.35 * sin(ph * 2.0 + 0.5) + 0.22 * sin(ph * 3.0 + 0.9)
			var nx := rng.randf_range(-1.0, 1.0)
			lp += 0.5 * (nx - lp)
			s += lp * 0.25 * (0.5 + 0.5 * sin(ph * 0.5))
		elif kind == "cng":
			var pul := pow(maxf(0.0, sin(ph)), 3.0)
			var nx := rng.randf_range(-1.0, 1.0)
			lp += 0.3 * (nx - lp)
			s = (0.6 * sin(ph) + 0.25 * sin(ph * 2.0) + lp * 1.4) * (0.35 + 0.65 * pul)
		else:
			var nx := rng.randf_range(-1.0, 1.0)
			lp += 0.42 * (nx - lp)
			var fire := pow(maxf(0.0, sin(ph * 0.5 + 0.5)), 3.0)
			s = 0.55 * sin(ph) + 0.30 * sin(ph * 2.0 + 0.4) + 0.16 * sin(ph * 3.0 + 0.8) + lp * (0.12 + 0.55 * fire)
			if kind == "truck" or kind == "minibus":
				s *= 0.9
		var v := int(clampf(s * 0.55, -1.0, 1.0) * 32767.0)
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
	_streams[kind] = st
	return st
