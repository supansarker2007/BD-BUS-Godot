extends RefCounted
## Akota Paribahan — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: green body, yellow and red double stripe, cream roof (Akota Paribahan local buses, Dhaka).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Akota", "lettering": "AKOTA", "logo": "AKOTA", "cls": "Local bus",
		"front": "flat", "rear": "grille", "lamps": "round", "mirror": "city",
		"roof_style": "flat", "deco": "double", "drive_style": "city",
		"paint": Color(0.060, 0.460, 0.340), "paint2": Color(0.040, 0.280, 0.200), "roof": Color(0.900, 0.890, 0.840),
		"stripe1": Color(0.960, 0.800, 0.160), "stripe2": Color(0.760, 0.120, 0.100), "letter_color": Color(1.000, 0.970, 0.860),
		"bumper": Color(0.300, 0.310, 0.330), "seat": Color(0.300, 0.260, 0.200), "seat2": Color(0.860, 0.840, 0.780),
		"dest": "MIRPUR", "seat_rows": 11,
	}
