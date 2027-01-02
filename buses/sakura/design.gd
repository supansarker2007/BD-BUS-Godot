extends RefCounted
## Sakura Paribahan — design file for the v0.16.9 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: pink body, white wave stripe with gold pinstripe, light roof (Sakura Paribahan).
## Basis: Sakura Paribahan palette kept; the 2027-01 photo check found only a video snippet of a green-white Sakura bus, not a reliable fleet photo, so this palette is unconfirmed.

static func data() -> Dictionary:
	return {
		"operator": "Sakura", "lettering": "SAKURA", "logo": "SAKURA", "cls": "AC coach",
		"front": "volvo", "rear": "vent", "lamps": "swept", "mirror": "coach",
		"roof_style": "sleeper", "deco": "wave", "drive_style": "coach",
		"paint": Color(0.800, 0.240, 0.420), "paint2": Color(0.520, 0.120, 0.280), "roof": Color(0.940, 0.920, 0.900),
		"stripe1": Color(1.000, 0.980, 0.940), "stripe2": Color(0.960, 0.780, 0.240), "letter_color": Color(1.000, 0.980, 0.960),
		"bumper": Color(0.860, 0.840, 0.820), "seat": Color(0.400, 0.200, 0.300), "seat2": Color(0.900, 0.860, 0.840),
		"dest": "COX'S BAZAR", "seat_rows": 11,
	}
