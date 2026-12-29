extends RefCounted
## Eagle Express — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: blue body, yellow band with red pinstripe, white roof (Eagle Express coaches; v0.15.1 palette).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Eagle", "lettering": "EAGLE", "logo": "EAGLE", "cls": "Company bus",
		"front": "hyundai", "rear": "high", "lamps": "quad", "mirror": "standard",
		"roof_style": "flat", "deco": "band", "drive_style": "coach",
		"paint": Color(0.080, 0.220, 0.420), "paint2": Color(0.050, 0.130, 0.260), "roof": Color(0.920, 0.920, 0.900),
		"stripe1": Color(0.950, 0.760, 0.160), "stripe2": Color(0.700, 0.120, 0.100), "letter_color": Color(1.000, 0.940, 0.720),
		"bumper": Color(0.660, 0.670, 0.690), "seat": Color(0.240, 0.300, 0.440), "seat2": Color(0.860, 0.880, 0.900),
		"dest": "KHULNA", "seat_rows": 11,
	}
