extends RefCounted
## v0.15.0 road ride texture: unevenness that follows the real OSM road.
## Pure functions only (no state), so the bus, the tests and the cost report
## use the same numbers. Height offsets are tiny (centimetres): the road mesh
## and bridge deck heights never move. The bus body reacts through its
## suspension (model pitch/roll) and the camera adds a small damped shake.

## Ride profiles: amp = unevenness in metres, joint = spacing of slab / brick
## joints in metres (0 = none), pothole = chance per metre, patch = broad
## patching per metre, roll = body roll gain, pitch = pitch gain.
const PROFILES := {
	"asphalt": {"amp": 0.010, "joint": 0.0, "pothole": 0.006, "patch": 0.030, "roll": 0.45, "pitch": 0.40},
	"concrete": {"amp": 0.030, "joint": 6.0, "pothole": 0.012, "patch": 0.020, "roll": 0.70, "pitch": 0.60},
	"brick": {"amp": 0.042, "joint": 1.4, "pothole": 0.018, "patch": 0.015, "roll": 0.85, "pitch": 0.75},
	"broken": {"amp": 0.070, "joint": 4.0, "pothole": 0.070, "patch": 0.060, "roll": 1.0, "pitch": 0.9},
	"gravel": {"amp": 0.058, "joint": 0.0, "pothole": 0.030, "patch": 0.020, "roll": 0.9, "pitch": 0.8},
	"dirt": {"amp": 0.078, "joint": 0.0, "pothole": 0.050, "patch": 0.030, "roll": 1.0, "pitch": 0.9},
	"construction": {"amp": 0.092, "joint": 5.0, "pothole": 0.060, "patch": 0.030, "roll": 1.0, "pitch": 1.0},
	"mud": {"amp": 0.088, "joint": 0.0, "pothole": 0.045, "patch": 0.050, "roll": 1.0, "pitch": 0.9},
}
## Asphalt is smoother on big roads and rougher on small streets.
const ASPHALT_CLASS_AMP := {
	"motorway": 0.006, "motorway_link": 0.007, "trunk": 0.006, "trunk_link": 0.008,
	"primary": 0.008, "primary_link": 0.009, "secondary": 0.010, "secondary_link": 0.011,
	"tertiary": 0.012, "tertiary_link": 0.013, "residential": 0.020, "unclassified": 0.022,
	"living_street": 0.020, "road": 0.024, "service": 0.026, "track": 0.030,
}
const SERVICE_BUMP_EVERY := 46.0
const SERVICE_BUMP_H := 0.075
const BRIDGE_JOINT_EVERY := 18.0
const FLYOVER_JOINT_EVERY := 26.0
const MAX_Y := 0.12
const MAX_PITCH := 0.030
const MAX_ROLL := 0.025


static func _h(n: int) -> float:
	## Deterministic value in -1..1 from an integer.
	var x := (n * 1103515245 + 12345) & 0x7fffffff
	x = (x ^ (x >> 13)) * 1274126177 & 0x7fffffff
	return float(x % 20001) / 10000.0 - 1.0


static func _u(n: int) -> float:
	return (_h(n) + 1.0) * 0.5


## Profile for one piece of road: surface class + road class + structure.
static func profile(surface: String, highway: String, bridge: bool = false, flyover: bool = false) -> Dictionary:
	var key := surface if PROFILES.has(surface) else "asphalt"
	var p: Dictionary = (PROFILES[key] as Dictionary).duplicate()
	p["id"] = key
	if key == "asphalt":
		p["amp"] = float(ASPHALT_CLASS_AMP.get(highway, 0.014))
		# Service roads carry speed humps; a few residential streets too.
		p["bumps"] = highway == "service"
		p["bump_every"] = SERVICE_BUMP_EVERY if highway == "service" else 0.76
	else:
		p["bumps"] = highway == "service"
		p["bump_every"] = SERVICE_BUMP_EVERY if highway == "service" else 0.76
	p["bridge"] = bridge
	p["flyover"] = flyover
	p["joint_every"] = 0.0
	if bridge:
		p["joint_every"] = BRIDGE_JOINT_EVERY
	elif flyover:
		p["joint_every"] = FLYOVER_JOINT_EVERY
	elif float(p["joint"]) > 0.0:
		p["joint_every"] = float(p["joint"])
	return p


