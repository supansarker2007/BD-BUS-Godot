extends RefCounted
## Hanif Enterprise — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: blue body, white and red double stripe, white roof (Hanif Enterprise coaches).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Hanif", "lettering": "HANIF", "logo": "HANIF", "cls": "AC coach",
		"front": "volvo", "rear": "vent", "lamps": "quad", "mirror": "coach",
		"roof_style": "sleeper", "deco": "double", "drive_style": "coach",
		"paint": Color(0.060, 0.200, 0.520), "paint2": Color(0.030, 0.120, 0.340), "roof": Color(0.940, 0.940, 0.920),
		"stripe1": Color(0.920, 0.920, 0.950), "stripe2": Color(0.800, 0.120, 0.100), "letter_color": Color(1.000, 1.000, 1.000),
		"bumper": Color(0.680, 0.700, 0.720), "seat": Color(0.300, 0.220, 0.420), "seat2": Color(0.880, 0.860, 0.900),
		"dest": "CHITTAGONG", "seat_rows": 11,
	}
