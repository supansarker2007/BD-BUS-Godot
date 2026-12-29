extends RefCounted
## Hea Coach — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: green body, yellow band with red pinstripe, cream roof (Hea Coach).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Hea", "lettering": "HEA", "logo": "HEA", "cls": "AC coach",
		"front": "scania", "rear": "grille", "lamps": "swept", "mirror": "coach",
		"roof_style": "ac", "deco": "band", "drive_style": "coach",
		"paint": Color(0.030, 0.380, 0.200), "paint2": Color(0.020, 0.240, 0.120), "roof": Color(0.900, 0.890, 0.840),
		"stripe1": Color(0.960, 0.780, 0.100), "stripe2": Color(0.680, 0.100, 0.080), "letter_color": Color(1.000, 0.960, 0.840),
		"bumper": Color(0.050, 0.240, 0.130), "seat": Color(0.220, 0.300, 0.480), "seat2": Color(0.860, 0.860, 0.820),
		"dest": "DHAKA", "seat_rows": 11,
	}
