extends RefCounted
## Green Line Paribahan — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: green body, yellow band with dark blue wave stripe, white roof (Green Line Paribahan coaches).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Green Line", "lettering": "GREEN LINE", "logo": "GREEN LINE", "cls": "AC coach",
		"front": "scania", "rear": "vent", "lamps": "swept", "mirror": "coach",
		"roof_style": "ac", "deco": "wave", "drive_style": "coach",
		"paint": Color(0.100, 0.480, 0.200), "paint2": Color(0.050, 0.300, 0.100), "roof": Color(0.940, 0.940, 0.920),
		"stripe1": Color(0.860, 0.860, 0.160), "stripe2": Color(0.080, 0.160, 0.420), "letter_color": Color(1.000, 0.990, 0.940),
		"bumper": Color(0.720, 0.730, 0.740), "seat": Color(0.160, 0.320, 0.220), "seat2": Color(0.840, 0.880, 0.820),
		"dest": "CHATTOGRAM", "seat_rows": 11,
	}