## Sample the ride at travelled distance `dist` (metres) for this road piece.
## Returns {"y": offset m, "pitch": rad, "roll": rad, "thud": 0..1, "rough": m}
## Pure and deterministic: same inputs, same ride texture.
static func evaluate(dist: float, surface: String, highway: String, bridge: bool, flyover: bool, speed: float, t: float) -> Dictionary:
	var p := profile(surface, highway, bridge, flyover)
	var amp: float = float(p["amp"])
	var d := maxf(0.0, dist)
	var y := 0.0
	var thud := 0.0
	var spd := clampf(absf(speed) / 30.0, 0.0, 1.0)
	# Continuous unevenness: two noise octaves, scaled by the profile.
	var cell_a := 2.4
	var cell_b := 0.9
	var ia := int(floor(d / cell_a))
	var fa := d / cell_a - float(ia)
	y += amp * 0.55 * (_h(ia * 7 + 11) * (1.0 - fa) + _h((ia + 1) * 7 + 11) * fa)
	var ib := int(floor(d / cell_b))
	var fb := d / cell_b - float(ib)
	y += amp * 0.30 * (_h(ib * 13 + 5) * (1.0 - fb) + _h((ib + 1) * 13 + 5) * fb)
	# Slab / brick joints: a short dip every joint_every metres.
	var je := float(p["joint_every"])
	if je > 0.01:
		var jf := fmod(d, je)
		var pulse := maxf(0.0, 1.0 - absf(jf - 0.12) / 0.35)
		y -= amp * 0.9 * pulse * pulse
		thud = maxf(thud, pulse * (0.35 + 0.35 * spd))
	# Broad patches: a few metres of slightly different level.
	var pc: float = float(p["patch"])
	if pc > 0.001:
		var pcell := 11.0
		var pi := int(floor(d / pcell))
		if _u(pi * 31 + 3) < pc * pcell:
			var pf := d / pcell - float(pi)
			var w := sin(clampf(pf, 0.0, 1.0) * PI)
			y += amp * 0.55 * (_h(pi * 17 + 9) * 0.5 + 0.5) * w
	# Potholes: localised dips with a short thud.
	var pot: float = float(p["pothole"])
	if pot > 0.0001:
		var ocell := 8.0
		var oi := int(floor(d / ocell))
		if _u(oi * 53 + 7) < pot * ocell:
			var at := _u(oi * 29 + 1) * ocell
			if d >= float(oi) * ocell + 6.0:
				at = (d - float(oi) * ocell) - 0.6
			var off := d - (float(oi) * ocell + at)
			var depth := amp * (1.6 + _u(oi * 41 + 13) * 2.2)
			if absf(off) < 0.35:
				var q := 1.0 - absf(off) / 0.35
				y -= depth * q * q
				thud = maxf(thud, q * (0.5 + 0.5 * spd))
	# Speed bumps / humps on service roads.
	if bool(p["bumps"]):
		var every: float = float(p["bump_every"])
		var boff := fmod(d, every)
		if boff < 1.3:
			var q2 := sin(boff / 1.3 * PI)
			y += SERVICE_BUMP_H * q2
			thud = maxf(thud, q2 * 0.55)
	# Rumble at the expansion joints of bridges and flyovers.
	var jb := 0.0
	if bridge:
		jb = maxf(0.0, 1.0 - absf(fmod(d, BRIDGE_JOINT_EVERY) - 0.25) / 0.4)
	elif flyover:
		jb = maxf(0.0, 1.0 - absf(fmod(d, FLYOVER_JOINT_EVERY) - 0.25) / 0.45)
	if jb > 0.0:
		y -= amp * 2.0 * jb * jb
		thud = maxf(thud, jb * 0.9)
	# Left / right wheel track difference gives a gentle body roll.
	var roll_src := amp * 0.6 * _h(ib * 19 + 23) * float(p["roll"])
	var roll := clampf(roll_src, -MAX_ROLL, MAX_ROLL) * (0.4 + 0.6 * spd)
	# Pitch from the slope of the unevenness.
	var slope := (_h((ib + 1) * 13 + 5) - _h(ib * 13 + 5)) * amp * 0.30 / cell_b
	var pitch := clampf(slope * float(p["pitch"]) * 2.2 + amp * 0.12 * _h(ia * 5 + 2) * float(p["pitch"]), -MAX_PITCH, MAX_PITCH) * (0.5 + 0.5 * spd)
	y = clampf(y, -MAX_Y, 0.10)
	return {"y": y, "pitch": pitch, "roll": roll, "thud": clampf(thud, 0.0, 1.0), "rough": amp}


## Rough-surface wear in taka per metre (economy: repair grows on rough roads).
static func wear_per_m(surface: String) -> float:
	match surface:
		"asphalt":
			return 0.0015
		"concrete":
			return 0.004
		"brick":
			return 0.006
		"broken":
			return 0.020
		"gravel":
			return 0.010
		"dirt":
			return 0.014
		"construction":
			return 0.022
		"mud":
			return 0.018
	return 0.006
