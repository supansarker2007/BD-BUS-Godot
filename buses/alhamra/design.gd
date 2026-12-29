extends RefCounted
## Alhamra Paribahan — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: blue body, yellow band with red wave stripe, light roof (Alhamra Paribahan buses, Dhaka).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Alhamra", "lettering": "ALHAMRA", "logo": "ALHAMRA", "cls": "Local bus",
		"front": "flat", "rear": "high", "lamps": "quad", "mirror": "city",
		"roof_style": "flat", "deco": "wave", "drive_style": "city",
		"paint": Color(0.100, 0.320, 0.580), "paint2": Color(0.060, 0.180, 0.360), "roof": Color(0.910, 0.900, 0.860),
		"stripe1": Color(0.950, 0.840, 0.300), "stripe2": Color(0.800, 0.200, 0.100), "letter_color": Color(1.000, 0.980, 0.900),
		"bumper": Color(0.200, 0.210, 0.240), "seat": Color(0.260, 0.300, 0.420), "seat2": Color(0.840, 0.860, 0.900),
		"dest": "UTTARA", "seat_rows": 11,
	}
