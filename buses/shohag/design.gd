extends RefCounted
## Shohag Paribahan — design file for the v0.16.9 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: orange body, yellow pinstripe over a green twin band, light roof (Shohag Paribahan).
## Basis: Orange Shohag fleet identity kept; the 2027-01 photo check found official Shohag Prestige video posts but no clear still photo for exact stripes, so stripe shades are unconfirmed.

static func data() -> Dictionary:
	return {
		"operator": "Shohag", "lettering": "SHOHAG", "logo": "SHOHAG", "cls": "AC coach",
		"front": "volvo", "rear": "high", "lamps": "stack", "mirror": "coach",
		"roof_style": "sleeper", "deco": "twin", "drive_style": "coach",
		"paint": Color(0.800, 0.230, 0.060), "paint2": Color(0.500, 0.120, 0.040), "roof": Color(0.940, 0.930, 0.900),
		"stripe1": Color(0.980, 0.820, 0.180), "stripe2": Color(0.080, 0.300, 0.160), "letter_color": Color(1.000, 0.980, 0.920),
		"bumper": Color(0.300, 0.200, 0.100), "seat": Color(0.360, 0.200, 0.120), "seat2": Color(0.880, 0.860, 0.800),
		"dest": "COX'S BAZAR", "seat_rows": 11,
	}
