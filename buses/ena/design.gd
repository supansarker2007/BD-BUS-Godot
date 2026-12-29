extends RefCounted
## Ena Transport — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: Ena Transport red body, yellow pinstripe over a white twin band, cream roof.
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Ena", "lettering": "ENA", "logo": "ENA", "cls": "Company bus",
		"front": "scania", "rear": "grille", "lamps": "swept", "mirror": "standard",
		"roof_style": "flat", "deco": "twin", "drive_style": "coach",
		"paint": Color(0.620, 0.100, 0.100), "paint2": Color(0.360, 0.050, 0.050), "roof": Color(0.900, 0.880, 0.820),
		"stripe1": Color(0.960, 0.800, 0.160), "stripe2": Color(0.960, 0.960, 0.940), "letter_color": Color(1.000, 0.960, 0.860),
		"bumper": Color(0.180, 0.180, 0.200), "seat": Color(0.420, 0.200, 0.200), "seat2": Color(0.880, 0.840, 0.800),
		"dest": "RAJSHAHI", "seat_rows": 11,
	}
