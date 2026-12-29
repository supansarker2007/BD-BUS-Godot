extends RefCounted
## Shah Fateh Ali Paribahan — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: maroon body, gold pinstripe over a white twin band, cream roof (Shah Fateh Ali Paribahan).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Shah Fateh Ali", "lettering": "SHAH FATEH ALI", "logo": "SHAH FATEH ALI", "cls": "AC coach",
		"front": "scania", "rear": "smooth", "lamps": "quad", "mirror": "coach",
		"roof_style": "ac", "deco": "twin", "drive_style": "coach",
		"paint": Color(0.420, 0.060, 0.080), "paint2": Color(0.260, 0.030, 0.050), "roof": Color(0.920, 0.900, 0.840),
		"stripe1": Color(0.950, 0.780, 0.220), "stripe2": Color(0.980, 0.960, 0.900), "letter_color": Color(1.000, 0.960, 0.860),
		"bumper": Color(0.240, 0.080, 0.080), "seat": Color(0.300, 0.160, 0.180), "seat2": Color(0.860, 0.820, 0.780),
		"dest": "DHAKA", "seat_rows": 11,
	}
