extends RefCounted
## Bikash Paribahan — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: blue body, yellow and red double stripe, white roof (Bikash Paribahan city buses, Dhaka).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Bikash", "lettering": "BIKASH", "logo": "BIKASH", "cls": "City bus",
		"front": "flat", "rear": "vent", "lamps": "round", "mirror": "city",
		"roof_style": "flat", "deco": "double", "drive_style": "city",
		"paint": Color(0.080, 0.420, 0.680), "paint2": Color(0.040, 0.260, 0.460), "roof": Color(0.920, 0.920, 0.900),
		"stripe1": Color(0.980, 0.840, 0.200), "stripe2": Color(0.780, 0.120, 0.100), "letter_color": Color(1.000, 0.980, 0.940),
		"bumper": Color(0.820, 0.820, 0.800), "seat": Color(0.240, 0.300, 0.400), "seat2": Color(0.880, 0.880, 0.860),
		"dest": "MOTIJHEEL", "seat_rows": 11,
	}
