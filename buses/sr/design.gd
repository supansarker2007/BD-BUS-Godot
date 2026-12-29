extends RefCounted
## SR Travels — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: orange body, yellow band with dark red arrow stripe, light roof (SR Travels coaches).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "SR", "lettering": "SR TRAVELS", "logo": "SR TRAVELS", "cls": "AC coach",
		"front": "merc", "rear": "smooth", "lamps": "stack", "mirror": "coach",
		"roof_style": "sleeper", "deco": "arrow", "drive_style": "coach",
		"paint": Color(0.800, 0.300, 0.060), "paint2": Color(0.440, 0.080, 0.060), "roof": Color(0.950, 0.940, 0.900),
		"stripe1": Color(1.000, 0.900, 0.300), "stripe2": Color(0.440, 0.080, 0.060), "letter_color": Color(1.000, 1.000, 0.960),
		"bumper": Color(0.260, 0.140, 0.100), "seat": Color(0.340, 0.260, 0.220), "seat2": Color(0.880, 0.860, 0.820),
		"dest": "COX'S BAZAR", "seat_rows": 11,
	}
