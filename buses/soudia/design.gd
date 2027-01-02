extends RefCounted
## Soudia Coach Service — design file for the v0.16.9 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: dark green body, gold band with cream pinstripe, cream roof (Soudia Coach Service).
## Basis: Soudia Coach Service palette kept; the 2027-01 photo check found only the operator Facebook photo page, no clear bus still, so this palette is unconfirmed.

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
