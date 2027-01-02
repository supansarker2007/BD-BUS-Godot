extends Node
## Procedural sound for BD BUS. Every sound is made in code at startup as a
## short AudioStreamWAV, so the repository holds no audio files.
## - Engine: diesel rumble that follows speed, gear and throttle (idle low
##   rumble, pitch rises with revs, small clunk at each gear change).
## - Tyres: light rolling noise, plus a screech on low-grip surfaces, hard
##   braking, handbrake stops and sliding (the same surface table as the bus).
## - Engine load layer: low throb when the bus pulls from a stop or uphill,
##   fading away when the pedal lifts.
## - Air brake hiss when the foot brake is used and when the handbrake is set
##   or released.
## - Impact crash when the bus hits a vehicle or a building; volume follows
##   the impact speed.
## - Quiet ambient city bed (traffic hum) with an occasional rickshaw bell or
##   CNG engine, well below the engine.
## - Calm original background music loop (16 s, synthesised in code). It fades
##   out when the game is paused or a menu is open and fades in while driving.
## The two-tone horn stays in scripts/bus.gd.
## Every audio call is guarded: headless runs (no audio device) skip sound.

const RATE := 16000
const MUSIC_RATE := 8000
const IDLE_RPM := 620.0
const MAX_RPM := 2350.0
const ENG_BASE_HZ := 50.0
## Virtual gear shift points (km/h) for the engine note in drive (D).
const D_SHIFT_KMH := [12.0, 24.0, 38.0, 54.0]
const AMBIENT_DB := -21.0
const MUSIC_DB := -12.0
const MUSIC_FADE_IN := 0.8
const MUSIC_FADE_OUT := 2.5
const IMPACT_MIN_DROP := 0.8
const IMPACT_FULL_DROP := 11.0
const IMPACT_COOLDOWN := 0.35

var bus = null

# Test / debug counters.
var impacts_total := 0
var gear_sounds_total := 0
var air_sounds_total := 0
var ambient_events_total := 0
var board_sounds_total := 0
var door_sounds_total := 0
var engine_rpm := IDLE_RPM
var engine_load := 0.0
var skid_level := 0.0
var last_impact_strength := 0.0
var music_active := true
var music_level := 0.0
var foot_brake_sounds_total := 0

var _audio_ok := false
var _rng := RandomNumberGenerator.new()
var _eng: AudioStreamPlayer
var _eng_load: AudioStreamPlayer
var _music: AudioStreamPlayer
var _roll: AudioStreamPlayer
var _screech: AudioStreamPlayer
var _amb: AudioStreamPlayer
var _amb_fx: AudioStreamPlayer
var _air: AudioStreamPlayer
var _gear_fx: AudioStreamPlayer
var _impact: AudioStreamPlayer
var _tick: AudioStreamPlayer
var _chime: AudioStreamPlayer
var _bell: AudioStreamWAV
var _cng: AudioStreamWAV

var _v_gear := 1
var _prev_changes := 0
var _prev_gear := "D"
var _prev_handbrake := false
var _prev_vel := Vector3.ZERO
var _prev_pos := Vector3.ZERO
var _impact_cool := 0.0
var _air_cool := 0.0
var _prev_braking := false
var _amb_timer := 4.0
var _started := false


func setup(bus_node) -> void:
	bus = bus_node
	_prev_gear = str(bus.gear)
	if bus.get("gear_change_count") != null:
		_prev_changes = int(bus.gear_change_count)
	if bus.get("gear_index") != null:
		_v_gear = int(bus.gear_index)
	_prev_pos = bus.global_position


## Small boarding tick, one per passenger who gets on the bus.
func play_board_tick(pitch: float = 1.0) -> void:
	if _tick == null:
		return
	board_sounds_total += 1
	_tick.pitch_scale = pitch
	_tick.play()


## Two-note door chime when the door opens or closes.
func play_door_chime() -> void:
	if _chime == null:
		return
	door_sounds_total += 1
	_chime.play()


