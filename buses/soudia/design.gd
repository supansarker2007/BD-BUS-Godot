extends RefCounted
## Soudia Paribahan — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: dark green body, gold band with cream pinstripe, cream roof (Soudia Paribahan).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Soudia", "lettering": "SOUDIA", "logo": "SOUDIA", "cls": "AC coach",
		"front": "merc", "rear": "smooth", "lamps": "quad", "mirror": "coach",
		"roof_style": "sleeper", "deco": "band", "drive_style": "coach",
		"paint": Color(0.050, 0.300, 0.180), "paint2": Color(0.030, 0.180, 0.100), "roof": Color(0.920, 0.900, 0.820),
		"stripe1": Color(0.900, 0.740, 0.200), "stripe2": Color(0.960, 0.940, 0.880), "letter_color": Color(1.000, 0.960, 0.840),
		"bumper": Color(0.580, 0.500, 0.260), "seat": Color(0.240, 0.280, 0.220), "seat2": Color(0.860, 0.840, 0.760),
		"dest": "DHAKA", "seat_rows": 11,
	}
