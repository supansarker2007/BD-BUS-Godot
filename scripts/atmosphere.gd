extends CanvasLayer
## Cheap post effects for GL Compatibility: a soft vignette and a sun flare.
## They are two full-screen ColorRect draws (no extra 3D passes, no SSR).
## Both are switched by the graphics preset (vignette / glow / light_shafts).

var _vignette: ColorRect = null
var _flare: ColorRect = null
var _v_mat: ShaderMaterial = null
var _f_mat: ShaderMaterial = null
var _vignette_on := 0
var _flare_on := 0
var _sun_strength := 0.0


func _ready() -> void:
	layer = 21
	_vignette = _make_rect("vignette", "shader_type canvas_item;\nuniform float intensity = 0.32;\nvoid fragment() {\n\tvec2 p = UV * 2.0 - 1.0;\n\tfloat v = smoothstep(0.50, 1.42, length(p));\n\tCOLOR = vec4(0.015, 0.02, 0.035, v * intensity);\n}\n")
	_v_mat = _vignette.material as ShaderMaterial
	_flare = _make_rect("sunflare", "shader_type canvas_item;\nrender_mode blend_add;\nuniform vec2 sun_pos = vec2(-2.0, -2.0);\nuniform float strength = 0.0;\nuniform vec3 tint : source_color = vec3(1.0, 0.84, 0.60);\nvoid fragment() {\n\tvec2 d = (UV - sun_pos) * vec2(1.777, 1.0);\n\tfloat r = length(d);\n\tfloat core = exp(-r * r * 120.0);\n\tfloat halo = exp(-r * r * 10.0) * 0.32;\n\tfloat streak = exp(-abs(d.y) * 80.0) * exp(-abs(d.x) * 3.0) * 0.22;\n\tfloat a = (core + halo + streak) * strength;\n\tCOLOR = vec4(tint * a, a);\n}\n")
	_f_mat = _flare.material as ShaderMaterial
	visible = false


func _make_rect(rect_name: String, code: String) -> ColorRect:
	var r := ColorRect.new()
	r.name = rect_name
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = code
	var mat := ShaderMaterial.new()
	mat.shader = sh
	r.material = mat
	add_child(r)
	return r


## rv: settings render values. night: 0 day .. 1 full night.
func apply_gfx(rv: Dictionary, night: float) -> void:
	_vignette_on = int(rv.get("vignette", 0))
	_flare_on = int(rv.get("glow", 0))
	if _v_mat != null:
		_v_mat.set_shader_parameter("intensity", 0.30 if _vignette_on > 0 else 0.0)
	if _vignette != null:
		_vignette.visible = _vignette_on > 0
	visible = _vignette_on > 0 or _flare_on > 0
	_update_flare(night)


func set_night(night: float) -> void:
	_update_flare(clampf(night, 0.0, 1.0))


func _update_flare(night: float) -> void:
	if _f_mat == null:
		return
	# The sun flare is strongest in the golden hour and fades at night.
	var base := 0.0
	if _flare_on > 0 and night < 0.9:
		base = clampf(1.0 - night * 0.9, 0.0, 1.0) * 0.55
	_sun_strength = base
	_f_mat.set_shader_parameter("strength", _sun_strength)
	if _flare != null:
		_flare.visible = _sun_strength > 0.001


## Projects the sun direction into the screen for the flare position.
func update_camera(cam: Camera3D, sun_dir: Vector3, night: float) -> void:
	if _f_mat == null:
		return
	if night < 0.9 and _flare_on > 0 and cam != null:
		var far := cam.global_position + sun_dir.normalized() * 1000.0
		if not cam.is_position_behind(far):
			var vp_size := get_viewport().get_visible_rect().size
			if vp_size.x > 1.0 and vp_size.y > 1.0:
				var sp := cam.unproject_position(far)
				_f_mat.set_shader_parameter("sun_pos", Vector2(sp.x / vp_size.x, sp.y / vp_size.y))
				return
	_f_mat.set_shader_parameter("sun_pos", Vector2(-2.0, -2.0))