func _ready() -> void:
	process_priority = 10
	# Keep running while the tree is paused so the music can fade out.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_audio_ok = _detect_audio()
	_build()


## Headless runs and machines without an audio driver report no driver (or the
## dummy driver). Sound is generated and played only when a real driver exists.
func _detect_audio() -> bool:
	if not is_inside_tree():
		return false
	var drv := ""
	if AudioServer.has_method("get_driver_name"):
		drv = str(AudioServer.get_driver_name())
	if drv == "" or drv == "Dummy":
		return false
	return AudioServer.get_bus_index("Master") >= 0


func set_music_active(active: bool) -> void:
	music_active = active


func _build() -> void:
	if not _audio_ok:
		return
	_rng.seed = 5052026
	_eng = _player("Engine", _make_engine(), -15.0)
	_eng_load = _player("EngineLoad", _make_engine_load(), -40.0)
	_music = _player("Music", _make_music(), MUSIC_DB)
	_roll = _player("Tyres", _make_roll(), -40.0)
	_screech = _player("Screech", _make_screech(), -30.0)
	_amb = _player("Ambient", _make_ambient(), AMBIENT_DB)
	_amb_fx = _player("AmbientFX", null, -22.0)
	_air = _player("AirBrake", _make_air_brake(), -10.0)
	_gear_fx = _player("GearChange", _make_gear_change(), -13.0)
	_impact = _player("Impact", _make_impact(), -6.0)
	_tick = _player("BoardTick", _make_board_tick(), -11.0)
	_chime = _player("DoorChime", _make_door_chime(), -13.0)
	_bell = _make_bell()
	_cng = _make_cng()
	_eng.play()
	_amb.play()
	_started = true


