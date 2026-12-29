extends RefCounted
## Shohag Paribahan — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: orange body, yellow pinstripe over a green twin band, light roof (Shohag Paribahan).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Shohag", "lettering": "SHOHAG", "logo": "SHOHAG", "cls": "AC coach",
		"front": "volvo", "rear": "high", "lamps": "stack", "mirror": "coach",
		"roof_style": "sleeper", "deco": "twin", "drive_style": "coach",
		"paint": Color(0.780, 0.220, 0.080), "paint2": Color(0.500, 0.120, 0.040), "roof": Color(0.940, 0.930, 0.900),
		"stripe1": Color(0.980, 0.820, 0.180), "stripe2": Color(0.080, 0.300, 0.160), "letter_color": Color(1.000, 0.980, 0.920),
		"bumper": Color(0.300, 0.200, 0.100), "seat": Color(0.360, 0.200, 0.120), "seat2": Color(0.880, 0.860, 0.800),
		"dest": "COX'S BAZAR", "seat_rows": 11,
	}