func _player(player_name: String, stream: AudioStream, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = player_name
	p.stream = stream
	p.volume_db = db
	# Volume sliders: music on "Music", engine / bus sounds on "Engine",
	# city bed on "Environment".
	if player_name == "Music":
		if AudioServer.get_bus_index("Music") >= 0:
			p.bus = "Music"
	elif player_name != "Ambient" and player_name != "AmbientFX" and AudioServer.get_bus_index("Engine") >= 0:
		p.bus = "Engine"
	elif AudioServer.get_bus_index("Environment") >= 0:
		p.bus = "Environment"
	add_child(p)
	return p


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	if not _audio_ok or not _started:
		return
	if get_tree().paused or bus == null:
		_update_music(dt)
		return
	_update_engine(dt)
	_update_tyres(dt)
	_update_events(dt)
	_update_ambient(dt)
	_update_music(dt)


# ------------------------------------------------------------------ per frame

func _update_engine(dt: float) -> void:
	# The bus gearbox gives the engine rpm for the current gear and speed;
	# the engine note (pitch) follows that rpm and the load (throttle).
	var throttle := clampf(bus.input_throttle, 0.0, 1.0)
	var target_rpm := IDLE_RPM + 140.0 * throttle
	if bus.get("bus_rpm") != null:
		target_rpm = clampf(float(bus.bus_rpm), IDLE_RPM, MAX_RPM + 40.0)
	var rate := 9.0 if target_rpm > engine_rpm else 6.0
	engine_rpm = lerpf(engine_rpm, target_rpm, clampf(rate * dt, 0.0, 1.0))
	var firing := engine_rpm * 0.05
	# Each bus folder has its own engine sound base (spec.cfg eng).
	var hz_scale := 1.0
	if bus.get("bus_engine_hz") != null:
		hz_scale = clampf(float(bus.bus_engine_hz) / 80.0, 0.5, 1.6)
	var rpm_ratio := clampf((engine_rpm - IDLE_RPM) / (MAX_RPM - IDLE_RPM), 0.0, 1.0)
	# bus_rpm comes from the gearbox, so every gear has its own pitch range.
	_eng.pitch_scale = clampf(firing / (ENG_BASE_HZ * hz_scale), 0.55, 2.6)
	# Engine load: pedal, low-rpm pull (start from stop / uphill) and road slope.
	var slope := 0.0
	if throttle > 0.05 and bus.has_method("get_global_transform"):
		var up: Vector3 = bus.global_transform.basis.y
		slope = clampf((1.0 - up.y) * 5.0, 0.0, 1.0)
	var load_target := clampf(throttle * (0.35 + 0.65 * (1.0 - rpm_ratio) * 0.6) + slope * throttle * 0.7, 0.0, 1.0)
	if load_target < engine_load:
		engine_load = lerpf(engine_load, load_target, clampf(8.0 * dt, 0.0, 1.0))
	else:
		engine_load = lerpf(engine_load, load_target, clampf(14.0 * dt, 0.0, 1.0))
	# Pitch and volume rise with rpm; lifting off drops both.
	_eng.volume_db = lerpf(-15.0, -5.0, clampf(rpm_ratio * 0.55 + engine_load * 0.45, 0.0, 1.0))
	# Low load throb: strong from a stop and uphill, silent on lift-off.
	if engine_load > 0.08:
		if not _eng_load.playing:
			_eng_load.play()
		_eng_load.volume_db = lerpf(-40.0, -7.0, engine_load)
		_eng_load.pitch_scale = 0.7 + rpm_ratio * 0.55
	elif _eng_load.playing:
		_eng_load.stop()
	# A small clunk at every gear change (auto shift up / down, D-N-R).
	var changes := 0
	if bus.get("gear_change_count") != null:
		changes = int(bus.gear_change_count)
	if changes != _prev_changes:
		_prev_changes = changes
		var up := true
		if bus.get("gear") != null and str(bus.gear) == "R":
			up = false
		elif bus.get("gear_index") != null and int(bus.gear_index) < _v_gear:
			up = false
		if bus.get("gear_index") != null:
			_v_gear = int(bus.gear_index)
		_play_gear(1.0 if up else 0.75)


func _update_tyres(dt: float) -> void:
	var kmh: float = bus.speed_kmh
	var speed_ratio := clampf(kmh / 90.0, 0.0, 1.0)
	var contact := false
	for w in bus.wheels:
		if w.is_in_contact():
			contact = true
			break
	# Light rolling noise.
	if contact and kmh > 1.0:
		_roll.volume_db = lerpf(-30.0, -11.0, clampf(kmh / 70.0, 0.0, 1.0))
		_roll.pitch_scale = 0.7 + speed_ratio * 0.9
		if not _roll.playing:
			_roll.play()
	elif _roll.playing:
		_roll.stop()
	# Screech: loose surfaces from the same surface table, hard braking,
	# handbrake at speed, or a sideways slide.
	var grip := Geo.surface_grip(bus.current_surface)
	var right: Vector3 = bus.global_transform.basis.x
	var lateral := absf(bus.linear_velocity.dot(right))
	var skid := 0.0
	if contact and kmh > 3.0:
		var low_grip := clampf((1.12 - grip) / 0.55, 0.0, 1.0)
		skid = maxf(skid, low_grip * clampf(kmh / 25.0, 0.0, 1.0))
		var brake_in := clampf(-bus.input_throttle, 0.0, 1.0)
		if brake_in > 0.45 and kmh > 12.0:
			skid = maxf(skid, clampf((brake_in - 0.45) / 0.4, 0.0, 1.0) * 0.85 * clampf(kmh / 30.0, 0.0, 1.0))
		if bus.handbrake_input and kmh > 8.0:
			skid = maxf(skid, 0.9)
		skid = maxf(skid, clampf((lateral - 1.2) / 3.5, 0.0, 1.0))
	skid = clampf(skid, 0.0, 1.0)
	skid_level = lerpf(skid_level, skid, clampf(dt * 7.0, 0.0, 1.0))
	if skid_level > 0.12 and contact and kmh > 3.0:
		if not _screech.playing:
			_screech.play()
		_screech.volume_db = lerpf(-24.0, -5.0, clampf((skid_level - 0.12) / 0.88, 0.0, 1.0))
		_screech.pitch_scale = 0.9 + skid_level * 0.22
	elif _screech.playing:
		_screech.stop()


func _update_events(dt: float) -> void:
	_impact_cool = maxf(0.0, _impact_cool - dt)
	var vel: Vector3 = bus.linear_velocity
	var pos: Vector3 = bus.global_position
	var h_now := Vector3(vel.x, 0.0, vel.z)
	var h_prev := Vector3(_prev_vel.x, 0.0, _prev_vel.z)
	var drop := (h_prev - h_now).length()
	var moved := pos.distance_to(_prev_pos)
	if _impact_cool <= 0.0 and moved < 5.0 and drop > IMPACT_MIN_DROP and h_prev.length() > 1.0 and drop < 30.0:
		_on_impact(drop)
		_impact_cool = IMPACT_COOLDOWN
	_prev_vel = vel
	_prev_pos = pos
	# Air brake hiss when the handbrake is set or released.
	var hb: bool = bus.handbrake_input
	if hb != _prev_handbrake:
		_prev_handbrake = hb
		_air.volume_db = -9.0 if hb else -11.0
		_air.pitch_scale = 0.95 if hb else 1.08
		_air.play()
		air_sounds_total += 1
	# Soft air hiss when the foot brake is pressed while the bus is moving.
	_air_cool = maxf(0.0, _air_cool - dt)
	var braking := clampf(-bus.input_throttle, 0.0, 1.0) > 0.3
	if braking and not _prev_braking and _air_cool <= 0.0 and bus.speed_kmh > 4.0:
		_air_cool = 0.7
		_air.volume_db = -15.0
		_air.pitch_scale = 1.12
		_air.play()
		foot_brake_sounds_total += 1
		air_sounds_total += 1
	_prev_braking = braking


func _on_impact(drop: float) -> void:
	impacts_total += 1
	last_impact_strength = drop
	var k := clampf((drop - IMPACT_MIN_DROP) / (IMPACT_FULL_DROP - IMPACT_MIN_DROP), 0.0, 1.0)
	_impact.volume_db = lerpf(-16.0, 0.0, k)
	_impact.pitch_scale = _rng.randf_range(0.92, 1.06)
	_impact.play()


func _play_gear(pitch: float) -> void:
	_gear_fx.pitch_scale = pitch
	_gear_fx.play()
	gear_sounds_total += 1


## True while the player is driving (not paused, no menu or summary open).
## The main game sets _ui_open for garage / settings / map and shows the
## summary panel at the end of a route day.
func _driving_ui() -> bool:
	var host := get_parent()
	if host == null:
		return true
	var ui = host.get("_ui_open")
	if ui != null and bool(ui):
		return false
	var sm = host.get("_summary_ui")
	if sm != null and sm.get("visible") != null and bool(sm.visible):
		return false
	return true


func _update_music(dt: float) -> void:
	if _music == null:
		return
	var active := music_active and _driving_ui() and not get_tree().paused
	var target := 1.0 if active else 0.0
	var rate := MUSIC_FADE_IN if active else MUSIC_FADE_OUT
	music_level = move_toward(music_level, target, dt / maxf(0.05, rate))
	if music_level <= 0.001:
		if _music.playing:
			_music.stop()
		return
	if not _music.playing:
		_music.play()
	_music.volume_db = MUSIC_DB + linear_to_db(maxf(music_level, 0.0001))


func _update_ambient(dt: float) -> void:
	if not _amb.playing:
		_amb.play()
	_amb_timer -= dt
	if _amb_timer <= 0.0:
		_amb_timer = _rng.randf_range(5.0, 11.0)
		_amb_fx.stream = _bell if _rng.randf() < 0.5 else _cng
		_amb_fx.volume_db = _rng.randf_range(-25.0, -19.0)
		_amb_fx.pitch_scale = _rng.randf_range(0.92, 1.08)
		_amb_fx.play()
		ambient_events_total += 1


# ------------------------------------------------------------- wave synthesis

func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	return _wav_rate(samples, loop, RATE)


func _wav_rate(samples: PackedFloat32Array, loop: bool, rate: int) -> AudioStreamWAV:
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = rate
	st.stereo = false
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	st.data = data
	if loop:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = 0
		st.loop_end = samples.size()
	return st


## Looping noise with soft low-pass filtering and a short crossfade at the
## loop point so there is no click.
func _noise_loop(dur: float, lp: float, lp2: float, gain: float) -> PackedFloat32Array:
	var count := int(dur * RATE)
	var fade := int(0.05 * RATE)
	var total := count + fade
	var raw := PackedFloat32Array()
	raw.resize(total)
	var y1 := 0.0
	var y2 := 0.0
	for i in total:
		var x := _rng.randf_range(-1.0, 1.0)
		y1 += lp * (x - y1)
		y2 += lp2 * (y1 - y2)
		raw[i] = y2 * gain
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		out[i] = raw[i]
	var f := float(fade)
	for i in fade:
		var a := float(i) / f
		out[i] = raw[i] * a + raw[count + i] * (1.0 - a)
	return out


func _make_engine() -> AudioStreamWAV:
	# Diesel character: 50 Hz firing fundamental, sub-rumble at 25 Hz, a few
	# harmonics and a noise knock on each firing pulse. 0.4 s = 20 cycles.
	var dur := 0.4
	var count := int(dur * RATE)
	var noise := _noise_loop(dur, 0.45, 0.55, 1.0)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(RATE)
		var ph := TAU * ENG_BASE_HZ * t
		var rumble := 0.50 * sin(ph) + 0.22 * sin(ph * 0.5) + 0.38 * sin(ph * 2.0 + 0.5) + 0.20 * sin(ph * 3.0 + 0.9) + 0.12 * sin(ph *4.0 + 0.2)
		var fire := pow(maxf(0.0, sin(ph * 0.5 + 0.6)), 3.0)
		var knock := noise[i] * (0.15 + 0.75 * fire)
		out[i] = (rumble * 0.62 + knock * 0.35) * 0.72
	return _wav(out, true)


func _make_engine_load() -> AudioStreamWAV:
	# Low diesel throb under load (pulling from a stop or uphill): 40 Hz pulse
	# with low-passed noise. 0.5 s loop.
	var dur := 0.5
	var count := int(dur * RATE)
	var noise := _noise_loop(dur, 0.05, 0.20, 1.0)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(RATE)
		var pulse := 0.55 + 0.45 * sin(TAU * 40.0 * t)
		var s := 0.65 * sin(TAU * 40.0 * t) + 0.35 * sin(TAU * 80.0 * t + 0.4) + noise[i] * 0.6
		out[i] = s * pulse * 0.58
	return _wav(out, true)


func _make_music() -> AudioStreamWAV:
	# Original calm driving track, 16 s seamless loop at 8 kHz mono.
	# Four 4 s chords (Am, Fmaj7, Cmaj, G) with a soft pad, a slow pluck
	# arpeggio and a quiet bass. Notes fade in and out, and the loop edges get
	# a short fade, so the loop point has no click or hard cut.
	var rate := MUSIC_RATE
	var dur := 16.0
	var count := int(rate * dur)
	var out := PackedFloat32Array()
	out.resize(count)
	var chords := [
		{"root": 110.0, "notes": [220.0, 261.63, 329.63, 440.0]},
		{"root": 87.31, "notes": [174.61, 220.0, 261.63, 329.63]},
		{"root": 130.81, "notes": [196.0, 261.63, 329.63, 392.0]},
		{"root": 98.0, "notes": [196.0, 246.94, 293.66, 392.0]},
	]
	var seg := 4.0
	var arp_period := 0.5
	for i in count:
		var t := float(i) / float(rate)
		var ci := clampi(int(t / seg), 0, 3)
		var ct := t - float(ci) * seg
		var chord: Dictionary = chords[ci]
		var pad_env := clampf(ct / 0.8, 0.0, 1.0) * clampf((seg - ct) / 0.9, 0.0, 1.0)
		var root := float(chord["root"])
		var notes: Array = chord["notes"]
		var s := 0.16 * sin(TAU * root * t) * pad_env
		for k in notes.size():
			var f := float(notes[k])
			s += (0.075 / float(1 + k)) * sin(TAU * f * t) * pad_env
			s += 0.02 * sin(TAU * f * 2.0 * t + 0.5) * pad_env
		var ai := int(ct / arp_period)
		var at := ct - float(ai) * arp_period
		var af := float(notes[ai % notes.size()])
		if ai % 4 == 3:
			af *= 2.0
		var arp_env := (1.0 - exp(-at * 120.0)) * exp(-at * 5.5)
		s += 0.10 * sin(TAU * af * at) * arp_env
		var bi := int(ct / 2.0)
		var bt := ct - float(bi) * 2.0
		var bass_env := (1.0 - exp(-bt * 30.0)) * exp(-bt * 1.8)
		s += 0.18 * sin(TAU * root * 0.5 * t) * bass_env
		out[i] = s * 0.62
	var fade := int(0.02 * rate)
	for i in fade:
		var a := float(i) / float(fade)
		out[i] *= a
		out[count - 1 - i] *= a
	return _wav_rate(out, true, rate)


func _make_roll() -> AudioStreamWAV:
	return _wav(_noise_loop(0.5, 0.30, 0.35, 0.55), true)


func _make_screech() -> AudioStreamWAV:
	# 0.4 s loop: 1100 Hz, 1650 Hz and 2200 Hz tones (whole cycles) with a
	# 10 Hz warble and band noise.
	var dur := 0.4
	var count := int(dur * RATE)
	var noise := _noise_loop(dur, 0.5, 0.9, 1.0)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(RATE)
		var w := 0.65 + 0.35 * sin(TAU * 10.0 * t)
		var s := 0.42 * sin(TAU * 1100.0 * t) + 0.30 * sin(TAU * 1650.0 * t + 0.7) + 0.18 * sin(TAU * 2200.0 * t)
		out[i] = (s * w * 0.55 + noise[i] * 0.35 * w) * 0.8
	return _wav(out, true)


func _make_ambient() -> AudioStreamWAV:
	# City hum: deep traffic rumble plus a softer mid band, with a slow swell.
	var dur := 1.2
	var count := int(dur * RATE)
	var low := _noise_loop(dur, 0.06, 0.25, 1.0)
	var mid := _noise_loop(dur, 0.35, 0.5, 1.0)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(RATE)
		var swell := 0.78 + 0.22 * sin(TAU * 2.5 * t)
		out[i] = (low[i] * 1.0 + mid[i] * 0.22) * swell * 0.7
	return _wav(out, true)


func _make_air_brake() -> AudioStreamWAV:
	# Air release hiss: bright noise with a fast attack and a short tail.
	var dur := 0.55
	var count := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var hi := 0.0
	var body := 0.0
	for i in count:
		var t := float(i) / float(RATE)
		var x := _rng.randf_range(-1.0, 1.0)
		hi += 0.75 * (x - hi)
		body += 0.22 * (hi - body)
		var env := (1.0 - exp(-t * 90.0)) * exp(-t * 6.5)
		out[i] = (hi * 0.40 + body * 0.95) * env * 0.66
	return _wav(out, false)


func _make_gear_change() -> AudioStreamWAV:
	# Short mechanical clunk: low thump, a tiny knock and a click.
	var dur := 0.16
	var count := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(RATE)
		var env := (1.0 - exp(-t * 320.0)) * exp(-t * 26.0)
		var click := _rng.randf_range(-1.0, 1.0) * exp(-t * 180.0)
		var s := 0.70 * sin(TAU * 95.0 * t) + 0.35 * sin(TAU * 210.0 * t) + click * 0.45
		out[i] = s * env * 0.75
	return _wav(out, false)


func _make_impact() -> AudioStreamWAV:
	# Crash: low boom, crumpling noise and a short metal ring.
	var dur := 0.6
	var count := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var lp := 0.0
	var lp2 := 0.0
	for i in count:
		var t := float(i) / float(RATE)
		var x := _rng.randf_range(-1.0, 1.0)
		lp += 0.35 * (x - lp)
		lp2 += 0.10 * (lp - lp2)
		var boom := 0.85 * sin(TAU * 52.0 * t) + 0.50 * sin(TAU * 88.0 * t + 0.3) + 0.30 * sin(TAU * 140.0 * t)
		var env_b := exp(-t * 9.0)
		var env_n := (1.0 - exp(-t * 400.0)) * exp(-t * 13.0)
		var ring := 0.25 * sin(TAU * 318.0 * t) * exp(-t * 22.0)
		out[i] = clampf(boom * env_b * 0.8 + lp2 * env_n * 1.6 + ring, -1.0, 1.0) * 0.9
	return _wav(out, false)


func _make_board_tick() -> AudioStreamWAV:
	# Short bright tick for one passenger stepping aboard.
	var dur := 0.09
	var count := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(RATE)
		var env := (1.0 - exp(-t * 500.0)) * exp(-t * 45.0)
		var s := 0.75 * sin(TAU * 880.0 * t) + 0.30 * sin(TAU * 1320.0 * t)
		out[i] = s * env * 0.7
	return _wav(out, false)


func _make_door_chime() -> AudioStreamWAV:
	# Two-note door chime: ding (660 Hz) then dong (880 Hz).
	var dur := 0.42
	var count := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(RATE)
		var s := 0.0
		if t < 0.19:
			s = sin(TAU * 660.0 * t) * exp(-t * 12.0)
		else:
			var u := t - 0.19
			s = sin(TAU * 880.0 * u) * exp(-u * 11.0)
		var env := 1.0 - exp(-t * 700.0)
		out[i] = s * env * 0.6
	return _wav(out, false)


func _make_bell() -> AudioStreamWAV:
	# Rickshaw bell: two bright pings close together.
	var dur := 0.5
	var count := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(RATE)
		var s := 0.0
		for k in 2:
			var t0 := 0.0 if k == 0 else 0.17
			if t >= t0:
				var u := t - t0
				var amp := 0.6 if k == 0 else 1.0
				s += (sin(TAU * 2150.0 * u) + 0.5 * sin(TAU * 2960.0 * u) + 0.25 * sin(TAU * 4300.0 * u)) * exp(-u * 16.0) * amp
		out[i] = s * 0.30
	return _wav(out, false)


func _make_cng() -> AudioStreamWAV:
	# CNG three-wheeler putter: 24 Hz pulses that fade away.
	var dur := 0.7
	var count := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var lp := 0.0
	for i in count:
		var t := float(i) / float(RATE)
		var x := _rng.randf_range(-1.0, 1.0)
		lp += 0.30 * (x - lp)
		var pul := pow(maxf(0.0, sin(TAU * 24.0 * t)), 4.0)
		var env := (1.0 - exp(-t * 30.0)) * exp(-t * 3.2)
		var s := (sin(TAU * 120.0 * t) * 0.5 + sin(TAU * 240.0 * t) * 0.3 + lp * 1.2) * pul
		out[i] = s * env * 0.42
	return _wav(out, false)
